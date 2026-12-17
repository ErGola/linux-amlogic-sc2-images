# Updates, snapshots and rollback

> **DRAFT.** Items marked *(to build)* are part of the first release but not written yet.

## System updates (Debian packages)

Update as on any Debian system:

```
sudo apt update
sudo apt upgrade
```

Before every `apt` run, a btrfs snapshot of the system is taken automatically. A daily snapshot
is taken after a good boot. The last 10 are kept.

Avoid:
- installing another kernel package (`linux-image-*`) from Debian: it cannot boot on this box and is
  ignored by the boot chain; kernels come only from this project (see below);
- changing `/etc/fstab` or the partitions on the eMMC;
- editing the U-Boot settings by hand (`fw_setenv` and similar). See DESIGN.md, "The one thing that
  must never happen".

## Kernel updates

Kernels come from this project, built from the published source
([linux-amlogic-sc2](https://github.com/themayankraut/linux-amlogic-sc2)). On the box:

```
sudo jmsc200a-kernel status
sudo jmsc200a-kernel install /path/to/boot-ml.img
sudo reboot
```

`install` checks the image, saves it on `cache` as a trial and writes it to `boot_a` next to the
current kernels. On the next restart:

1. the new kernel boots;
2. if Linux starts completely, `jmsc200a-boot-ok.service` makes it the **good kernel** (copy on
   `cache`), and the trial state is cleared;
3. if it does not start (hang, crash, no full boot), the next power-cycles lead to the rescue
   system, which puts the **good kernel** back into `boot_a`, resets the boot counter and restarts.

So there is always one kernel known to work on your box.

*(to build)* A Debian package `jmsc200a-kernel` that wraps this, and updating the rescue system
together with a confirmed kernel.

## Snapshots

| Command | What it does |
|---|---|
| `sudo jmsc200a-rollback --list` | list system snapshots by date and reason (`daily`, `manual`, `apt`) |
| `sudo jmsc200a-snapshot manual` | take a snapshot by hand (reason `manual`; any word from `[A-Za-z0-9_-]` is accepted) |
| `sudo jmsc200a-rollback <number>` | make that snapshot the system on the next start; the current state is kept as `@-failed-<date>`, so nothing is lost |

Snapshots are taken daily (at most one per calendar day) and before every `apt` run if the hook is
installed; `apt`-triggered snapshots are created through `95jmsc200a-snapshot.apt.conf`.

Rollback affects only the system (`/`). Your files in `/home` are never rolled back. Snapshots are
not a backup of your files: copy important data off the box.

*(to build)* Automatic rollback to the newest snapshot when the system fails to boot, and
snapshots before `apt remove`/`purge`.
