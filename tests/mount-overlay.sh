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

if grep -q '/dev/kmsg' "$SCRIPT" &&
	grep -q 'say()' "$SCRIPT"; then
	ok "mount_overlay writes its lines to /dev/kmsg"
else
	bad "mount_overlay writes its lines to /dev/kmsg"
fi

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
