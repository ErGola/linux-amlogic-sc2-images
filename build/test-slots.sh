#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# Synthetic eMMC metadata and regular files only. No root or box required.
set -euo pipefail
cd "$(dirname "$0")/.."
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
export PYTHONDONTWRITEBYTECODE=1
gcc -Wall -Wextra -Werror -O2 tools/jmsc200a-env/jmsc200a-env.c -o "$t/env"
PYTHONPATH=tools/env-reference python3 - "$t" <<'PY'
from pathlib import Path
import sys
import ubootenv
t = Path(sys.argv[1])
def copy(slot):
    env = dict(bootcmd='run storeboot', active_slot=slot, lock='10100000',
               storeboot='test', common_dtb_load='test', storeargs='test',
               loadaddr_kernel='0x3080000', dtb_mem_addr='0x1000000')
    env['serial#'] = 'test-unit'
    return ubootenv.build_copy(env, list(env))
for tag, left, right in [('a','_a','_a'), ('b','_b','_b'), ('mixed','_a','_b'),
                         ('invalid','_c','_c'), ('badcrc','_b','_b')]:
    image = bytearray(copy(left) + copy(right))
    if tag == 'badcrc':
        image[-1] ^= 1
    (t/tag).write_bytes(image.ljust(8388608, b'\x55'))
PY
sed -n '/^boot_target() {/,/^}/p' tools/initramfs/mainline/init | sed 's|/proc/cmdline|"$t/cmdline"|' > "$t/target.sh"
sed 's|/sys/block/mmcblk0/|"$t"/sys/|' installer/box/slot.sh > "$t/slot.sh"
# shellcheck disable=SC1091
. "$t/slot.sh"
# shellcheck disable=SC1091
. "$t/target.sh"
i=0
for name in cache env boot_a boot_b userdata; do
	dir=$t/sys/$name
	mkdir -p "$dir"
	i=$((i+1))
	echo "$i" > "$dir/partition"
	echo $((i*131072)) > "$dir/start"
	echo 131072 > "$dir/size"
done
reject() { if "$@" >/dev/null 2>&1; then echo "unexpected success: $*"; exit 1; fi; }
# Run the restore script entirely against sparse files. Replace device checks
# and the cache flush, retaining checksum, slot and readback logic.
mkdir "$t/dev" "$t/backup" "$t/bin"
sed -e 's|/dev/|$t/dev/|g' -e 's|/usr/local/sbin/jmsc200a-env|$t/env|' \
	-e 's|-b |-f |g' -e 's|/proc/sys/vm/drop_caches|$t/drop|' \
	-e 's|%t:%T|%i|g' rootfs/jmsc200a-restore-stock.sh > "$t/restore"
printf '#!/bin/sh\nstat -c %%s "$2"\n' > "$t/bin/blockdev"
printf '#!/bin/sh\nexit 0\n' > "$t/bin/sync"
chmod +x "$t/bin/"*
export t PATH="$t/bin:$PATH"
for p in boot_a boot_b; do
	echo "stock $p" > "$t/backup/$p.img"
	truncate -s 64M "$t/backup/$p.img"
done
for slot in a b; do
	if [ "$slot" = a ]; then BOOT=boot_b; else BOOT=boot_a; fi
	[[ $("$t/env" inactive "$t/$slot") == "$BOOT" ]]
	mk_blkdevparts > "$t/parts"
	grep -q "(boot_$slot)ro," "$t/parts"
	grep -q "($BOOT)," "$t/parts"
	bash build/test-env.sh "$t/$slot" "$t/parts"
	"$t/env" native "$t/$slot" "$t/linux" "$t/parts" --tries 3
	chain=$("$t/env" get "$t/linux" mainline_boot)
	[[ $chain == *'${dtb_mem_addr} '"$BOOT "* && $chain == *'${loadaddr_kernel} '"$BOOT "* ]]
	[[ $chain == *" jboot=$BOOT "* && $chain != *"boot_$slot"* ]]
	echo "console=ttyS0 $(cat "$t/parts") jboot=$BOOT linux_tries=4" > "$t/cmdline"
	[[ $(boot_target) == "$BOOT" ]]
	echo "jboot=boot_$slot" >> "$t/cmdline"
	reject boot_target
	echo "$(cat "$t/parts") jboot=boot_$slot" > "$t/cmdline"
	reject boot_target
	sed 's/)ro,/),/g' "$t/parts" > "$t/unsafe"
	reject "$t/env" native "$t/$slot" "$t/linux" "$t/unsafe"
	cp "$t/linux" "$t/dev/env"
	ln -sfn "$t/dev/$BOOT" "$t/dev/jmsc200a-boot"
	for p in boot_a boot_b; do
		echo "running $p" > "$t/dev/$p"
		truncate -s 64M "$t/dev/$p"
	done
	(cd "$t/dev" && sha256sum boot_a boot_b env > before)
	cp "$t/${BOOT#boot_}" "$t/backup/env.img"
	(cd "$t/backup" && sha256sum ./*.img | sed 's|  ./|  |' > SHA256SUMS)
	reject sh "$t/restore" "$t/backup"
	(cd "$t/dev" && sha256sum -c before)
	cp "$t/$slot" "$t/backup/env.img"
	(cd "$t/backup" && sha256sum *.img > SHA256SUMS)
	sh "$t/restore" "$t/backup"
	(cd "$t/dev" && grep "  boot_$slot$" before | sha256sum -c -)
	cmp "$t/$slot" "$t/dev/env"
	cmp "$t/backup/$BOOT.img" "$t/dev/$BOOT"
done
for tag in badcrc mixed invalid; do
	reject "$t/env" inactive "$t/$tag"
	reject "$t/env" native "$t/$tag" "$t/linux" "$t/parts"
done
echo 'SLOT TEST PASS'
