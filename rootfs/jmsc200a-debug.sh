#!/bin/sh
# Rescue-system diagnostics + last-resort access. Runs after multi-user.target:
#  - collects failed units, the boot journal, network state into a file on the
#    (persistent) rescue filesystem
#  - copies it to boot_a +56 MiB so it can be read from Android after a fallback
#  - if sshd is not running, starts a telnet shell on port 23 (rescue only!)
#  - if networkd did not set the address, sets the direct-cable address by hand
set -u
LOG=/var/log/jmsc200a-boot.log
BA=/dev/boot_a

{
	echo "== jmsc200a rescue diagnostics $(date)"
	echo "== failed units"
	systemctl --failed --no-pager 2>&1 | head -20
	echo "== network"
	ip -4 addr 2>&1 | grep -vE ' lo |NOPREFIXROUTE' | head -10
	ip route 2>&1 | head -5
	echo "== listeners"
	ss -tln 2>&1 | head -10
	echo "== journal (tail)"
	journalctl -b --no-pager 2>&1 | tail -60
} > $LOG 2>&1

# copy to boot_a +56 MiB (readable from Android with dd)
if [ -b $BA ]; then
	dd if=/dev/zero bs=1024 count=1024 2>/dev/null | dd of=$BA bs=1M seek=56 conv=notrunc 2>/dev/null
	head -c 1048000 $LOG | dd of=$BA bs=1M seek=56 conv=notrunc 2>/dev/null
fi

# never lose the network: static address if networkd did not configure one
ip -4 addr show eth0 2>/dev/null | grep -q 'inet ' || ip addr add 192.168.10.2/24 dev eth0 2>/dev/null
ip link set eth0 up 2>/dev/null

# last-resort shell if sshd is dead (telnet, root, rescue only)
if ! systemctl is-active --quiet ssh; then
	echo "sshd not running; starting the fallback telnet shell on :23" >> $LOG
	/usr/local/sbin/jmsc200a-busybox telnetd -l /bin/sh -p 23 >/dev/null 2>&1 &
fi
sync
