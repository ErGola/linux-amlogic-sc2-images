#!/bin/sh
# Choose what the box starts on the next power-on: Linux (default) or Android.
#   jmsc200a-boot android     start stock Android on the next restart
#   jmsc200a-boot linux       back to the Linux boot chain
# The setting lives in the box's own boot settings (linux_off); nothing else
# is changed. Restart with `reboot` afterwards.
set -u
E=/usr/local/sbin/jmsc200a-env
[ -x "$E" ] || { echo "$E missing"; exit 1; }
case "${1:-}" in
android)
	"$E" set /dev/env linux_off 1 || exit 1
	echo "the box will start Android on the next restart: reboot"
	;;
linux)
	"$E" set /dev/env linux_off 0 || exit 1
	echo "the box will start Linux on the next restart: reboot"
	;;
*)
	echo "usage: jmsc200a-boot android | linux"
	exit 2
	;;
esac
