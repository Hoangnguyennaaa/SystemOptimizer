#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

if [[ -z "${THEOS:-}" ]]; then
    if [[ -d "$HOME/theos" ]]; then
        export THEOS="$HOME/theos"
    elif [[ -d "/opt/theos" ]]; then
        export THEOS="/opt/theos"
    else
        echo "[!] Error: THEOS environment variable is not set and ~/theos was not found." >&2
        exit 1
    fi
fi

echo "[*] Using THEOS=$THEOS"
make clean || true
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless

LATEST_DEB=$(ls -t packages/*.deb 2>/dev/null | head -n 1 || true)
if [[ -z "$LATEST_DEB" ]]; then
    echo "[!] Error: No .deb package produced in packages/." >&2
    exit 1
fi

cp "$LATEST_DEB" ../DuoPad_rootless.deb
cp "$LATEST_DEB" ./DuoPad_rootless.deb
echo "[+] Build succeeded: $LATEST_DEB -> ../DuoPad_rootless.deb"
