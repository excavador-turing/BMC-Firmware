#!/bin/sh
#
# The card layout of mount_overlay on a loop device, with the real sfdisk,
# partx, blkid, mke2fs and dumpe2fs.
#
# tests/mount-overlay.sh checks the decisions with stubs. This one checks that
# the tools do what the script expects of them, and cuts the power after each
# command that changes the card.
#
# Needs root, loop devices and the tools above.
#
# Run:  sudo sh tests/card-layout.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/sbin/mount_overlay}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

[ "$(id -u)" = 0 ] || { echo "run this as root" >&2; exit 1; }

work=$(mktemp -d)
DISK=
cleanup() {
	umount "$work/overlay" 2>/dev/null
	[ -z "$DISK" ] || losetup -d "$DISK"
	rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 1' INT TERM
mkdir -p "$work/bin" "$work/overlay"

# From step CUT on, every command that changes the card fails.
for tool in sfdisk mke2fs; do
	cat > "$work/bin/$tool" <<STUB
#!/bin/sh
n=\$((\$(cat "$work/steps") + 1))
echo "\$n" > "$work/steps"
[ "\$n" -lt "\${CUT:-999}" ] || { [ -t 0 ] || cat > /dev/null; exit 1; }
exec $(command -v "$tool") "\$@"
STUB
	chmod +x "$work/bin/$tool"
done

{
	sed -e '/^say "mounting overlay"$/,$d' -e 's/^set -euo pipefail$/set -eu/' "$SCRIPT"
	# shellcheck disable=SC2016 # expanded when the copy runs
	printf 'MOUNTPOINT="%s"\nmount_mmc "$1"\n' "$work/overlay"
} > "$work/mount_mmc"

# The runner's udev can still be creating the partition nodes, and it
# can take them away again while it probes the disk.
wait_disk() {
	n=0
	while [ "$n" -lt 50 ]; do
		if [ -b "${DISK}p4" ]; then
			p4=$(blkid -p -o value -s PART_ENTRY_NAME "${DISK}p4" 2>/dev/null || true)
			case "$p4" in
				overlay|overlay-new) break ;;
			esac
		elif [ -b "${DISK}p2" ]; then
			p2=$(blkid -p -o value -s PART_ENTRY_NAME "${DISK}p2" 2>/dev/null || true)
			[ "$p2" = rootfs ] && break
		fi
		n=$((n + 1))
		sleep 0.1
	done
	if command -v udevadm > /dev/null 2>&1; then
		udevadm settle --timeout=5 > /dev/null 2>&1 || true
	fi
	if command -v flock > /dev/null 2>&1; then
		flock -x "$DISK" true || true
	fi
}

run() {
	wait_disk
	echo 0 > "$work/steps"
	PATH="$work/bin:$PATH" sh "$work/mount_mmc" "$DISK" > "$work/out" 2>&1 < /dev/null
}

# A 400 MiB card as genimage leaves it: no second partition table at the end.
new_card() {
	umount "$work/overlay" 2>/dev/null
	[ -z "$DISK" ] || losetup -d "$DISK"
	rm -f "$work/card"
	truncate -s 48M "$work/card"
	printf 'label: gpt\nsize=1MiB,name=boot\nsize=20MiB,name=rootfs\n' |
		sfdisk -q "$work/card"
	truncate -s 47M "$work/card"
	truncate -s 400M "$work/card"
	DISK=$(losetup -P -f --show "$work/card")
	wait_disk
	CUT=999
	export CUT
}
name() { blkid -p -o value -s PART_ENTRY_NAME "${DISK}p$1" 2>/dev/null; }
laid_out() {
	wait_disk
	[ "$(name 3)" = log ] && [ "$(name 4)" = overlay ] && [ ! -e "${DISK}p5" ] &&
		mountpoint -q "$work/overlay" &&
		[ "$(blkid -p -o value -s TYPE "${DISK}p3")" = ext4 ]
}
restart() { umount "$work/overlay" 2>/dev/null; run; }

new_card
if run && laid_out && [ "$(blockdev --getsize64 "${DISK}p3")" = $((16 * 1024 * 1024)) ] &&
	[ "$(blockdev --getsize64 "${DISK}p4")" -gt $((350 * 1024 * 1024)) ]; then
	ok "a new card gets a 16 MiB log, and overlay to the end"
else
	bad "a new card gets a 16 MiB log, and overlay to the end: $(cat "$work/out")"
fi
steps=$(cat "$work/steps")
echo settings > "$work/overlay/kept"
if restart && laid_out && [ -e "$work/overlay/kept" ] && [ "$(cat "$work/steps")" = 0 ]; then
	ok "a second start changes nothing"
else
	bad "a second start changes nothing: $(cat "$work/out")"
fi
if sfdisk --verify "$DISK" > "$work/out" 2>&1; then
	ok "sfdisk finds no fault in the partition table"
else
	bad "sfdisk finds no fault in the partition table: $(cat "$work/out")"
fi

cut=1
failed=
while [ "$cut" -le "$steps" ]; do
	new_card
	CUT=$cut
	run
	CUT=999
	restart && laid_out || failed="$failed $cut"
	cut=$((cut + 1))
done
if [ "$steps" -ge 6 ] && [ -z "$failed" ]; then
	ok "a power cut at each of the $steps steps is repaired by the next start"
else
	bad "a power cut is not repaired at step:$failed (of $steps)"
fi

# What older firmware could leave: the name, and nothing on it.
new_card
printf '%s\n' 'size=16MiB,name=log' 'name=overlay' |
	sfdisk -q --no-reread --no-tell-kernel --append "$DISK"
partx --add --nr 3:4 "$DISK"
wait_disk
if run && laid_out; then
	ok "an empty log and an empty overlay are formatted"
else
	bad "an empty log and an empty overlay are formatted: $(cat "$work/out")"
fi

echo settings > "$work/overlay/kept"
umount "$work/overlay"
dd if=/dev/zero of="${DISK}p4" bs=1k count=8 conv=notrunc 2>/dev/null
if ! run && [ "$(cat "$work/steps")" = 0 ] && grep -q 'is not formatted' "$work/out"; then
	ok "an overlay with a damaged superblock is not formatted"
else
	bad "an overlay with a damaged superblock is not formatted: $(cat "$work/out")"
fi
# mke2fs picks the block size, so the backup is not always the 1 KiB copy
# at 8193. is_empty looks for the same three copies.
repaired=0
for copy in "8193 1024" "16384 2048" "32768 4096"; do
	status=0
	e2fsck -fy -b "${copy% *}" -B "${copy#* }" "${DISK}p4" > "$work/out" 2>&1 ||
		status=$?
	if [ "$status" -le 1 ]; then
		repaired=1
		break
	fi
done
if [ "$repaired" = 1 ] && restart && [ -e "$work/overlay/kept" ]; then
	ok "and e2fsck brings its settings back"
else
	bad "and e2fsck brings its settings back: $(cat "$work/out")"
fi

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
