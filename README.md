<!--
  Project provenance and attribution:
  This repository is a modified edition of the original macOS Tahoe Liquid KDE
  project by Lester Cordero Murillo:
  https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde

  Keep upstream copyright, license, and third-party attribution notices when
  redistributing or modifying this project.
-->

<p align="center">
  <img src="assets/logo.gif" alt="Macostahoe project logo" width="190">
</p>

<h1 align="center">macOS Tahoe Shell for KDE Linux</h1>

<p align="center">
  <strong>A Liquid Glass-inspired desktop experience for KDE Plasma.</strong><br>
  Bring a Tahoe-inspired menu bar, Dock, Control Centre, widgets, lock screen and more to your Linux desktop.
</p>

<p align="center">
  <a href="https://github.com/iamaayansingh/macostahoe/releases"><img src="https://img.shields.io/github/v/release/iamaayansingh/macostahoe?label=release&color=blue" alt="Latest release"></a>
  <a href="https://github.com/iamaayansingh/macostahoe/actions/workflows/test.yml"><img src="https://github.com/iamaayansingh/macostahoe/actions/workflows/test.yml/badge.svg?branch=dev" alt="Tests"></a>
  <a href="https://kde.org/plasma-desktop/"><img src="https://img.shields.io/badge/KDE%20Plasma-6.6%2B-1d99f3?logo=kde" alt="KDE Plasma 6.6+"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue" alt="GPL-3.0 license"></a>
  <a href="https://github.com/iamaayansingh/macostahoe/issues/new"><img src="https://img.shields.io/badge/report-a%20bug-red?logo=github" alt="Report a bug"></a>
</p>

<p align="center">
  <a href="README.md">🇺🇸 English</a> ·
  <a href="README.es.md">🇪🇸 Español</a> ·
  <a href="README.zh-CN.md">🇨🇳 简体中文</a> ·
  <a href="README.pt-BR.md">🇧🇷 Português (Brasil)</a> ·
  <a href="README.de.md">🇩🇪 Deutsch</a> ·
  <a href="README.fr.md">🇫🇷 Français</a> ·
  <a href="README.it.md">🇮🇹 Italiano</a> ·
  <a href="README.ja.md">🇯🇵 日本語</a> ·
  <a href="README.ko.md">🇰🇷 한국어</a> ·
  <a href="README.ru.md">🇷🇺 Русский</a> ·
  <a href="README.ar.md">🇸🇦 العربية</a> ·
  <a href="README.hi.md">🇮🇳 हिन्दी</a> ·
  <a href="README.nl.md">🇳🇱 Nederlands</a> ·
  <a href="README.pl.md">🇵🇱 Polski</a> ·
  <a href="README.tr.md">🇹🇷 Türkçe</a>
</p>

---

> [!NOTE]
> **About this edition**  
> This repository is maintained by **Aayan Singh** and is a modified edition of **[Lester Cordero Murillo's original macOS Tahoe Liquid KDE project](https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde)**. The original project is the foundation for this work; please retain its required copyright, license, and third-party notices when redistributing the project.
>
> **Macostahoe customizes Linux. It does not install macOS, provide Apple services, or make Linux an Apple-supported system.** macOS, Tahoe and Apple are trademarks of Apple Inc.; this is an independent community project and is not affiliated with Apple.

> [!IMPORTANT]
> **Project status — no further updates planned**  
> I consider this project to have reached the visual goal I set for it: bringing a macOS Tahoe-inspired look and desktop experience to KDE Plasma. I am still a student, so I need to focus on my studies. For that reason, I do not plan to actively maintain this project or release future updates. The repository will remain available as it is, but compatibility with future Plasma releases, distributions, and third-party components is not guaranteed. Thank you to everyone who explored, tested, and supported the project.

## ✨ Overview

Macostahoe is a preconfigured desktop customization for **KDE Plasma 6.6 and newer**. It combines a macOS Tahoe-inspired visual style with practical desktop integrations, configurable effects, widgets, and a graphical installer.

The project is designed to make a KDE desktop feel cohesive: the menu bar, Dock, application launcher, Control Centre, notifications, file manager styling, wallpapers, and window effects share one visual direction. You can choose components in the installer instead of treating every feature as mandatory.

## 🖼️ Demos

The following previews use the demonstration media already included in this repository.

| Feature | Preview |
|---|---|
| **AirDrop-inspired sharing** | ![AirDrop-inspired sharing demo](assets/airdrop.gif) |
| **Control Centre** | ![Control Centre demo](assets/control%20centre.gif) |
| **Dock** | ![Dock demo](assets/dock.gif) |
| **Notification Centre** | ![Notification Centre demo](assets/notification%20centre.gif) |
| **Spotlight Search** | ![Spotlight Search demo](assets/spotlight%20search_compressed.gif) |

<details>
<summary><strong>More previews — appearance, Liquid Glass and Dock settings</strong></summary>

<p align="center">
  <img src="src/screenshots/previews/golden-gate-iridescence-appearance-c772e6c09be4.gif" alt="Appearance settings and Liquid Glass preview" width="100%">
</p>
<p align="center">
  <img src="src/screenshots/previews/tahoe-dock-settings-53fdcbb9826b.gif" alt="Dock settings preview" width="100%">
</p>

</details>

## 🚀 Features

### Desktop experience


- **macOS-style menu bar** — a top panel with global-menu integration for the active application, system indicators, date and time, and access to desktop actions.
- **Control Centre** — quick access to supported Wi-Fi, Bluetooth, and audio controls, with configurable menu-bar integration across displays.
- **Dock** — pinned applications, recent-app shortcuts, hover magnification, notification badges, auto-hide/visibility options, and multi-display-aware behavior. The supplied profile includes a magnification preset; the exact appearance can be adjusted in Dock settings.
- **Launchpad** — browse applications by category and pin favourites for quicker access.
- **Spotlight-style search** — press `Alt` + `Space`, or use the menu-bar search entry, to search for applications and access supported calculations and system actions.
- **macOS-inspired lock screen** — a Tahoe-style appearance for the KDE Plasma lock-screen experience. This styles the Linux session lock screen; it is not a separate macOS login system.
- **Notification Centre** — review grouped notifications from the date-and-time area, with inline replies where the application supports them.
- **Clipboard history** — search clipboard entries and pin useful copied text or images.

### Liquid Glass and visual customization


- **Liquid Glass effects** — choose between Water, Normal, and Frosted shader presets, with controls for blur, tint, and gradients.
- **Consistent Light and Dark appearance** — coordinate application styling, icons, cursors, and window decorations.
- **Automatic day/night appearance** — use the available automatic appearance switching and wallpaper options.
- **Per-monitor wallpapers** — configure wallpaper behavior for individual displays.
- **KWin effects** — apply the project's tuned transparency, blur, and other supported desktop effects.
- **GTK and Firefox styling** — bring supported GTK applications and Firefox profiles closer to the desktop theme. Firefox profile settings are backed up before the theme is applied.
- **Icons, cursors and window decorations** — matching visual assets help keep the desktop consistent.

### Widgets and desktop utilities


- **Desktop widgets** — Liquid Glass-style calendar, weather, photo-folder, media-player, and lyrics widgets.
- **Focus-aware widget appearance** — supported widgets can switch between Glass and Solid appearance depending on focus.
- **KVitals system monitor** — show available system vital information in the tray, such as CPU, memory, GPU, temperature, battery, and network information (availability depends on the hardware and monitoring support).
- **About This Computer** — view hardware and system information from the customized desktop.
- **Tahoe Terminal** — an optional Kitty-based terminal profile with glass styling, folder glyphs, and directory-aware Bash titles. Pass `--no-terminal` during installation to skip the terminal component.

### File manager and previews


- **Finder-inspired Nautilus styling** — apply the project's file-manager appearance customizations to Nautilus.
- **Quick Look-style preview** — the Nautilus integration can use the `Space` key to preview the selected item through the configured Nautilus preview action/helper.
- **Preview support depends on the installed preview backend and file type.** This integration is Nautilus-specific; it does not add the same Spacebar behavior to Dolphin or every other file manager.

### Sharing and system integration


- **AirDrop-inspired sharing interface** — the repository includes a sharing demonstration. This is a Linux-side project feature/interface, not Apple's AirDrop service or an Apple-device interoperability guarantee.
- **Plymouth boot splash** — an optional matching boot splash for systems where Plymouth is available and configured.
- **OLED care** — optional periodic pixel shifting for supported Dock and panel elements to help reduce static display exposure.
- **Installer localization** — the graphical installer includes 15 language choices; individual Plasma widgets may follow the system locale.

### Installer, updates and recovery


- **PyQt6 graphical installer** — a guided interface for choosing which components to install.
- **Preconfigured PC profile** — apply a coordinated desktop setup, including Dock preferences, widgets, Control Centre adjustments, Notification Centre integration, KVitals, and KWin effects.
- **Existing-layout awareness** — the installer is designed to preserve existing panel layouts where possible.
- **Backup and restoration** — settings are backed up so supported changes can be restored during removal/recovery.
- **Built-in software updater** — check for updates from **Apple menu → System Settings → General → Software Update**.
- **Update channels** — recommended updates are the default; experimental updates can be enabled in the updater.
- **Disk-space cleanup** — remove reclaimable project data without deleting the Git checkout or local modifications.

> [!TIP]
> Some features are optional or depend on the selected installer components, installed packages, desktop session, distribution, hardware, and upstream application support. The installer may not enable every feature in every configuration.

## 🐧 Compatibility


- **Desktop:** KDE Plasma **6.6+**.
- **Platform:** Linux. This project customizes an existing KDE Plasma installation; it is not a Linux distribution or operating-system installer.
- **Test coverage:** the repository includes VM test records for CachyOS, Arch Linux, EndeavourOS, Fedora, Manjaro, Artix Linux, Garuda, Nobara, openSUSE Tumbleweed, KDE neon, and Debian testing/sid. NixOS is marked experimental.

See **[VM test records](tests/vm/PROOF.md)** for the current test evidence and distribution-specific notes. Compatibility can vary with Plasma releases, package availability, graphics drivers, Wayland/X11 session details, and the installed version of each dependency.

## 📦 Installation

> [!WARNING]
> **Test in a virtual machine first.** Desktop theming installers can change user configuration and system-level components. Test on a VM matching your distribution and Plasma version before applying it to your primary desktop, and review the installer selections before proceeding.

```bash
git clone --filter=blob:none https://github.com/iamaayansingh/macostahoe.git
cd macostahoe
./installer
```

The graphical installer guides you through the available components. Some system-level integrations may request administrator permission. Read each prompt and select only the components you want.

## 🔄 Updating


1. Open **Apple menu → System Settings → General → Software Update**.
2. Select **Check for updates**.
3. Choose **Update now** when an update is available.
4. Enable **Also include experimental updates** only when you want to test the experimental channel.

<p align="center">
  <img src="src/screenshots/previews/software-update-1b8584e1bfbd.png" alt="Macostahoe Software Update panel" width="720">
</p>

To open the standard KDE configuration pages, go to **System Settings → General → Open KDE System Settings**.

## 🧹 Freeing disk space

To reclaim eligible space without removing your repository checkout or local modifications, run:

```bash
./installer --free-space
```

## ⚙️ Configuration notes


- Use the Macostahoe Settings pages to adjust the Dock, appearance, Liquid Glass effects, and other supported components.
- The Dock's magnification, visibility behavior, pinned applications, and display behavior can be customized; the defaults shown in screenshots may differ from your own profile.
- The Tahoe Terminal component can be skipped with `--no-terminal` when launching the installer.
- To use the normal KDE settings panels, open **System Settings → General → Open KDE System Settings**.

## 🛠️ Troubleshooting and support

Before reporting a problem:


1. Confirm that your system meets the Plasma version requirement.
2. Check the [VM test records](tests/vm/PROOF.md) and any distribution-specific notes.
3. Reproduce the issue with only the relevant optional components enabled, if possible.
4. Include your Linux distribution, Plasma version, session type, relevant installer selections, and any error output when opening an issue.


- **Bug reports:** [Open an issue](https://github.com/iamaayansingh/macostahoe/issues/new)
- **Source code:** [Browse the repository](https://github.com/iamaayansingh/macostahoe)
- **Releases:** [View releases](https://github.com/iamaayansingh/macostahoe/releases)

## 🙏 Credits and licensing

This project is maintained by **Aayan Singh** and is based on the work of **[Lester Cordero Murillo](https://github.com/lestercorderomurillo)**, creator of the original [macOS Tahoe Liquid KDE project](https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde). Full credit and thanks go to the upstream author and to the maintainers of the themes, widgets, plugins, fonts, icons, and other third-party components used by this project.

The project is distributed under **[GNU General Public License v3.0](LICENSE)**. Third-party components and assets may be subject to their own licenses and attribution requirements; consult the relevant license and notice files before redistributing them.

---

<p align="center">
  <strong>Made for KDE Plasma · Inspired by macOS Tahoe · Built for Linux</strong><br>
  <sub>Independent community project — not affiliated with or endorsed by Apple Inc.</sub>
</p>
