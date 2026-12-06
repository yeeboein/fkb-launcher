#!/usr/bin/env bash
# Tests for FKB Launcher. Uses a fake `waydroid` on PATH; no Android needed.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
launcher="$here/../bin/fkb-launcher"
pass=0 fail=0

eq() { # eq <name> <expected> <actual>
    if [[ "$2" == "$3" ]]; then ((pass++)); else ((fail++)); printf 'FAIL %s\n  want: %s\n  got:  %s\n' "$1" "$2" "$3"; fi
}

# ---- link translation
uri() { FKB_NO_LOG=1 "$launcher" uri "$1"; }
eq "web play button" "roblox://placeId=920587237" \
   "$(uri 'roblox-player:1+launchmode:play+gameinfo:abc+launchtime:1700000000+placelauncherurl:https%3A%2F%2Fassetgame.roblox.com%2Fgame%2FPlaceLauncher.ashx%3Frequest%3DRequestGame%26browserTrackerId%3D1%26placeId%3D920587237%26isPlayTogetherGame%3Dfalse+browsertrackerid:1+robloxLocale:en_us+gameLocale:en_us')"
eq "games url" "roblox://placeId=606849621" "$(uri 'https://www.roblox.com/games/606849621/Jailbreak')"
eq "games start url" "roblox://placeId=123" "$(uri 'https://www.roblox.com/games/start?placeId=123&launchData=x')"
eq "roblox scheme" "roblox://placeId=42" "$(uri 'roblox://experiences/start?placeId=42')"
eq "private server" "roblox://placeId=99&linkCode=AbC123" "$(uri 'https://www.roblox.com/games/99/X?privateServerLinkCode=AbC123')"
eq "bare roblox link passthrough" "roblox://navigation/home" "$(uri 'roblox://navigation/home')"
eq "unknown link" "" "$(uri 'https://example.com/')"

# ---- launch flow against a fake waydroid
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home"
cat >"$tmp/bin/waydroid" <<'FAKE'
#!/usr/bin/env bash
echo "waydroid $*" >>"$FAKE_LOG"
case "$1 ${2:-}" in
  "status ") printf 'Session:\tRUNNING\nContainer:\tRUNNING\n' ;;
  "app list") printf 'Name: Roblox\npackageName: com.roblox.client\n' ;;
esac
FAKE
printf '#!/bin/sh\nexit 0\n' >"$tmp/bin/systemctl"
printf '#!/bin/sh\nexit 1\n' >"$tmp/bin/flatpak"   # Sober not installed
chmod +x "$tmp/bin/"*
run() { HOME="$tmp/home" PATH="$tmp/bin:$PATH" FAKE_LOG="$tmp/log" FKB_NO_LOG=1 "$launcher" "$@" 2>/dev/null; }

: >"$tmp/log"; run 'https://www.roblox.com/games/555/Foo'
eq "join via intent" "waydroid app intent android.intent.action.VIEW roblox://placeId=555" "$(grep 'app intent' "$tmp/log")"

: >"$tmp/log"; run
eq "plain launch" "waydroid app launch com.roblox.client" "$(grep 'app launch' "$tmp/log")"

# config file selects backend; env var overrides config
mkdir -p "$tmp/home/.config/fkb-launcher"
echo 'FKB_BACKEND=sober' >"$tmp/home/.config/fkb-launcher/config"
run; eq "config backend=sober errors when Sober missing" "1" "$?"
: >"$tmp/log"; FKB_BACKEND=waydroid run
eq "env overrides config" "waydroid app launch com.roblox.client" "$(grep 'app launch' "$tmp/log")"
# shellcheck disable=SC2016
echo 'FKB_BACKEND=$(touch '"$tmp"'/pwned)' >"$tmp/home/.config/fkb-launcher/config"
run >/dev/null; eq "config is not executed" "no" "$([[ -e $tmp/pwned ]] && echo yes || echo no)"

run doctor >/dev/null; eq "doctor exits 0" "0" "$?"

echo "passed: $pass  failed: $fail"
(( fail == 0 ))
