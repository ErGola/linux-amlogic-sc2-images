#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Stage 2 of the installation, run automatically from the rescue system on
# first boot after stage 1 (jmsc200a-autoinstall.service; fallback mainline
# kernel, root on cache). DESTRUCTIVE: computes the new user's password hash, updates the
# rescue system's own recovery login, erases Android's user data (userdata)
# and creates the btrfs filesystem for the main system there.
#   jmsc200a-stage2 PAYLOAD_DIR [DRYRUN]
# The mainline initramfs creates the subvolumes and unpacks the main system on
# the next boot (fresh-install mode), reading the payload and the user files
# left here on cache. This script also refreshes the mainline kernel in the inactive boot partition
# from the payload, so the inactive boot partition and the payload never disagree.
set -u
E=/usr/local/sbin/jmsc200a-env
UD=/dev/userdata
BA=/dev/jmsc200a-boot
P=${1:?usage: jmsc200a-stage2 PAYLOAD_DIR [DRYRUN]}
DRY=${2:-}
D=/var/lib/jmsc200a
UF=$D/install-user
PF=$D/install-password
KF=$D/user-authorized_keys
UC=$D/user.conf

fail() { echo "STAGE2 ABORT: $*"; exit 1; }

echo "== stage 2: payload $P"
for f in main-rootfs.tar.gz boot-ml.img fire.dtb; do
	[ -f "$P/$f" ] || fail "missing: $P/$f"
done
ls -l "$P" | sed 's/^/  /'
[ -x "$E" ] || fail "$E missing"
[ -b "$BA" ] && [ "$(readlink "$BA")" = "/dev/$("$E" inactive /dev/env)" ] || fail "boot slot mismatch"
[ -b "$UD" ] || fail "$UD missing"
grep -q " $UD " /proc/mounts && fail "$UD is mounted"

echo "== new user and password"
[ -f "$UF" ] || fail "missing $UF (run install --stage1 first)"
USER=""
while IFS='=' read -r k v; do
	[ "$k" = USER ] && USER=$v
done < "$UF"
case "$USER" in
'' | *[!a-z0-9_-]* | [0-9]* | [-_]*) fail "invalid user name in $UF" ;;
esac
[ ${#USER} -le 32 ] || fail "user name too long"
[ -f "$PF" ] || fail "missing $PF (run install --stage1 first)"
psz=$(stat -c %s "$PF")
[ "$psz" -ge 1 ] && [ "$psz" -le 256 ] || fail "invalid password file size $psz"
HASH=$(openssl passwd -6 -stdin < "$PF" 2>/dev/null | tr -d '\r\n') || HASH=""
case "$HASH" in
'$6$'*) ;;
*) fail "could not compute the password hash (openssl missing?)" ;;
esac
printf 'USER=%s\nHASH=%s\n' "$USER" "$HASH" > "$UC.tmp" && chmod 600 "$UC.tmp" &&
	mv "$UC.tmp" "$UC" || fail "cannot write $UC"
echo "   user: $USER (password hash written to $UC)"

# Recovery access to this rescue system: the user's key and password replace
# the per-install upload; rescue only ever runs on the cache partition.
if [ -s "$KF" ]; then
	mkdir -p /root/.ssh && cp "$KF" /root/.ssh/authorized_keys &&
		chmod 700 /root/.ssh && chmod 600 /root/.ssh/authorized_keys ||
		fail "cannot install the SSH key for rescue"
fi
awk -F: -v OFS=: -v h="$HASH" '$1 == "root" { $2 = h } { print }' /etc/shadow > /etc/shadow.new &&
	chmod 640 /etc/shadow.new && mv /etc/shadow.new /etc/shadow || fail "cannot set the rescue password"
mkdir -p /etc/ssh/sshd_config.d
printf 'PermitRootLogin yes\nPasswordAuthentication yes\n' > /etc/ssh/sshd_config.d/50-jmsc200a.conf ||
	fail "cannot update the rescue sshd config"
# plaintext password is no longer needed
rm -f "$PF" "$UF"
sync

[ -n "$DRY" ] && { echo "dry run: all checks passed"; exit 0; }

echo "== the inactive boot partition: refresh the mainline kernel from the payload"
MSZ=$(stat -c %s "$P/boot-ml.img")
[ "$MSZ" -gt 4096 ] && [ "$MSZ" -le $((24 * 1024 * 1024)) ] || fail "bad boot-ml.img size"
head -c 8 "$P/boot-ml.img" | grep -q 'ANDROID!' || fail "boot-ml.img is not an Android boot image"
dd if="$P/boot-ml.img" of=$BA bs=1M seek=24 conv=notrunc 2>/dev/null || fail "write failed"
sync
md=$(dd if=$BA bs=1M skip=24 count=25 2>/dev/null | head -c "$MSZ" | md5sum | cut -d' ' -f1)
[ "$md" = "$(md5sum < "$P/boot-ml.img" | cut -d' ' -f1)" ] || fail "boot-ml readback mismatch"
echo "   mainline kernel verified ($MSZ bytes)"

echo "== good-kernel copy on cache (for repairs)"
KG=$D/good-kernel
rm -f "$D/kernel-trial" "$D/trial.img" "$D/kernel-trial.new"
mkdir -p "$KG"
for f in boot-ml.img fire.dtb; do cp "$P/$f" "$KG/" || fail "cannot save $f"; done
for f in "$P"/modules-*.tar.gz; do [ -f "$f" ] && cp "$f" "$KG/"; done

echo "== mkfs.btrfs $UD (erases Android's user data)"
mkfs.btrfs -f -L jmsc200a "$UD" || fail "mkfs.btrfs failed"

echo "== resetting the boot counter"
"$E" set /dev/env linux_tries 0 || fail "cannot reset linux_tries"
echo "== stage 2 complete; rebooting into the fresh-install boot"
sync
sleep 2
reboot
