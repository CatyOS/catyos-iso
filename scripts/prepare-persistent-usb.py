#!/usr/bin/env python3
"""Prepare persistent storage on a freshly flashed CatyOS USB."""

import json
import os
import re
import stat
import struct
import subprocess
import sys
from pathlib import Path


LABEL = "CATYOS_PERSIST"
SECTOR_SIZE = 512
ALIGNMENT = 2048
MIN_SECTORS = 2 * 1024 * 1024


def fail(message):
    raise SystemExit(f"ERROR: {message}")


def run(*args):
    subprocess.run(args, check=True)


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def inspect_disk(device):
    data = json.loads(output(
        "lsblk", "--json", "--tree", "-o",
        "PATH,TYPE,TRAN,MOUNTPOINTS", device
    ))["blockdevices"][0]

    if data["type"] != "disk" or data["tran"] != "usb":
        fail("Target must be a physical USB disk.")

    def check(node):
        if any(node.get("mountpoints") or []):
            fail(f"Device is in use: {node['path']}")

        holders = Path("/sys/class/block") / \
            Path(node["path"]).name / "holders"

        if holders.exists() and any(holders.iterdir()):
            fail(f"Device has active holders: {node['path']}")

        for child in node.get("children", []):
            check(child)

    check(data)


if os.geteuid() != 0:
    fail("Run this utility with sudo.")

if len(sys.argv) != 3:
    fail("Usage: prepare-persistent-usb.py IMAGE.iso /dev/sdX")

iso = Path(sys.argv[1]).resolve()
device = os.path.realpath(sys.argv[2])

if not iso.is_file():
    fail("ISO image not found.")

if not re.fullmatch(r"/dev/sd[a-z]+", device):
    fail("Unsupported USB device path.")

if not stat.S_ISBLK(os.stat(device).st_mode):
    fail("Target is not a block device.")

inspect_disk(device)

if int(output("blockdev", "--getss", device)) != SECTOR_SIZE:
    fail("Only 512-byte logical sectors are supported.")

existing = subprocess.run(
    ["blkid", "-c", "/dev/null", "-L", LABEL],
    capture_output=True
)

if existing.returncode == 0:
    fail("A persistent storage partition already exists.")

image_size = iso.stat().st_size
disk_size = int(output("blockdev", "--getsize64", device))

if image_size < 65536:
    fail("Invalid ISO image.")

if disk_size // SECTOR_SIZE > 0xFFFFFFFF:
    fail("Device exceeds supported MBR capacity.")

image_sectors = (image_size + 511) // 512
start = ((image_sectors + ALIGNMENT - 1) // ALIGNMENT) * ALIGNMENT
length = disk_size // SECTOR_SIZE - start

if length < MIN_SECTORS:
    fail("At least 1 GiB of unused storage is required.")

with iso.open("rb") as source:
    head = source.read(65536)
    source.seek(image_size - 65536)
    tail = source.read(65536)

mbr = head[:512]

if mbr[510:512] != b"\x55\xaa":
    fail("Invalid MBR signature.")

# Reject protective MBRs used by native GPT disks.
if any(mbr[offset + 4] == 0xEE for offset in (446, 462, 478, 494)):
    fail("Native GPT partition tables are not supported.")

# Hybrid ISO images may contain auxiliary GPT metadata.
# Determine the actual partition layout independently.
tables = []

for candidate in (str(iso), device):
    try:
        table = json.loads(
            output("sfdisk", "--json", candidate)
        )["partitiontable"]
    except (subprocess.CalledProcessError, json.JSONDecodeError, KeyError):
        fail(f"Cannot determine partition table: {candidate}")

    if table.get("label") != "dos":
        fail(f"Unsupported partition table: {candidate}")

    if table.get("sectorsize") != SECTOR_SIZE:
        fail(f"Unsupported sector size: {candidate}")

    partitions = table.get("partitions", [])

    if len(partitions) != 2:
        fail(f"Unexpected partition count: {candidate}")

    tables.append([
        (
            partition["start"],
            partition["size"],
            partition["type"].lower(),
            partition.get("bootable", False)
        )
        for partition in partitions
    ])

if tables[0] != tables[1]:
    fail("USB partition layout does not match the ISO.")

if head[512:520] == b"EFI PART":
    print("PASS: CatyOS hybrid MBR with auxiliary GPT metadata.")
else:
    print("PASS: CatyOS MBR partition layout.")

if head[32769:32774] != b"CD001":
    fail("ISO9660 signature not found.")

# Require the existing CatyOS hybrid partition layout.
first = mbr[446:462]
second = mbr[462:478]

if first[0] != 0x80 or first[4] != 0 or second[4] != 0xEF:
    fail("Unexpected CatyOS hybrid partition layout.")

for entry in (first, second):
    part_start, part_size = struct.unpack_from("<II", entry, 8)

    if part_size == 0 or part_start + part_size > image_sectors:
        fail("Existing partition extends beyond the ISO image.")

if any(mbr[478:510]):
    fail("Reserved partition entries are already occupied.")

print("\n===== CATYOS PERSISTENT USB =====")
print(f"Target:              {device}")
print(f"ISO size:            {image_size / 2**30:.2f} GiB")
print(f"Persistent storage:  {length * 512 / 2**30:.2f} GiB")
print(f"Filesystem:          ext4")
print(f"Label:               {LABEL}")

print("\nWARNING: The new storage partition will be formatted.")
print("Existing CatyOS boot partition entries will be preserved.")

if input(f"Type {device} to continue: ").strip() != device:
    fail("Operation cancelled.")

inspect_disk(device)

# Exclusive access prevents changes while the disk is in use.
fd = os.open(device, os.O_RDWR | os.O_EXCL)

try:
    if os.pread(fd, 65536, 0) != head:
        fail("USB does not match the supplied ISO.")

    if os.pread(fd, 65536, image_size - 65536) != tail:
        fail("USB image tail does not match.")

    # Modify only the third MBR partition entry.
    # Preserve boot code and the first two partition entries.
    entry = struct.pack(
        "<B3sB3sII",
        0,
        b"\xfe\xff\xff",
        0x83,
        b"\xfe\xff\xff",
        start,
        length
    )

    updated = mbr[:478] + entry + mbr[494:]

    if os.pwrite(fd, updated, 0) != 512:
        fail("Incomplete MBR write.")

    os.fsync(fd)

    if os.pread(fd, 512, 0) != updated:
        fail("Partition table write verification failed.")

finally:
    os.close(fd)

run("blockdev", "--rereadpt", device)
run("udevadm", "settle")

partition = device + "3"

if not os.path.exists(partition):
    fail("New partition was not detected.")

inspect_disk(device)

sysfs = Path("/sys/class/block") / Path(partition).name

if int((sysfs / "start").read_text()) != start:
    fail("Unexpected partition start.")

if int((sysfs / "size").read_text()) != length:
    fail("Unexpected partition size.")

def has_storage_signature(returncode, probe_output):
    if returncode == 2:
        return False

    if returncode == 8:
        return True

    if returncode != 0:
        fail(f"Filesystem detection failed: exit {returncode}.")

    tags = set()

    for line in probe_output.splitlines():
        if not line.strip():
            continue

        key, separator, value = line.partition("=")

        if not separator:
            fail("Unexpected filesystem probe output.")

        tags.add(key)

    if not tags:
        fail("Empty successful filesystem probe.")

    # Partition-entry metadata is not a filesystem signature.
    return any(
        key != "DEVNAME" and not key.startswith("PART_ENTRY_")
        for key in tags
    )


signature = subprocess.run(
    ["blkid", "--probe", "--output", "export", partition],
    capture_output=True,
    text=True
)

if has_storage_signature(signature.returncode, signature.stdout):
    run("wipefs", "--no-act", partition)
    fail("Existing storage signature detected. Manual review required.")

print("PASS: No existing filesystem signature.")


print("\n===== CREATING PERSISTENT FILESYSTEM =====")

run("mkfs.ext4", "-L", LABEL, "-m", "1", partition)
run("sync")

print("\n===== PREPARATION COMPLETE =====")
print("Reboot and select Start CatyOS (Persistent USB).")
