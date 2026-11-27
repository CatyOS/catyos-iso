#!/usr/bin/env bash

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "ERROR: Run inside the root ISO builder."
    exit 1
fi

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_DIR="$PROJECT_ROOT/localrepo"
KEY_DIR="/root/catyos-signing"

cd "$REPO_DIR"

shopt -s nullglob
packages=(calamares-*.pkg.tar.zst)

if [[ ${#packages[@]} -ne 1 ]]; then
    echo "ERROR: Expected exactly one Calamares package."
    exit 1
fi

install -d -m 700 "$KEY_DIR"

get_key() {
    gpg --homedir "$KEY_DIR" --with-colons \
        --list-secret-keys |
        awk -F: '$1=="fpr" && !found {print $10; found=1}'
}

KEY_ID="$(get_key)"

if [[ -z "$KEY_ID" ]]; then
    gpg --homedir "$KEY_DIR" \
        --batch --pinentry-mode loopback \
        --passphrase '' \
        --quick-generate-key \
        "CatyOS Development Signing" ed25519 sign 1y

    KEY_ID="$(get_key)"
fi

test -n "$KEY_ID"

pacman-key --init

gpg --homedir "$KEY_DIR" --export "$KEY_ID" |
    pacman-key --add -

pacman-key --lsign-key "$KEY_ID"

for package in "${packages[@]}"; do
    gpg --homedir "$KEY_DIR" \
        --local-user "$KEY_ID" \
        --batch --yes --detach-sign "$package"

    pacman-key --verify "$package.sig" "$package"
done

rm -f catyos.db catyos.db.tar.gz \
      catyos.files catyos.files.tar.gz

repo-add --include-sigs catyos.db.tar.gz "${packages[@]}"

echo "CatyOS repository prepared successfully."
