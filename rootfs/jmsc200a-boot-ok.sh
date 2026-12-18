#!/bin/sh
# Confirm a trial kernel, or record the boot as good and take the daily snapshot.
# Runs from the main system after multi-user.target. If resetting the counter
# fails, the boot ladder keeps moving and the box falls back to the rescue
# system / Android (by design).
E=/usr/local/sbin/jmsc200a-env
DEV=/dev/env
[ -x "$E" ] || { echo "jmsc200a-boot-ok: $E missing"; exit 1; }

# Confirm a trial kernel if one was pending: it only becomes the good kernel
# when this system has booted completely with exactly that image in the inactive boot partition.
D=/mnt/jmsc200a-cache/debian/var/lib/jmsc200a
CACHE=/mnt/jmsc200a-cache
if [ -b /dev/cache ]; then
	mkdir -p "$CACHE" 2>/dev/null
	mounted=0
	if ! mountpoint -q "$CACHE" 2>/dev/null; then
		if mount -t ext4 -o rw,noatime /dev/cache "$CACHE"; then
			mounted=1
			trap 'umount "$CACHE"' EXIT
		fi
	fi
	# An unreadable cache cannot establish that no trial is pending.
	if ! mountpoint -q "$CACHE" 2>/dev/null || [ ! -d "$D" ]; then
		echo "jmsc200a-boot-ok: cannot check trial state; preserving boot counter"
		exit 1
	fi
	if [ -f "$D/kernel-trial" ]; then
		# U-Boot loads offset 0 on the third attempt. The bytes at
		# 24 MiB still match the failed trial, not the running kernel.
		if ! grep -Eq '(^| )linux_tries=[12]( |$)' /proc/cmdline; then
			echo "jmsc200a-boot-ok: trial not booted; leaving it for rescue on restart"
			exit 1
		fi
		read -r want_md want_sz < "$D/kernel-trial"
		cur_md=$(dd if=/dev/jmsc200a-boot bs=1M skip=24 count=25 2>/dev/null | head -c "${want_sz:-0}" | md5sum | cut -d' ' -f1)
		if [ -n "${want_md:-}" ] && [ "$cur_md" = "$want_md" ] && [ -f "$D/trial.img" ] &&
		   [ "$(md5sum < "$D/trial.img" | cut -d' ' -f1)" = "$want_md" ]; then
			if cp "$D/trial.img" "$D/good-kernel/boot-ml.img.new" && sync && \
			   mv "$D/good-kernel/boot-ml.img.new" "$D/good-kernel/boot-ml.img" && sync; then
				echo "jmsc200a-boot-ok: trial kernel $want_md confirmed as the good kernel"
				rm -f "$D/kernel-trial" "$D/trial.img"
				sync
			else
				echo "jmsc200a-boot-ok: could not save the confirmed trial kernel"
				exit 1
			fi
		else
			echo "jmsc200a-boot-ok: trial mismatch; preserving the good kernel for repair"
			exit 1
		fi
	fi
	if [ "$mounted" = 1 ]; then
		umount "$CACHE" || exit 1
		trap - EXIT
	fi
else
	echo "jmsc200a-boot-ok: cache device missing; preserving boot counter"
	exit 1
fi

out=$($E set "$DEV" linux_tries 0 2>&1) || { echo "jmsc200a-boot-ok: FAILED: $out"; exit 1; }
echo "jmsc200a-boot-ok: $out"
touch /run/jmsc200a-boot-ok || exit 1

# snapshot after a good boot, at most one per day
/usr/local/sbin/jmsc200a-snapshot daily >/dev/null 2>&1 || true
