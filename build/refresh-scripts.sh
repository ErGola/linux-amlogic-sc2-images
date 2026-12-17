#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# Install this project's scripts, units and the env tool into the two root
# filesystems (called by build-rootfs.sh, and by build-release.sh when it
# reuses already built root filesystems).
#   refresh-scripts.sh REPO_DIR TOOLS_DIR ROOTFS_DIR
set -euo pipefail
REPO=$1; T=$2; RS=$3/rescue; M=$3/main
U=etc/systemd/system
W=$U/multi-user.target.wants

for D in "$RS" "$M"; do
	mkdir -p "$D/usr/local/sbin" "$D/$W" "$D/var/lib/jmsc200a"
	install -m 755 "$T/jmsc200a-env" "$D/usr/local/sbin/jmsc200a-env"
	for s in rollback kernel boot restore-stock; do
		install -m 755 "$REPO/rootfs/jmsc200a-$s.sh" "$D/usr/local/sbin/jmsc200a-$s"
	done
done

# rescue system
install -m 755 "$REPO/rootfs/jmsc200a-stage2.sh" "$RS/usr/local/sbin/jmsc200a-stage2"
for s in autoinstall trial-repair debug; do
	install -m 755 "$REPO/rootfs/jmsc200a-$s.sh" "$RS/usr/local/sbin/jmsc200a-$s"
	install -m 644 "$REPO/rootfs/jmsc200a-$s.service" "$RS/$U/jmsc200a-$s.service"
	ln -sf "/$U/jmsc200a-$s.service" "$RS/$W/jmsc200a-$s.service"
done

# main system
for s in boot-ok snapshot; do
	install -m 755 "$REPO/rootfs/jmsc200a-$s.sh" "$M/usr/local/sbin/jmsc200a-$s"
done
install -m 644 "$REPO/rootfs/jmsc200a-boot-ok.service" "$M/$U/jmsc200a-boot-ok.service"
ln -sf "/$U/jmsc200a-boot-ok.service" "$M/$W/jmsc200a-boot-ok.service"
mkdir -p "$M/etc/apt/apt.conf.d"
install -m 644 "$REPO/rootfs/95jmsc200a-snapshot.apt.conf" "$M/etc/apt/apt.conf.d/95jmsc200a-snapshot"
echo "scripts installed into $RS and $M"
