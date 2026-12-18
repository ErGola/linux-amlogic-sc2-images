# Building a release

The release zip is built on an x86-64 Debian or Ubuntu machine (WSL2 works) as root.

## Requirements

```
sudo apt install debootstrap qemu-user-static gcc-aarch64-linux-gnu rsync zip e2fsprogs python3
```

`build-rootfs.sh` registers the `qemu-aarch64` binfmt handler with the `F` flag itself if it is
missing (on WSL2 the registration is lost when the WSL VM stops).

## Kernel

Build the kernel from [linux-amlogic-sc2](https://github.com/themayankraut/linux-amlogic-sc2)
(branch `sc2-v7.3.9`) and put into one directory:

| File | What |
|---|---|
| `Image.gz` | the kernel |
| `fire.dtb` | `meson-sc2-s905x4-jio-jmsc200a.dtb` |
| `modules-<release>.tar.gz` | `lib/modules/<release>` packed relative to `lib/modules` |

The initramfs takes the btrfs module stack listed in `tools/initramfs/mainline/modules.order`
from that modules tar, and BusyBox from Debian's `busybox-static` package; no binaries are kept in
this repository.

## Build

```
sudo build/build-release.sh VERSION KERNEL_DIR WORK_DIR OUT_DIR
```

It builds the static arm64 tools (`jmsc200a-env`, `jmsc200a-fw`, `jmsc200a-subvol`), `boot-ml.img`
(kernel + initramfs), the Debian 13 root filesystems with debootstrap (`build-rootfs.sh`), the
stage-2 payload, `rescue.img` and finally `OUT_DIR/jmsc200a-linux-VERSION.zip` with `SHA256SUMS`.
The main Debian filesystem is stored inside `images/rescue.img` at
`/debian/var/lib/jmsc200a/payload/main-rootfs.tar.gz`, alongside the kernel modules.
The mainline initramfs unpacks it into the `@` btrfs subvolume on first installation.
The two release assets are the generated ZIP and its matching `.zip.sha256` file.
The ZIP includes the offline guides. Never package an extracted test folder or device backups.

`REUSE_ROOTFS=1` refreshes project scripts, tools, systemd units and login banners in
the cached roots. Only use it with pristine build roots and the same kernel and modules.
Rebuild from scratch after changing packages, kernel files or base configuration.

The root filesystems contain no keys, passwords, fixed addresses or firmware: the user account,
SSH host keys and firmware are created on each box.
