#!/system/bin/sh
# Stage 1 of the installation, from Android as root, in ONE command (so nothing can
# change between the env write and the reboot):
#   1. verify artifact checksums
#   2. boot_a: vendor image @0, mainline kernel @24M, dtb @48M (readback-verified)
#   3. cache: unmount, write the rescue image (readback-verified)
#   4. env: write the boot chain via jmsc200a-env (md5 precheck, CRC, readback,
#      restore on mismatch)
#   5. final check, then reboot into the rescue system (linux_tries=3)
# Nothing outside boot_a, cache and env is ever written.
D=/data/local/tmp/jmsc200a
BN=/dev/block/by-name
E=$D/jmsc200a-env
cd $D || { echo "ABORT: no $D"; exit 1; }

fail() { echo "STAGE1 ABORT: $*"; exit 1; }
step() { echo "== $*"; }

step "artifact checksums"
sha256sum -c STAGE1.SHA256SUMS >/dev/null 2>&1 || { sha256sum -c STAGE1.SHA256SUMS 2>&1 | grep -v ': OK'; fail "artifact checksums"; }
echo "   all artifacts OK"

step "boot_a: vendor image @0"
dd if=$BN/boot_a bs=8 count=1 2>/dev/null | grep -q 'ANDROID!' || fail "boot_a header (before) not ANDROID!"
VSZ=$(stat -c %s boot-vendor.img)
dd if=boot-vendor.img of=$BN/boot_a bs=1M conv=notrunc 2>/dev/null || fail "write vendor image"
sync
echo 3 > /proc/sys/vm/drop_caches
vmd=$(dd if=$BN/boot_a bs=1M count=14 2>/dev/null | head -c $VSZ | md5sum | cut -d' ' -f1)
[ "$vmd" = "$(md5sum < boot-vendor.img | cut -d' ' -f1)" ] || fail "vendor image readback"
echo "   vendor image verified ($(stat -c %s boot-vendor.img) bytes)"

step "boot_a: mainline kernel @24M"
MSZ=$(stat -c %s boot-ml.img)
dd if=boot-ml.img of=$BN/boot_a bs=1M seek=24 conv=notrunc 2>/dev/null || fail "write mainline image"
sync
echo 3 > /proc/sys/vm/drop_caches
mmd=$(dd if=$BN/boot_a bs=1M skip=24 count=25 2>/dev/null | head -c $MSZ | md5sum | cut -d' ' -f1)
[ "$mmd" = "$(md5sum < boot-ml.img | cut -d' ' -f1)" ] || fail "mainline image readback"
echo "   mainline image verified ($MSZ bytes)"

step "boot_a: dtb @48M"
DSZ=$(stat -c %s fire.dtb)
dd if=fire.dtb of=$BN/boot_a bs=1M seek=48 conv=notrunc 2>/dev/null || fail "write dtb"
sync
echo 3 > /proc/sys/vm/drop_caches
dmd=$(dd if=$BN/boot_a bs=1M skip=48 count=1 2>/dev/null | head -c $DSZ | md5sum | cut -d' ' -f1)
[ "$dmd" = "$(md5sum < fire.dtb | cut -d' ' -f1)" ] || fail "dtb readback"
dd if=$BN/boot_a bs=8 count=1 2>/dev/null | grep -q 'ANDROID!' || fail "boot_a header (after)"
echo "   dtb verified ($DSZ bytes); boot_a header intact"

step "cache: unmount and write the rescue system"
grep -q " /cache " /proc/mounts && { umount /cache || fail "cannot unmount /cache"; }
grep -q " /cache " /proc/mounts && fail "/cache still mounted"
RSZ=$(stat -c %s rescue.img)
[ "$RSZ" -lt 1610612736 ] || fail "rescue.img larger than the cache partition"
dd if=rescue.img of=$BN/cache bs=1M conv=notrunc 2>/dev/null || fail "write cache"
sync
echo 3 > /proc/sys/vm/drop_caches
rmd=$(dd if=$BN/cache bs=1M 2>/dev/null | head -c $RSZ | md5sum | cut -d' ' -f1)
[ "$rmd" = "$(md5sum < rescue.img | cut -d' ' -f1)" ] || fail "rescue readback"
echo "   rescue system verified ($RSZ bytes)"

step "env: boot chain"
CUR=$(md5sum $BN/env | cut -d' ' -f1)
$E write $BN/env env-new.img "$CUR" || fail "env write (see messages above; nothing was rebooted)"
$E check $BN/env | grep -q 'verdict: SAFE' || fail "env final check"
echo "   boot chain written and verified"

step "rebooting into the rescue system (linux_tries=3)"
sync
echo "STAGE1 OK at $(date)"
sleep 2
reboot
