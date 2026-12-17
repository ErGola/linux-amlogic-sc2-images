#!/system/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# install --check, box side. Runs as root in Android (toybox sh). READ-ONLY:
# only getprop, ls, blockdev --getsize64 and jmsc200a-env (opens O_RDONLY).
#   sh check.sh DIR      DIR holds jmsc200a-env
# Output: one "PASS|WARN|FAIL <item>: <detail>" line per item, then "RESULT: PASS|FAIL".

D=${1:-/data/local/tmp/jmsc200a}
ENVTOOL=$D/jmsc200a-env
BN=/dev/block/by-name
fails=0

# Partition table for the mainline kernel (blkdevparts=), from the running
# kernel's own partition list (Android's command line does not carry it).
# Linux may write only cache, env, misc, boot_a, metadata and userdata.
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
		case "$name" in cache|env|misc|boot_a|metadata|userdata) ro="" ;; *) ro=ro ;; esac
		out="$out${out:+,}$((sz / 2))K@$((st / 2))K($name)$ro"
	done
	for need in "(cache)" "(env)" "(boot_a)" "(userdata)"; do
		case "$out" in *"$need"*) ;; *) return 1 ;; esac
	done
	echo "blkdevparts=mmcblk0:$out"
}

say() { echo "$1 $2"; [ "$1" = FAIL ] && fails=$((fails + 1)); return 0; }

# 1. root
[ "$(id -u)" = 0 ] && say PASS "root: uid 0" || say FAIL "root: not running as root (uid $(id -u))"

# 2. model
m=$(getprop ro.product.model)
[ "$m" = JMSC200A ] && say PASS "model: $m" || say FAIL "model: '$m' is not a JMSC200A"
say INFO "device: $(getprop ro.product.device), hardware id: $(getprop ro.boot.hardwareid)"

# 3. firmware version (the two seen builds are tested; others allowed with a warning)
fp=$(getprop ro.build.fingerprint)
case "$fp" in
*/25.1.9/*|*/24.2.15/*) say PASS "Android firmware: tested build (${fp#*/})" ;;
*) say WARN "Android firmware: '$fp' has not been tested (tested: 24.2.15, 25.1.9)" ;;
esac
say INFO "bootloader: $(getprop ro.boot.bootloader), security patch: $(getprop ro.build.version.security_patch)"

# 4. unlocked (orange = unlocked bootloader)
v=$(getprop ro.boot.verifiedbootstate)
[ "$v" = orange ] && say PASS "verified boot state: orange (unlocked)" \
	|| say FAIL "verified boot state: '$v' (must be orange = unlocked)"

# 5. active slot must be _b: Linux uses the inactive boot_a
s=$(getprop ro.boot.slot_suffix)
[ "$s" = _b ] && say PASS "active slot: _b" \
	|| say FAIL "active slot: '$s' (only _b is supported; boot_a must be unused)"

# 6. partitions and sizes (bytes)
part() { # name expected_bytes
	if [ ! -e "$BN/$1" ]; then say FAIL "partition $1: missing"; return; fi
	sz=$(blockdev --getsize64 "$BN/$1" 2>/dev/null)
	if [ -z "$2" ]; then say INFO "partition $1: $sz bytes"
	elif [ "$sz" = "$2" ]; then say PASS "partition $1: $sz bytes"
	else say FAIL "partition $1: $sz bytes (expected $2)"; fi
}
part env 8388608
part boot_a 67108864
part boot_b 67108864
part cache 1610612736
part userdata ""
if ML=$(mk_blkdevparts); then
	say PASS "partition table: $(echo "$ML" | tr ',' '\n' | wc -l) partitions readable"
else
	say FAIL "partition table: cannot read it from /sys/block/mmcblk0"
fi
[ -e /dev/block/mmcblk0 ] && say INFO "eMMC: $(blockdev --getsize64 /dev/block/mmcblk0) bytes"

# 7. boot settings (env): CRC of both copies, unlock state
if [ ! -x "$ENVTOOL" ]; then
	say FAIL "boot settings: $ENVTOOL missing"
else
	out=$("$ENVTOOL" check "$BN/env" 2>&1); rc=$?
	echo "$out" | grep -v '^bootcmd' | sed 's/^/    /'
	[ $rc = 0 ] && say PASS "boot settings: both checks safe" || say FAIL "boot settings: not safe (see above)"
	# load addresses the Linux boot chain uses (tested values only)
	for a in loadaddr_kernel=0x3080000 dtb_mem_addr=0x1000000; do
		n=${a%%=*}; want=${a#*=}; have=$("$ENVTOOL" get "$BN/env" "$n" 2>/dev/null)
		[ "$have" = "$want" ] && say PASS "boot settings: $n=$have" \
			|| say FAIL "boot settings: $n='$have' (tested: $want)"
	done
	"$ENVTOOL" get "$BN/env" linux_boot >/dev/null 2>&1 \
		&& say WARN "boot settings: a Linux boot chain is already installed"
fi

# 8. Wi-Fi chip (SDIO IDs). Supported: RTL8822ES 024c:a822. Others: no Wi-Fi, not fatal.
chip=""
for d in /sys/bus/sdio/devices/*; do
	[ -r "$d/vendor" ] || continue
	id="$(sed 's/^0x//' "$d/vendor"):$(sed 's/^0x//' "$d/device")"
	case "$id" in *:*) chip="$chip $id" ;; esac
done
case "$chip" in
*024c:a822*) say PASS "Wi-Fi chip: RTL8822ES (024c:a822)" ;;
"") say WARN "Wi-Fi chip: none found on SDIO (powered off by Android?)" ;;
*) say WARN "Wi-Fi chip:$chip is not the tested RTL8822ES: Wi-Fi/Bluetooth will not work" ;;
esac

# 9. Wi-Fi / Bluetooth firmware sources on this unit (missing = no Wi-Fi/BT later, not fatal)
bt=""
for f in /vendor/firmware/rtl8822es_8822cs_fw /vendor/firmware/rtl8822es_fw /vendor/firmware/rtl8822e_8822c_fw; do
	[ -f "$f" ] && bt="$bt $(basename $f)" && break
done
for f in /vendor/firmware/rtl8822es_8822cs_config /vendor/firmware/rtl8822es_config /vendor/firmware/rtl8822e_8822c_config; do
	[ -f "$f" ] && bt="$bt $(basename $f)" && break
done
[ -n "$bt" ] && say PASS "Bluetooth firmware source:$bt" || say WARN "Bluetooth firmware source: not found"
wf=""
for c in /vendor/lib/modules/8822es.ko /vendor/lib/modules/8822cs.ko /vendor/lib/modules/8822e.ko; do
	[ -f "$c" ] && wf="$wf $(basename $c)" && break
done
[ -n "$wf" ] && say PASS "Wi-Fi driver source:$wf" || say WARN "Wi-Fi driver source: not found"

# 10. free space needed for backup/stage1 payload (the backup is ~4 GB)
dk=$(df -k /data 2>/dev/null | awk 'NR==2 {print $4}')
case "$dk" in
''|*[!0-9]*) say WARN "free space on /data: unknown" ;;
*)
	if [ "$dk" -ge 6291456 ]; then
		say PASS "free space on /data: $((dk / 1024)) MiB (need 6144 MiB)"
	else
		say FAIL "free space on /data: $((dk / 1024)) MiB (need 6144 MiB; free space in Android first)"
	fi ;;
esac

[ $fails = 0 ] && echo "RESULT: PASS" || echo "RESULT: FAIL ($fails)"
[ $fails = 0 ]
