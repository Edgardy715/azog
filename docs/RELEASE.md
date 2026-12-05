# First standalone release

The repository remains private during preparation. Passing source and installer tests does not certify a fresh graphical desktop or all supported hardware.

## Packaging gate

- [x] Separate shell source from personal desktop dotfiles.
- [x] Preserve the runtime paths required by integrations.
- [x] Keep native plugin sources and exclude machine-specific shared libraries.
- [x] Document naming, installation, configuration and architecture.
- [x] Review isolated installer tests and [CI on the private checkout](https://github.com/Edgardy715/azog/actions/runs/43735362017).
- [x] Compile Wpscan and all five Rust helpers in isolated output directories.

## Clean-VM gate

Run with a normal user on a clean supported Arch/CachyOS Hyprland session. Record image version, date, package versions, commands, outcomes and screenshots in a release issue.

Verified 2026-11-15 on the Arch cloud image (Hyprland 0.57.2, Quickshell 0.3.2, Qt 6.12, software rendering): the four README lines typed on tty1 with password `sudo` and no preinstalled Python or git, reboot, typed login, desktop autostart, launcher, terminal, browser, notifications, mixer, connectivity and Files operations. Also: a second user's existing config (refusal, `--replace`, `--session` append, uninstall restore), clipboard, calendar, MPRIS with mpv, simulated WPA2 Wi-Fi (connect and wrong password), lock with wrong and right password, suspend/resume on standard VGA (virtio-gpu loses its framebuffer after S3 in QEMU), corrupt wallpaper rollback, `scripts/update.sh`, clean exit and headless monitor hotplug. Bluetooth needs real hardware.

Verified 2026-11-24 from the official Arch ISO 2026.11.01 with `archinstall` 4.5 (Minimal profile, NetworkManager, PipeWire, UEFI, 4 GB of RAM, Latin American keyboard): the four README lines with one `sudo` prompt in about five minutes, reboot, SDDM login, desktop and launcher, keyboard layout carried over, repeat run, uninstall back to a clean console and reinstall. Laptop and desktop profiles were checked by simulating the hardware; a physical laptop, several monitors and NVIDIA are still open.

- [x] Install documented prerequisites without relying on the author's machine.
- [x] Clone to a path containing spaces; install, check, launch, restart and log in again.
- [x] Confirm a second installation is idempotent.
- [x] Exercise existing-file conflicts, explicit replacement, backups and removal.
- [ ] Validate original Isla migration and reject foreign compatibility symlinks.
- [x] Exercise Cinnabar, initial palette creation and a failed wallpaper generation.
- [x] Check launcher, workspace controls, notifications, clipboard and calendar.
- [x] Check audio, MPRIS, suspend/resume, network and device reconnects.
- [x] Build optional helpers and exercise file operations with disposable files.
- [x] Verify lock/unlock, failure handling and PAM before relying on Azog for session security.
- [x] Verify clean shutdown and no leftover capture or helper processes.
- [ ] Verify optional portals and rollback on a disposable user profile.
- [ ] Test Git updates followed by a native-module rebuild after a Qt upgrade.
- [x] Verify the shell updater with separate shell/dotfiles repositories, real native builds, local-change protection and build-failure recovery. Qt-upgrade coverage remains pending above.
- [ ] Check standard and custom XDG paths; note optional-helper limitations.

## Hardware gate

- [ ] Native Wayland QA with an integrated GPU.
- [ ] Native Wayland QA with NVIDIA where available.
- [ ] Multiple monitors, mixed scales, hotplug and active-monitor routing.
- [ ] Keyboard navigation, text scaling, reduced motion and reduced transparency.

VMs establish reproducibility; hardware tests establish native behavior. Neither substitutes for the other.

## Identity & presentation gate

- [x] Final logo and small-size/monochrome variants ([logo kit](../assets/brand/logo/README.md)).
- [ ] Four verified captures: Bead merging, Amalgam reacting to music, Crucible, Cinnabar changing the accent.
- [ ] Remove private content from every capture.
- [ ] Replace provisional brand artwork if the final identity changes.
- [ ] Record a launch video against the tagged release.
- [ ] Publish a version tag and release notes with known limitations.
- [ ] Make the repository public only when preparation is complete.
