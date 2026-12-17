# linux-amlogic-sc2-images

> **DRAFT - not released yet.** The installer and these guides are being tested end to end on a
> real unit. Do not use anything here until a release is published under "Releases".

Unofficial Debian-based Linux images for the **Jio JMSC200A** set-top box (Amlogic SC2 / S905X4),
running a **mainline Linux kernel** that boots natively from the box's eMMC, with stock Android
kept as a fallback.

> [!WARNING]
> **Flash at your own risk.** Installing this changes the software on your box's internal storage.
> Although every step is designed to be recoverable, a mistake, a power cut, a different hardware
> revision or an unknown bug can leave the box **unable to start (bricked)**, possibly for good.
>
> - **The author is not responsible** for any damage, bricked device, lost data, lost warranty,
>   lost service or any other loss resulting from using this project. Everything here is provided
>   "as is", **without any warranty** (see [LICENSE](LICENSE), sections 11 and 12).
> - Only use it on a box **you own and can afford to lose**. Do not use it on a rented or leased
>   unit, or on a box you need for your TV/internet service.
> - Everything here was developed and tested on **one unit only: the author's personal JMSC200A**.
>   Other units, even of the same model, may have different hardware or firmware. Nothing has been
>   tested on any other box.
> - By installing, you accept these risks.

Not affiliated with, endorsed by or supported by Jio, Amlogic, Realtek or the Debian project.
"Debian" is a registered trademark of Software in the Public Interest, Inc.; these are unofficial,
Debian-based images.

## What works, what doesn't

| Area | State | Notes |
|---|---|---|
| Boot | ✅ native | Power on → Linux. Automatic fallback to a second kernel, then to Android |
| CPU | ✅ | 4× Cortex-A55, frequency scaling 100-1512 MHz (higher frequencies not yet) |
| eMMC | ✅ | HS200 (≈114 MB/s read) |
| Ethernet | ✅ | 100 Mbit/s |
| Wi-Fi | ✅ ⚠️ | RTL8822ES, 5 GHz 2x2, measured ~360 Mbit/s send / ~290 Mbit/s receive. **Firmware not included** (see below) |
| Bluetooth | ✅ ⚠️ | RTL8822ES over UART. **Firmware not included** (see below) |
| USB | ✅ | Host port (USB 2.0) |
| HDMI | ✅ | Console and desktop up to 1080p60 (CEA modes) |
| GPU | ✅ | Mali-G31 with panfrost (OpenGL ES 3.1) |
| Video overlay | ✅ | NV12, NV21, YUYV, I420, YUV422 |
| Thermal / cooling | ✅ | CPU throttling from 85 °C |
| Hardware video decoding | ❌ | Not available: 1080p video plays with CPU decoding only, 4K not |
| HDMI audio | ❌ | Not yet |
| HDMI CEC, IR remote | ❌ | Not yet |
| CPU idle states, CPU above 1512 MHz | ❌ | Not yet |
| Suspend / resume | ❔ | Not tested |

**Good for:** home server, NAS, Docker, Pi-hole/AdGuard, Home Assistant, SSH box, light desktop.
**Not good for:** media playback (no hardware decoding), anything needing HDMI audio.

## How it is built to be safe

```
power on
  └─ main Linux kernel (boot_a) ───────── boots → normal use
       └─ fails twice in a row
            └─ vendor kernel + rescue system (cache)
                 └─ fails too → stock Android (never modified)
```

- **Nothing that starts the box is ever written:** the bootloader, TEE, factory and calibration
  partitions are never touched. Only `boot_a`, `cache`, `userdata` and the boot settings (`env`)
  are used.
- **Backup first:** the installer copies the box's partitions to your PC and checks them before it
  writes anything. Without a verified backup it does not continue.
- **Your box's own settings:** the boot chain is generated from your unit's own `env`, keeping its
  unlock state. Both copies are written, read back and verified before any reboot.
- **Kernel updates are tried first:** a new kernel boots once on trial and only becomes the main one
  after a successful boot; if it fails, the previous good kernel is restored from the rescue system
  automatically.
- **Snapshots:** the system lives on btrfs; a snapshot is taken before every `apt` run and daily.
  A broken system can be rolled back from the main system or the rescue system without touching
  your files in `/home`.
- **Way back:** a script restores the backed-up partitions, then a factory reset in Android
  recovery returns the box to Android as it was before the installation (still unlocked and
  rooted).

## Before you start

You need:
- A **Jio JMSC200A** (other JMSx models are refused by the installer).
- The box **already unlocked and rooted**. This project does not cover unlocking or rooting, and
  boxes with newer firmware may not be unlockable at all.
- A PC (Windows or Linux) with `adb`, a USB cable, and about 10 GB free space for the backup.
- 30-60 minutes, and a stable power supply for the box during installation.

Read [docs/INSTALL.md](docs/INSTALL.md) fully before starting, and keep
[docs/RECOVERY.md](docs/RECOVERY.md) at hand.

## Wi-Fi and Bluetooth firmware

The RTL8822ES needs firmware files from Realtek (`rtw88/rtw8822e_fw.bin`, `rtw88/rtw8822e_wow_fw.bin`,
`rtl_bt/rtl8822es_fw.bin`, `rtl_bt/rtl8822es_config.bin`). They are not in linux-firmware yet and
are **not included** in these images. The installer copies them from **your own box's Android
system** during installation; they never leave your unit. [docs/FIRMWARE.md](docs/FIRMWARE.md) has
the details. If that fails, everything else still works (use Ethernet).

## Documentation

| | |
|---|---|
| [docs/INSTALL.md](docs/INSTALL.md) | step-by-step installation |
| [docs/RECOVERY.md](docs/RECOVERY.md) | what to do if something goes wrong, and returning to stock Android |
| [docs/UPDATES.md](docs/UPDATES.md) | system and kernel updates, snapshots, rollback |
| [docs/DESIGN.md](docs/DESIGN.md) | partition layout and boot chain in detail |
| [docs/FIRMWARE.md](docs/FIRMWARE.md) | Wi-Fi / Bluetooth firmware |
| [RELEASE.md](RELEASE.md) | draft release notes and initial test log (not released yet) |

## Sources and credits

- Kernel: [themayankraut/linux-amlogic-sc2](https://github.com/themayankraut/linux-amlogic-sc2),
  branch `sc2-v7.3.9` (mainline Linux 7.3.9 + the SC2/JMSC200A series); patch series and changelog:
  [themayankraut/linux-amlogic-sc2-patches](https://github.com/themayankraut/linux-amlogic-sc2-patches).
  Each image names the exact kernel commit it was built from.
- The kernel builds on the work of the upstream Linux and Amlogic communities (BayLibre, Amlogic,
  the linux-amlogic maintainers) and on Realtek's GPL drivers; see the patches repository for the
  full credits.
- Root filesystem: Debian packages from the Debian project, under their own licences.

## Tool use

This project is developed with an AI coding assistant (Claude, Anthropic, through Claude Code). It
does much of the hands-on work: building, testing on the hardware, and drafting code and
documentation. I direct the work, review every change and publish it, and I take responsibility for
it.

## Licence

Scripts and documentation in this repository: GPL-2.0 (see LICENSE). The images contain the Linux
kernel (GPL-2.0) and Debian packages under their own licences; the kernel source is published in the
repositories above.
