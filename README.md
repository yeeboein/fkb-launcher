# FKB Launcher

A Roblox launcher for **Linux on 64-bit ARM (aarch64)**: Raspberry Pi 5, Rockchip RK3588 boards,
Snapdragon X laptops, Asahi Linux on Apple Silicon, and similar.

## What you get

- **A window** (`fkb-launcher-gui`, GTK 4 + libadwaita): a **Launch Android** button that starts Waydroid and
  opens the Android desktop, an **Open Roblox directly** button, a Setup checklist for your machine, Settings,
  and a Log. It is a thin launcher, like [Sober](https://vinegarhq.org/Sober/): sign-in, friends, search and
  games all happen inside Roblox itself. FKB Launcher never sees your password.
- **A command line** (`fkb-launcher`) that does the same work, for scripts and terminals.

## How it works

Roblox has no Linux client. Its Windows client won't run under Wine, Box64 or FEX either,
because the Hyperion anti-cheat blocks them. The Roblox **Android** app does have native
ARM64 builds, so FKB Launcher runs it in [Waydroid](https://waydro.id) and handles the rest:

- starts the Waydroid container and session when needed
- opens Roblox, or joins a game straight from a website link
- registers as the handler for `roblox-player:` / `roblox:` links, so the website's **Play** button works
- asks **you** for a 64-bit ARM Roblox APK the first time, and checks it before installing.
  FKB Launcher never downloads Roblox.
- uses [Sober](https://vinegarhq.org/Sober/) if it is installed and runnable (backend `auto`)

## Requirements

- An aarch64 Linux machine on a **Wayland** session (GNOME, KDE Plasma, Sway, …)
- A kernel with binder support (`binder_linux` module or binderfs). `fkb-launcher doctor` checks this.
- Waydroid
- `unzip` (or `bsdtar`/`python3`) so the launcher can check your APK
- Optional: `zenity` or `kdialog` for a graphical APK picker. Without one you type the path in the terminal.
- A **Roblox APK for 64-bit ARM** (`arm64-v8a`, or a universal APK that includes it) that you
  supply yourself. It must be a single `.apk`: Waydroid can't install split bundles (`.xapk`, `.apks`, `.apkm`).

## Distro notes

FKB Launcher is a single Bash script. It works the same on any distro and doesn't care about
your init system: it uses systemd or OpenRC if it finds them, otherwise it starts the Waydroid
container itself. It gets root through `sudo`, `doas` or `pkexec`, whichever you have.

### Arch Linux / Arch Linux ARM

```bash
yay -S waydroid            # AUR (or paru)
sudo pacman -S unzip zenity
```

The stock `linux`, `linux-lts` and `linux-zen` kernels include binder. With other kernels,
install `binder_linux-dkms` from the AUR. See the [ArchWiki page](https://wiki.archlinux.org/title/Waydroid).

### Gentoo

```bash
sudo eselect repository enable guru
sudo emaint sync -r guru
sudo emerge app-containers/waydroid app-arch/unzip
```

In your kernel config enable `CONFIG_ANDROID_BINDER_IPC=y` and `CONFIG_ANDROID_BINDERFS=y`
(Device Drivers → Android), plus the netfilter NAT/masquerade options emerge warns about.
Then rebuild the kernel.

- **OpenRC:** if the ebuild installed an init script (`waydroid` or `waydroid-container`),
  enable it with `rc-update add <name> default`. Without one, FKB Launcher runs
  `waydroid -w container start` as root itself when needed.
- **systemd:** `systemctl enable --now waydroid-container`

## Setup

```bash
# 1. Initialise Waydroid (downloads the ARM64 Android image)
sudo waydroid init

# 2. Install FKB Launcher (to ~/.local, no root needed)
./install.sh

# 3. Check everything
fkb-launcher doctor

# 4. Launch. The first time, it asks you to choose your arm64-v8a Roblox APK.
fkb-launcher
```

To choose or replace the APK yourself at any time:

```bash
fkb-launcher install-apk                       # opens a file picker
fkb-launcher install-apk ~/Downloads/roblox.apk
fkb-launcher check-apk ~/Downloads/roblox.apk  # check only, install nothing
```

Before handing an APK to Waydroid, the launcher checks that:

1. it is a single `.apk` file, not a split bundle
2. it is the Roblox app (`com.roblox.client`). Set `FKB_FORCE=1` to override.
3. it contains `arm64-v8a` native code. 32-bit ARM or x86-only builds are refused, with the ABIs found.

## Usage

```bash
fkb-launcher                                          # open Roblox
fkb-launcher 'https://www.roblox.com/games/606849621' # join a game
fkb-launcher install-apk                              # choose / replace your Roblox APK
fkb-launcher stop                                     # shut down Waydroid
fkb-launcher doctor                                   # diagnose problems
```

You can also launch it from your app menu as **FKB Launcher**, or click **Play** on roblox.com.

## Configuration

Copy `config.example` to `~/.config/fkb-launcher/config`. Environment variables of the same
name override it.

| Setting | Default | Meaning |
|---|---|---|
| `FKB_BACKEND` | `auto` | `auto` (Sober if installed, else Waydroid if the kernel has binder, else the Android VM), `waydroid`, `vm`, or `sober` |
| `FKB_VM_IMAGE` | empty | Your Android arm64 disk image for the `vm` backend |
| `FKB_WAYDROID_FULL_UI` | `0` | `1` shows the full Android desktop |
| `FKB_SESSION_TIMEOUT` | `60` | Seconds to wait for Waydroid to boot |
| `FKB_NO_GUI` | `0` | `1` always asks for the APK path in the terminal |
| `FKB_INIT` | auto | Force `systemd`, `openrc` or `other` |

The config file is parsed as plain `KEY=VALUE`, never executed. Logs go to
`~/.local/state/fkb-launcher/`.

## No binder? Use the Android VM backend

Waydroid needs your kernel to have Android's *binder*. If it doesn't, FKB Launcher
can run the same Roblox Android app inside a small Android virtual machine
(QEMU + KVM) instead. The VM has its own kernel, so your host kernel needs no
binder, only KVM (`/dev/kvm`).

You supply two things, as with the Roblox APK, because FKB Launcher downloads nothing:

1. **An Android arm64 disk image** (`.img` or `.qcow2`) that boots under QEMU's `virt`
   machine, with adb over the network on port 5555 and no adb authorisation prompt.
2. **Your arm64-v8a Roblox APK**, as before.

```bash
# Arch / Arch Linux ARM
sudo pacman -S qemu-system-aarch64 qemu-img android-tools edk2-aarch64
sudo usermod -aG kvm "$USER"      # then log out and back in
```

Choose the image in **Settings -> Android image**, or put it in the config file:

```
FKB_VM_IMAGE=/path/to/android-arm64.img
FKB_BACKEND=auto     # picks the VM automatically when there is no binder and an image is set
```

Your image is never modified: changes go to an overlay under
`~/.local/state/fkb-launcher/vm/`. `fkb-launcher doctor` checks every piece.

**Honest limits.** This backend has only been tested against simulated QEMU and adb, not
on real hardware. It needs KVM to work on your kernel (not guaranteed on every Apple
Silicon distro). Graphics go through virtio-gpu, which can be slower than Waydroid.

## Known limitations

- You get the **mobile** Roblox client: touch-style UI, and mobile servers in some games.
- Performance depends on your GPU's Mesa driver (Panfrost/Panthor, Freedreno, Asahi).
  NVIDIA GPUs are not supported by Waydroid.
- On X11, run Waydroid inside a nested Wayland compositor such as `cage` or `weston`.

## Languages

The window is available in **English, Español, Français, Deutsch, Português (Brasil), 日本語, 简体中文, Gaeilge
and Magyar**. It follows your system language, or pick one under **Settings → Language** (restart to apply).
The command-line tool (`fkb-launcher`, `doctor`) and the messages it prints stay in English.

The translations were written without native review, and the Irish and Hungarian ones especially would benefit
from a check. To fix or add a language, edit or add `share/fkb-launcher/translations/<code>.json` (English text
on the left, translation on the right, keep placeholders like `{k}` unchanged). `tests/run.sh` fails if a file
is missing a string or breaks a placeholder.

## Screenshots

[`docs/preview.html`](docs/preview.html) shows the real window, rendered from the actual app. The
"MacBook Neo" shots are the app run against a simulated Neo; see below for why that machine can't run it yet.

The window needs `python3`, PyGObject, GTK 4.10+ and libadwaita 1.5+:

| Distro | Packages |
|---|---|
| Arch / Arch Linux ARM | `python-gobject gtk4 libadwaita` |
| Gentoo | `dev-python/pygobject gui-libs/gtk gui-libs/libadwaita` |
| Fedora Asahi Remix | `python3-gobject gtk4 libadwaita` |
| Debian / Ubuntu | `python3-gi gir1.2-gtk-4.0 gir1.2-adw-1` |

## MacBook Neo

The Neo uses Apple's A18 Pro. Under macOS, install Roblox's own Mac app. Under Linux, support for that chip is
only starting (basic boot, no GPU driver yet), and Asahi kernels use 16K memory pages while Android images
expect 4K. FKB Launcher's Setup page checks both and says so instead of failing mysteriously.

## Development

```bash
tests/run.sh      # runs against a fake waydroid and generated test APKs; no Android needed
```

## Uninstall

```bash
./uninstall.sh
```

FKB Launcher is not affiliated with or endorsed by Roblox Corporation.
