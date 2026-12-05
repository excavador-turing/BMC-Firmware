#!/bin/sh
#
# The kexec reboot: /sbin/kexec-reboot.
#
# A kexec skips U-Boot, and U-Boot is what boots a staged update
# (nextboot), leaves safe mode and picks the board's device tree. So the
# script must refuse whenever the next boot has to go through U-Boot, and
# every refusal or failure must end in a normal reboot, never in a stuck one.
# This checks the decisions, with stubs for kexec, fw_printenv and the device
# tree tools; what the device tree edits do on a board is not tested here.
#
# Run:  sh tests/kexec-reboot.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/sbin/kexec-reboot}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
bin="$work/bin"
mkdir -p "$bin" "$work/regulators" "$work/overlay" "$work/chosen" "$work/proc" "$work/sys/kernel"
: > "$work/proc/mounts"
log="$work/overlay/kexec-reboot.log"
echo '123.45 200.00' > "$work/uptime"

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
# -t sysfs make the directory look mounted
cat > "$bin/mount" <<'STUB'
#!/bin/sh
echo "mount $*" >> "$STUB_TRACE"
[ -z "${STUB_MOUNT_FAIL:-}" ] || exit 1
case "$1 $2" in
"-t proc") : > "$4/mounts" ;;
"-t sysfs") mkdir -p "$4/kernel" ;;
esac
STUB
# umount -a -r: records; like BusyBox on the board it takes /proc and /sys
# away (STUB_UMOUNT_KEEP=sys keeps /sys, =all keeps both)
cat > "$bin/umount" <<'STUB'
#!/bin/sh
echo "umount $*" >> "$STUB_TRACE"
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
cat > "$bin/fw_printenv" <<'STUB'
#!/bin/sh
case "${STUB_NEXTBOOT:-unset}" in
unset) echo '## Error: "nextboot" not defined' >&2; exit 1 ;;
unreadable) echo 'Cannot read environment, using default' >&2; exit 1 ;;
empty) exit 0 ;;
*) echo "$STUB_NEXTBOOT" ;;
esac
STUB
# fdtget: a FIT with one kernel and one fdt, and a running DT that names its
# configuration (unless STUB_NO_BOOTCONF); every other property is absent
cat > "$bin/fdtget" <<'STUB'
#!/bin/sh
case "$*" in
*"/chosen u-boot,bootconf")
	[ -z "${STUB_NO_BOOTCONF:-}" ] || exit 1
	echo 'config-v2.5.1#locked' ;;
*"/configurations/config-v2.5.1 kernel") echo kernel6_8 ;;
*"/configurations/config-v2.5.1 fdt") echo fdt-v2.5.1 ;;
"-l "*" /images") printf 'kernel6_8\nfdt-v2.5.1\n' ;;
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
cat > "$bin/dumpimage" <<'STUB'
#!/bin/sh
while [ $# -gt 0 ]; do
	case "$1" in -o) printf 'x' > "$2"; shift ;; esac
	shift
done
STUB
chmod +x "$bin"/*
: > "$work/fdt"
: > "$work/itb"

# run CMD with a fresh trace; the environment is a normal boot of rootfs
run() {
	: > "$work/trace"
	: > "$work/proc/mounts"; mkdir -p "$work/sys/kernel"
	PATH="$bin:$PATH" \
	STUB_TRACE="$work/trace" \
	BMC_KEXEC_FDT="$work/fdt" \
	BMC_KEXEC_ITB="$work/itb" \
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
	STUB_PROC="$work/proc" \
	STUB_SYS="$work/sys" \
	RUNLEVEL="${RUNLEVEL:-6}" \
	sh "$SCRIPT" "$@" > "$work/out" 2>&1
}

normal_boot() {
	rm -f "$work/nokexec"
	echo 'loglevel=4 cma=8M init=/sbin/preinit ubi.mtd=ubi ubi.block=0,rootfs root=254:0 normalboot' > "$work/cmdline"
	unset STUB_NEXTBOOT STUB_NO_BOOTCONF STUB_KEXEC_FAIL
}

loaded()     { grep -q '^kexec -l ' "$work/trace"; }
not_loaded() { ! loaded; }

echo "1. a normal boot of rootfs loads the next kernel"
normal_boot
run load
if loaded && grep -q -- "--dtb=$work/load/dtb" "$work/trace" \
	&& grep -q -- '--command-line=.*ubi.block=0,rootfs.*normalboot' "$work/trace"; then
	ok "kexec -l with the built DTB and the running command line"
else
	bad "no kexec -l as expected: $(cat "$work/trace" "$work/out")"
fi
grep -q 'fdtput -t s .* /chosen bmc-kexec' "$work/trace" && ok "the DTB is marked /chosen/bmc-kexec" \
	|| bad "no /chosen/bmc-kexec marker"
STUB_NEXTBOOT=empty run load
loaded && ok "an empty nextboot is not armed" || bad "an empty nextboot refused the kexec"

echo "2. whenever U-Boot has to choose the next boot, nothing is loaded"
refuses() {
	run load
	if not_loaded && grep -q 'normal reboot' "$work/out"; then
		ok "$1"
	else
		bad "$1: $(cat "$work/trace" "$work/out")"
	fi
	normal_boot
}
normal_boot; touch "$work/nokexec";                       refuses "/run/nokexec"
normal_boot; export STUB_NEXTBOOT='bootmode=postupdate; distro_bootpart=rootfs_new; run boot_do_scan'
                                                          refuses "nextboot armed (staged update)"
normal_boot; export STUB_NEXTBOOT=unreadable;             refuses "U-Boot environment unreadable"
normal_boot; sed -i 's/normalboot/safemode/' "$work/cmdline"; refuses "a safe-mode boot"
normal_boot; sed -i 's/ normalboot/ bootmode=postupdate/; s/normalboot/postupdate/' "$work/cmdline"
                                                          refuses "a postupdate (tentative) boot"
normal_boot; sed -i 's/rootfs /rootfs_prev /' "$work/cmdline"; refuses "running from rootfs_prev"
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
want="sync|umount -a -r|mount -t proc proc $work/proc|mount -t sysfs sysfs $work/sys|kexec -e|"
want="${want}mount -o remount,rw $work/overlay|sync|mount -o remount,ro $work/overlay|"
[ "$seq" = "$want" ] && ok "sync, umount -a -r, /proc and /sys again, kexec -e; a remount only after it returned" \
	|| bad "exec order: $seq"
if [ "$(grep -c ' exec: ' "$log")" = 3 ] && sed -n 1p "$log" | grep -q 'exec: start (RUNLEVEL=6)$' \
	&& sed -n 2p "$log" | grep -q 'exec: starting kexec -e after sync and umount -a -r$' \
	&& sed -n 3p "$log" | grep -q 'exec: kexec -e returned (exit 3), normal reboot$'; then
	ok "the log: exec: start, the marker before the umount, and the kexec -e that returned"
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
	&& [ "$(wc -l < "$log" | tr -d ' ')" = 2 ] && tail -n 1 "$log" | grep -q 'exec: starting kexec -e'; then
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

echo
echo "passed $PASS, failed $FAIL"
[ "$FAIL" -eq 0 ]
