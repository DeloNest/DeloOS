<p align="right"><strong>English</strong> | <a href="README.ar.md">العربية</a></p>

# DeloOS

An Arch-based Linux distribution with first-class Arabic support and the [DeloWay](https://github.com/DeloNest/DeloWay) desktop environment on Hyprland.

[Download Latest ISO](https://github.com/DeloNest/DeloOS/releases/latest) · [DeloWay](https://github.com/DeloNest/DeloWay)

![Desktop](docs/screenshots/desktop.webp)

## Overview

- **Arabic-ready from first boot:** Arabic fonts, RTL layout, Arabic keyboard layout, and Hijri calendar are preconfigured.
- **DeloWay desktop:** Three top bar capsules, application dock, and dark, light, and translucent glass themes.
- **Safe updates:** Automatic btrfs snapshot before each system update, bootable from GRUB.
- **Guided installer:** Erase disk, install alongside Windows, or manual partitioning, with optional disk encryption.
- **Arch foundation:** Official Arch repositories, AUR support, and a signed `[deloos]` system package repository.

## Screenshots

| Quick Settings | Window Overview |
|---|---|
| ![Quick Settings](docs/screenshots/qs.webp) | ![Window Overview](docs/screenshots/overview.webp) |
| **Settings** | **Installer** |
| ![Settings](docs/screenshots/settings.webp) | ![Installer](docs/screenshots/installer.webp) |

## Installation

1. Download the latest ISO from [Releases](https://github.com/DeloNest/DeloOS/releases/latest) and verify its `sha256` checksum.
2. Write the image to a USB drive (using [Ventoy](https://www.ventoy.net) or `dd`).
3. Boot from the USB drive. DeloWay opens directly into the live session and launches the installer.
4. Select **Install DeloOS** and follow the steps.

**Requirements:** 64-bit CPU, at least 4 GB RAM, 25 GB storage, and an internet connection during installation.

> On VMware, enable **Accelerate 3D graphics** in the virtual machine display settings.

## Repository Structure

| Directory | Contents |
|---|---|
| `packages/` | System packages: `deloway-shell`, `deloway-settings`, `deloway-meta`, graphics drivers, icons, installer, and signing key |
| `build/` | Build scripts for the `[deloos]` package repository |
| `iso/` | `archiso` profile for the live installation image |
| `installer/` | QML installer interface and `archinstall` backend |
| `tests/` | QEMU live ISO test scripts |

### Local Build

```bash
build/build-repo.sh          # Build package repository in out/repo
sudo iso/build-iso.sh        # Build ISO image in out/iso
tests/vm.sh live             # Boot the ISO in QEMU
```

Automated builds run on GitHub Actions and publish the repository and ISO to Releases.

## Issue Reporting

Bug reports and suggestions can be opened in [Issues](https://github.com/DeloNest/DeloOS/issues). For issues specific to the desktop shell (top bar, settings, themes), report them in [DeloWay](https://github.com/DeloNest/DeloWay/issues).

## License

Licensed under [GPL-3.0](LICENSE).
