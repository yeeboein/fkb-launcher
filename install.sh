#!/usr/bin/env bash
# Installs FKB Launcher for the current user (no root needed).
#   ./install.sh                              install to ~/.local
#   sudo PREFIX=/usr/local ./install.sh       system-wide
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${PREFIX:-$HOME/.local}"
bindir="$PREFIX/bin"
appdir="$PREFIX/share/applications"
icondir="$PREFIX/share/icons/hicolor/scalable/apps"
trdir="$PREFIX/share/fkb-launcher/translations"

case "$(uname -m)" in
    aarch64|arm64) ;;
    *) echo "note: this machine is $(uname -m); FKB Launcher is built for ARM64 but will install anyway." >&2 ;;
esac

install -Dm755 "$here/bin/fkb-launcher"     "$bindir/fkb-launcher"
install -Dm755 "$here/bin/fkb-launcher-gui" "$bindir/fkb-launcher-gui"
install -Dm644 "$here/share/applications/fkb-launcher.desktop"      "$appdir/fkb-launcher.desktop"
install -Dm644 "$here/share/applications/org.fkb.Launcher.desktop"  "$appdir/org.fkb.Launcher.desktop"
install -Dm644 "$here/share/icons/hicolor/scalable/apps/org.fkb.Launcher.svg" "$icondir/org.fkb.Launcher.svg"

for f in "$here"/share/fkb-launcher/translations/*.json; do
    install -Dm644 "$f" "$trdir/$(basename "$f")"
done

# Absolute paths in Exec= so browsers and menus work even if ~/.local/bin is not on PATH.
sed -i -e "s|^Exec=fkb-launcher-gui|Exec=$bindir/fkb-launcher-gui|" \
       -e "s|^Exec=fkb-launcher|Exec=$bindir/fkb-launcher|" \
       "$appdir/fkb-launcher.desktop" "$appdir/org.fkb.Launcher.desktop"

command -v update-desktop-database >/dev/null && update-desktop-database "$appdir" 2>/dev/null || true
command -v gtk-update-icon-cache  >/dev/null && gtk-update-icon-cache -q -t "$PREFIX/share/icons/hicolor" 2>/dev/null || true
if command -v xdg-mime >/dev/null && [[ "$PREFIX" == "$HOME"/* ]]; then
    xdg-mime default fkb-launcher.desktop x-scheme-handler/roblox-player
    xdg-mime default fkb-launcher.desktop x-scheme-handler/roblox
fi

echo "FKB Launcher installed: $bindir/fkb-launcher (command line) and fkb-launcher-gui (window)"
case ":$PATH:" in *":$bindir:"*) ;; *) echo "note: add $bindir to your PATH to run it from a terminal." ;; esac
python3 -c 'import gi; gi.require_version("Adw","1"); gi.require_version("Gtk","4.0")' 2>/dev/null ||
    echo "note: the window needs python3, PyGObject, GTK 4 and libadwaita (Arch: python-gobject gtk4 libadwaita; Gentoo: dev-python/pygobject gui-libs/gtk gui-libs/libadwaita)."
echo "Next: run 'fkb-launcher doctor', then open FKB Launcher from your app menu."
