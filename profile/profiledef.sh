#!/usr/bin/env bash
# shellcheck disable=SC2034

iso_name="catyos"
iso_label="CATYOS_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"
iso_publisher="CatyOS Project"
iso_application="CatyOS Live Environment"
iso_version="$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y.%m.%d)"
install_dir="arch"
bootmodes=('bios.syslinux'
           'uefi.grub')
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'xz' '-Xbcj' 'x86,arm64' '-b' '1M' '-Xdict-size' '1M')
bootstrap_tarball_compression=('zstd' '-c' '-T0' '--auto-threads=logical' '--long' '-19')
kernel_params_aarch64="clk_ignore_unused pd_ignore_unused arm64.nopauth"
declare -gA file_permissions=(
  ["/etc/polkit-1/rules.d/49-catyos-live-timezone.rules"]="0:0:644"
  ["/etc/polkit-1/rules.d/49-catyos-live-installer.rules"]="0:0:644"
  ["/usr/lib/tmpfiles.d/catyos-runtime.conf"]="0:0:644"
  ["/etc/sudoers.d/90-catyos-runtime"]="0:0:440"
  ["/usr/lib/catyos/live-admin-setup"]="0:0:755"
  ["/etc/systemd/system/catyos-live-admin.service"]="0:0:644"
  ["/usr/bin/catyos-installer"]="0:0:755"
  ["/usr/bin/catyos-live-shortcuts"]="0:0:755"
  ["/usr/lib/catyos/welcome-autostart"]="0:0:755"
  ["/etc/shadow"]="0:0:400"
  ["/root"]="0:0:750"
  ["/root/.automated_script.sh"]="0:0:755"
  ["/root/.gnupg"]="0:0:700"
  ["/usr/local/bin/choose-mirror"]="0:0:755"
  ["/usr/local/bin/Installation_guide"]="0:0:755"
  ["/usr/local/bin/livecd-sound"]="0:0:755"
  ["/usr/lib/catyos/default-wallpaper"]="0:0:755" \
)
