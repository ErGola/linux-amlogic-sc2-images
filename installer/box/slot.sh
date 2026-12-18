#!/system/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Shared by the read-only check and the final pre-write check.
detect_slot() {
	ACTIVE=$(getprop ro.boot.slot_suffix)
	BOOT=$("$1" inactive "$BN/env") || return 1
	case "$ACTIVE:$BOOT" in
	_a:boot_b|_b:boot_a) ;;
	*) return 1 ;;
	esac
	a=$(stat -Lc '%t:%T' "$BN/boot_a") || return 1
	b=$(stat -Lc '%t:%T' "$BN/boot_b") || return 1
	[ -b "$BN/boot_a" ] && [ -b "$BN/boot_b" ] && [ "$a" != "$b" ] &&
		[ "$(blockdev --getsize64 "$BN/boot_a")" = 67108864 ] &&
		[ "$(blockdev --getsize64 "$BN/boot_b")" = 67108864 ]
}

# Partition table for the mainline kernel (blkdevparts=), from the running
# kernel's own partition list (Android's command line does not carry it).
# Linux may write only cache, env, misc, the inactive boot partition, metadata and userdata.
mk_blkdevparts() {
	out=""; cnt=0
	for line in $(for d in /sys/block/mmcblk0/*/partition; do
			p=${d%/partition}; echo "$(cat "$d"):${p##*/}:$(cat "$p/start"):$(cat "$p/size")"
		done | sort -n -t: -k1,1); do
		IFS=: read -r num name st sz <<EOF
$line
EOF
		cnt=$((cnt + 1))
		[ "$num" = "$cnt" ] || return 1
		case "$name" in
		boot_a|boot_b)
			[ "$sz" = 131072 ] && [ $((st % 2)) = 0 ] || return 1
			;;
		esac
		case "$name" in cache|env|misc|"$BOOT"|metadata|userdata) ro="" ;; *) ro=ro ;; esac
		out="$out${out:+,}$((sz / 2))K@$((st / 2))K($name)$ro"
	done
	for need in "(cache)" "(env)" "(boot_a)" "(boot_b)" "(userdata)"; do
		case "$out" in *"$need"*) ;; *) return 1 ;; esac
	done
	echo "blkdevparts=mmcblk0:$out"
}
