#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Choose what the box starts on the next power-on.
#   jmsc200a-boot rescue      start the rescue system once (then Linux again)
#   jmsc200a-boot linux       the Linux boot chain (default)
#   jmsc200a-boot android     start stock Android - this ERASES Linux, see below
# The setting lives in the box's own boot settings (linux_*); nothing else is
# changed. Restart with `reboot` afterwards.
set -u
E=/usr/local/sbin/jmsc200a-env
[ -x "$E" ] || { echo "$E missing"; exit 1; }
case "${1:-}" in
rescue)
	"$E" set /dev/env linux_next rescue || exit 1
	echo "the box will start the rescue system on the next restart (once): reboot"
	;;
linux)
	"$E" set /dev/env linux_off 0 || exit 1
	"$E" set /dev/env linux_tries 0 || exit 1
	echo "the box will start Linux on the next restart: reboot"
	;;
android)
	cat <<'EOF'
WARNING: when Android starts, it finds Linux's btrfs file system in its user
data partition and formats it (like a factory reset). Linux and ALL files in
/home are erased. Copy your files off the box first.
To return to stock Android properly, use the installer's "restore" option
(docs/RECOVERY.md, "Returning to stock Android").
EOF
	if [ "${2:-}" != "--yes" ]; then
		printf 'Type ERASE LINUX to continue: '
		read -r ans
		[ "$ans" = "ERASE LINUX" ] || { echo "cancelled"; exit 1; }
	fi
	"$E" set /dev/env linux_off 1 || exit 1
	echo "the box will start Android on the next restart: reboot"
	;;
*)
	echo "usage: jmsc200a-boot rescue | linux | android"
	exit 2
	;;
esac
