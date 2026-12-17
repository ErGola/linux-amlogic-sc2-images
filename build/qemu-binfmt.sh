#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# Make sure arm64 programs run on this x86-64 host through qemu-user (binfmt_misc
# entry with the F flag). Lost when the machine (or the WSL2 VM) restarts.
set -euo pipefail
BM=/proc/sys/fs/binfmt_misc
[ -f $BM/register ] || mount -t binfmt_misc binfmt_misc $BM
if ! grep -q '^flags:.*F' $BM/qemu-aarch64 2>/dev/null; then
	[ -x /usr/bin/qemu-aarch64-static ] || { echo "install qemu-user-static"; exit 1; }
	[ -f $BM/qemu-aarch64 ] && echo -1 > $BM/qemu-aarch64
	# the escapes must reach the kernel as text: binfmt_misc decodes \xHH itself
	printf '%s' ':qemu-aarch64:M::\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\xb7\x00:\xff\xff\xff\xff\xff\xff\xff\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff:/usr/bin/qemu-aarch64-static:F' > $BM/register
fi
grep -q '^magic 7f454c460201010000000000000000000200b700' $BM/qemu-aarch64 ||
	{ echo "unexpected qemu-aarch64 binfmt entry"; exit 1; }
