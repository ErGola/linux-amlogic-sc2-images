# Design: partitions, boot chain, fallbacks

> DRAFT. Describes the design of the first release. Items marked *(to build)* are not implemented
> yet; everything else has been run on the development unit.

## Partitions on the eMMC

| Partition | Size (JMSC200A) | Use | Touched by the installer |
|---|---|---|---|
| `bootloader`, `tee`, `factory`, `cri_data`, `param`, `reserved`, `frp` | - | U-Boot, secure firmware, calibration | **never** |
| `boot_b`, `vendor_boot_*`, `super`, `vbmeta*`, `dtbo_*` | - | stock Android (active slot `_b`) | **never** |
| `env` | 8 MiB | U-Boot settings | boot chain added, unlock state kept, both copies verified |
| `boot_a` | 64 MiB | unused by Android (inactive slot) | kernels + rescue boot image, see below |
| `cache` | 1.5 GiB | Android cache | **rescue system** (ext4) + copy of the last good kernel |
| `userdata` | rest | Android user data | **Linux system and your files** (btrfs) |

Android itself (`boot_b`, `super`, `vbmeta`) is never modified, so it still boots as the last
fallback, and a factory reset returns the box to stock.

### `boot_a` layout (64 MiB)

| Offset | Content |
|---|---|
| 0 | the box's **own stock vendor kernel** (copied from its `boot_b` at install time) with the rescue initramfs |
| 24 MiB | current mainline kernel + initramfs (ANDROID! v2 boot image) |
| 48 MiB | mainline device tree |
| 56-64 MiB | boot logs for diagnosis |

The vendor kernel is taken from the user's own unit, never shipped.

## Boot chain (runs at every power-on)

The U-Boot `env` gets `bootcmd = run linux_boot; run storeboot`. `linux_boot` keeps a counter
`linux_tries` that Linux resets to 0 once it has booted completely (`jmsc200a-boot-ok.service`).
The ladder, as implemented in `tools/mknative_env.py`:

| `linux_tries` at power-on | What `linux_boot` does | What starts |
|---|---|---|
| `linux_off=1` | stops | stock Android |
| 4 | stops (stays 4 until reset) | stock Android |
| 3 | sets 4, `jroot=cache`, vendor kernel | vendor kernel -> **rescue system** on `cache` |
| 2 | sets 3, normal args, vendor kernel | vendor initramfs cannot mount the btrfs `userdata` and falls through to **rescue system** on `cache` |
| 1 | sets 2, mainline kernel | **main system** on `userdata` |
| unset / 0 / other | sets 1, mainline kernel | **main system** on `userdata` |

Linux running normally resets the counter to 0 on every boot, so in practice:

- a main system that fails to come up twice is followed by the **rescue system** on the next
  power-on (start with tries=0: power-on 1 -> tries 1, mainline; power-on 2 -> tries 2, mainline;
  power-on 3 -> tries 3, vendor kernel -> rescue);
- a rescue system that fails to come up is followed by **stock Android** on the next power-on
  (rescue armed with tries=3 boots with tries=4; the next power-on stops and runs `storeboot`);
- if anything in `linux_boot` fails to load or bootm returns, `run storeboot` boots Android in the
  same power-on.

`jmsc200a-boot android` sets `linux_off=1` to choose Android deliberately; `jmsc200a-boot linux`
sets it back to 0.

### U-Boot `env` copies

The vendor U-Boot's `saveenv` during `linux_boot` rewrites **only copy 0** of the two env copies;
copy 1 keeps whatever was there before. Copy 0 is the copy U-Boot reads, so it is authoritative.
`jmsc200a-env set` therefore accepts differing copies when both CRCs are valid and copy 0 has the
unlocked state: it takes copy 0, changes the requested `linux_*` variables, writes **both** copies,
reads both back and verifies them.

### The one thing that must never happen: a damaged `env`

If both `env` copies were unreadable, U-Boot would fall back to its built-in default settings. Those
**mark the bootloader as locked again**, and the unlocked/rooted Android may then be refused. Android
recovery boots from the same images, so that would be close to a brick. The fallbacks above do
**not** cover this case; it is prevented instead:

- the new `env` is built from the unit's own `env` (never a shipped file), changing only the
  `linux_*`, `linux_boot`-related variables and `bootcmd`; the unlock state is checked before and after;
- the CRC is computed and checked before writing; both copies are written, read back and compared
  byte for byte;
- the write and the reboot happen in the same root command, because Android keeps its own copy of
  the settings and can write it back at any time (it rewrites some display settings on every boot);
- Linux itself only changes the boot counter and the kernel selection, through the same checked
  writer (`jmsc200a-env set`), never by hand.

Whether U-Boot falls back to copy 1 when copy 0 is damaged has not been verified, so nothing relies
on it.

## Kernel updates: always one good kernel behind

Implemented in `rootfs/jmsc200a-kernel.sh`, `rootfs/jmsc200a-boot-ok.sh` and
`rootfs/jmsc200a-trial-repair.sh`:

1. `jmsc200a-kernel install NEW_BOOT_ML.IMG` checks the image, stores it on `cache` as
   `trial.img` with a `kernel-trial` marker (md5 + size), and writes it to the mainline area of
   `boot_a`. The previous **good kernel** stays in `cache:.../good-kernel/boot-ml.img`.
2. On the next boot, `jmsc200a-boot-ok.service` runs after `multi-user.target`, after the main
   system has come up completely. If the `boot_a` mainline area matches the trial marker, the
   trial image is promoted to `good-kernel/boot-ml.img` and the trial state is cleared.
3. If the new kernel does not get that far, the boot counter moves on to the rescue system. Its
   `jmsc200a-trial-repair.service` writes the **good kernel** from `cache` back into `boot_a`,
   verifies it, clears the trial state, resets `linux_tries=0` and reboots into the restored
   system. The rescue log is `/var/log/jmsc200a-trial.log`.

`jmsc200a-kernel status` shows the running kernel, the good-kernel copy on `cache` and any
pending trial kernel. Tested on the development unit: promotion after a good boot, and automatic
restore after a failed trial.

*(to build)* A `jmsc200a-kernel` Debian package that wraps this, and updating the rescue system
together with a confirmed kernel.

## System protection: btrfs snapshots

`userdata` is one btrfs filesystem with subvolumes:

| Subvolume | Mounted at | Snapshots |
|---|---|---|
| `@` | `/` (system) | before every `apt` run (`95jmsc200a-snapshot.apt.conf`), daily, and by hand; last 10 kept |
| `@home` | `/home` (your files) | never rolled back |
| `@snapshots` | `/.snapshots` | storage for the snapshots |

- `jmsc200a-snapshot [daily|manual]` creates a read-only snapshot. `daily` creates at most one per
  calendar day. After pruning to the newest 10, the sorted list is written to
  `cache:/var/lib/jmsc200a/snapshots.list` (`/usr/local/sbin/jmsc200a-snapshot`).
- `jmsc200a-rollback --list` lists the snapshots (from `/.snapshots` in the main system, from the
  cache index in the rescue system, which cannot read btrfs).
- `jmsc200a-rollback <number|name>` writes `rollback-request` to the cache partition
  (`/var/lib/jmsc200a/rollback-request`), consumed by the mainline initramfs on the next boot before
  `@` is mounted: the current `@` is renamed to `@-failed-<date>` (kept), and the chosen snapshot is
  made the new writable `@` via `jmsc200a-subvol`. If applying the request fails, the old `@` is
  put back. `/home` is never touched.
- From the rescue system, `jmsc200a-rollback` also resets `linux_tries=0` so the next boot returns
  to the main system.

Not implemented: automatic rollback after repeated boot failures, and `apt` triggers for
remove/purge (only the `apt` hook is present).

## Installation order

Android cannot erase `userdata` while it is using it, so installation has two stages: from Android
(backup, rescue system on `cache`, kernels in `boot_a`, boot chain in `env`), then from the rescue
system (`mkfs.btrfs` on `userdata`), then the mainline initramfs on the next boot creates the
subvolumes and unpacks the Debian system from the payload on `cache`. This is the order the
development unit was set up in.

## Rescue system

A small Debian on `cache` (ext4, so both the vendor kernel and U-Boot can read it) with SSH,
networking and the tools to: restore the good kernel after a failed trial, roll back a snapshot,
check the btrfs filesystem, and switch the box back to Android. It is updated with each release.

## Returning to stock

`jmsc200a-restore-stock BACKUP_DIR [--factory-reset]` (box-side script) verifies the backup's
SHA256SUMS and writes back `env.img` and `boot_a.img` with read-back verification. With
`--factory-reset` it also writes Android's recovery command (`wipe data + cache`) to `misc`, so
the next start wipes `userdata` (Linux) and `cache` (rescue) and brings up a fresh Android.

*(to build)* The PC installer command `install --restore-stock` that uploads and runs it, and
restoring `cache` on its own (not needed when Android recovery wipes it anyway).

This returns the box to the state it was in **before the installation** (still unlocked and
rooted). Undoing the unlock or root is outside this project.
