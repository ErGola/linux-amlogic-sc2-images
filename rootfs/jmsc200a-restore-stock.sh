#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Return the box to its pre-install boot state from the backup taken by the
# installer, and optionally factory-reset Android.
#   jmsc200a-restore-stock BACKUP_DIR [--factory-reset]
# Runs as root from Android (device paths /dev/block/by-name/*) or from the
# main Linux or rescue system.
#
# Only the two partitions the installer changed that hold the boot chain are
# written back: env (boot settings) and the inactive Android boot partition
# that holds the Linux kernels. Stock Android itself (active boot, super, vbmeta,
# vendor_boot, ...) was never modified. The backup files are checked against
# SHA256SUMS first and each partition is read back and compared.
#
# cache (the rescue system) is not restored here: Android's factory reset
# formats cache together with userdata. With --factory-reset the Android
# recovery command "wipe data + cache" is written to misc, so the next start
# wipes Linux (userdata) and cache and brings up a fresh Android.
set -u
B=${1:?usage: jmsc200a-restore-stock BACKUP_DIR [--factory-reset]}
FR=${2:-}
[ $# -le 2 ] || { echo "usage: jmsc200a-restore-stock BACKUP_DIR [--factory-reset]"; exit 2; }
[ -d "$B" ] || { echo "no such backup directory: $B"; exit 1; }
[ -f "$B/SHA256SUMS" ] || { echo "no SHA256SUMS in $B"; exit 1; }
cd "$B" || exit 1

dev() {
	if [ -b "/dev/block/by-name/$1" ]; then echo "/dev/block/by-name/$1"
	elif [ -b "/dev/$1" ]; then echo "/dev/$1"
	else echo ""; fi
}

echo "== verifying backup checksums"
ENVDEV=$(dev env)
[ -n "$ENVDEV" ] || { echo "missing env"; exit 1; }
E=/usr/local/sbin/jmsc200a-env
if [ -b /dev/block/by-name/env ]; then E=./jmsc200a-env; fi
BOOT=$("$E" inactive "$ENVDEV") || { echo "cannot verify live slot"; exit 1; }
case "$BOOT" in boot_a|boot_b) ;; *) exit 1 ;; esac
if [ -b /dev/block/by-name/env ]; then
	case "$(getprop ro.boot.slot_suffix):$BOOT" in
	_a:boot_b|_b:boot_a) ;;
	*) echo "Android and U-Boot slots disagree"; exit 1 ;;
	esac
else
	[ "$(readlink /dev/jmsc200a-boot)" = "/dev/$BOOT" ] ||
		{ echo "running Linux boot partition mismatch"; exit 1; }
fi
for f in env.img "$BOOT.img"; do
	[ -f "$f" ] || { echo "missing $f in backup"; exit 1; }
	grep " $f\$" SHA256SUMS | sha256sum -c - >/dev/null || { echo "checksum FAILED: $f"; exit 1; }
	echo "   ok $f ($(stat -c %s "$f") bytes)"
done
[ "$("$E" inactive env.img)" = "$BOOT" ] || { echo "backup slot differs"; exit 1; }
serial=$("$E" get "$ENVDEV" 'serial#')
[ -n "$serial" ] && [ "$serial" = "$("$E" get env.img 'serial#')" ] ||
	{ echo "backup belongs to a different box"; exit 1; }
[ "$(stat -c %s env.img)" = 8388608 ] && [ "$(stat -c %s "$BOOT.img")" = 67108864 ] ||
	{ echo "unexpected backup sizes"; exit 1; }
if [ "$FR" = --factory-reset ]; then
	[ -f misc.img ] || { echo "misc.img missing in backup"; exit 1; }
	grep " misc.img\$" SHA256SUMS | sha256sum -c - >/dev/null || { echo "checksum FAILED: misc.img"; exit 1; }
	echo "   ok misc.img"
fi
[ -z "$FR" ] || [ "$FR" = --factory-reset ] || { echo "unknown option: $FR"; exit 2; }
for p in env "$BOOT" ${FR:+misc}; do
	device=$(dev "$p")
	[ -n "$device" ] && [ "$(blockdev --getsize64 "$device")" = "$(stat -c %s "$p.img")" ] ||
		{ echo "missing or wrong size: $p"; exit 1; }
done
a=$(stat -Lc '%t:%T' "$(dev boot_a)") || exit 1
b=$(stat -Lc '%t:%T' "$(dev boot_b)") || exit 1
[ "$a" != "$b" ] || { echo "aliased boot devices"; exit 1; }

restore() { # FILE PARTNAME
	f=$1
	dev=$(dev "$2")
	[ -n "$dev" ] || { echo "device for $2 missing"; exit 1; }
	sz=$(stat -c %s "$f")
	dd if="$f" of="$dev" bs=1M conv=notrunc 2>/dev/null || { echo "write failed: $dev"; exit 1; }
	sync
	echo 3 > /proc/sys/vm/drop_caches 2>/dev/null
	h1=$(sha256sum < "$f" | cut -d' ' -f1)
	h2=$(dd if="$dev" bs=1M 2>/dev/null | head -c "$sz" | sha256sum | cut -d' ' -f1)
	[ "$h1" = "$h2" ] || { echo "readback mismatch: $dev"; exit 1; }
	echo "   restored $2 ($dev, $sz bytes, sha256 ${h1%${h1#????????????}}...)"
}

echo "== restoring the boot settings and $BOOT"
restore env.img env
restore "$BOOT.img" "$BOOT"

if [ "$FR" = --factory-reset ]; then
	echo "== scheduling the Android factory reset (wipe userdata + cache)"
	dev=$(dev misc)
	[ -n "$dev" ] || { echo "device for misc missing"; exit 1; }
	tmp=/tmp/jmsc200a-bcb.bin
	dd if=/dev/zero of="$tmp" bs=2048 count=1 2>/dev/null
	printf 'boot-recovery' | dd of="$tmp" bs=1 seek=0 conv=notrunc 2>/dev/null
	printf 'recovery\n--wipe_data\n--wipe_cache\n' | dd of="$tmp" bs=1 seek=64 conv=notrunc 2>/dev/null
	dd if="$tmp" of="$dev" bs=2048 conv=notrunc 2>/dev/null || { echo "write failed: $dev"; exit 1; }
	sync
	rm -f "$tmp"
	echo "   factory reset command written to $dev"
fi

echo "== done: stock boot chain restored"
echo "restart now: reboot   (with --factory-reset, Android recovery wipes the box once and reboots)"
