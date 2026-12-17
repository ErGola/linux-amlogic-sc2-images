#!/bin/sh
# Stage 2 of the installation, run from the rescue system (root on cache, vendor kernel).
# DESTRUCTIVE: erases Android's user data (userdata) and creates the btrfs filesystem
# for the main system there.
#   jmsc200a-stage2 PAYLOAD_DIR [DRYRUN]
# The vendor 5.4 kernel has no btrfs support, so this only does what is possible
# in userspace (mkfs.btrfs); the subvolumes and the main system are created by the
# mainline initramfs on the next boot (fresh-install mode), reading the same
# payload from cache. This script also refreshes the mainline kernel in boot_a
# from the payload, so boot_a and the payload never disagree.
# On success the boot counter is reset (linux_tries=0) and the box reboots into
# the fresh-install boot.
set -u
E=/usr/local/sbin/jmsc200a-env
UD=/dev/userdata
BA=/dev/boot_a
P=${1:?usage: jmsc200a-stage2 PAYLOAD_DIR [DRYRUN]}
DRY=${2:-}

echo "== stage 2: payload $P"
for f in main-rootfs.tar.gz boot-ml.img fire.dtb; do
	[ -f "$P/$f" ] || { echo "missing: $P/$f"; exit 1; }
done
ls -l "$P" | sed 's/^/  /'
[ -x "$E" ] || { echo "$E missing"; exit 1; }
[ -b "$UD" ] || { echo "$UD missing"; exit 1; }
grep -q " $UD " /proc/mounts && { echo "ABORT: $UD is mounted"; exit 1; }
[ -n "$DRY" ] && { echo "dry run: all checks passed"; exit 0; }

echo "== boot_a: refresh the mainline kernel from the payload"
MSZ=$(stat -c %s "$P/boot-ml.img")
[ "$MSZ" -lt $((24*1024*1024)) ] || { echo "boot-ml.img too large"; exit 1; }
dd if="$P/boot-ml.img" of=$BA bs=1M seek=24 conv=notrunc 2>/dev/null || { echo "write failed"; exit 1; }
sync
md=$(dd if=$BA bs=1M skip=24 count=25 2>/dev/null | head -c "$MSZ" | md5sum | cut -d' ' -f1)
[ "$md" = "$(md5sum < "$P/boot-ml.img" | cut -d' ' -f1)" ] || { echo "boot-ml readback mismatch"; exit 1; }
echo "   mainline kernel verified ($MSZ bytes)"

echo "== good-kernel copy on cache (for repairs)"
KG=/var/lib/jmsc200a/good-kernel
rm -f /var/lib/jmsc200a/kernel-trial /var/lib/jmsc200a/trial.img /var/lib/jmsc200a/kernel-trial.new
mkdir -p "$KG"
for f in boot-ml.img fire.dtb; do cp "$P/$f" "$KG/"; done
for f in "$P"/modules-*.tar.gz; do [ -f "$f" ] && cp "$f" "$KG/"; done

echo "== mkfs.btrfs $UD (erases Android's user data)"
mkfs.btrfs -f -L jmsc200a "$UD" || exit 1

echo "== resetting the boot counter"
"$E" set /dev/env linux_tries 0 || exit 1
echo "== stage 2 complete; rebooting into the fresh-install boot"
sync
sleep 2
reboot
