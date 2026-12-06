#!/usr/bin/env bash
# Installs FKB Launcher for the current user (no root needed).
#   ./install.sh            install to ~/.local
#   PREFIX=/usr/local sudo -E ./install.sh   system-wide
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${PREFIX:-$HOME/.local}"
bindir="$PREFIX/bin"
appdir="$PREFIX/share/applications"

case "$(uname -m)" in
    aarch64|arm64) ;;
    *) echo "note: this machine is $(uname -m); FKB Launcher is built for ARM64 but will install anyway." >&2 ;;
esac

install -Dm755 "$here/bin/fkb-launcher" "$bindir/fkb-launcher"
install -Dm644 "$here/share/applications/fkb-launcher.desktop" "$appdir/fkb-launcher.desktop"
# Absolute path in Exec so browsers work even if ~/.local/bin is not on PATH.
sed -i -e "s|^Exec=fkb-launcher |Exec=$bindir/fkb-launcher |" \
       -e "s|'fkb-launcher |'$bindir/fkb-launcher |" "$appdir/fkb-launcher.desktop"

if command -v update-desktop-database >/dev/null; then
    update-desktop-database "$appdir" 2>/dev/null || true
fi
if command -v xdg-mime >/dev/null && [[ "$PREFIX" == "$HOME"/* ]]; then
    xdg-mime default fkb-launcher.desktop x-scheme-handler/roblox-player
    xdg-mime default fkb-launcher.desktop x-scheme-handler/roblox
fi

echo "FKB Launcher installed to $bindir/fkb-launcher"
case ":$PATH:" in *":$bindir:"*) ;; *) echo "note: add $bindir to your PATH to run 'fkb-launcher' from a terminal." ;; esac
echo "Next: run 'fkb-launcher doctor' to check your setup."
