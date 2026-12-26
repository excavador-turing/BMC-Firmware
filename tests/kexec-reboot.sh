#!/bin/sh
#
# The kexec reboot: /sbin/kexec-reboot.
#
# A kexec skips U-Boot, so it may only boot what U-Boot would boot next: the
# running image after a normal boot, the staged update (rootfs_new,
# postupdate) when nextboot is armed, and rootfs normally after a tentative
# boot (BMC-Firmware#199). The staged update must consume nextboot exactly
# when U-Boot would, right before the boot, and every refusal or failure must
# end in a normal reboot through U-Boot, never in a stuck one or a half-done
# update. This checks the decisions, with stubs for kexec, fw_printenv,
# fw_setenv, ubiblock, mount and the device tree tools; what the kexec and
# the device tree edits do on a board is not tested here.
#
# Run:  sh tests/kexec-reboot.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/sbin/kexec-reboot}
BOOTSCR=${BOOTSCR:-tp2bmc/board/tp2bmc/boot.scr}
OSUPDATE=${OSUPDATE:-tp2bmc/board/tp2bmc/overlay/sbin/osupdate}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
bin="$work/bin"
mkdir -p "$bin" "$work/regulators" "$work/overlay" "$work/chosen" "$work/proc" "$work/sys/kernel" \
	"$work/dev" "$work/block" "$work/rom" "$work/vols"
: > "$work/proc/mounts"
log="$work/overlay/kexec-reboot.log"
echo '123.45 200.00' > "$work/uptime"

# what osupdate arms
STAGED='bootmode=postupdate; distro_bootpart=rootfs_new; run boot_do_scan'
# the first bootargs of the repository's boot script
BASE=$(sed -n 's/^setenv bootargs \([^$]*\)$/\1/p' "$BOOTSCR")

# kexec: records its arguments; -l fails when STUB_KEXEC_FAIL is set, -e
# returns 3 (a kexec that did not happen)
cat > "$bin/kexec" <<'STUB'
#!/bin/sh
echo "kexec $*" >> "$STUB_TRACE"
case "$1" in
-l) [ -z "${STUB_KEXEC_FAIL:-}" ] || { echo 'kexec_load failed: Invalid argument' >&2; exit 1; } ;;
-e) exit 3 ;;
esac
exit 0
STUB
# mount, sync: record; mount fails when STUB_MOUNT_FAIL is set; -t proc and
# -t sysfs make the directory look mounted; -t erofs copies the files of the
# volume (STUB_VOLS/<block device name>) to the mount point, and fails when
# STUB_EROFS_FAIL is set. With STUB_STORAGE set, a remount of the storage
# (STUB_OVERLAY) fails when it is not in the mount table, as BusyBox does;
# -t ubifs adds it again and fails when STUB_UBIFS_FAIL is set
cat > "$bin/mount" <<'STUB'
#!/bin/sh
echo "mount $*" >> "$STUB_TRACE"
[ -z "${STUB_MOUNT_FAIL:-}" ] || exit 1
if [ "$2" = remount,ro ] && [ "$3" = "${STUB_RO_FAIL:-}" ]; then
	echo "mount: $3 is busy" >&2
	exit 1
fi
if [ -n "${STUB_STORAGE:-}" ] && [ "$1" = -o ] && [ "$3" = "$STUB_OVERLAY" ] \
	&& ! grep -q " $3 " "$STUB_PROC/mounts"; then
	echo "mount: can't find $3 in /proc/mounts" >&2
	exit 1
fi
case "$1 $2" in
"-t proc")
	: > "$4/mounts"
	[ ! -f "$4.table" ] || cp "$4.table" "$4/mounts" ;;
"-t ubifs")
	[ -z "${STUB_UBIFS_FAIL:-}" ] || { echo 'mount: Device or resource busy' >&2; exit 1; }
	echo "$5 $6 ubifs ro 0 0" >> "$STUB_PROC/mounts" ;;
"-t sysfs") mkdir -p "$4/kernel" ;;
"-t erofs")
	[ -z "${STUB_EROFS_FAIL:-}" ] || { echo 'mount: wrong fs type' >&2; exit 1; }
	[ -d "$STUB_VOLS/${5##*/}" ] || exit 1
	cp -R "$STUB_VOLS/${5##*/}/." "$6/" ;;
esac
STUB
# umount -a -r: records; like BusyBox on the board it takes /proc and /sys
# away (STUB_UMOUNT_KEEP=sys keeps /sys, =all keeps both); umount DIR only
# records. With STUB_STORAGE=gone it takes the storage out of the mount table
# (the root overlay does not keep its mount busy), with =busy it stays
cat > "$bin/umount" <<'STUB'
#!/bin/sh
echo "umount $*" >> "$STUB_TRACE"
[ "$1" = -a ] || exit 0
case "${STUB_STORAGE:-}" in
gone) grep -v " $STUB_OVERLAY " "$STUB_PROC/mounts" > "$STUB_PROC.table" ;;
busy) cp "$STUB_PROC/mounts" "$STUB_PROC.table" ;;
esac
case "${STUB_UMOUNT_KEEP:-}" in
all) ;;
sys) rm -f "$STUB_PROC/mounts" ;;
*) rm -f "$STUB_PROC/mounts"; rm -rf "$STUB_SYS/kernel" ;;
esac
STUB
cat > "$bin/sync" <<'STUB'
#!/bin/sh
echo "sync" >> "$STUB_TRACE"
STUB
# ubiblock --create|--remove DEV/ubi0_N: records; makes (with a dev file,
# 254:9) or removes ubiblock0_N in the block class and in /dev; --create
# fails when STUB_UBIBLOCK_FAIL is set, --remove when
# STUB_UBIBLOCK_REMOVE_FAIL is
cat > "$bin/ubiblock" <<'STUB'
#!/bin/sh
echo "ubiblock $*" >> "$STUB_TRACE"
n=${2##*_}
case "$1" in
--create)
	[ -z "${STUB_UBIBLOCK_FAIL:-}" ] || { echo 'ubiblock: error!: cannot create block device' >&2; exit 1; }
	mkdir -p "$STUB_BLOCK/ubiblock0_$n"; echo 254:9 > "$STUB_BLOCK/ubiblock0_$n/dev"
	: > "$STUB_DEV/ubiblock0_$n" ;;
--remove)
	[ -z "${STUB_UBIBLOCK_REMOVE_FAIL:-}" ] || { echo 'ubiblock: error!: Device or resource busy' >&2; exit 1; }
	rm -rf "$STUB_BLOCK/ubiblock0_$n" "$STUB_DEV/ubiblock0_$n" ;;
esac
STUB
# mountpoint -d DIR: the device of the running root, STUB_ROOTDEV (254:0 by
# default; "none": not a mount point). -q DIR (close-storage): the storage is
# mounted unless STUB_NO_STORAGE is set
cat > "$bin/mountpoint" <<'STUB'
#!/bin/sh
if [ "$1" = -q ]; then [ -z "${STUB_NO_STORAGE:-}" ]; exit; fi
d=${STUB_ROOTDEV:-254:0}
[ "$d" != none ] || exit 1
echo "$d"
STUB
# The U-Boot environment's nextboot: the file STUB_NB if it exists ("unset",
# "unreadable", "empty" or "=VALUE"), else STUB_NEXTBOOT (the same words).
cat > "$bin/fw_printenv" <<'STUB'
#!/bin/sh
if [ -f "$STUB_NB" ]; then s=$(cat "$STUB_NB"); else s=${STUB_NEXTBOOT:-unset}; fi
case "$s" in
unset) echo '## Error: "nextboot" not defined' >&2; exit 1 ;;
unreadable) echo 'Cannot read environment, using default' >&2; exit 1 ;;
empty) exit 0 ;;
=*) echo "${s#=}" ;;
*) echo "$s" ;;
esac
STUB
# fw_setenv nextboot [VALUE]: records; deletes or sets STUB_NB. A delete fails
# and changes nothing with STUB_SETENV=fail, leaves an unreadable environment
# with =break, exits 0 and changes nothing with =ignore; a set fails with
# STUB_PUTBACK_FAIL.
cat > "$bin/fw_setenv" <<'STUB'
#!/bin/sh
echo "fw_setenv $*" >> "$STUB_TRACE"
if [ $# -ge 2 ]; then
	[ -z "${STUB_PUTBACK_FAIL:-}" ] || { echo 'Cannot write environment' >&2; exit 1; }
	echo "=$2" > "$STUB_NB"
	exit 0
fi
case "${STUB_SETENV:-}" in
fail) echo 'Cannot write environment' >&2; exit 1 ;;
break) echo unreadable > "$STUB_NB" ;;
ignore) ;;
*) echo unset > "$STUB_NB" ;;
esac
STUB
# fdtget: a FIT with one kernel and one fdt, each with a sha1 hash-1 of "x"
# (what the dumpimage stub writes; STUB_BAD_HASH another, STUB_NO_HASH none),
# and a running DT that names its configuration (unless STUB_NO_BOOTCONF);
# every other property is absent
cat > "$bin/fdtget" <<'STUB'
#!/bin/sh
case "$*" in
*"/chosen u-boot,bootconf")
	[ -z "${STUB_NO_BOOTCONF:-}" ] || exit 1
	echo 'config-v2.5.1#locked' ;;
*"/configurations/config-v2.5.1 kernel") echo kernel6_8 ;;
*"/configurations/config-v2.5.1 fdt") echo fdt-v2.5.1 ;;
"-l "*" /images") printf 'kernel6_8\nfdt-v2.5.1\n' ;;
"-l "*" /images/"*) [ -n "${STUB_NO_HASH:-}" ] || echo hash-1 ;;
"-t s "*"/hash-1 algo") echo sha1 ;;
"-t bx "*"/hash-1 value")
	if [ -n "${STUB_BAD_HASH:-}" ]; then
		echo '0 1 2 3 4 5 6 7 8 9 a b c d e f 10 11 12 13'
	else
		echo '11 f6 ad 8e c5 2a 29 84 ab aa fd 7c 3b 51 65 3 78 5c 20 72'
	fi ;;
*) exit 1 ;;
esac
STUB
cat > "$bin/fdtput" <<'STUB'
#!/bin/sh
echo "fdtput $*" >> "$STUB_TRACE"
STUB
cat > "$bin/dtc" <<'STUB'
#!/bin/sh
exit 0
STUB
# dumpimage: writes "x" to -o and records which FIT it read
cat > "$bin/dumpimage" <<'STUB'
#!/bin/sh
while [ $# -gt 0 ]; do
	case "$1" in -o) printf 'x' > "$2"; shift ;; esac
	[ $# -gt 1 ] || echo "dumpimage $1" >> "$STUB_TRACE"
	shift
done
STUB
# the real close-storage, with the stubs above
cat > "$bin/close-storage" <<STUB
#!/bin/sh
exec sh "$PWD/${CLOSE_STORAGE:-tp2bmc/board/tp2bmc/overlay/sbin/close-storage}"
STUB
chmod +x "$bin"/*
: > "$work/fdt"
: > "$work/itb"

# mkscr TEXT OUT: TEXT as `mkimage -T script` writes it: the 64-byte legacy
# header (magic, type 6 at byte 30), the length, a zero word, the text
mkscr() {
	n=$(wc -c < "$1" | tr -d ' ')
	{
		printf '\047\005\031\126'
		head -c 26 /dev/zero
		printf '\006'
		head -c 33 /dev/zero
		for s in 24 16 8 0; do
			# shellcheck disable=SC2059
			printf "$(printf '\\%03o' $(((n >> s) & 255)))"
		done
		head -c 4 /dev/zero
		cat "$1"
	} > "$2"
}

# vol NAME SCRTEXT: the files of a volume at STUB_VOLS/NAME (a FIT and the
# boot script made from SCRTEXT)
vol() {
	mkdir -p "$work/vols/$1/boot"
	: > "$work/vols/$1/boot/turing-pi2.itb"
	mkscr "$2" "$work/vols/$1/boot/boot.scr.uimg"
}

mkscr "$BOOTSCR" "$work/rom/boot.scr.uimg"
vol ubiblock0_1 "$BOOTSCR"
vol ubiblock0_2 "$BOOTSCR"
vol ubiblock0_3 "$BOOTSCR"

# ubivols NAME...: UBI volumes ubi0_0, ubi0_1, ... with these names;
# rootblock ID...: the UBI volumes attached as block devices, the first as
# 254:0 (the running root), the next as 254:1, and so on
ubivols() {
	rm -rf "$work/ubi"
	i=0
	for n in "$@"; do
		mkdir -p "$work/ubi/ubi0/ubi0_$i"
		echo "$n" > "$work/ubi/ubi0/ubi0_$i/name"
		i=$((i + 1))
	done
}
rootblock() {
	rm -rf "$work/block"/ubiblock* "$work/dev"/ubiblock*
	j=0
	for i in "$@"; do
		mkdir -p "$work/block/ubiblock0_$i"
		echo "254:$j" > "$work/block/ubiblock0_$i/dev"
		: > "$work/dev/ubiblock0_$i"
		j=$((j + 1))
	done
}

# nb STATE: nextboot from now on (unset, unreadable, empty, =VALUE)
nb() { echo "$1" > "$work/nb"; }

# run CMD with a fresh trace; the environment is a normal boot of rootfs
run() {
	: > "$work/trace"
	printf '%s' "${MOUNTS:-}" > "$work/proc/mounts"; mkdir -p "$work/sys/kernel"
	rm -f "$work/proc.table"
	STUB_OVERLAY="$work/overlay" \
	PATH="$bin:$PATH" \
	BMC_KEXEC_ROM="$work/rom" \
	STUB_TRACE="$work/trace" \
	STUB_NB="$work/nb" \
	STUB_VOLS="$work/vols" \
	STUB_BLOCK="$work/block" \
	STUB_DEV="$work/dev" \
	BMC_KEXEC_FDT="$work/fdt" \
	BMC_KEXEC_ITB="$work/itb" \
	BMC_KEXEC_SCR="$work/rom/boot.scr.uimg" \
	BMC_KEXEC_UBI_SYS="$work/ubi" \
	BMC_KEXEC_BLOCK_SYS="$work/block" \
	BMC_KEXEC_DEV="$work/dev" \
	BMC_KEXEC_REGULATORS="$work/regulators" \
	BMC_KEXEC_DIR="$work/load" \
	BMC_KEXEC_NOKEXEC="$work/nokexec" \
	BMC_KEXEC_CMDLINE="$work/cmdline" \
	BMC_KEXEC_LOADED="$work/loaded" \
	BMC_KEXEC_LOG="$log" \
	BMC_KEXEC_LOG_KEEP="${KEEP:-300}" \
	BMC_KEXEC_LOG_MNT="$work/overlay" \
	BMC_KEXEC_KMSG="$work/kmsg" \
	BMC_KEXEC_UPTIME="$work/uptime" \
	BMC_KEXEC_CHOSEN="$work/chosen" \
	BMC_KEXEC_BOOT_ID="$work/boot_id" \
	MOUNT_BIN="$bin/mount" \
	BMC_KEXEC_PROC="$work/proc" \
	BMC_KEXEC_SYS="$work/sys" \
	SYNC_BIN="$bin/sync" \
	UMOUNT_BIN="$bin/umount" \
	MOUNTPOINT_BIN="$bin/mountpoint" \
	CLOSE_STORAGE_BIN="$bin/close-storage" \
	CLOSE_STORAGE_MNT="$work/overlay" \
	CLOSE_STORAGE_KMSG="$work/kmsg" \
	STUB_PROC="$work/proc" \
	STUB_SYS="$work/sys" \
	RUNLEVEL="${RUNLEVEL:-6}" \
	sh "$SCRIPT" "$@" > "$work/out" 2>&1
}

normal_boot() {
	rm -f "$work/nokexec" "$work/nb"
	echo "$BASE ubi.mtd=ubi ubi.block=0,rootfs root=254:0 normalboot" > "$work/cmdline"
	ubivols uboot-env overlay rootfs rootfs_new
	rootblock 2
	unset STUB_NEXTBOOT STUB_NO_BOOTCONF STUB_KEXEC_FAIL STUB_SETENV STUB_PUTBACK_FAIL \
		STUB_BAD_HASH STUB_NO_HASH STUB_UBIBLOCK_FAIL STUB_EROFS_FAIL \
		STUB_ROOTDEV STUB_UBIBLOCK_REMOVE_FAIL MOUNTS
}

# staged: a normal boot of rootfs with an update staged by osupdate
staged() { normal_boot; nb "=$STAGED"; }

# tentative: the first boot of a staged update, by U-Boot or by kexec, before
# S99postupdate renamed anything
tentative() {
	normal_boot
	echo "$BASE ubi.mtd=ubi ubi.block=0,rootfs_new root=254:0 postupdate" > "$work/cmdline"
	rootblock 3
}

loaded()     { grep -q '^kexec -l ' "$work/trace"; }
not_loaded() { ! loaded; }
# cl: the --command-line of the kexec -l in the trace
cl() { sed -n 's/^kexec -l .* --command-line=//p' "$work/trace"; }
# attached: a ubiblock other than the root's is left behind
attached() { [ -n "$(find "$work/block" -name 'ubiblock0_*' ! -name "ubiblock0_$1")" ]; }

echo "1. a normal boot of rootfs loads the next kernel"
normal_boot
run load
if loaded && grep -q -- "--dtb=$work/load/dtb" "$work/trace" \
	&& [ "$(cl)" = "$(cat "$work/cmdline")" ]; then
	ok "kexec -l with the built DTB and the running command line"
else
	bad "no kexec -l as expected: $(cat "$work/trace" "$work/out")"
fi
grep -q 'fdtput -t s .* /chosen bmc-kexec' "$work/trace" && ok "the DTB is marked /chosen/bmc-kexec" \
	|| bad "no /chosen/bmc-kexec marker"
if ! grep -q '^ubiblock\|^fw_setenv' "$work/trace" && grep -q "^dumpimage $work/itb$" "$work/trace" \
	&& [ ! -e "$work/load/nextboot" ]; then
	ok "the running FIT, nothing attached, nothing for exec to consume"
else
	bad "normal boot touched more than before: $(cat "$work/trace")"
fi
STUB_NEXTBOOT=empty run load
loaded && ok "an empty nextboot is not armed" || bad "an empty nextboot refused the kexec"

echo "2. whenever U-Boot has to choose the next boot, nothing is loaded"
refuses() {
	run load
	if not_loaded && grep -q 'normal reboot' "$work/out" && ! attached 2 && [ ! -e "$work/load/nextboot" ]; then
		ok "$1"
	else
		bad "$1: $(cat "$work/trace" "$work/out")"
	fi
	normal_boot
}
normal_boot; touch "$work/nokexec";                       refuses "/run/nokexec"
normal_boot; nb '=run bootcmd_dhcp';                      refuses "nextboot armed with something osupdate does not arm"
normal_boot; nb unreadable;                               refuses "U-Boot environment unreadable"
normal_boot; sed -i 's/normalboot/safemode/' "$work/cmdline"; refuses "a safe-mode boot"
normal_boot; sed -i 's/normalboot/recovery/' "$work/cmdline"; refuses "a recovery boot"
normal_boot; sed -i 's/normalboot/normalboot postupdate/' "$work/cmdline"; refuses "both normalboot and postupdate"
normal_boot; sed -i 's/rootfs /rootfs_prev /' "$work/cmdline"; refuses "running from rootfs_prev, nothing staged"
normal_boot; export STUB_NO_BOOTCONF=1;                   refuses "no /chosen/u-boot,bootconf"
normal_boot; export STUB_KEXEC_FAIL=1
run load
if grep -q '^kexec -u' "$work/trace" && grep -q 'normal reboot' "$work/out"; then
	ok "a failed kexec -l unloads and goes on as a normal reboot"
else
	bad "failed kexec -l: $(cat "$work/trace" "$work/out")"
fi
normal_boot
RUNLEVEL=0 run load
not_loaded && ok "runlevel 0 (poweroff, halt) never loads" || bad "runlevel 0 loaded a kernel"

echo "3. exec starts only what was loaded, only on a reboot"
normal_boot
echo 1 > "$work/loaded"
run exec
grep -q '^kexec -e' "$work/trace" && ok "loaded: kexec -e" || bad "loaded, but no kexec -e"
echo 0 > "$work/loaded"
run exec
grep -q '^kexec' "$work/trace" && bad "nothing loaded, but kexec ran" || ok "nothing loaded: nothing run"
echo 1 > "$work/loaded"; touch "$work/nokexec"
run exec
if grep -q '^kexec -u' "$work/trace" && ! grep -q '^kexec -e' "$work/trace"; then
	ok "/run/nokexec after the load: unloaded, normal reboot"
else
	bad "/run/nokexec at exec: $(cat "$work/trace")"
fi
rm -f "$work/nokexec"
RUNLEVEL=0 run exec
grep -q '^kexec -e' "$work/trace" && bad "runlevel 0 ran kexec -e" || ok "runlevel 0 never runs kexec -e"

# has LOG PATTERN: grep -E in the persistent log
has() { grep -qE -- "$1" "$log"; }

echo "4. load and exec leave a log that survives the reboot"
normal_boot
rm -f "$log"; : > "$work/kmsg"; echo 0 > "$work/loaded"
run load
ts='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z up=123\.45 '
has "${ts}load: RUNLEVEL=6 " && ok "a line: UTC time, uptime, step, message" \
	|| bad "no timestamped RUNLEVEL line: $(cat "$log" 2>&1)"
if has 'load: why_not: nothing against a kexec' && has 'load: fw_printenv -n nextboot: exit 1: .*not defined' \
	&& has 'load: dumpimage -T flat_dt -p 0 .*: exit 0' && has 'load: dtc -q -I dtb -O dts .*: exit 0' \
	&& has 'load: kexec -l .*--dtb=.*: exit 0$' && has 'load: done in [0-9.]+ s, kexec_loaded=0$'; then
	ok "load logs why_not, each tool with its exit status, the time and kexec_loaded"
else
	bad "load log incomplete: $(cat "$log")"
fi
grep -q '^kexec-reboot: load: RUNLEVEL=6' "$work/kmsg" && ok "each line also goes to /dev/kmsg" \
	|| bad "nothing on kmsg: $(cat "$work/kmsg")"
grep -q '^kexec-reboot: loaded' "$work/out" && ok "and still to stdout" || bad "stdout: $(cat "$work/out")"
STUB_KEXEC_FAIL=1 run load
has 'load: kexec -l .*: exit 1: kexec_load failed: Invalid argument$' \
	&& ok "kexec -l's stderr is in the log" || bad "no kexec -l stderr: $(tail -n 5 "$log")"
STUB_NEXTBOOT=unreadable run load
has 'load: no kexec, normal reboot: cannot read nextboot' && ok "a refusal is in the log" \
	|| bad "no refusal logged: $(tail -n 3 "$log")"

rm -f "$log"
run check
[ ! -e "$log" ] && ok "check writes no log" || bad "check wrote $(cat "$log")"

seq 1 400 | sed 's/^/old line /' > "$log"
KEEP=20 run load
n=$(wc -l < "$log" | tr -d ' ')
if [ "$n" = 20 ] && tail -n 1 "$log" | grep -q 'load: done in' && ! grep -qx 'old line 380' "$log"; then
	ok "the log is cut to its last BMC_KEXEC_LOG_KEEP lines"
else
	bad "cap: $n lines: $(head -n 2 "$log")"
fi
[ ! -e "$log.new" ] && ok "no temporary file left" || bad "$log.new left"

normal_boot
rm -f "$log"; : > "$work/kmsg"; echo 1 > "$work/loaded"
run exec
seq=$(grep -E '^(mount|umount|sync|kexec)' "$work/trace" | tr '\n' '|')
want="sync|sync|mount -o remount,ro /|mount -o remount,ro $work/overlay|"
want="${want}umount -a -r|mount -t proc proc $work/proc|mount -t sysfs sysfs $work/sys|kexec -e|"
want="${want}mount -o remount,rw $work/overlay|sync|mount -o remount,ro $work/overlay|"
[ "$seq" = "$want" ] && ok "sync, / then the storage read-only, umount -a -r, /proc and /sys, kexec -e, the log's remount" \
	|| bad "exec order: $seq"
if [ "$(grep -c ' exec: ' "$log")" = 4 ] && sed -n 1p "$log" | grep -q 'exec: start (RUNLEVEL=6)$' \
	&& sed -n 2p "$log" | grep -q 'exec: fw_printenv -n nextboot: exit 1: .*not defined' \
	&& sed -n 3p "$log" | grep -q 'exec: starting kexec -e after sync and umount -a -r$' \
	&& sed -n 4p "$log" | grep -q 'exec: kexec -e returned (exit 3), normal reboot$'; then
	ok "the log: exec: start, nextboot unset, the marker before the umount, and the kexec -e that returned"
else
	bad "exec log: $(cat "$log")"
fi
if grep -q "kexec-reboot: exec: mounted $work/proc and $work/sys again" "$work/kmsg" \
	&& grep -q "mounted $work/proc and $work/sys again" "$work/out" && ! has 'again after umount'; then
	ok "after the umount: kmsg and stdout only, not the log"
else
	bad "kmsg-only: $(cat "$work/kmsg" "$log")"
fi
rm -f "$log"; : > "$work/kmsg"
STUB_MOUNT_FAIL=1 run exec
if grep -q '^kexec -e' "$work/trace" && grep -q "cannot remount $work/overlay read-write" "$work/kmsg" \
	&& [ "$(wc -l < "$log" | tr -d ' ')" = 3 ] && tail -n 1 "$log" | grep -q 'exec: starting kexec -e'; then
	ok "the line after a returned kexec -e is best effort: a failed remount only logs to kmsg"
else
	bad "remount failure: $(cat "$work/trace" "$work/kmsg" "$log")"
fi
rm -f "$log"; echo 0 > "$work/loaded"
run exec
has 'exec: kexec_loaded=0, nothing to start, normal reboot$' && has 'exec: start \(RUNLEVEL=6\)$' \
	&& ! grep -q '^umount' "$work/trace" && ok "exec logs its start and kexec_loaded != 1, and leaves the umount to inittab" \
	|| bad "no early return logged: $(cat "$log" 2>&1)"
echo 1 > "$work/loaded"; touch "$work/nokexec"
run exec
has 'exec: .*nokexec exists, normal reboot$' && ok "exec logs nokexec" || bad "no nokexec line: $(cat "$log")"
rm -f "$work/nokexec"
RUNLEVEL=0 run exec
has 'exec: runlevel 0 is not a reboot' && ok "exec logs a runlevel that is not 6" || bad "no runlevel line: $(cat "$log")"

echo "5. status judges the boot from the log"
rm -f "$log" "$work/chosen/bmc-kexec" "$work/boot_id"
run status
if grep -q 'no log at' "$work/out" && [ ! -e "$log" ]; then
	ok "no log: says so, writes nothing"
else
	bad "status without a log: $(cat "$work/out")"
fi
marker() {
	printf '%s\n' '2026-12-05T10:00:00Z up=99.00 load: done in 2.00 s, kexec_loaded=1' \
		'2026-12-05T10:00:01Z up=100.00 exec: starting kexec -e after sync and umount -a -r' > "$log"
}
marker
run status
has 'boot: previous kexec -e did not reach the new kernel \(exec returned or the new kernel died; this boot came through U-Boot\)$' \
	&& ok "marker last, no /chosen/bmc-kexec: kexec -e did not reach the new kernel" || bad "died: $(cat "$log")"
marker; echo '2026-12-05T10:00:02Z up=100.50 exec: kexec -e returned (exit 255), normal reboot' >> "$log"
run status
has 'boot: previous kexec -e failed and returned$' && ok "kexec -e returned last: it failed and returned" \
	|| bad "returned: $(cat "$log")"
marker
printf '1733392801\000' > "$work/chosen/bmc-kexec"
run status
has 'boot: kexec boot OK \(bmc-kexec=1733392801' && ok "/chosen/bmc-kexec: kexec boot OK with its value" \
	|| bad "kexec OK: $(cat "$log")"
rm -f "$work/chosen/bmc-kexec"
printf '%s\n' '2026-12-05T10:00:00Z up=99.00 load: no kexec, normal reboot: /run/nokexec exists' \
	'2026-12-05T10:00:01Z up=100.00 exec: kexec_loaded=0, nothing to start, normal reboot' > "$log"
run status
has 'boot: normal U-Boot boot$' && ok "no marker, no /chosen/bmc-kexec: normal U-Boot boot" || bad "normal: $(cat "$log")"
marker
echo 0f00-ba11 > "$work/boot_id"
run status; run status
if [ "$(grep -c 'boot: ' "$log")" = 1 ] && has 'did not reach .*\[boot_id=0f00-ba11\]$'; then
	ok "one verdict per boot (boot_id), a second run only prints it"
else
	bad "status twice: $(cat "$log")"
fi
rm -f "$work/boot_id"
printf '%s\n' '2026-12-05T10:00:00Z up=98.00 load: RUNLEVEL=6 PREVLEVEL=3' \
	'2026-12-05T10:00:01Z up=99.00 load: loaded; the reboot starts it without a reset' \
	'2026-12-05T10:00:01Z up=99.00 load: done in 2.00 s, kexec_loaded=1' > "$log"
run status
has 'boot: kexec was loaded but the exec step left no trace \(this boot came through U-Boot\)$' \
	&& ok "loaded, no exec: line after it: the exec step left no trace" || bad "no trace: $(cat "$log")"
printf '%s\n' '2026-12-05T09:00:00Z up=98.00 load: RUNLEVEL=6 PREVLEVEL=3' \
	'2026-12-05T09:00:01Z up=99.00 load: loaded; the reboot starts it without a reset' \
	'2026-12-05T09:00:01Z up=99.00 load: done in 2.00 s, kexec_loaded=1' \
	'2026-12-05T10:00:00Z up=98.00 load: RUNLEVEL=6 PREVLEVEL=3' \
	'2026-12-05T10:00:00Z up=98.00 load: no kexec, normal reboot: /run/nokexec exists' \
	'2026-12-05T10:00:01Z up=99.00 load: done in 0.10 s, kexec_loaded=0' > "$log"
run status
has 'boot: normal U-Boot boot$' && ok "a later load that refused: normal U-Boot boot" \
	|| bad "refused load judged as: $(tail -n 1 "$log")"

echo "6. exec mounts /proc and /sys again after its own umount -a -r"
normal_boot
echo 1 > "$work/loaded"
rm -f "$log"
STUB_UMOUNT_KEEP=sys run exec
grep -q "mounted $work/proc again after umount -a -r" "$work/out" && ! grep -q 'sysfs' "$work/trace" \
	&& ok "only /proc gone: only /proc mounted" || bad "proc only: $(cat "$work/trace" "$work/out")"
STUB_UMOUNT_KEEP=all run exec
grep -q -- '-t proc\|-t sysfs' "$work/trace" && bad "mounted though both were there: $(cat "$work/trace")" \
	|| ok "both there: nothing mounted"
: > "$work/kmsg"
STUB_MOUNT_FAIL=1 run exec
if grep -q "exec: cannot mount $work/proc and $work/sys again" "$work/kmsg" \
	&& grep -q '^kexec -e' "$work/trace"; then
	ok "a mount that fails only logs; kexec -e still runs"
else
	bad "mount failure: $(cat "$work/kmsg" "$work/out")"
fi

echo "6b. storage that cannot be closed never stops the kexec"
normal_boot
echo 1 > "$work/loaded"
: > "$work/kmsg"
STUB_RO_FAIL="$work/overlay" run exec
if grep -q "^close-storage: cannot remount $work/overlay read-only: mount: $work/overlay is busy$" "$work/kmsg" \
	&& grep -q '^umount -a -r' "$work/trace" && grep -q '^kexec -e' "$work/trace"; then
	ok "a failed read-only remount is reported; umount and kexec -e still run"
else
	bad "storage busy: $(cat "$work/trace" "$work/kmsg")"
fi
: > "$work/kmsg"
STUB_NO_STORAGE=1 run exec
if ! grep -q 'remount,ro /$' "$work/trace" && ! grep -q close-storage "$work/kmsg" \
	&& grep -q '^kexec -e' "$work/trace"; then
	ok "storage not mounted: nothing remounted, nothing said"
else
	bad "no storage: $(cat "$work/trace" "$work/kmsg")"
fi

echo "6c. the line after a returned kexec -e, when umount -a -r took the storage away"
# storage_exec STATE: exec with the storage in the mount table; STATE as
# STUB_STORAGE
storage_exec() {
	normal_boot
	rm -f "$log"; : > "$work/kmsg"; echo 1 > "$work/loaded"
	MOUNTS="/dev/ubi0_1 $work/overlay ubifs rw 0 0
"
	export STUB_STORAGE="$1"
	run exec
	unset STUB_STORAGE MOUNTS
}
returned() { tail -n 1 "$log" | grep -q 'exec: kexec -e returned (exit 3), normal reboot$'; }
after_e() { grep -E '^(mount|umount|sync|kexec)' "$work/trace" | sed -n '/^kexec -e/,$p' | tr '\n' '|'; }
storage_exec gone
want="kexec -e|mount -t ubifs -o ro /dev/ubi0_1 $work/overlay|"
want="${want}mount -o remount,rw $work/overlay|sync|mount -o remount,ro $work/overlay|"
[ "$(after_e)" = "$want" ] && returned \
	&& ok "unmounted: mounted again read-only, the line written, read-only after it" \
	|| bad "unmounted: $(after_e) $(cat "$work/kmsg" "$log")"
storage_exec busy
[ "$(after_e)" = "kexec -e|mount -o remount,rw $work/overlay|sync|mount -o remount,ro $work/overlay|" ] \
	&& returned && ok "still mounted: not mounted a second time, the line written" \
	|| bad "still mounted: $(after_e) $(cat "$work/kmsg" "$log")"
export STUB_UBIFS_FAIL=1
storage_exec gone
unset STUB_UBIFS_FAIL
grep -q "cannot mount $work/overlay again" "$work/kmsg" && ! returned \
	&& grep -q "kexec-reboot: exec: kexec -e returned (exit 3), normal reboot$" "$work/kmsg" \
	&& ok "a mount that fails only logs to kmsg, and the reboot goes on" \
	|| bad "mount again fails: $(cat "$work/trace" "$work/kmsg" "$log")"

echo "7. a staged update is loaded as U-Boot would boot it (BMC-Firmware#199)"
staged
rm -f "$log"
run load
if loaded && [ "$(cl)" = "$BASE ubi.mtd=ubi ubi.block=0,rootfs_new root=254:0 postupdate" ]; then
	ok "kexec -l with the command line U-Boot builds: rootfs_new, postupdate"
else
	bad "staged load: $(cat "$work/trace" "$work/out")"
fi
seq=$(grep -E '^(ubiblock|mount -t erofs|umount|dumpimage|kexec)' "$work/trace" | tr '\n' '|')
want="ubiblock --create $work/dev/ubi0_3|mount -t erofs -o ro $work/dev/ubiblock0_3 $work/load/root|"
want="${want}dumpimage $work/load/root/boot/turing-pi2.itb|dumpimage $work/load/root/boot/turing-pi2.itb|"
want="${want}umount $work/load/root|ubiblock --remove $work/dev/ubi0_3|kexec -l"
case "$seq" in
"$want"*) ok "rootfs_new attached read-only, kernel and DTB from its FIT, detached before kexec -l" ;;
*) bad "staged order: $seq" ;;
esac
! attached 2 && ok "no ubiblock left behind" || bad "left attached: $(ls "$work/block")"
[ "$(cat "$work/load/nextboot" 2> /dev/null)" = "$STAGED" ] && ok "the nextboot for exec to consume is recorded" \
	|| bad "no nextboot plan: $(ls "$work/load")"
[ "$(cat "$work/nb")" = "=$STAGED" ] && ! grep -q '^fw_setenv' "$work/trace" \
	&& ok "load leaves nextboot armed: only exec consumes it" || bad "load touched nextboot: $(cat "$work/trace")"
has 'load: kernel6_8: 1 hash\(es\) match the FIT' && has 'load: fdt-v2.5.1: 1 hash\(es\) match the FIT' \
	&& ok "kernel and DTB checked against the FIT's hashes" || bad "no hash check: $(cat "$log")"
has 'load: the running command line is what its boot script builds' \
	&& ok "the running command line checked against the running boot script first" || bad "no self-check: $(cat "$log")"
has 'load: loading the next kernel: the staged update: volume rootfs_new with bootmode=postupdate' \
	&& ok "the log names what is booted" || bad "no plan logged: $(cat "$log")"
run check
grep -q 'a reboot now is a kexec into the staged update' "$work/out" && ok "check says so" \
	|| bad "check: $(cat "$work/out")"
staged
sed 's/^\(setenv bootargs [^$]*\)$/\1 quiet/' "$BOOTSCR" > "$work/newscr"
vol ubiblock0_3 "$work/newscr"
run load
[ "$(cl)" = "$BASE quiet ubi.mtd=ubi ubi.block=0,rootfs_new root=254:0 postupdate" ] \
	&& ok "a staged image with other first bootargs: its own, not the running ones" || bad "new bootargs: $(cl)"
vol ubiblock0_3 "$BOOTSCR"
staged
sed -i 's/,rootfs /,rootfs_prev /' "$work/cmdline"
ubivols uboot-env overlay rootfs_prev rootfs_new rootfs
rootblock 4
run load
loaded && [ "$(cl)" = "$BASE ubi.mtd=ubi ubi.block=0,rootfs_new root=254:0 postupdate" ] \
	&& ok "staged from a boot of rootfs_prev (U-Boot runs nextboot whatever ran before)" \
	|| bad "staged from rootfs_prev: $(cat "$work/trace" "$work/out")"

echo "8. anything unexpected about a staged update: no kexec, nothing left attached"
refuses_staged() {
	run load
	if not_loaded && grep -q 'normal reboot' "$work/out" && ! attached 2 && [ ! -e "$work/load/nextboot" ] \
		&& [ "$(cat "$work/nb" 2> /dev/null)" = "=$STAGED" ]; then
		ok "$1"
	else
		bad "$1: $(cat "$work/trace" "$work/out")"
	fi
	vol ubiblock0_3 "$BOOTSCR"
	staged
}
staged; sed -i 's/ ubi.mtd=ubi ubi.block=0,rootfs root=254:0//' "$work/cmdline"
                                       refuses_staged "a boot that is not from UBI (an SD card)"
staged; sed -i 's/normalboot/normalboot quiet/' "$work/cmdline"
                                       refuses_staged "a running command line its boot script does not build"
staged; printf 'garbage' > "$work/rom/boot.scr.uimg"
                                       refuses_staged "a running boot script that is not a script image"
mkscr "$BOOTSCR" "$work/rom/boot.scr.uimg"
staged; { cat "$BOOTSCR"; echo 'echo extra'; } > "$work/newscr"; vol ubiblock0_3 "$work/newscr"
                                       refuses_staged "a staged boot script with another command"
staged; sed 's/^setenv bootargs \([^$]*\)$/setenv bootargs ${extra} \1/' "$BOOTSCR" > "$work/newscr"
vol ubiblock0_3 "$work/newscr";        refuses_staged "staged first bootargs that are not plain words"
staged; sed 's/root=254:0$/root=254:1/' "$BOOTSCR" > "$work/newscr"; vol ubiblock0_3 "$work/newscr"
                                       refuses_staged "a staged boot script that builds the UBI root otherwise"
staged; printf 'garbage' > "$work/vols/ubiblock0_3/boot/boot.scr.uimg"
                                       refuses_staged "a staged boot script that is not a script image"
staged; rm -f "$work/vols/ubiblock0_3/boot/boot.scr.uimg"
                                       refuses_staged "no boot script in the staged volume"
staged; export STUB_BAD_HASH=1;        refuses_staged "a FIT image whose hash does not match"
staged; export STUB_NO_HASH=1;         refuses_staged "a FIT image with no hash"
staged; ubivols uboot-env overlay rootfs other
                                       refuses_staged "no volume named rootfs_new"
staged; export STUB_UBIBLOCK_FAIL=1;   refuses_staged "ubiblock --create fails"
staged; export STUB_EROFS_FAIL=1;      refuses_staged "the EROFS mount fails (and the ubiblock is removed)"
staged; export STUB_NO_BOOTCONF=1;     refuses_staged "no /chosen/u-boot,bootconf"
# refuses_root DESC: no kexec, and nothing attached or removed
refuses_root() {
	run load
	if not_loaded && ! grep -q '^ubiblock' "$work/trace" && [ ! -e "$work/load/nextboot" ] \
		&& grep -q 'cannot tell which UBI volume is the running root' "$work/out"; then
		ok "$1"
	else
		bad "$1: $(cat "$work/trace" "$work/out")"
	fi
	staged
}
staged; ubivols uboot-env rootfs_new overlay rootfs; rootblock 3 1; export STUB_ROOTDEV=254:1
                                       refuses_root "root= on the command line and the device of /mnt/rom differ"
staged; export STUB_ROOTDEV=none;      refuses_root "/mnt/rom is not a mount point"
staged; echo 254:5 > "$work/block/ubiblock0_2/dev"
                                       refuses_root "no ubiblock has the root's device number"
staged; rootblock 2 3; echo 254:0 > "$work/block/ubiblock0_3/dev"
                                       refuses_root "two ubiblocks with the root's device number"
staged; export STUB_KEXEC_FAIL=1
run load
if grep -q '^kexec -u' "$work/trace" && [ ! -e "$work/load/nextboot" ] && grep -q 'normal reboot' "$work/out"; then
	ok "a failed kexec -l of the staged kernel unloads and drops the plan"
else
	bad "staged kexec -l failure: $(cat "$work/trace" "$work/out")"
fi

echo "9. exec consumes nextboot right before kexec -e, as U-Boot does before it boots"
# exec_staged STATE [SETENV [PUTBACK_FAIL]]: a staged load, then exec with
# STATE as nextboot, the fw_setenv stub set to SETENV and PUTBACK_FAIL
exec_staged() {
	staged
	run load
	echo 1 > "$work/loaded"
	rm -f "$log"
	nb "$1"
	export STUB_SETENV="${2:-}" STUB_PUTBACK_FAIL="${3:-}"
	run exec
}
exec_staged "=$STAGED"
seq=$(grep -E '^(fw_setenv|mount|umount|sync|kexec)' "$work/trace" | tr '\n' '|')
want="fw_setenv nextboot|sync|sync|mount -o remount,ro /|mount -o remount,ro $work/overlay|"
want="${want}umount -a -r|mount -t proc proc $work/proc|mount -t sysfs sysfs $work/sys|kexec -e|"
case "$seq" in
"$want"*) ok "nextboot deleted, then sync, read-only, umount and kexec -e" ;;
*) bad "consume order: $seq" ;;
esac
if has 'exec: nextboot consumed' && has "exec: fw_setenv nextboot '$STAGED': exit 0" \
	&& has 'exec: nextboot put back; U-Boot boots the staged update' \
	&& tail -n 1 "$log" | grep -q 'exec: kexec -e returned (exit 3), normal reboot$' \
	&& [ "$(cat "$work/nb")" = "=$STAGED" ]; then
	ok "a kexec -e that returns puts nextboot back, so U-Boot still boots the update"
else
	bad "put back: $(cat "$log" "$work/nb")"
fi
# not_execd DESC: kexec unloaded, no kexec -e
not_execd() {
	if grep -q '^kexec -u' "$work/trace" && ! grep -q '^kexec -e' "$work/trace" && grep -q 'normal reboot' "$work/out"; then
		ok "$1"
	else
		bad "$1: $(cat "$work/trace" "$work/out")"
	fi
}
exec_staged unset
not_execd "nextboot cancelled after the load: the staged kernel is not started"
grep -q '^fw_setenv' "$work/trace" && bad "fw_setenv on a cancelled update" || ok "and nextboot is not touched"
exec_staged '=bootmode=postupdate; distro_bootpart=rootfs_other; run boot_do_scan'
not_execd "nextboot changed after the load"
exec_staged unreadable
not_execd "nextboot unreadable at exec"
exec_staged "=$STAGED" fail
not_execd "fw_setenv fails: no kexec, nextboot stays armed for U-Boot"
[ "$(cat "$work/nb")" = "=$STAGED" ] && ok "and nextboot is still armed" || bad "nextboot: $(cat "$work/nb")"
exec_staged "=$STAGED" ignore
not_execd "fw_setenv exits 0 but nextboot reads back armed: no kexec"
exec_staged "=$STAGED" break
not_execd "a delete that leaves the environment unreadable: no kexec"
if grep -q "^fw_setenv nextboot $STAGED$" "$work/trace" && [ "$(cat "$work/nb")" = "=$STAGED" ]; then
	ok "and nextboot is put back for U-Boot"
else
	bad "no put-back after a broken delete: $(cat "$work/trace" "$work/nb")"
fi
exec_staged "=$STAGED" '' 1
has 'exec: E: cannot put nextboot back \(nextboot is unset\)' && grep -q '^kexec -e' "$work/trace" \
	&& tail -n 1 "$log" | grep -q 'exec: kexec -e returned (exit 3), normal reboot$' \
	&& ok "a put-back that fails after kexec -e returned says the update is dropped" \
	|| bad "put-back failure: $(cat "$log")"
normal_boot
run load
echo 1 > "$work/loaded"
nb "=$STAGED"
run exec
not_execd "nextboot armed after a normal load: U-Boot boots the update"
grep -q '^fw_setenv' "$work/trace" && bad "fw_setenv without a plan" || ok "and nextboot is not touched"

echo "10. the reboot after a tentative boot boots rootfs normally, as U-Boot would"
tentative
run load
if loaded && [ "$(cl)" = "$BASE ubi.mtd=ubi ubi.block=0,rootfs root=254:0 normalboot" ] \
	&& grep -q "^ubiblock --create $work/dev/ubi0_2$" "$work/trace" \
	&& grep -q "^dumpimage $work/load/root/boot/turing-pi2.itb$" "$work/trace" \
	&& [ ! -e "$work/load/nextboot" ] && ! attached 3; then
	ok "rollback (rootfs is still the old image): its FIT, rootfs, normalboot, nothing to consume"
else
	bad "rollback: $(cat "$work/trace" "$work/out")"
fi
tentative
ubivols uboot-env overlay rootfs_prev rootfs
run load
if loaded && [ "$(cl)" = "$BASE ubi.mtd=ubi ubi.block=0,rootfs root=254:0 normalboot" ] \
	&& ! grep -q '^ubiblock' "$work/trace" && grep -q "^dumpimage $work/itb$" "$work/trace"; then
	ok "after promotion (rootfs is the running image): the running FIT, rootfs, normalboot"
else
	bad "promoted: $(cat "$work/trace" "$work/out")"
fi
run check
grep -q 'a reboot now is a kexec into volume rootfs with bootmode=normalboot, as U-Boot after a postupdate boot' \
	"$work/out" && ok "check says so" || bad "check: $(cat "$work/out")"
tentative; sed -i 's/ ubi.mtd=ubi ubi.block=0,rootfs_new root=254:0//' "$work/cmdline"
run load
not_loaded && ok "a postupdate boot that is not from UBI: U-Boot" || bad "postupdate on SD: $(cat "$work/trace")"
tentative; sed -i 's/postupdate/postupdate quiet/' "$work/cmdline"
run load
not_loaded && ! attached 3 && ok "a tentative command line its boot script does not build: U-Boot" \
	|| bad "tentative self-check: $(cat "$work/trace")"
tentative; ubivols uboot-env overlay rootfs_new
run load
not_loaded && ok "no volume named rootfs: U-Boot (which tries rootfs_prev)" || bad "no rootfs: $(cat "$work/trace")"
tentative; nb "=$STAGED"
run load
[ "$(cl)" = "$BASE ubi.mtd=ubi ubi.block=0,rootfs_new root=254:0 postupdate" ] \
	&& ok "staged again during a tentative boot: nextboot wins, as in U-Boot" || bad "staged on tentative: $(cl)"

echo "11. the staged volume already attached by the kernel; the root is not the lowest id"
# Hive board A, 2026-12-17: an update staged on the promoted boot of the one
# before it. The command line still says ubi.block=0,rootfs_new, so the kernel
# attached the new rootfs_new (ubi0_1) as ubiblock0_1 (254:1) the moment it was
# created; the running root is ubi0_3, now named rootfs, as ubiblock0_3 (254:0).
board_a() {
	staged
	echo "$BASE ubi.mtd=ubi ubi.block=0,rootfs_new root=254:0 postupdate" > "$work/cmdline"
	ubivols uboot-env rootfs_new overlay rootfs
	rootblock 3 1
}
board_a
rm -f "$log"
run load
seq=$(grep -E '^(ubiblock|mount -t erofs|umount|kexec)' "$work/trace" | tr '\n' '|')
want="ubiblock --remove $work/dev/ubi0_1|ubiblock --create $work/dev/ubi0_1|"
want="${want}mount -t erofs -o ro $work/dev/ubiblock0_1 $work/load/root|umount $work/load/root|"
want="${want}ubiblock --remove $work/dev/ubi0_1|kexec -l"
case "$seq" in
"$want"*) ok "the kernel's ubiblock0_1 is removed and attached again before the FIT is read" ;;
*) bad "board A order: $seq" ;;
esac
[ "$(cl)" = "$BASE ubi.mtd=ubi ubi.block=0,rootfs_new root=254:0 postupdate" ] \
	&& ok "loaded: rootfs_new, postupdate" || bad "board A: $(cat "$work/trace" "$work/out")"
if ! grep -q 'ubi0_3' "$work/trace" && [ -d "$work/block/ubiblock0_3" ] \
	&& has "load: running root: root=254:0 on the command line, $work/rom is 254:0"; then
	ok "the root is found by its device number (ubiblock0_3) and never touched"
else
	bad "root: $(cat "$work/trace" "$log")"
fi
board_a; MOUNTS="$work/dev/ubiblock0_1 /mnt/x erofs ro 0 0
"
run load
if not_loaded && ! grep -q '^ubiblock' "$work/trace" && grep -q 'ubiblock0_1 exists already and is mounted' "$work/out"; then
	ok "an attached staged volume that is mounted: no kexec, left alone"
else
	bad "mounted: $(cat "$work/trace" "$work/out")"
fi
board_a; export STUB_UBIBLOCK_REMOVE_FAIL=1
run load
if not_loaded && ! grep -q '^ubiblock --create' "$work/trace" \
	&& grep -q 'ubiblock0_1 exists already and cannot be removed' "$work/out"; then
	ok "an attached staged volume that cannot be removed: no kexec"
else
	bad "remove fails: $(cat "$work/trace" "$work/out")"
fi
normal_boot

echo "12. what kexec-reboot assumes of the other files"
want=$(sed -n "s/^KX_STAGED_NEXTBOOT='\(.*\)'$/\1/p" "$SCRIPT")
got=$(
	eval "$(grep -E '^(NEWVOL_NAME|NEXTBOOT)=' "$OSUPDATE")"
	echo "${NEXTBOOT:-}"
)
[ -n "$want" ] && [ "$want" = "$got" ] && [ "$want" = "$STAGED" ] \
	&& ok "osupdate arms exactly the nextboot kexec-reboot boots ($got)" \
	|| bad "nextboot: osupdate '$got', kexec-reboot '$want'"
[ -n "$BASE" ] && grep -q "^setenv bootargs $BASE$" "$BOOTSCR" \
	&& ok "the boot script has one plain first setenv bootargs (the staged case above loads with it)" \
	|| bad "boot script: first bootargs '$BASE'"

echo
echo "passed $PASS, failed $FAIL"
[ "$FAIL" -eq 0 ]
