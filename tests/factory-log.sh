#!/bin/sh
#
# Factory card layout: log 16 MiB, overlay 32 MiB, overlay grows once.
#
# Run:  sh tests/factory-log.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/sbin/mount_overlay}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

if grep -q 'grow_factory_overlay' "$SCRIPT" &&
	grep -q '33 \* 1024 \* 1024' "$SCRIPT"; then
	ok "a 32 MiB factory overlay is grown once"
else
	bad "a 32 MiB factory overlay is grown once"
fi

if grep -q 'ext4_bytes' "$SCRIPT" &&
	grep -q 'fs_size' "$SCRIPT" &&
	grep -q 'fs_size" -lt "$part_size"' "$SCRIPT"; then
	ok "overlay growth compares the filesystem size with the partition"
else
	bad "overlay growth compares the filesystem size with the partition"
fi

if grep -q '"$DEVPATH"p\*' "$SCRIPT"; then
	ok "overlay growth refuses a partition that is not on the root disk"
else
	bad "overlay growth refuses a partition that is not on the root disk"
fi

if grep -q 'resize2fs failed' "$SCRIPT" &&
	! grep -q 'resize2fs "$PARTPATH" >/dev/null 2>&1 || true' "$SCRIPT"; then
	ok "a failed resize2fs is written to the log"
else
	bad "a failed resize2fs is written to the log"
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
if patch "$patched" < tp2bmc/board/tp2bmc/factory_overlay_conf.diff >/dev/null &&
	grep -q 'image factory_log.ext4' "$patched" &&
	grep -q 'size = 16M' "$patched" &&
	grep -q 'image factory_overlay.ext4' "$patched" &&
	grep -q 'size = 32M' "$patched"; then
	ok "the factory genimage patch keeps both image sizes"
else
	bad "the factory genimage patch keeps both image sizes"
fi

# Product-card mke2fs -t ext4 keeps the default journal. A reduced
# feature list on factory log would drop it.
log_block=$(awk '/image factory_log.ext4/,/^}/' "$patched")
if printf '%s\n' "$log_block" | grep -q 'label = "log"' &&
	! printf '%s\n' "$log_block" | grep -q 'features'; then
	ok "the factory log image keeps the default ext4 journal"
else
	bad "the factory log image keeps the default ext4 journal"
fi
rm -f "$patched"

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
