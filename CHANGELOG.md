# Changelog

## 0.1.0-beta1 (not released yet: final hardware test pending)

First installable release: `jmsc200a-linux-0.1.0-beta1.zip` with a PC installer for Windows
(`install.bat`) and Linux (`install.sh`).

- Debian 13 (trixie) arm64, built with debootstrap; NetworkManager (`nmtui` for Wi-Fi), SSH,
  `sudo`, avahi (`jmsc200a.local`), btrfs snapshots before every `apt` run and daily.
- Kernel: mainline Linux 7.3.9 + the SC2/JMSC200A series, `sc2-v7.3.9` tag `sc2-v7.3.9-v5.2`
  (published commit `d1b216ba34a6`, same tree as the build at `c2edde420b`).
- Installer: file verification, adb download offer, root detection (adb root / `su`), read-only box
  check, verified full backup to the PC, user account and optional SSH key, typed
  `I ACCEPT THE RISK`, unattended stage 2 and first start, waiting for Linux on the network,
  diagnostics, return to stock Android over SSH or adb.
- Wi-Fi/Bluetooth firmware taken from each box's own Android at installation (`jmsc200a-fw`).
- Boot ladder: current kernel x2, fallback kernel, rescue system (held once it has started), Android.
  The rescue system now runs the mainline fallback kernel; no vendor kernel or vendor module is
  used.
- No keys, passwords, fixed addresses or firmware in the images; SSH host keys are created on
  each box.
- Fixed first-login account creation with the ARM64 BusyBox initramfs. The TV now shows
  Ethernet IPv4 and separate login instructions for Debian and rescue. Windows discovery
  also tries IPv6.
- Confirm boots after two minutes and multi-user startup. A fallback boot cannot approve
  a failed trial. Preserve pending repair if writing the previous kernel back fails.
- Detect the inactive boot partition automatically. Cross-check Android, both U-Boot
  copies and the backup before installation. Use the selected partition through recovery.

### Test log

The box-side flow (check, backup, stage 1, rescue, stage 2, fresh install, snapshots, rollback from
Linux and from the rescue system, kernel trial promotion and rejection, env copy divergence, return
to stock with factory reset) was tested on a second JMSC200A (hardware id V06, Android 24.2.15,
slot `_b`) on 2026-12-17 with the development build (vendor-kernel rescue). Offline for this
release: env generator Python/C byte-identical, shell syntax and shellcheck, PowerShell parse.
On December 18 the mainline-rescue installer reached Debian first boot on box 2 after a
verified PC backup, but account provisioning failed. The fix passed an offline ARM64 test.
**Still to do before publishing:** repeat the Windows installation through login and SSH,
verify snapshots, rollback, trial promotion and fallback repair, and exercise stock restore
with the current mainline rescue build.

### Known limitations

- Only the `_b`-active layout has been used on hardware. Both slot directions have
  offline coverage; the new automatic selection still needs an installation test.
- No hardware video decoding, HDMI audio, CEC or IR remote yet; CPU limited to 1512 MHz.
- No automatic rollback after failed starts (rescue system + `jmsc200a-rollback` instead).
- Tested on the author's units only.
