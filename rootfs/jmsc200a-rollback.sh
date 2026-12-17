#!/bin/sh
# Roll the system back to an earlier snapshot, or list snapshots.
#   jmsc200a-rollback --list              list snapshots (newest last)
#   jmsc200a-rollback <name-or-number>     choose the snapshot for the next start
#
# Works from the main system and from the rescue system.
# The running root cannot be replaced underneath itself, so the swap is done by
# the mainline initramfs on the next boot: the snapshot name is written to
# cache:/debian/var/lib/jmsc200a/rollback-request, where the initramfs finds it
# (it has btrfs and the vendor kernel does not). /home is never touched.
set -u
ENVTOOL=/usr/local/sbin/jmsc200a-env
CACHE=/mnt/jmsc200a-cache
SNAPDIR=/.snapshots

usage() { echo "usage: jmsc200a-rollback --list | <snapshot name/number>"; exit 2; }

# main system: btrfs on /, cache partition is not mounted
# rescue system: ext4 on cache (itself), no btrfs
if [ "$(stat -f -c %T / 2>/dev/null)" = btrfs ]; then MAIN=1; else MAIN=0; fi

# Mount the cache partition on the main system where the request file lives.
# On the rescue system the cache partition is the root file system already.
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

# list of snapshot names, oldest first
list_names() {
	if [ $MAIN = 1 ]; then
		mountpoint -q "$SNAPDIR" || mount "$SNAPDIR" 2>/dev/null || true
		for s in "$SNAPDIR"/jmsc200a-*; do
			[ -d "$s" ] && basename "$s"
		done | sort
	else
		cache_mount || { echo "cannot read the snapshot list (cache not mounted)" >&2; return 1; }
		if [ -f "$CDIR/snapshots.list" ]; then
			grep '^jmsc200a-' "$CDIR/snapshots.list" | grep -v '\.\.' | sort
		fi
		cache_umount
	fi
}

if [ "${1:-}" = "--list" ]; then
	names=$(list_names) || exit 1
	i=0
	for n in $names; do
		i=$((i+1)); printf '%2d  %s\n' "$i" "$n"
	done
	[ $i = 0 ] && echo "(no snapshots)"
	exit 0
fi
[ $# = 1 ] || usage
names=$(list_names) || exit 1
[ -n "$names" ] || { echo "no snapshots recorded"; exit 1; }

target=""
case "$1" in
''|*[!0-9]*) target="$1" ;;
*)	i=0
	for n in $names; do
		i=$((i+1)); [ "$i" = "$1" ] && target="$n"
	done ;;
esac
[ -n "$target" ] || { echo "snapshot not found: $1"; exit 1; }
case "$target" in
jmsc200a-*) ;;
*) echo "not a snapshot name: $target"; exit 1 ;;
esac
case "$target" in
*[!A-Za-z0-9._-]*) echo "bad snapshot name: $target"; exit 1 ;;
esac
found=0
for n in $names; do [ "$n" = "$target" ] && found=1; done
[ $found = 1 ] || { echo "snapshot not found: $target"; exit 1; }

cache_mount || { echo "cannot write the rollback request (cache not mounted)"; exit 1; }
req="$CDIR/rollback-request"
if ! { printf '%s\n' "$target" > "$req.tmp" && mv "$req.tmp" "$req" && sync; }; then
	cache_umount
	echo "cannot write $req"
	exit 1
fi
cache_umount
echo "rollback to $target will be applied on the next start"

if [ $MAIN = 0 ]; then
	# leaving the rescue system: the boot counter is 3 or 4, go back to the mainline kernel
	[ -x "$ENVTOOL" ] || { echo "$ENVTOOL missing; set linux_tries=0 by hand"; exit 1; }
	"$ENVTOOL" set /dev/env linux_tries 0 || { rm -f "$req"; echo "cannot reset the boot counter; request removed"; exit 1; }
fi
echo "now restart: reboot"
