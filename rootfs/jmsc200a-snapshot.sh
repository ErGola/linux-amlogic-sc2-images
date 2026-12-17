#!/bin/sh
# Take a read-only btrfs snapshot of the running system (subvolume @) into /.snapshots.
#   jmsc200a-snapshot [reason]     (default reason: manual)
# For reason "daily" only one snapshot is taken per calendar day.
# Keeps the newest 10 jmsc200a-* snapshots. Called by jmsc200a-boot-ok (daily),
# before every apt run (via /etc/apt/apt.conf.d/95jmsc200a-snapshot) and by hand.
set -u
REASON=${1:-manual}
case "$REASON" in
''|*[!A-Za-z0-9_-]*|?????????????????????*)
	echo "usage: jmsc200a-snapshot [reason]  (reason: up to 20 letters, digits, _ or -)"; exit 2 ;;
esac
Snapdir=/.snapshots
[ "$(stat -f -c %T / 2>/dev/null)" = btrfs ] || { echo "not on btrfs, no snapshot"; exit 0; }
mountpoint -q "$Snapdir" || mount "$Snapdir" 2>/dev/null || true
[ -d "$Snapdir" ] || { echo "no $Snapdir"; exit 1; }

# The rescue system (vendor kernel without btrfs) cannot list the snapshots;
# publish the list on the cache partition where it can read it.
# (cache partition layout: /debian is the root of the rescue system)
sync_index() {
	mp=/mnt/jmsc200a-cache
	mkdir -p "$mp" 2>/dev/null || return 0
	here=0
	if ! mountpoint -q "$mp"; then
		mount -t ext4 -o rw,noatime /dev/cache "$mp" 2>/dev/null || return 0
		here=1
	fi
	d="$mp/debian/var/lib/jmsc200a"
	if [ -d "$d" ]; then
		ls -1 "$Snapdir" 2>/dev/null | grep '^jmsc200a-' | sort > "$d/snapshots.list.new" &&
			mv "$d/snapshots.list.new" "$d/snapshots.list" && sync
	fi
	[ $here = 1 ] && umount "$mp" 2>/dev/null
	return 0
}

if [ "$REASON" = daily ]; then
	if ls -1d "$Snapdir"/jmsc200a-"$(date +%Y%m%d)"-*-daily >/dev/null 2>&1; then
		sync_index
		exit 0
	fi
fi

name="$Snapdir/jmsc200a-$(date +%Y%m%d-%H%M%S)-$REASON"
if btrfs subvolume snapshot -r / "$name" >/dev/null 2>&1; then
	echo "snapshot: $(basename "$name")"
else
	echo "snapshot failed"; exit 1
fi
# prune: keep the newest 10 of ours
ls -1d "$Snapdir"/jmsc200a-* 2>/dev/null | sort | head -n -10 | while read -r old; do
	btrfs subvolume delete "$old" >/dev/null 2>&1 && echo "pruned: $(basename "$old")"
done
sync_index
