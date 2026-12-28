#!/bin/sh
#
# The card layout that mount_overlay makes: log 16 MiB, overlay the rest.
#
# The functions of the script run against stubs that keep a small partition
# table in files. tests/card-layout.sh runs the same cases on a loop device
# with the real tools, and needs root.
#
# Run:  sh tests/mount-overlay.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/sbin/mount_overlay}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
bin="$work/bin"
mkdir -p "$bin"
DISK="$work/dev/mmcblk0"

# A partition is a file mmcblk0pN. Beside it: .name and .fs, where .fs is
# ext4, damaged, or absent when nothing is on the partition.
#
# Every command that changes the card takes a step. From step STUB_CUT on
# they all fail, which leaves the card as a power cut there would.
cat > "$bin/step" <<'STUB'
#!/bin/sh
n=$(($(cat "$STUB_STEPS") + 1))
echo "$n" > "$STUB_STEPS"
echo "$*" >> "$STUB_TRACE"
[ "$n" -lt "${STUB_CUT:-999}" ]
STUB
cat > "$bin/sfdisk" <<'STUB'
#!/bin/sh
mode=
while :; do
	case "$1" in
		--append|--part-label) mode=$1; shift; break ;;
		--relocate) step relocate; exit ;;
		-*) shift ;;
		*) exit 64 ;;
	esac
done
disk=$1
if [ "$mode" = --part-label ]; then
	step "rename p$2 $3" || exit 1
	echo "$3" > "${disk}p$2.name"
	exit 0
fi
step append || { cat > /dev/null; exit 1; }
while IFS= read -r line; do
	n=1
	while [ -e "${disk}p$n.name" ]; do n=$((n + 1)); done
	echo "${line##*name=}" > "${disk}p$n.name"
	echo "$line" >> "$STUB_TRACE"
done
STUB
cat > "$bin/partx" <<'STUB'
#!/bin/sh
n=${3%%:*}
[ -e "${4}p$n.name" ] && : > "${4}p$n"
STUB
cat > "$bin/blkid" <<'STUB'
#!/bin/sh
for part in "$@"; do :; done
[ -e "$part.name" ] || exit 2
case " $* " in
	*" PART_ENTRY_NAME "*) cat "$part.name" ;;
	*) [ "$(cat "$part.fs" 2>/dev/null)" != ext4 ] || echo ext4 ;;
esac
STUB
cat > "$bin/dumpe2fs" <<'STUB'
#!/bin/sh
for part in "$@"; do :; done
[ "$(cat "$part.fs" 2>/dev/null)" != damaged ] || echo "Filesystem volume name:   <none>"
exit 1
STUB
cat > "$bin/dd" <<'STUB'
#!/bin/sh
[ "${STUB_UNREADABLE:-}" != "${1##*p}" ]
STUB
cat > "$bin/mke2fs" <<'STUB'
#!/bin/sh
for part in "$@"; do :; done
[ "${STUB_MKFS_FAIL:-}" != "${part##*p}" ] || exit 1
step "mke2fs p${part##*p}" || exit 1
echo ext4 > "$part.fs"
STUB
cat > "$bin/mount" <<'STUB'
#!/bin/sh
echo "mount p${1##*p}" >> "$STUB_TRACE"
[ "$(cat "$1.fs" 2>/dev/null)" = ext4 ]
STUB
chmod +x "$bin"/*

# The functions only. What follows them finds the root device of the board.
# dash has no pipefail. The stubs become functions, because some builds of
# BusyBox run their own applets before anything in PATH.
export PATH="$bin:$PATH"
{
	for tool in sfdisk partx blkid dumpe2fs dd mke2fs mount; do
		printf '%s() { "%s/%s" "$@"; }\n' "$tool" "$bin" "$tool"
	done
	sed -e '/^say "mounting overlay"$/,$d' -e 's/^set -euo pipefail$/set -eu/' "$SCRIPT"
	# shellcheck disable=SC2016 # expanded when the copy runs
	printf 'mount_mmc "$1"\n'
} > "$work/mount_mmc"
grep -q '^mount_mmc()' "$work/mount_mmc" || { echo "mount_mmc not found" >&2; exit 1; }

export STUB_TRACE="$work/trace" STUB_STEPS="$work/steps"

# The shell that runs this test runs the script too.
shell=$(readlink "/proc/$$/exe" 2>/dev/null || echo sh)
case "$shell" in
	*busybox*) run_shell="$shell ash" ;;
	*) run_shell=$shell ;;
esac

run() {
	: > "$STUB_TRACE"
	echo 0 > "$STUB_STEPS"
	# shellcheck disable=SC2086 # "busybox ash" is two words
	$run_shell "$work/mount_mmc" "$DISK" > "$work/out" 2>&1
}

# part N NAME [FS]
part() {
	: > "${DISK}p$1"
	echo "$2" > "${DISK}p$1.name"
	[ $# -lt 3 ] || echo "$3" > "${DISK}p$1.fs"
}

new_card() {
	rm -rf "${work:?}/dev"
	mkdir -p "$work/dev"
	part 1 boot vfat
	part 2 rootfs erofs
	STUB_CUT=999 STUB_UNREADABLE='' STUB_MKFS_FAIL=''
	export STUB_CUT STUB_UNREADABLE STUB_MKFS_FAIL
}

name() { cat "${DISK}p$1.name" 2>/dev/null; }
laid_out() {
	[ "$(name 3)" = log ] && [ "$(name 4)" = overlay ] && [ ! -e "${DISK}p5.name" ] &&
		grep -q '^mount p4$' "$STUB_TRACE"
}
why() { tr '\n' ';' < "$STUB_TRACE"; cat "$work/out"; }

new_card
if run && laid_out && grep -q '^size=16MiB,type=linux,name=log-new$' "$STUB_TRACE"; then
	ok "a new card gets a 16 MiB log, then overlay"
else
	bad "a new card gets a 16 MiB log, then overlay: $(why)"
fi
steps=$(cat "$STUB_STEPS")
if run && laid_out && [ "$(cat "$STUB_STEPS")" = 0 ]; then
	ok "a second start changes nothing"
else
	bad "a second start changes nothing: $(why)"
fi

# An old filesystem can sit behind the new table; both are formatted anyway.
cut=1
failed=
while [ "$cut" -le "$steps" ]; do
	new_card
	echo ext4 > "${DISK}p3.fs"
	echo ext4 > "${DISK}p4.fs"
	STUB_CUT=$cut
	run
	STUB_CUT=999
	run && laid_out || failed="$failed $cut"
	cut=$((cut + 1))
done
if [ "$steps" -ge 6 ] && [ -z "$failed" ]; then
	ok "a power cut at each of the $steps steps is repaired by the next start"
else
	bad "a power cut is not repaired at step:$failed (of $steps)"
fi

new_card
part 3 log ext4
part 4 overlay-new ext4
if run && laid_out && grep -q '^mke2fs p4$' "$STUB_TRACE" && ! grep -q '^mke2fs p3$' "$STUB_TRACE"; then
	ok "an unfinished overlay is formatted again, even with an old filesystem on it"
else
	bad "an unfinished overlay is formatted again, even with an old filesystem on it: $(why)"
fi

new_card
part 3 log ext4
if run && laid_out && [ "$(grep -c 'name=' "$STUB_TRACE")" = 1 ]; then
	ok "a card that has log gets only overlay"
else
	bad "a card that has log gets only overlay: $(why)"
fi

new_card
part 3 overlay ext4
if run && [ "$(cat "$STUB_STEPS")" = 0 ] && grep -q '^mount p3$' "$STUB_TRACE"; then
	ok "a card from older firmware is left as it is"
else
	bad "a card from older firmware is left as it is: $(why)"
fi

new_card
part 3 log ext4
part 4 overlay
if run && laid_out && grep -q '^mke2fs p4$' "$STUB_TRACE"; then
	ok "an empty overlay is formatted"
else
	bad "an empty overlay is formatted: $(why)"
fi

new_card
part 3 log ext4
part 4 overlay damaged
if ! run && [ "$(cat "$STUB_STEPS")" = 0 ] && grep -q 'is not formatted' "$work/out"; then
	ok "a damaged overlay is not formatted, and the log says so"
else
	bad "a damaged overlay is not formatted, and the log says so: $(why)"
fi

new_card
part 3 log ext4
part 4 overlay
STUB_UNREADABLE=4
run
if [ "$(cat "$STUB_STEPS")" = 0 ]; then
	ok "an overlay that cannot be read is not formatted"
else
	bad "an overlay that cannot be read is not formatted: $(why)"
fi

new_card
STUB_MKFS_FAIL=3
if run && [ "$(name 3)" = log-new ] && grep -q '^mount p4$' "$STUB_TRACE"; then
	ok "a log partition that cannot be formatted does not stop overlay"
else
	bad "a log partition that cannot be formatted does not stop overlay: $(why)"
fi

new_card
part 4 data ext4
if run && [ "$(name 4)" = data ] && ! grep -q 'mke2fs p4' "$STUB_TRACE" &&
	[ "$(name 3)" = log ] && [ "$(name 5)" = overlay ]; then
	ok "a gap in the partition numbers leaves the other partition alone"
else
	bad "a gap in the partition numbers leaves the other partition alone: $(why)"
fi

new_card
: > "$work/dev/mmcblk1p1"
echo overlay > "$work/dev/mmcblk1p1.name"
if run && laid_out && [ ! -e "$work/dev/mmcblk1p1.fs" ]; then
	ok "a partition named overlay on another disk is not touched"
else
	bad "a partition named overlay on another disk is not touched: $(why)"
fi

if grep -q '> /dev/kmsg' "$SCRIPT"; then
	ok "mount_overlay writes its lines to /dev/kmsg"
else
	bad "mount_overlay writes its lines to /dev/kmsg"
fi

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
