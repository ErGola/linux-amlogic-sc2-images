# Recovery: when something goes wrong

> **DRAFT.** Commands marked *(to build)* do not exist yet. Cases are tested on the development unit
> before the first release; until then nothing here is promised.

First: **don't panic, and don't write anything to the box by hand.** The box is designed so that
power-cycling it moves on to the next fallback by itself.

"Power-cycle" below means: unplug the power adapter, wait 10 seconds, plug it back in, then wait
3 minutes.

## Which case are you in?

| What you see | Case |
|---|---|
| Linux was working, now it does not come up (no SSH, no login on HDMI) | [A](#a-linux-does-not-start) |
| Linux starts but something is broken after an update or a change you made | [B](#b-linux-starts-but-is-broken) |
| The rescue system does not come up either | [C](#c-the-rescue-system-does-not-start) |
| Android starts instead of Linux | [D](#d-android-starts-instead-of-linux) |
| Nothing comes up at all, after several power-cycles | [E](#e-nothing-starts) |
| You want Android back for good | [Returning to stock Android](#returning-to-stock-android) |

## A. Linux does not start

1. Power-cycle the box, waiting 3 minutes each time. Each failed start counts: the mainline kernel
   is tried twice in a row; on the **third** power-on the box starts the **rescue system** instead.
2. If a kernel update was on trial (`jmsc200a-kernel install`), the rescue system restores the last
   good kernel automatically, resets the boot counter and restarts. Nothing to do; the reason is in
   `/var/log/jmsc200a-trial.log` and `jmsc200a-kernel status`.
3. If you need to work in the rescue system:
   - on your network, look for the box's rescue hostname/IP in your router *(to build: fixed
     name/address)*, or connect HDMI + USB keyboard;
   - the rescue system has the same repair tools: `jmsc200a-kernel status`,
     `jmsc200a-rollback --list` and `jmsc200a-rollback <number>` (see case B), plus the usual
     filesystem tools (`btrfs check`, `smartctl`).
4. Restart from the rescue system: `reboot` (the rescue tools reset the boot counter so the box
   returns to the main system).

*(to build)* A single `jmsc200a-repair` command and a rescue login for the user (the development
rescue system logs in with the installer's SSH key).

## B. Linux starts but is broken

Typical causes: an upgrade went wrong, a package was removed, a configuration file was edited.

1. List the snapshots: `sudo jmsc200a-rollback --list`. A snapshot is taken before every `apt` run
   and once a day.
2. Go back to the newest snapshot from before the problem: `sudo jmsc200a-rollback <number>`, then
   `sudo reboot`. The swap happens in the initramfs on the next start; the broken system is kept
   as `@-failed-<date>`.
3. If the new system does not start, power-cycle until the rescue system comes up and run the same
   two commands there.

Your files in `/home` are **not** changed by a rollback. Only the system is.

## C. The rescue system does not come up

Power-cycle again, up to 3 more times. After the rescue system, the next power-on starts
**stock Android**. Go to case D.

## D. Android starts instead of Linux

That is the last fallback working as designed: Linux and the rescue system both failed, or Linux was
switched off on purpose (`jmsc200a-boot android`).

1. Connect with `adb` as during installation.
2. *(to build)* Run `install --diagnose` from the release folder on the PC. It collects the boot
   logs that the failed starts left in `boot_a` and tells you what to do: usually
   `install --repair`, which writes the kernels and the rescue system again from the release
   (the backup is checked first, your Linux files are not touched).
3. If you want to report a problem, attach the file it creates.

Until the PC tool exists: the box's Android can switch back with `jmsc200a-boot linux` from the main
system, or you reinstall from the backup as described under "Returning to stock Android".

## E. Nothing starts

If the TV stays dark and neither Linux, rescue nor Android answer after 4 power-cycles:

1. Try once more with a different power outlet and HDMI cable, and wait 5 minutes.
2. The box's pinhole button, held while plugging in the power, should start Android recovery.
   **This has not yet been verified on the JMSC200A.** In Android recovery: "Reboot system now".
3. If that does not help, open an issue with what the TV and the front LED show. Do not try
   unbrick tools for other boxes: they write the bootloader and can make things worse.

## Returning to stock Android

This returns the box to how it was **before the installation** (unlocked, rooted Android).

1. From Linux, switch the box to Android: `sudo jmsc200a-boot android`, then `sudo reboot`. The box
   restarts into Android. (If Linux does not start, cases A-D get you to Android too.)
2. From Android as root (the same way the installer runs there), run the restore script with the
   backup folder copied to the box:
   ```
   jmsc200a-restore-stock BACKUP_DIR --factory-reset
   ```
   It verifies the backup, writes back `env` and `boot_a` from the backup with read-back
   verification, and tells Android recovery to wipe `userdata` and `cache` on the next start.
   *(to build)* The PC command `install --restore-stock <backup folder>` that uploads the script and
   the backup files and runs it for you.
3. Restart: `reboot`. Android recovery wipes `userdata` (your Linux files) and `cache` (the rescue
   system), then Android starts as after a factory reset.

Copy off any Linux files you want to keep **before** step 2: they are gone afterwards.
