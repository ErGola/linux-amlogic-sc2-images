#!/bin/sh
# Confirm a trial kernel, or record the boot as good and take the daily snapshot.
# Runs from the main system after multi-user.target. If resetting the counter
# fails, the boot ladder keeps moving and the box falls back to the rescue
# system / Android (by design).
E=/usr/local/sbin/jmsc200a-env
DEV=/dev/env
[ -x "$E" ] || { echo "jmsc200a-boot-ok: $E missing"; exit 1; }
out=$($E set "$DEV" linux_tries 0 2>&1) || { echo "jmsc200a-boot-ok: FAILED: $out"; exit 1; }
echo "jmsc200a-boot-ok: $out"

# Confirm a trial kernel if one was pending: it only becomes the good kernel
# when this system has booted completely with exactly that image in boot_a.
D=/mnt/jmsc200a-cache/debian/var/lib/jmsc200a
CACHE=/mnt/jmsc200a-cache
if [ -b /dev/cache ]; then
	mkdir -p "$CACHE" 2>/dev/null
	mounted=0
	if ! mountpoint -q "$CACHE" 2>/dev/null; then
		mount -t ext4 -o rw,noatime /dev/cache "$CACHE" 2>/dev/null && mounted=1
	fi
	if mountpoint -q "$CACHE" 2>/dev/null && [ -f "$D/kernel-trial" ]; then
		read -r want_md want_sz < "$D/kernel-trial"
		cur_md=$(dd if=/dev/boot_a bs=1M skip=24 count=25 2>/dev/null | head -c "${want_sz:-0}" | md5sum | cut -d' ' -f1)
		if [ -n "${want_md:-}" ] && [ "$cur_md" = "$want_md" ] && [ -f "$D/trial.img" ]; then
			if cp "$D/trial.img" "$D/good-kernel/boot-ml.img.new" && sync && \
			   mv "$D/good-kernel/boot-ml.img.new" "$D/good-kernel/boot-ml.img" && sync; then
				echo "jmsc200a-boot-ok: trial kernel $want_md confirmed as the good kernel"
				rm -f "$D/kernel-trial" "$D/trial.img"
				sync
			else
				echo "jmsc200a-boot-ok: could not save the confirmed trial kernel"
			fi
		else
			echo "jmsc200a-boot-ok: stale trial marker (boot_a does not match); cleared"
			rm -f "$D/kernel-trial" "$D/trial.img"
		fi
	fi
	[ $mounted = 1 ] && umount "$CACHE" 2>/dev/null
fi

# snapshot after a good boot, at most one per day
/usr/local/sbin/jmsc200a-snapshot daily >/dev/null 2>&1 || true
