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
mkdir -p "$bin" "$work/regulators"

# kexec: records its arguments; -l fails when STUB_KEXEC_FAIL is set
cat > "$bin/kexec" <<'STUB'
#!/bin/sh
echo "kexec $*" >> "$STUB_TRACE"
case "$1" in -l) [ -z "${STUB_KEXEC_FAIL:-}" ] || exit 1 ;; esac
exit 0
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
	PATH="$bin:$PATH" \
	STUB_TRACE="$work/trace" \
	BMC_KEXEC_FDT="$work/fdt" \
	BMC_KEXEC_ITB="$work/itb" \
	BMC_KEXEC_REGULATORS="$work/regulators" \
	BMC_KEXEC_DIR="$work/load" \
	BMC_KEXEC_NOKEXEC="$work/nokexec" \
	BMC_KEXEC_CMDLINE="$work/cmdline" \
	BMC_KEXEC_LOADED="$work/loaded" \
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

echo
echo "passed $PASS, failed $FAIL"
[ "$FAIL" -eq 0 ]
