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

# ---- fake system: waydroid, systemctl, pgrep, flatpak
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/state" "$tmp/apks"
cat >"$tmp/bin/waydroid" <<'FAKE'
#!/usr/bin/env bash
echo "waydroid $*" >>"$FAKE_STATE/log"
case "$*" in
  status)           printf 'Session:\tRUNNING\nVendor type:\tMAINLINE\n' ;;
  "app list")       [[ -e "$FAKE_STATE/installed" ]] && printf 'Name: Roblox\npackageName: com.roblox.client\n' ;;
  "app install "*)  touch "$FAKE_STATE/installed" ;;
  "-w container start") touch "$FAKE_STATE/container" ;;
esac
exit 0
FAKE
printf '#!/bin/sh\nexit 0\n' >"$tmp/bin/systemctl"
# shellcheck disable=SC2016
printf '#!/bin/sh\n[ -e "$FAKE_STATE/container" ]\n' >"$tmp/bin/pgrep"
printf '#!/bin/sh\nexit 1\n' >"$tmp/bin/flatpak"   # Sober not installed
chmod +x "$tmp/bin/"*
run() { HOME="$tmp/home" PATH="$tmp/bin:$PATH" FAKE_STATE="$tmp/state" FKB_NO_LOG=1 FKB_NO_GUI=1 \
        FKB_INIT="${FKB_INIT:-systemd}" "$launcher" "$@" </dev/null 2>"$tmp/err"; }
reset() { rm -f "$tmp/state/"*; : >"$tmp/state/log"; }
err() { cat "$tmp/err"; }

# ---- fake APKs (zip files with a manifest naming the package in UTF-16, like real ones)
mkapk() { # mkapk <out> <package> <abi...>
    python3 -I - "$@" <<'PY'
import sys, zipfile
out, pkg, *abis = sys.argv[1:]
with zipfile.ZipFile(out, "w") as z:
    z.writestr("AndroidManifest.xml", b"\x03\x00\x08\x00" + pkg.encode("utf-16-le") + b"\x00\x00")
    z.writestr("classes.dex", b"dex\n035\x00")
    for abi in abis:
        z.writestr(f"lib/{abi}/libroblox.so", b"\x7fELF")
PY
}
mkapk "$tmp/apks/roblox-arm64.apk"  com.roblox.client arm64-v8a
mkapk "$tmp/apks/roblox-univ.apk"   com.roblox.client arm64-v8a armeabi-v7a x86_64
mkapk "$tmp/apks/roblox-armv7.apk"  com.roblox.client armeabi-v7a
mkapk "$tmp/apks/roblox-x86.apk"    com.roblox.client x86_64
mkapk "$tmp/apks/roblox-base.apk"   com.roblox.client
mkapk "$tmp/apks/other-arm64.apk"   com.example.game  arm64-v8a
cp "$tmp/apks/roblox-arm64.apk" "$tmp/apks/roblox.xapk"
echo "not a zip" >"$tmp/apks/broken.apk"

run check-apk "$tmp/apks/roblox-arm64.apk"; eq "arm64 APK accepted" 0 $?
run check-apk "$tmp/apks/roblox-univ.apk";  eq "universal APK accepted" 0 $?
run check-apk "$tmp/apks/roblox-armv7.apk"; eq "32-bit ARM APK rejected" 1 $?
grep -q 'not a 64-bit ARM build (it contains: armeabi-v7a)' "$tmp/err"; eq "armv7 reason" 0 $?
run check-apk "$tmp/apks/roblox-x86.apk";   eq "x86_64 APK rejected" 1 $?
run check-apk "$tmp/apks/roblox-base.apk";  eq "split base APK rejected" 1 $?
run check-apk "$tmp/apks/other-arm64.apk";  eq "non-Roblox APK rejected" 1 $?
FKB_FORCE=1 run check-apk "$tmp/apks/other-arm64.apk"; eq "FKB_FORCE allows non-Roblox" 0 $?
run check-apk "$tmp/apks/roblox.xapk";      eq "bundle rejected" 1 $?
run check-apk "$tmp/apks/broken.apk";       eq "broken zip rejected" 1 $?
run check-apk "$tmp/apks/missing.apk";      eq "missing file rejected" 1 $?

# ---- install + launch
reset; run install-apk "$tmp/apks/roblox-armv7.apk"
eq "wrong APK never reaches waydroid" "" "$(grep 'app install' "$tmp/state/log")"

reset; run install-apk "$tmp/apks/roblox-arm64.apk"
eq "install-apk installs" "waydroid app install $tmp/apks/roblox-arm64.apk" "$(grep 'app install' "$tmp/state/log")"

reset; run
eq "launch without Roblox and no terminal/picker fails" 1 $?
grep -q "Run 'fkb-launcher install-apk'" "$tmp/err"; eq "tells user how to pick an APK" 0 $?
eq "no download attempted" "" "$(grep -Ei 'curl|wget|http' "$tmp/state/log")"

reset; touch "$tmp/state/installed"
run 'https://www.roblox.com/games/555/Foo'
eq "join via intent" "waydroid app intent android.intent.action.VIEW roblox://placeId=555" "$(grep 'app intent' "$tmp/state/log")"

reset; touch "$tmp/state/installed"; run
eq "plain launch" "waydroid app launch com.roblox.client" "$(grep 'app launch' "$tmp/state/log")"

# Gentoo/OpenRC without an init script, or any other init: starts the container manager itself
reset; touch "$tmp/state/installed"; FKB_INIT=openrc run; eq "openrc fallback launch ok" 0 $?
grep -q 'waydroid -w container start' "$tmp/state/log"; eq "openrc fallback starts container" 0 $?
reset; touch "$tmp/state/installed"; FKB_INIT=other run; eq "no-init fallback launch ok" 0 $?

# ---- config file
mkdir -p "$tmp/home/.config/fkb-launcher"
echo 'FKB_BACKEND=sober' >"$tmp/home/.config/fkb-launcher/config"
reset; run; eq "config backend=sober errors when Sober missing" 1 $?
reset; touch "$tmp/state/installed"; FKB_BACKEND=waydroid run
eq "env overrides config" "waydroid app launch com.roblox.client" "$(grep 'app launch' "$tmp/state/log")"
# shellcheck disable=SC2016
echo 'FKB_BACKEND=$(touch '"$tmp"'/pwned)' >"$tmp/home/.config/fkb-launcher/config"
run >/dev/null; eq "config is not executed" "no" "$([[ -e $tmp/pwned ]] && echo yes || echo no)"
rm "$tmp/home/.config/fkb-launcher/config"

run doctor >/dev/null; eq "doctor exits 0" 0 $?
for d in arch gentoo; do
    out="$(FKB_INIT=openrc HOME="$tmp/home" PATH="$tmp/bin:$PATH" FAKE_STATE="$tmp/state" FKB_NO_LOG=1 \
           bash -c 'D=$2; source "$1"; distro_id() { echo "$D"; }; hint install; hint binder' _ "$launcher" "$d")"
    case $d in
      arch)   if [[ "$out" == *AUR* && "$out" == *linux-zen* ]]; then rc=0; else rc=1; fi; eq "arch hints" 0 "$rc" ;;
      gentoo) if [[ "$out" == *GURU* && "$out" == *CONFIG_ANDROID_BINDERFS* ]]; then rc=0; else rc=1; fi; eq "gentoo hints" 0 "$rc" ;;
    esac
done

# ---- status (machine-readable state the window reads)
st() { FKB_TEST_ARCH="$1" FKB_TEST_PAGESIZE="$2" FKB_TEST_MODEL="$3" FKB_TEST_GPU="$4" FKB_TEST_BINDER=1 run status; }
out="$(st aarch64 4096 'Raspberry Pi 5' 1)"
eq "status: arm64 key present and 1" "arm64=1" "$(grep '^arm64=' <<<"$out")"
eq "status: every key is lowercase [a-z0-9_] = value" "0" "$(grep -vcE '^[a-z0-9_]+=' <<<"$out")"
out="$(st x86_64 4096 'PC' 1)"
eq "status: x86 is not arm64" "arm64=0" "$(grep '^arm64=' <<<"$out")"
out="$(st aarch64 16384 'Apple MacBook Neo (A18 Pro)' 0)"
eq "status: Apple Silicon detected" "apple_silicon=1" "$(grep '^apple_silicon=' <<<"$out")"
eq "status: 16K pages reported" "page_size=16384" "$(grep '^page_size=' <<<"$out")"
eq "status: no GPU reported" "gpu=0" "$(grep '^gpu=' <<<"$out")"
grep -q '^hint_gpu=.*Aurora' <<<"$out"; eq "status: Apple GPU hint is about the missing driver, points to Aurora" 0 $?
out="$(st aarch64 16384 'Apple MacBook Neo (A18 Pro)' 1)"
eq "status: Apple chip with a GPU driver is not blocked" "gpu=1" "$(grep '^gpu=' <<<"$out")"
reset
out="$(st aarch64 4096 'Raspberry Pi 5' 1)"
eq "status: session running, Roblox not installed" "roblox=0" "$(grep '^roblox=' <<<"$out")"
touch "$tmp/state/installed"
out="$(st aarch64 4096 'Raspberry Pi 5' 1)"
eq "status: session running, Roblox installed" "roblox=1" "$(grep '^roblox=' <<<"$out")"

# ---- VM backend (no binder needed): fake qemu, qemu-img, adb
mkdir -p "$tmp/vmbin"
cat >"$tmp/vmbin/qemu-system-aarch64" <<'FAKE'
#!/usr/bin/env bash
echo "qemu $*" >>"$FAKE_STATE/log"
[[ "$*" == *"-device help"* ]] && { echo 'name "virtio-gpu-gl-pci"'; exit 0; }
while [[ $# -gt 0 ]]; do [[ "$1" == -pidfile ]] && pf="$2"; shift; done
echo $$ >"$pf"; touch "$FAKE_STATE/vmup"
sleep 20
FAKE
cat >"$tmp/vmbin/qemu-img" <<'FAKE'
#!/usr/bin/env bash
echo "qemu-img $*" >>"$FAKE_STATE/log"
for a; do last="$a"; done; : >"$last"
FAKE
cat >"$tmp/vmbin/adb" <<'FAKE'
#!/usr/bin/env bash
echo "adb $*" >>"$FAKE_STATE/log"
[[ "$1" == -s ]] && shift 2
case "$*" in
  devices)                       printf 'List of devices attached\n127.0.0.1:5555\tdevice\n' ;;
  "shell getprop sys.boot_completed") echo 1 ;;
  "shell pm list packages com.roblox.client") [[ -e "$FAKE_STATE/vminstalled" ]] && echo package:com.roblox.client ;;
  install*)                      touch "$FAKE_STATE/vminstalled" ;;
esac
exit 0
FAKE
chmod +x "$tmp/vmbin/"*
echo fakeimage >"$tmp/android.img"; echo fakefw >"$tmp/fw.fd"
vmrun() { HOME="$tmp/home" PATH="$tmp/vmbin:$tmp/bin:$PATH" FAKE_STATE="$tmp/state" FKB_NO_LOG=1 FKB_NO_GUI=1 \
          XDG_STATE_HOME="$tmp/vmstate" FKB_TEST_BINDER=0 FKB_TEST_KVM="${KVM:-1}" FKB_VM_IMAGE="${IMG-$tmp/android.img}" \
          FKB_VM_FIRMWARE="$tmp/fw.fd" FKB_VM_BOOT_TIMEOUT=6 FKB_INIT=systemd "$launcher" "$@" </dev/null 2>"$tmp/err"; }
vmstop() { [[ -f "$tmp/vmstate/fkb-launcher/vm/qemu.pid" ]] && kill "$(cat "$tmp/vmstate/fkb-launcher/vm/qemu.pid")" 2>/dev/null; rm -rf "$tmp/vmstate"; sleep 0.2; }
trap 'vmstop; rm -rf "$tmp"' EXIT

reset; vmstop
eq "auto picks vm when there is no binder and an image is set" "backend=vm" "$(vmrun status | grep '^backend=')"
eq "auto stays on waydroid with no image" "backend=waydroid" "$(IMG= vmrun status | grep '^backend=')"
eq "status: kvm and qemu detected" "kvm=1 qemu=1 vm_image=1" \
   "$(vmrun status | grep -E '^(kvm|qemu|vm_image)=' | sort -r | tr '\n' ' ' | sed 's/ $//' | awk '{print $1" "$2" "$3}' | sed 's/vm_image=1 qemu=1 kvm=1/kvm=1 qemu=1 vm_image=1/')"
eq "status: roblox unknown while VM is off" "roblox=-1" "$(vmrun status | grep '^roblox=')"
eq "status: only one roblox= line" 1 "$(vmrun status | grep -c '^roblox=')"

KVM=0 vmrun install-apk "$tmp/apks/roblox-arm64.apk"; eq "vm without KVM fails" 1 $?
grep -q '/dev/kvm is not usable' "$tmp/err"; eq "vm without KVM explains why" 0 $?
IMG= FKB_BACKEND=vm vmrun install-apk "$tmp/apks/roblox-arm64.apk"; eq "vm without image fails" 1 $?
grep -q 'no Android image chosen' "$tmp/err"; eq "vm without image says how to set one" 0 $?

reset; vmstop
vmrun install-apk "$tmp/apks/roblox-armv7.apk"; eq "vm: wrong APK rejected before booting" 1 $?
eq "vm: no QEMU started for a bad APK" "" "$(grep '^qemu ' "$tmp/state/log")"

reset; vmstop
vmrun install-apk "$tmp/apks/roblox-arm64.apk"; eq "vm: install-apk works" 0 $?
grep -q -- '-accel kvm -cpu host' "$tmp/state/log"; eq "vm: QEMU uses KVM" 0 $?
grep -q 'hostfwd=tcp:127.0.0.1:5555-:5555' "$tmp/state/log"; eq "vm: adb port forwarded to localhost only" 0 $?
grep -q 'qemu-img create.*-b '"$tmp"'/android.img' "$tmp/state/log"; eq "vm: user image used as read-only backing file" 0 $?
grep -q 'adb -s 127.0.0.1:5555 install -r '"$tmp"'/apks/roblox-arm64.apk' "$tmp/state/log"; eq "vm: APK installed with adb" 0 $?
eq "vm: status says Roblox installed" "roblox=1" "$(vmrun status | grep '^roblox=')"

reset; touch "$tmp/state/vminstalled"
vmrun; grep -q 'shell monkey -p com.roblox.client' "$tmp/state/log"; eq "vm: launch starts Roblox app" 0 $?
eq "vm: launch reuses the running VM" 0 "$(grep -c '^qemu .*-name' "$tmp/state/log")"
reset; touch "$tmp/state/vminstalled"
vmrun 'roblox-player:1+placelauncherurl:https%3A%2F%2Fx%2Fgame%2FPlaceLauncher.ashx%3FplaceId%3D77'
grep -q "am start -a android.intent.action.VIEW -d 'roblox://placeId=77' com.roblox.client" "$tmp/state/log"; eq "vm: join link opened as Android intent" 0 $?
eq "vm: waydroid never touched" "" "$(grep '^waydroid' "$tmp/state/log")"

other="$tmp/other.img"; echo x >"$other"
vmrun install-apk "$tmp/apks/roblox-arm64.apk"   # creates the overlay for android.img
kill "$(cat "$tmp/vmstate/fkb-launcher/vm/qemu.pid")" 2>/dev/null; sleep 0.3   # stop the VM, keep its disk
IMG="$other" vmrun install-apk "$tmp/apks/roblox-arm64.apk"; eq "vm: changed image refused (keeps your install safe)" 1 $?
grep -q 'image changed' "$tmp/err"; eq "vm: changed image explained" 0 $?
vmstop

# ---- translations: every UI string translated in every language, placeholders intact
tr_report="$(python3 -I - "$here/../bin/fkb-launcher-gui" "$here/../share/fkb-launcher/translations" <<'PY'
import ast, glob, json, os, re, sys
src, trdir = sys.argv[1], sys.argv[2]
keys = {n.args[0].value for n in ast.walk(ast.parse(open(src, encoding="utf-8").read()))
        if isinstance(n, ast.Call) and isinstance(n.func, ast.Name) and n.func.id == "_"
        and n.args and isinstance(n.args[0], ast.Constant)}
ph = lambda t: sorted(re.findall(r"\{\w+\}", t))
files = sorted(glob.glob(os.path.join(trdir, "*.json")))
print("files", len(files))
for f in files:
    d = json.load(open(f, encoding="utf-8"))
    code = os.path.basename(f)[:-5]
    for k in sorted(keys - set(d)):  print(f"{code}: missing: {k[:60]}")
    for k in sorted(set(d) - keys):  print(f"{code}: stale: {k[:60]}")
    for k, v in d.items():
        if k in keys and (not v.strip() or ph(k) != ph(v)): print(f"{code}: bad: {k[:60]}")
PY
)"
n_files="$(sed -n '1s/^files //p' <<<"$tr_report")"
eq "translations: at least 8 language files" 1 "$(( n_files >= 8 ))"
eq "translations: complete, no stale or broken entries" "" "$(tail -n +2 <<<"$tr_report")"

echo "passed: $pass  failed: $fail"
(( fail == 0 ))
