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

# grow_factory_overlay against stubs. They keep the two sizes, in MiB, in
# files. tests/factory-grow.sh does the same with the real tools.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
bin="$work/bin"
mkdir -p "$bin"
DISK="$work/mmcblk0"
export STUB="$work"

cat > "$bin/blockdev" <<'STUBEOF'
#!/bin/sh
echo $(($(cat "$STUB/part") * 1024 * 1024))
STUBEOF
cat > "$bin/tune2fs" <<'STUBEOF'
#!/bin/sh
[ "$(cat "$STUB/fs")" != unreadable ] || exit 1
echo "Block count:              $(($(cat "$STUB/fs") * 1024))"
echo "Block size:               1024"
STUBEOF
cat > "$bin/sfdisk" <<'STUBEOF'
#!/bin/sh
echo "sfdisk $*" >> "$STUB/trace"
case " $* " in *" -N "*) cat > /dev/null; echo 100000 > "$STUB/part" ;; esac
STUBEOF
printf '#!/bin/sh\n' > "$bin/partx"
cat > "$bin/e2fsck" <<'STUBEOF'
#!/bin/sh
echo e2fsck >> "$STUB/trace"
exit "$(cat "$STUB/fsck")"
STUBEOF
cat > "$bin/resize2fs" <<'STUBEOF'
#!/bin/sh
echo resize2fs >> "$STUB/trace"
[ ! -e "$STUB/resize-fails" ] || exit 1
cat "$STUB/part" > "$STUB/fs"
STUBEOF
chmod +x "$bin"/*

# Functions, because some builds of BusyBox run their own applets first.
{
	echo 'set -eu'
	for tool in blockdev tune2fs sfdisk partx e2fsck resize2fs; do
		printf '%s() { "%s/%s" "$@"; }\n' "$tool" "$bin" "$tool"
	done
	sed -n -e '/^ext4_bytes()/,/^}/p' -e '/^grow_failed()/,/^}/p' \
		-e '/^grow_factory_overlay()/,/^}/p' "$SCRIPT"
	# shellcheck disable=SC2016 # expanded when the copy runs
	printf 'grow_factory_overlay "$1" "$2"\n'
} > "$work/grow"

shell=$(readlink "/proc/$$/exe" 2>/dev/null || echo sh)
case "$shell" in
	*busybox*) run_shell="$shell ash" ;;
	*) run_shell=$shell ;;
esac

# grow PART_MIB FS_MIB [PARTITION]
grow() {
	echo "$1" > "$work/part"
	echo "$2" > "$work/fs"
	: > "$work/trace"
	# shellcheck disable=SC2086 # "busybox ash" is two words
	$run_shell "$work/grow" "$DISK" "${3:-${DISK}p4}" > "$work/out" 2>&1
}
why() { tr '\n' ';' < "$work/trace"; cat "$work/out"; }

echo 0 > "$work/fsck"
if grow 32 32 && [ "$(cat "$work/part")" = 100000 ] && [ "$(cat "$work/fs")" = 100000 ] &&
	[ "$(tail -n 2 "$work/trace" | tr '\n' ' ')" = "e2fsck resize2fs " ]; then
	ok "a 32 MiB overlay grows: the partition, a check, the filesystem"
else
	bad "a 32 MiB overlay grows: the partition, a check, the filesystem: $(why)"
fi
if grow 100000 100000 && [ ! -s "$work/trace" ]; then
	ok "a second start does nothing"
else
	bad "a second start does nothing: $(why)"
fi
if grow 100000 99993 && [ ! -s "$work/trace" ]; then
	ok "a few MiB that mke2fs left unused do not count"
else
	bad "a few MiB that mke2fs left unused do not count: $(why)"
fi
if grow 100000 32 && [ "$(cat "$work/fs")" = 100000 ] && ! grep -q sfdisk "$work/trace"; then
	ok "a grow that stopped after the partition is finished"
else
	bad "a grow that stopped after the partition is finished: $(why)"
fi
if grow 32 32 "$work/mmcblk1p1" && [ ! -s "$work/trace" ]; then
	ok "a partition on another disk is left alone"
else
	bad "a partition on another disk is left alone: $(why)"
fi
if grow 100000 unreadable && [ ! -s "$work/trace" ]; then
	ok "a filesystem that cannot be read is left alone"
else
	bad "a filesystem that cannot be read is left alone: $(why)"
fi
echo 4 > "$work/fsck"
if grow 100000 32 && ! grep -q resize2fs "$work/trace" && grep -q 'e2fsck returned 4' "$work/out"; then
	ok "an error that e2fsck cannot correct stops the grow, not the boot"
else
	bad "an error that e2fsck cannot correct stops the grow, not the boot: $(why)"
fi
echo 1 > "$work/fsck"
: > "$work/resize-fails"
if grow 100000 32 && grep -q 'resize2fs failed' "$work/out"; then
	ok "a failed resize2fs is written to the log, and the boot goes on"
else
	bad "a failed resize2fs is written to the log, and the boot goes on: $(why)"
fi

if [ "$(grep -c '^BR2_PACKAGE_E2FSPROGS=y$' tp2bmc/configs/tp2bmc_defconfig)" = 1 ] &&
	grep -q '^BR2_PACKAGE_E2FSPROGS_RESIZE2FS=y$' tp2bmc/configs/tp2bmc_defconfig; then
	ok "the image has resize2fs"
else
	bad "the image has resize2fs"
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
patched="$work/genimage.cfg"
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

overlay_block=$(awk '/image factory_overlay.ext4/,/^}/' "$patched")
if printf '%s\n' "$overlay_block" | grep -q 'extraargs = "-E resize=536870912"'; then
	ok "the factory overlay reserves room to grow to 2 TiB"
else
	bad "the factory overlay reserves room to grow to 2 TiB"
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

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
