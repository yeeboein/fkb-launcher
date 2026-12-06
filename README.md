# FKB Launcher

A Roblox launcher for **Linux on 64-bit ARM (aarch64)**: Raspberry Pi 5, Rockchip RK3588 boards,
Snapdragon X laptops, Asahi Linux on Apple Silicon, and similar.

## How it works

Roblox has no Linux client. Its Windows client won't run under Wine, Box64 or FEX either,
because the Hyperion anti-cheat blocks them. The Roblox **Android** app does have native
ARM64 builds, so FKB Launcher runs it in [Waydroid](https://waydro.id) and handles the rest:

- starts the Waydroid container and session when needed
- opens Roblox, or joins a game straight from a website link
- registers as the handler for `roblox-player:` / `roblox:` links, so the website's **Play** button works
- uses [Sober](https://vinegarhq.org/Sober/) if it is installed and runnable (backend `auto`)

## Requirements

- An aarch64 Linux machine on a **Wayland** session (GNOME, KDE Plasma, Sway, …)
- A kernel with binder support (`binder_linux` module or binderfs). Most distro kernels have it.
  Some vendor/board kernels don't; `fkb-launcher doctor` will tell you.
- Waydroid: see https://docs.waydro.id/usage/install-on-desktops

## Setup

```bash
# 1. Install Waydroid with your package manager, then initialise it.
#    -s GAPPS gives you the Play Store, which is the easiest way to get Roblox.
sudo waydroid init -s GAPPS
sudo systemctl enable --now waydroid-container

# 2. Install FKB Launcher (to ~/.local, no root needed)
./install.sh

# 3. Get Roblox into Waydroid, EITHER from the Play Store
#    (fkb-launcher's "full UI" mode shows the Android desktop):
FKB_WAYDROID_FULL_UI=1 fkb-launcher
#    OR from an arm64-v8a / universal .apk you have:
fkb-launcher install-apk ~/Downloads/roblox.apk

# 4. Check everything
fkb-launcher doctor
```

Using a GAPPS image means registering the Waydroid device with Google once. See the
[Waydroid FAQ](https://docs.waydro.id/faq/google-play-certification).

## Usage

```bash
fkb-launcher                                          # open Roblox
fkb-launcher 'https://www.roblox.com/games/606849621' # join a game
fkb-launcher stop                                     # shut down Waydroid
fkb-launcher doctor                                   # diagnose problems
```

You can also launch it from your app menu as **FKB Launcher**, or click **Play** on roblox.com.

## Configuration

Copy `config.example` to `~/.config/fkb-launcher/config`. Environment variables of the same
name override it.

| Setting | Default | Meaning |
|---|---|---|
| `FKB_BACKEND` | `auto` | `auto` (Sober if installed, else Waydroid), `waydroid`, or `sober` |
| `FKB_WAYDROID_FULL_UI` | `0` | `1` shows the full Android desktop |
| `FKB_SESSION_TIMEOUT` | `60` | Seconds to wait for Waydroid to boot |

The config file is parsed as plain `KEY=VALUE`, never executed. Logs go to
`~/.local/state/fkb-launcher/`.

## Known limitations

- You get the **mobile** Roblox client: touch-style UI, and mobile servers in some games.
- Performance depends on your GPU's Mesa driver (Panfrost/Panthor, Freedreno, Asahi).
  NVIDIA GPUs are not supported by Waydroid.
- On X11, run Waydroid inside a nested Wayland compositor such as `cage` or `weston`.

## Development

```bash
tests/run.sh      # runs against a fake waydroid; no Android needed
```

## Uninstall

```bash
./uninstall.sh
```

FKB Launcher is not affiliated with or endorsed by Roblox Corporation.
