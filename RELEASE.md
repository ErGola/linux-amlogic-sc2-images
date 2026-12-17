# Release notes — DRAFT (first release, not published yet)

> **DRAFT — not a release.** This file is the draft text for the repository's "Releases" section
> and the initial test log. No installable release archive exists yet: the PC installer front-end
> (`install`), automatic firmware extraction from Android, and user creation in stage 2 are still
> marked *(to build)* in [docs/INSTALL.md](docs/INSTALL.md). Do not install from this repository
> yet.

Repository: `themayankraut/linux-amlogic-sc2-images`
Status at commit `5eee8e1`: box-side installer, rescue system, snapshots/rollback, kernel
trial/repair and restore-to-stock scripts; documentation is DRAFT.

## What is in the repository

- `installer/box/` — scripts run as root in Android: `check.sh`, `backup.sh`, `stage1.sh`
- `rootfs/` — scripts and systemd units installed into the Linux system and rescue system:
  boot-ok, snapshot, rollback, kernel trial/repair, boot selector, restore-stock
- `tools/` — `jmsc200a-env` (U-Boot env tool, C), `jmsc200a-subvol` (btrfs subvolume
  create/snapshot helper, C), mainline initramfs (`init`, modules, helpers), the env generator
  `mknative_env.py` and the U-Boot env helper `ubootenv.py`
- `docs/` — design, install, recovery, updates, firmware notes
- `LICENSE` — GPL-2.0
- Not in the repository: built kernel/rootfs image artifacts and the private test notes
  (`linux/work/box2/`).

## Tested build (development build, not attached)

| Piece | Identifier |
|---|---|
| Kernel | `7.3.9-jmsc200a+ #2`, commit `c2edde420b` (soaked v5.2 base) |
| `boot-ml.img` | 13,254,656 B, sha256 `91a972e95d88cea8c7b119c0ecd221d908447b87d42a9f14fa58a62dcc801a59`, md5 `85933137b54a2dbdb100674b67157108` |
| `rescue.img` | 1,520,435,200 B (sparse 1,450 MiB), sha256 `3aac12828c04313b9686ee9581b686eaad6ba6fbecae9bc97f6f5b9fea4bf37c` |
| `main-rootfs.tar.gz` | 210,292,364 B, md5 `056363bf431b53e4dc45cd168cde614e` |
| `jmsc200a-env` (arm64, static) | 597,944 B, md5 `9689d860e1cf98ae7033a6a90022dd74` |

## Initial test log — box 2 (test unit), 2026-12-17

Hardware: JMSC200A, hardware id V06, 64 GB eMMC, Android firmware 24.2.15, unlocked (orange,
`lock=10100000`), active slot `_b`, RTL8822ES. Root used only per command via the owner's
`rootshell2.jar` (not made permanent). Dev unit V03 / 25.1.9 had been tested earlier in the
development cycle.

| Step | Result |
|---|---|
| `check.sh` (read-only) | PASS — model, unlock state, slot `_b`, partitions (only `userdata` larger than the dev unit), boot settings safe |
| `backup.sh` | 35 images written and double-hashed, `SHA256SUMS` verified on the PC (`backup/box2-2026-12-17`) |
| `stage1.sh` (Android) | PASS — checksums, vendor image @0, mainline @24M, dtb @48M, rescue on cache, env chain written and verified; rebooted to rescue |
| Rescue first boot | Fixed during bring-up: rescue fstab root by `LABEL=rescue`, persistent journal, debug service. SSH/reachability verified |
| `stage2` (rescue) | PASS — mainline kernel refreshed, `good-kernel` copy saved, `mkfs.btrfs` on `userdata`, `linux_tries=0` |
| Fresh-install boot (initramfs) | PASS — created `@`/`@home`/`@snapshots`, unpacked main rootfs, booted mainline `7.3.9-jmsc200a+ #2`, 0 failed units, `boot-ok` active, env copies re-synced, `linux_tries=0` |
| Daily snapshot dedupe | PASS — two snapshots after repeated boots found; fixed to one per calendar day; index published on cache |
| Rollback from main | PASS — marker file reverted, new file removed, `/home` kept, `@-failed-*` kept, request consumed by initramfs; found/fixed `@-failed` name collision in the 1970 initramfs clock |
| Rollback from rescue | PASS — rescue boot via `linux_tries=3`; `--list` read from cache index; rollback to snapshot 1 applied on reboot; rescue reset `linux_tries=0` |
| Env copies divergence | Reproduced vendor U-Boot `saveenv` updating only copy 0; `jmsc200a-env set` now uses copy 0 as authoritative and re-synchronises copy 1 (both CRCs valid, copy 0 unlocked) |
| Kernel trial — promotion | PASS — distinguishable trial `boot-ml.img` installed to `boot_a` + cache, confirmed by `boot-ok` after full boot, became `good-kernel` |
| Kernel trial — rejection | PASS — forced rescue path (`linux_tries=2`); `jmsc200a-trial-repair` log: trial kernel not confirmed, restored `good-kernel` (md5 `23bdce81…`), reset `linux_tries=0`, rebooted into main; trial state cleared |
| Restore to stock + factory reset | PASS — owner approved; backup checksums verified, original `env` restored (159 vars, `bootcmd=run storeboot`, no Linux chain, `lock=10100000`) and `boot_a` restored with readback; recovery command `--wipe_data --wipe_cache` written to `misc`; on reboot Android recovery wiped `userdata`+`cache` and stock Android came up at the setup/Home screen (confirmed on TV) |

Owner decision after the restore test: box 2 is left on stock Android.

## Known limitations (first release)

- PC `install` front-end not written yet (check/backup/stage1/stage2/restore-stock orchestration,
  warnings and typed `I ACCEPT THE RISK`); only box-side scripts exist and were run manually in
  the test.
- Wi-Fi/Bluetooth firmware is not included; automatic extraction from the user's own Android is
  not written yet.
- User name/password creation in stage 2 not written yet.
- `jmsc200a-kernel` Debian package wrapper, automatic rollback / `jmsc200a-repair`, and snapshots
  on `apt remove`/`purge` are not written yet.
- Tested on one JMSC200A installer run (box 2) and the development unit; see the risk warning in
  [README.md](README.md). No other units or firmware versions have been tested.
