#!/bin/sh
# Rescue system: an unconfirmed trial kernel (jmsc200a-kernel install) did not
# finish booting, so restore the good kernel to the inactive boot partition, clear the trial state,
# reset the boot counter and restart. Runs once at every rescue boot; does
# nothing when no kernel update is pending.
D=/var/lib/jmsc200a
GOOD=$D/good-kernel/boot-ml.img
BA=/dev/jmsc200a-boot
ENVTOOL=/usr/local/sbin/jmsc200a-env
LOG=/var/log/jmsc200a-trial.log

log() { echo "jmsc200a-trial-repair: $*"; echo "$(date -u) $*" >> "$LOG" 2>/dev/null; }

[ -f "$D/kernel-trial" ] || exit 0

log "trial kernel $(cat "$D/kernel-trial") was not confirmed; restoring the good kernel"
if [ ! -b "$BA" ]; then log "no $BA; cannot restore"; exit 1; fi
[ "$(readlink "$BA")" = "/dev/$("$ENVTOOL" inactive /dev/env)" ] ||
	{ log "boot slot mismatch"; exit 1; }
if [ ! -f "$GOOD" ]; then log "good kernel missing"; exit 1; fi
if ! head -c 8 "$GOOD" | grep -q 'ANDROID!'; then log "good kernel has a bad header"; exit 1; fi
sz=$(stat -c %s "$GOOD")
if [ "$sz" -le 4096 ] || [ "$sz" -gt $((24 * 1024 * 1024)) ]; then log "good kernel size $sz invalid"; exit 1; fi
if ! dd if="$GOOD" of=$BA bs=1M seek=24 conv=notrunc 2>/dev/null; then log "write failed"; exit 1; fi
sync
md=$(dd if=$BA bs=1M skip=24 count=25 2>/dev/null | head -c "$sz" | md5sum | cut -d' ' -f1)
if [ "$md" != "$(md5sum < "$GOOD" | cut -d' ' -f1)" ]; then log "readback mismatch; not rebooting"; exit 1; fi
rm -f "$D/kernel-trial" "$D/trial.img" "$D/kernel-trial.new"
sync
if [ -x "$ENVTOOL" ]; then
	"$ENVTOOL" set /dev/env linux_tries 0 >> "$LOG" 2>&1 || log "could not reset linux_tries"
fi
log "good kernel restored ($md, $sz bytes); rebooting"
sync
sleep 2
reboot
