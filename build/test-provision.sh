#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# Run the initramfs's provision_user() (fresh-install account creation) for
# real, under the release's arm64 BusyBox (qemu-user), against a copy of the
# main system's /etc, and check the result.
#   test-provision.sh INIT BUSYBOX MAIN_ROOTFS
set -euo pipefail
INIT=$1; BB=$2; MAIN=$3
bash "$(dirname "$0")/qemu-binfmt.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/mnt/debian/var/lib/jmsc200a" "$T/newroot/@" "$T/newroot/@home" "$T/tmp"
install -m 755 "$BB" "$T/bin/busybox"
mkdir -p "$T/dev"; mknod -m 666 "$T/dev/null" c 1 3
cp -a "$MAIN/etc" "$T/newroot/@/etc"
# the function exactly as in init, plus a k() that prints
sed -n '/^provision_user() {/,/^}/p' "$INIT" > "$T/provision.sh"
grep -q '^provision_user() {' "$T/provision.sh" || { echo "provision_user not found in $INIT"; exit 1; }
HASH=$(printf 'correct horse 42' | openssl passwd -6 -stdin)
printf 'USER=alice\nHASH=%s\n' "$HASH" > "$T/mnt/debian/var/lib/jmsc200a/user.conf"
echo "ssh-ed25519 AAAATESTKEY test@pc" > "$T/mnt/debian/var/lib/jmsc200a/user-authorized_keys"
# qemu-user loses argv[0], so BusyBox applet symlinks don't work here; call
# the applets through functions instead (on the box the symlinks are used)
F='k() { echo "k: $*"; };'
for a in grep sed awk head cp mkdir chmod chown mv cat stat; do F="$F $a() { /bin/busybox $a \"\$@\"; };"; done
chroot "$T" /bin/busybox sh -c "$F . /provision.sh; provision_user"
E=$T/newroot/@/etc
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
chk "passwd entry"      "grep -q '^alice:x:1000:1000:alice:/home/alice:/bin/bash\$' '$E/passwd'"
chk "shadow hash"       "grep -qF 'alice:$HASH:' '$E/shadow'"
chk "own group"         "grep -q '^alice:x:1000:' '$E/group'"
chk "sudo group"        "grep -q '^sudo:.*[:,]alice\\(,\\|\$\\)' '$E/group'"
chk "home owned 1000"   "[ \"\$(stat -c %u:%g '$T/newroot/@home/alice')\" = 1000:1000 ]"
chk "ssh key installed" "grep -q TESTKEY '$T/newroot/@home/alice/.ssh/authorized_keys'"
chk "ssh dir mode 700"  "[ \"\$(stat -c %a '$T/newroot/@home/alice/.ssh')\" = 700 ]"
[ $fail = 0 ] && echo "PROVISION TEST PASS" || { echo "PROVISION TEST FAIL"; exit 1; }
