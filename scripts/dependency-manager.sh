#!/usr/bin/env bash

catyos_manage_dependencies() (
    set -euo pipefail

    local mode="$1"
    local container="$2"
    local manifest="$3"

    shift 3

    local -a runtime=("$@")
    local temporary

    temporary="$(mktemp)" || return 1
    trap 'rm -f "$temporary"' EXIT

    if ! "${runtime[@]}" exec "$container" \
        pacman -Q | LC_ALL=C sort > "$temporary"; then

        echo "ERROR: Dependency inventory failed." >&2
        return 1
    fi

    if [[ ! -s "$temporary" ]]; then
        echo "ERROR: Empty dependency inventory." >&2
        return 1
    fi

    case "$mode" in
        --capture)
            if [[ -e "$manifest" ]]; then
                echo "ERROR: Baseline already exists." >&2
                echo "Existing manifest preserved." >&2
                return 1
            fi

            mkdir -p "$(dirname "$manifest")" || return 1

            install -m 644 "$temporary" "$manifest" || return 1

            echo "Dependency baseline captured: $manifest"
            ;;

        --check)
            if [[ ! -s "$manifest" ]]; then
                echo "ERROR: Dependency baseline missing." >&2
                return 1
            fi

            if ! cmp -s "$manifest" "$temporary"; then
                echo "ERROR: Dependency version drift detected." >&2

                diff -u "$manifest" "$temporary" || true

                return 1
            fi

            echo "$container: Dependency baseline PASS"
            ;;

        *)
            echo "ERROR: Unsupported dependency operation." >&2
            return 1
            ;;
    esac

    echo "Installed packages: $(wc -l < "$temporary")"
)
