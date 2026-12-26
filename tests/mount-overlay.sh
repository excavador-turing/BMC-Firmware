#!/bin/sh
#
# First-boot card layout: log 16 MiB, overlay the rest; factory overlay grows.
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

if grep -q 'grow_factory_overlay' "$SCRIPT" &&
	grep -q '33 \* 1024 \* 1024' "$SCRIPT"; then
	ok "a 32 MiB factory overlay is grown once"
else
	bad "a 32 MiB factory overlay is grown once"
fi

if grep -q '/dev/kmsg' "$SCRIPT" &&
	grep -q 'say()' "$SCRIPT"; then
	ok "mount_overlay writes its lines to /dev/kmsg"
else
	bad "mount_overlay writes its lines to /dev/kmsg"
fi

if grep -q 'label = "log"' tp2bmc/board/tp2bmc/factory_overlay_conf.diff &&
	grep -q 'size = 16M' tp2bmc/board/tp2bmc/factory_overlay_conf.diff &&
	grep -q 'size = 32M' tp2bmc/board/tp2bmc/factory_overlay_conf.diff; then
	ok "the factory image bakes log 16 MiB and overlay 32 MiB"
else
	bad "the factory image bakes log 16 MiB and overlay 32 MiB"
fi

# The hunk counts have to match the added lines. A short count makes patch
# drop the size lines, and genimage then refuses factory_log.ext4.
patched=$(mktemp)
cp tp2bmc/board/tp2bmc/genimage.cfg "$patched"
if patch -s "$patched" < tp2bmc/board/tp2bmc/factory_overlay_conf.diff &&
	grep -q 'image factory_log.ext4' "$patched" &&
	grep -q 'size = 16M' "$patched" &&
	grep -q 'image factory_overlay.ext4' "$patched" &&
	grep -q 'size = 32M' "$patched"; then
	ok "the factory genimage patch keeps both image sizes"
else
	bad "the factory genimage patch keeps both image sizes"
fi
rm -f "$patched"

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
