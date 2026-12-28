#!/bin/sh
#
# First-boot card layout: log 16 MiB, overlay the rest.
#
# Run:  sh tests/mount-overlay.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/sbin/mount_overlay}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

if grep -q 'size=16MiB,type=linux,name=log' "$SCRIPT" &&
	grep -q 'type=linux,name=overlay' "$SCRIPT"; then
	ok "a new product card gets a 16 MiB log partition, then overlay"
else
	bad "a new product card gets a 16 MiB log partition, then overlay"
fi

if grep -q "printf '%s\\\\n' 'size=16MiB,type=linux,name=log' 'type=linux,name=overlay'" "$SCRIPT"; then
	ok "both partitions are written in one sfdisk append"
else
	bad "both partitions are written in one sfdisk append"
fi

if grep -q 'part_on_disk' "$SCRIPT" &&
	grep -q 'PARTLABEL="$label"' "$SCRIPT" &&
	! grep -q 'LOG_PARTPATH=${DEVPATH}p${partno}' "$SCRIPT"; then
	ok "log and overlay are resolved by PARTLABEL on this disk"
else
	bad "log and overlay are resolved by PARTLABEL on this disk"
fi

if grep -q 'has_filesystem' "$SCRIPT" &&
	grep -q 'do not append' "$SCRIPT"; then
	ok "a leftover log without a filesystem is formatted, not appended again"
else
	bad "a leftover log without a filesystem is formatted, not appended again"
fi

if grep -q 'NEW_LOG=1' "$SCRIPT" &&
	grep -q 'force" = 1' "$SCRIPT"; then
	ok "a partition this start just added is always formatted"
else
	bad "a partition this start just added is always formatted"
fi

if grep -q 'has_filesystem "$MMC_PARTPATH"' "$SCRIPT"; then
	ok "an overlay partition without a filesystem is formatted"
else
	bad "an overlay partition without a filesystem is formatted"
fi

if grep -q 'add_missing_parts' "$SCRIPT" &&
	! grep -q 'partx --add --nr "${partno}:$((partno+1))"' "$SCRIPT"; then
	ok "new partitions are added by missing node, not by assumed consecutive numbers"
else
	bad "new partitions are added by missing node, not by assumed consecutive numbers"
fi

if grep -q 'could not format log' "$SCRIPT"; then
	ok "a failed log format still lets overlay mount"
else
	bad "a failed log format still lets overlay mount"
fi

if grep -q '/dev/kmsg' "$SCRIPT" &&
	grep -q 'say()' "$SCRIPT"; then
	ok "mount_overlay writes its lines to /dev/kmsg"
else
	bad "mount_overlay writes its lines to /dev/kmsg"
fi

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
