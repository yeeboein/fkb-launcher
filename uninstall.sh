#!/usr/bin/env bash
# Removes FKB Launcher. Leaves Waydroid, Sober and your config alone.
set -euo pipefail
PREFIX="${PREFIX:-$HOME/.local}"
rm -f "$PREFIX/bin/fkb-launcher" "$PREFIX/bin/fkb-launcher-gui" \
      "$PREFIX/share/applications/fkb-launcher.desktop" "$PREFIX/share/applications/org.fkb.Launcher.desktop" \
      "$PREFIX/share/icons/hicolor/scalable/apps/org.fkb.Launcher.svg"
rm -rf "$PREFIX/share/fkb-launcher"
command -v update-desktop-database >/dev/null && update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
echo "FKB Launcher removed. Config (if any) is in ${XDG_CONFIG_HOME:-$HOME/.config}/fkb-launcher"
