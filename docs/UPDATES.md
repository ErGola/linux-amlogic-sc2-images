# Updates, snapshots and rollback

## System updates (Debian packages)

Update as on any Debian system:

```
sudo apt update
sudo apt upgrade
```

Before every `apt` run a btrfs snapshot of the system is taken automatically, and one daily after a
good boot. The last 10 are kept.

Avoid:
- Debian kernel packages (`linux-image-*`): they cannot boot on this box. They are blocked by an
  apt pin (`/etc/apt/preferences.d/jmsc200a-no-debian-kernel`); kernels come from this project.
- changing `/etc/fstab` or the partitions on the eMMC;
- editing the U-Boot settings by hand (`fw_setenv` and similar). See DESIGN.md, "The one thing that
  must never happen".

## Kernel updates

Kernels come from this project, built from the published source
([linux-amlogic-sc2](https://github.com/themayankraut/linux-amlogic-sc2)). New kernels are published
as `boot-ml.img` in the releases. On the box:

```
sudo jmsc200a-kernel status
sudo jmsc200a-kernel install /path/to/boot-ml.img
sudo reboot
```

`install` checks the image, saves it on `cache` as a trial and writes it to the inactive boot partition. On the next
restart:

1. the new kernel boots;
2. after multi-user mode and at least two minutes of uptime on the trial kernel, it
   becomes the **good kernel** (copy on `cache`). Check with `sudo jmsc200a-kernel status`;
3. if it does not, the next power-cycles use the fallback kernel and then the rescue system, which
   puts the good kernel back into that partition, resets the boot counter and restarts.

So there is always a kernel known to work on your box.

## Snapshots

| Command | What it does |
|---|---|
| `sudo jmsc200a-rollback --list` | list system snapshots (date and reason: `daily`, `manual`, `apt`) |
| `sudo jmsc200a-snapshot` | take a snapshot by hand (reason `manual`; `sudo jmsc200a-snapshot before-docker` for your own word) |
| `sudo jmsc200a-rollback <number>` | make that snapshot the system on the next start; the current state is kept as `@-failed-<date>` |

Rollback affects only the system (`/`). Your files in `/home` are never rolled back. Snapshots are
not a backup of your files: copy important data off the box.

Not available yet: automatic rollback when the system fails to start (use the rescue system), and
deleting old `@-failed-*` subvolumes automatically
(`sudo mount /dev/userdata /mnt && sudo btrfs subvolume delete /mnt/@-failed-<date>`).
