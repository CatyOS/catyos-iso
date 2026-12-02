#!/usr/bin/env bash

# Validate host requirements without modifying the host.
catyos_host_preflight() {
    local mode="${1:-rootless}"
    local command
    local -a missing=()
    local -a required=(
        podman
        git
        flock
        python3
        bash
        realpath
        sha256sum
    )

    case "$mode" in
        rootless)
            if (( EUID == 0 )); then
                echo "ERROR: Run as a normal user." >&2
                return 1
            fi
            ;;
        rootful)
            required+=(sudo)
            ;;
        *)
            echo "ERROR: Invalid preflight mode." >&2
            return 1
            ;;
    esac

    if [[ "$(uname -m)" != "x86_64" ]]; then
        echo "ERROR: Unsupported host architecture." >&2
        return 1
    fi

    for command in "${required[@]}"; do
        if ! command -v "$command" >/dev/null 2>&1; then
            missing+=("$command")
        fi
    done

    if (( ${#missing[@]} > 0 )); then
        echo "ERROR: Missing host dependencies:" >&2
        printf '  %s\n' "${missing[@]}" >&2

        echo "Fedora:" >&2
        echo "  sudo dnf install podman git util-linux python3 coreutils bash sudo" >&2

        echo "Ubuntu / Kubuntu:" >&2
        echo "  sudo apt install podman git util-linux python3 coreutils bash sudo" >&2

        return 1
    fi

    echo "===== CATYOS HOST PREFLIGHT ====="

    if [[ -r /etc/os-release ]]; then
        (
            source /etc/os-release
            echo "Host OS: ${PRETTY_NAME:-Unknown}"
        )
    fi

    echo "Architecture: $(uname -m)"
    echo "Podman: $(podman --version)"
    echo "Git: $(git --version)"
    echo "Execution mode: $mode"
    echo "Host dependency validation: PASS"
}
