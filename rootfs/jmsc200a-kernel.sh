#!/bin/sh
# Kernel updates: always one good kernel behind.
#   jmsc200a-kernel status
#   jmsc200a-kernel install NEW_BOOT_ML.IMG
# The new kernel is written to the inactive boot partition (mainline area at 24 MiB) and marked
# "on trial" together with a copy on cache; the previous good kernel stays in
# cache:/var/lib/jmsc200a/good-kernel/. If the new kernel does not finish
# booting, the rescue system restores the good kernel and restarts.
set -u
CACHE=/mnt/jmsc200a-cache
BA=/dev/jmsc200a-boot

usage() { echo "usage: jmsc200a-kernel status | install NEW_BOOT_ML.IMG"; exit 2; }

if [ "$(stat -f -c %T / 2>/dev/null)" = btrfs ]; then MAIN=1; else MAIN=0; fi

cache_mount() {
	CACHE_HERE=0
	if [ $MAIN = 1 ]; then
		mkdir -p "$CACHE" || return 1
		if ! mountpoint -q "$CACHE"; then
			mount -t ext4 -o rw,noatime /dev/cache "$CACHE" 2>/dev/null || return 1
			CACHE_HERE=1
		fi
		CDIR="$CACHE/debian/var/lib/jmsc200a"
	else
		CDIR=/var/lib/jmsc200a
	fi
	[ -d "$CDIR" ]
}
cache_umount() {
	[ $MAIN = 1 ] && [ "$CACHE_HERE" = 1 ] && umount "$CACHE" 2>/dev/null
	return 0
}

write_boot() { # FILE
	f=$1
	sz=$(stat -c %s "$f")
	[ "$sz" -gt 4096 ] && [ "$sz" -le $((24 * 1024 * 1024)) ] || { echo "image size $sz invalid"; return 1; }
	head -c 8 "$f" | grep -q 'ANDROID!' || { echo "not an Android boot image (no ANDROID! header)"; return 1; }
	dd if="$f" of=$BA bs=1M seek=24 conv=notrunc 2>/dev/null || return 1
	sync
	md=$(dd if=$BA bs=1M skip=24 count=25 2>/dev/null | head -c "$sz" | md5sum | cut -d' ' -f1)
	[ "$md" = "$(md5sum < "$f" | cut -d' ' -f1)" ]
}

case "${1:-}" in
status)
	[ $# = 1 ] || usage
	cache_mount || { echo "cannot access the cache partition"; exit 1; }
	GOOD=$CDIR/good-kernel/boot-ml.img
	echo "running kernel: $(uname -r)"
	if [ -f "$GOOD" ]; then
		echo "good kernel on cache: $(stat -c %s "$GOOD") bytes, md5 $(md5sum < "$GOOD" | cut -d' ' -f1)"
	else
		echo "good kernel on cache: MISSING"
	fi
	if [ -f "$CDIR/kernel-trial" ]; then
		echo "trial kernel: pending ($(cat "$CDIR/kernel-trial"))"
	else
		echo "trial kernel: none"
	fi
	cache_umount
	;;
install)
	[ $# = 2 ] || usage
	[ -b "$BA" ] && [ "$(readlink "$BA")" = "/dev/$(/usr/local/sbin/jmsc200a-env inactive /dev/env)" ] ||
		{ echo "boot slot mismatch"; exit 1; }
	if [ "$MAIN" = 1 ] && [ ! -f /run/jmsc200a-boot-ok ]; then
		echo "Boot not confirmed yet. Wait at least two minutes, then check systemctl status jmsc200a-boot-ok.service."
		exit 1
	fi
	NEW=$2
	[ -f "$NEW" ] || { echo "no such file: $NEW"; exit 1; }
	sz=$(stat -c %s "$NEW")
	[ "$sz" -gt 4096 ] && [ "$sz" -le $((24 * 1024 * 1024)) ] || { echo "image size $sz invalid (max 24 MiB)"; exit 1; }
	head -c 8 "$NEW" | grep -q 'ANDROID!' || { echo "not an Android boot image (no ANDROID! header)"; exit 1; }
	cache_mount || { echo "cannot access the cache partition"; exit 1; }
	if [ -f "$CDIR/kernel-trial" ]; then
		echo "A trial is already pending; reboot before installing another kernel."
		cache_umount; exit 1
	fi
	GOOD=$CDIR/good-kernel/boot-ml.img
	if [ ! -f "$GOOD" ]; then
		echo "no good kernel recorded on cache ($GOOD missing); refusing"
		cache_umount; exit 1
	fi
	mkdir -p "$CDIR/good-kernel"
	# stash the trial image and marker before the inactive boot partition is touched, so a crash
	# at any point leaves either the old kernel confirmed or a repair pending
	if ! { cp "$NEW" "$CDIR/trial.img.new" && sync && mv "$CDIR/trial.img.new" "$CDIR/trial.img"; }; then
		echo "cannot save trial.img on cache"; cache_umount; exit 1
	fi
	md=$(md5sum < "$CDIR/trial.img" | cut -d' ' -f1)
	if ! { printf '%s %s\n' "$md" "$sz" > "$CDIR/kernel-trial.new" && mv "$CDIR/kernel-trial.new" "$CDIR/kernel-trial" && sync; }; then
		echo "cannot write the trial marker on cache"; rm -f "$CDIR/trial.img" "$CDIR/kernel-trial" "$CDIR/kernel-trial.new"; cache_umount; exit 1
	fi
	if ! write_boot "$CDIR/trial.img"; then
		echo "writing the inactive boot partition failed; restoring the good kernel"
		if write_boot "$GOOD"; then
			rm -f "$CDIR/kernel-trial" "$CDIR/trial.img"
		else
			echo "WARNING: could not restore the good kernel; leaving repair pending"
		fi
		cache_umount; exit 1
	fi
	cache_umount
	echo "trial kernel written to the inactive boot partition ($sz bytes, md5 $md)"
	echo "the good kernel stays on cache; if the new kernel does not start completely,"
	echo "the rescue system restores it automatically."
	echo "restart now to test it: reboot"
	;;
*) usage ;;
esac
