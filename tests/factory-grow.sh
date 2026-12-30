#!/bin/sh
#
# The first starts of a factory card on a loop device, with the real sfdisk,
# partx, e2fsck and resize2fs, and a power cut after each step.
#
# Needs root, loop devices and the tools above.
#
# Run:  sudo sh tests/factory-grow.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/sbin/mount_overlay}
# A sparse file, so a large card costs little. 119G is a 128 GB card.
# A 32 MiB overlay without reserved group descriptors grows on a 2G card
# and fails above about 32 GiB, so the default is the large card.
CARD=${CARD:-119G}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

[ "$(id -u)" = 0 ] || { echo "run this as root" >&2; exit 1; }

work=$(mktemp -d)
DISK=
DECOY=
cleanup() {
	umount "$work/overlay" 2>/dev/null
	[ -z "$DISK" ] || losetup -d "$DISK"
	[ -z "$DECOY" ] || losetup -d "$DECOY"
	rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 1' INT TERM
mkdir -p "$work/bin" "$work/overlay" "$work/content"
echo settings > "$work/content/kept"

# From step CUT on, every command that changes the card fails.
for tool in sfdisk e2fsck resize2fs; do
	cat > "$work/bin/$tool" <<STUB
#!/bin/sh
n=\$((\$(cat "$work/steps") + 1))
echo "\$n" > "$work/steps"
[ "\$n" -lt "\${CUT:-999}" ] || exit 8
exec $(command -v "$tool") "\$@"
STUB
	chmod +x "$work/bin/$tool"
done

{
	sed -e '/^# Detect root device$/,$d' -e '/^say "mounting overlay"$/d' \
		-e 's/^set -euo pipefail$/set -eu/' "$SCRIPT"
	# shellcheck disable=SC2016 # expanded when the copy runs
	printf 'MOUNTPOINT="%s"\nmount_mmc "$1"\n' "$work/overlay"
} > "$work/mount_mmc"

# A start: the kernel reads the partition table of the card again.
start() {
	umount "$work/overlay" 2>/dev/null
	[ -z "$DISK" ] || losetup -d "$DISK"
	DISK=$(losetup -P -f --show "$work/card")
	# The runner's udev can still be creating the partition nodes, and it
	# can take them away again while it probes the disk.
	n=0
	while [ "$n" -lt 50 ]; do
		name=$(blkid -p -o value -s PART_ENTRY_NAME "${DISK}p4" 2>/dev/null || true)
		[ "$name" = overlay ] && break
		n=$((n + 1))
		sleep 0.1
	done
	if command -v udevadm > /dev/null 2>&1; then
		udevadm settle --timeout=5 > /dev/null 2>&1 || true
	fi
	if command -v flock > /dev/null 2>&1; then
		flock -x "$DISK" true || true
	fi
	echo 0 > "$work/steps"
	PATH="$work/bin:$PATH" sh "$work/mount_mmc" "$DISK" > "$work/out" 2>&1 < /dev/null
}

# As genimage leaves it: log 16 MiB, overlay 32 MiB with files in it, and no
# second partition table at the end.
new_card() {
	umount "$work/overlay" 2>/dev/null
	[ -z "$DISK" ] || losetup -d "$DISK"
	DISK=
	rm -f "$work/card"
	truncate -s 80M "$work/card"
	printf 'label: gpt\nsize=1MiB,name=boot\nsize=20MiB,name=rootfs\nsize=16MiB,name=log\nsize=32MiB,name=overlay\n' |
		sfdisk -q "$work/card"
	truncate -s 79M "$work/card"
	truncate -s "$CARD" "$work/card"
	truncate -s 16M "$work/log.ext4"
	truncate -s 32M "$work/overlay.ext4"
	mke2fs -Fq -t ext4 "$work/log.ext4"
	mke2fs -Fq -t ext4 -b 4096 -E resize=536870912 -d "$work/content" "$work/overlay.ext4"
	dd if="$work/log.ext4" of="$work/card" bs=1M seek=22 conv=notrunc 2>/dev/null
	dd if="$work/overlay.ext4" of="$work/card" bs=1M seek=38 conv=notrunc 2>/dev/null
	CUT=999
	export CUT
}

# A runner can hold another disk whose partition is also named overlay.
# blkid without a disk walks every device, so the start has to look here.
make_decoy() {
	truncate -s 64M "$work/decoy"
	printf 'label: gpt\nsize=32MiB,name=overlay\n' | sfdisk -q "$work/decoy"
	DECOY=$(losetup -P -f --show "$work/decoy")
	n=0
	while [ "$n" -lt 50 ]; do
		name=$(blkid -p -o value -s PART_ENTRY_NAME "${DECOY}p1" 2>/dev/null || true)
		[ "$name" = overlay ] && break
		n=$((n + 1))
		sleep 0.1
	done
	mke2fs -Fq -t ext4 "${DECOY}p1"
}

mib() { df -m "$work/overlay" | awk 'NR == 2 { print $2 }'; }
large=$(($(truncate -s "$CARD" "$work/size" && stat -c %s "$work/size") / 1024 / 1024 * 85 / 100))
grown() {
	mountpoint -q "$work/overlay" && [ "$(mib)" -gt "$large" ] && [ -e "$work/overlay/kept" ]
}

make_decoy
new_card
if start && grown; then
	ok "the overlay grows to $(mib) MiB and keeps its files"
else
	bad "the overlay grows and keeps its files: $(mib) MiB; $(cat "$work/out")"
fi
steps=$(cat "$work/steps")
if start && grown && [ "$(cat "$work/steps")" = 0 ]; then
	ok "a second start changes nothing"
else
	bad "a second start changes nothing: $(cat "$work/out")"
fi

cut=1
failed=
: > "$work/fail"
while [ "$cut" -le "$steps" ]; do
	new_card
	CUT=$cut
	start && [ -e "$work/overlay/kept" ] || {
		failed="$failed $cut(start)"
		echo "cut $cut start:" >> "$work/fail"
		cat "$work/out" >> "$work/fail"
	}
	CUT=999
	start && grown || {
		failed="$failed $cut"
		echo "cut $cut recovery:" >> "$work/fail"
		cat "$work/out" >> "$work/fail"
	}
	cut=$((cut + 1))
done
if [ "$steps" -ge 4 ] && [ -z "$failed" ]; then
	ok "a power cut at each of the $steps steps still mounts, and the next start finishes"
else
	bad "a power cut is not repaired at step:$failed (of $steps): $(cat "$work/fail")"
fi

umount "$work/overlay"
if e2fsck -fn "${DISK}p4" > "$work/out" 2>&1; then
	ok "e2fsck finds no fault in the grown filesystem"
else
	bad "e2fsck finds no fault in the grown filesystem: $(cat "$work/out")"
fi

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
