# Installing Linux on the JMSC200A

> **DRAFT.** *(to build)* The PC installer (`install`), the automatic firmware extraction from
> Android, and the user creation in stage 2. The box-side scripts (`installer/box/*.sh`,
> `rootfs/*.sh`) exist and are being tested on the development unit.

> [!WARNING]
> **Flash at your own risk.** This can brick your box. The author is **not responsible** for any
> bricked device or other loss; there is **no warranty**. Use only a box you own and can afford to
> lose. Everything was tested on **one unit only, the author's personal JMSC200A**. Full warning:
> [README](../README.md). By continuing, you accept these risks.

Read this whole page before you start. Keep [RECOVERY.md](RECOVERY.md) open in another window.

## What the installation does, in plain words

- Android stays on the box, untouched, as the last fallback.
- Android's **user data (apps, logins, files in Android) is erased**: Linux lives in that space.
  Everything else in Android stays.
- Nothing that starts the box (bootloader, secure firmware, calibration data) is ever written.
- Before anything is written, a full backup of the box goes to your PC.

At any point **before step 5**, nothing on the box has changed yet and you can simply stop.

## What you need

| | |
|---|---|
| Box | Jio **JMSC200A**, already **unlocked and rooted** (not covered here). Other JMSx models are refused. |
| PC | Windows 10/11 or Linux, with ~10 GB free disk space |
| Tools on the PC | Android platform tools (`adb`) from developer.android.com |
| Cable | USB cable for the box's USB port, or the box and PC on the same network (adb over Wi-Fi) |
| Network for the box | Ethernet cable to your router (recommended: Wi-Fi needs firmware, see [FIRMWARE.md](FIRMWARE.md)) |
| Power | The box's own power adapter. **Do not unplug the box during steps 5-7.** |
| Time | 30-60 minutes |

## Step 1: download and check the release

1. Download the latest release from the "Releases" page: `jmsc200a-linux-<version>.zip`.
2. Unpack it into a folder with a short path, e.g. `C:\jmsc200a`.
3. Check the download:
   - Windows: `.\verify.ps1`
   - Linux: `./verify.sh`

   It must print `ALL FILES OK`. **If not:** download again. Never install a release that fails this
   check.

## Step 2: connect to the box

1. On the box, in Android: Settings → Developer options → USB debugging (or network debugging) on.
2. On the PC: `adb devices`. The box must show as `device` (not `unauthorized`; if so, confirm the
   prompt on the TV).

## Step 3: check the box (read-only)

```
install --check
```

This only reads. It checks the model, the unlock state, root access, the Android version, the
partition layout and the free space on the PC, and prints a table with **PASS / FAIL** per item.

**If any line says FAIL:** stop here. The message tells you why. Nothing has been changed.

## Step 4: backup (read-only for the box)

```
install --backup
```

Copies every partition the installation could ever touch, plus the boot settings and the partition
table, into `backup-<serial>-<date>` on your PC, and checks every file twice (on the box and on the
PC). Takes 5-15 minutes.

**Copy this backup folder somewhere else as well** (USB stick, cloud). It is your way back to stock.

**If it fails:** run it again. The installer will not continue without a complete, verified backup.

## Step 5: install, stage 1 (from Android)

```
install --stage1
```

This is the first step that changes the box. The installer shows the warning again and continues
only if you type `I ACCEPT THE RISK`. It then:

- Writes the rescue system to `cache` and the kernels to `boot_a`.
- Adds the Linux boot chain to the box's own boot settings (both copies), reads them back and
  compares them before continuing.
- Reboots the box into the rescue system.

The TV may stay dark for up to 2 minutes. The installer waits for the rescue system to report back.

**If the box does not report back within 5 minutes:** unplug the box, wait 10 s, plug it in. The
boot counter sends it to the rescue system again, and after further failures back to Android. Then
see [RECOVERY.md](RECOVERY.md), case A.

## Step 6: install, stage 2 (from the rescue system)

Runs automatically after step 5:

- Erases Android's user data space and creates the Linux file system (btrfs) there.
- Unpacks the Debian system, sets the hostname, and creates your user (you choose the user name and
  password when the installer asks).
- Marks the new kernel as "good" only after the full system has started once.

## Step 7: first start

The box restarts into Linux. When the installer prints `INSTALLATION COMPLETE`, it also shows the
box's IP address. Log in:

```
ssh <your user>@<IP address>
```

or with a USB keyboard and an HDMI screen.

## After the installation

- Updates: [UPDATES.md](UPDATES.md). Use `sudo apt upgrade` as on any Debian system; snapshots are
  taken automatically.
- Keep the backup folder from step 4.
- To go back to Android: [RECOVERY.md](RECOVERY.md), "Returning to stock Android".
