# Atom Shell

**English** | [Türkçe](README.tr.md)

Atom Shell is a customizable desktop shell for [Hyprland](https://hyprland.org), built with QML and [Quickshell](https://github.com/outfoxxed/quickshell) on the [Caelestia Shell](https://github.com/caelestia-dots/shell) architecture.

It brings the desktop bar, launcher, media controls, device management, and Nexus settings center into one interface. Setup and management scripts handle dependencies, configuration backups, updates, and rollback. Arch Linux and CachyOS are the primary native targets.

---

## Screenshots & Desktop Components

All screenshots are captured natively at 1080p from a clean installation.

| Desktop Bar & Workspaces | Application Launcher |
|:---:|:---:|
| ![Desktop Bar](assets/screenshots/01-desktop-bar.png) | ![Launcher](assets/screenshots/02-launcher.png) |

| Dashboard Overview | Dashboard Media & Lyrics |
|:---:|:---:|
| ![Overview](assets/screenshots/03-dashboard-overview.png) | ![Media](assets/screenshots/04-dashboard-media.png) |

| Phone Integration | System Performance HUD |
|:---:|:---:|
| ![Phone](assets/screenshots/05-dashboard-phone.png) | ![Performance](assets/screenshots/06-dashboard-performance.png) |

| Nexus Settings Center | In-Game Performance Panel |
|:---:|:---:|
| ![Nexus](assets/screenshots/11-nexus-settings.png) | ![Game Mode](assets/screenshots/15-game-mode-panel.png) |

---

## Features

- **Comprehensive Bilingual UI:** Full English and Turkish support across all QML modules (`qsTr()` catalogs and live language switching in Nexus).
- **Material You Dynamic Theming:** Wallpaper-derived color schemes, custom accent palettes, blur, and opacity controls.
- **Nexus Control Center:** 15 modular setting panels managing displays, networks, Bluetooth, audio, power, updates, plugins, shortcuts, and apps.
- **Game Mode & Frame Generation:** Real-time FPS overlay HUD, direct scanout passthrough, GPU/CPU performance governor, and 3D test cube.
- **Phone & Tailscale Integration:** Live battery state, drag-and-drop file transfers, scrcpy screen mirroring, remote call answering, and mesh discovery.
- **Graceful Low-Battery Hibernation:** Multi-stage countdown and secure snapshot to disk before battery exhaustion.
- **Ergonomic Keyboard Shortcuts:** Interactive search HUD (`F12` / `Super + Shift + H`) and conflict-free Hyprland Lua keybindings.
- **Safe Setup & Rollbacks:** Interactive setup, timestamped backups, and configuration merge and rollback tools.

---

## Supported Distributions

| Distribution | Runtime | Support Level |
|---|---|---|
| **Arch Linux** | Native Qt 6.9+, Quickshell | Tier 1 (Full Native) |
| **CachyOS** | Native Qt 6.9+, Quickshell | Tier 1 (Full Native) |
| **Debian 13/14** | Nix runtime + apt integration | Supported |
| **Ubuntu / Linux Mint** | Nix runtime + apt integration | Experimental (requires Hyprland 0.55+) |

For distribution-specific prerequisites and details, refer to the [Distribution Guide](docs/DISTROS.md).

---

## Quick Start & Installation

Requirements: Hyprland 0.55+, Qt 6.9+, and Quickshell 0.3 or a current Git build. The installer handles platform-specific dependencies; review the [Distribution Guide](docs/DISTROS.md) before setup.

Clone the repository and start the interactive setup wizard:

```bash
git clone https://github.com/aToom13/Atom-Shell.git
cd Atom-Shell

# Interactive installation wizard
./setup.sh
```

Alternatively, you can run `./install.sh` with granular command-line flags:

```bash
# Preview actions without modifying system files
./install.sh --dry-run

# Non-interactive automated install
./install.sh --non-interactive --config-mode merge
```

The installer lists paths before deletion and requires explicit approval. Unattended installation stops if it would delete files.

`./update.sh --check` checks the tracked branch or the same branch name on `origin` when no upstream is configured. Use `--branch NAME` to select the source branch. Updates only fast-forward. If tests or installation fail, the updater attempts to restore the previous commit and backed-up files. Rollback excludes Nix profiles and service state.

### Post-Installation & Health Check

Run the built-in diagnostic tool to check dependencies and report missing integrations:

```bash
atomshell doctor
```

---

## Shell Management CLI

The `atomshell` management utility is installed to `~/.local/bin/atomshell`:

```bash
atomshell start      # Launch Atom Shell in background
atomshell stop       # Safely stop active shell instance
atomshell restart    # Reload and restart shell components
atomshell nexus      # Open Nexus Control Center
atomshell doctor     # Run dependency and health diagnostics
atomshell log        # Stream live quickshell logs
```

---

## Modular Documentation

Detailed topics and technical guides are split into dedicated documents:

- **[Nexus Control Center Guide](docs/nexus.md):** Deep dive into the 15 control pages and configuration state.
- **[Game Mode & Optimization Guide](docs/game-mode.md):** Frame Generation, in-game HUD, VRR, and test cube.
- **[Phone & Tailscale Integration](docs/phone-tailscale.md):** KDE Connect, wireless ADB, clipboard sync, and SSH automation.
- **[Keyboard Shortcuts Guide](docs/shortcuts.md):** Window tiling, special workspaces, and shortcut search HUD.
- **[Architecture & Runtime](docs/ARCHITECTURE.md):** Quickshell lifecycle, IPC mechanisms, and configuration hierarchy.
- **[Distribution Notes](docs/DISTROS.md):** Platform requirements, package lists, and Nix runtime details.

## License and upstream

Licensed under [GPL-3.0](LICENSE). Atom Shell builds on Caelestia Shell; upstream copyright and license notices are retained.
