#!/bin/sh
#
# /sbin/close-storage, and where post_build.sh puts it in the inittab.
#
# It makes "/" and then /mnt/overlay read-only before a shutdown's
# `umount -a -r`, so the persistent storage is marked clean. It must never
# fail a shutdown. Stubs stand for mount, mountpoint and sync; the inittab
# edit is the real block of post_build.sh on a sample inittab.
#
# Run:  sh tests/close-storage.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/sbin/close-storage}
POSTBUILD=${POSTBUILD:-tp2bmc/board/tp2bmc/post_build.sh}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
bin="$work/bin"
mkdir -p "$bin"

cat > "$bin/mount" <<'STUB'
#!/bin/sh
echo "mount $*" >> "$STUB_TRACE"
if [ "$3" = "${STUB_RO_FAIL:-}" ]; then
	printf 'mount: %s\nis busy\n' "$3" >&2
	exit 1
fi
STUB
cat > "$bin/mountpoint" <<'STUB'
#!/bin/sh
[ -z "${STUB_NO_STORAGE:-}" ]
STUB
cat > "$bin/sync" <<'STUB'
#!/bin/sh
echo sync >> "$STUB_TRACE"
[ -z "${STUB_SYNC_FAIL:-}" ]
STUB
chmod +x "$bin"/*

# run: close-storage with a fresh trace and kmsg; rc is its exit status
run() {
	: > "$work/trace"
	: > "$work/kmsg"
	STUB_TRACE="$work/trace" \
	SYNC_BIN="$bin/sync" \
	MOUNT_BIN="$bin/mount" \
	MOUNTPOINT_BIN="$bin/mountpoint" \
	CLOSE_STORAGE_MNT=/mnt/overlay \
	CLOSE_STORAGE_KMSG="${KMSG:-$work/kmsg}" \
	sh "$SCRIPT" > "$work/out" 2>&1
	rc=$?
}
trace() { tr '\n' '|' < "$work/trace"; }
all='sync|mount -o remount,ro /|mount -o remount,ro /mnt/overlay|'

echo "1. close-storage"
run
[ "$rc" = 0 ] && [ "$(trace)" = "$all" ] && [ ! -s "$work/kmsg" ] && [ ! -s "$work/out" ] \
	&& ok "sync, / read-only, then the storage; silent" || bad "rc=$rc $(trace) $(cat "$work/kmsg" "$work/out")"

STUB_RO_FAIL=/mnt/overlay run
[ "$rc" = 0 ] \
	&& [ "$(cat "$work/kmsg")" = 'close-storage: cannot remount /mnt/overlay read-only: mount: /mnt/overlay is busy' ] \
	&& ok "a busy storage: one line on kmsg with the error, exit 0" || bad "rc=$rc $(cat "$work/kmsg")"

STUB_RO_FAIL=/ run
[ "$rc" = 0 ] && [ "$(trace)" = "$all" ] && grep -q 'cannot remount / read-only' "$work/kmsg" \
	&& ok "a busy /: reported, the storage is still tried" || bad "rc=$rc $(trace) $(cat "$work/kmsg")"

STUB_SYNC_FAIL=1 run
[ "$rc" = 0 ] && [ "$(trace)" = "$all" ] && grep -q 'sync failed' "$work/kmsg" \
	&& ok "a failed sync: reported, goes on" || bad "rc=$rc $(trace) $(cat "$work/kmsg")"

STUB_NO_STORAGE=1 run
[ "$rc" = 0 ] && [ ! -s "$work/trace" ] && [ ! -s "$work/kmsg" ] && [ ! -s "$work/out" ] \
	&& ok "storage not mounted (safe mode): does and says nothing" || bad "rc=$rc $(trace) $(cat "$work/out")"

STUB_RO_FAIL=/mnt/overlay KMSG="$work/no/kmsg" run
[ "$rc" = 0 ] && grep -q '^close-storage: cannot remount /mnt/overlay' "$work/out" \
	&& ok "no kmsg: the line goes to stderr" || bad "rc=$rc $(cat "$work/out")"

echo "2. the inittab"
# the block of post_build.sh from the inittab's name to its chmod
sed -n '/^inittab="/,/^chmod 755 /{/^chmod 755 /!p;}' "$POSTBUILD" > "$work/edit.sh"
# edit SWAPOFF_LINE: run the block on a sample inittab, twice (a rebuild)
edit() {
	mkdir -p "$work/target/etc"
	printf '%s\n' 'shd0:06:wait:/etc/init.d/rcK' "$1" 'shd2:06:wait:/bin/umount -a -r' \
		'hlt0:0:wait:/sbin/halt -dhp' 'reb0:6:wait:/sbin/reboot' > "$work/target/etc/inittab"
	TARGET_DIR="$work/target" sh -eu "$work/edit.sh" && TARGET_DIR="$work/target" sh -eu "$work/edit.sh"
}
for swapoff in 'shd1:06:wait:/sbin/swapoff -a' '# no swapoff'; do
	if edit "$swapoff" > "$work/out" 2>&1 \
		&& [ "$(grep -c '^shdc:06:wait:/sbin/close-storage$' "$work/target/etc/inittab")" = 1 ] \
		&& [ "$(grep -B1 '^shd2:' "$work/target/etc/inittab" | head -n 1)" = 'shdc:06:wait:/sbin/close-storage' ]; then
		ok "close-storage once, runlevels 0 and 6, right before umount -a -r ($swapoff)"
	else
		bad "inittab ($swapoff): $(cat "$work/out" "$work/target/etc/inittab")"
	fi
done

echo
echo "passed $PASS, failed $FAIL"
[ "$FAIL" -eq 0 ]
