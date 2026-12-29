#!/bin/sh
#
# The network file is rewritten before the network starts:
# /etc/init.d/S39interfaces (#312).
#
# Two mistakes matter. Starting bmcd as a daemon from here, and holding up the
# boot: a board that does not get past this script has no network at all.
#
# A stub in place of bmcd records how it was called and does what the case
# tells it to.
#
# Run:  sh tests/interfaces-rewrite.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/etc/init.d/S39interfaces}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

work=$(mktemp -d)
trace="$work/trace"
export STUB_TRACE="$trace" STUB_PID="$work/pid"
export BMCD="$work/bmcd" REWRITE_LIMIT=2

cat > "$work/bmcd" <<'STUB'
#!/bin/sh
echo "$*" >> "$STUB_TRACE"
echo $$ > "$STUB_PID"
case "${STUB_DOES:-}" in
unknown) echo "error: unexpected argument '$1' found" >&2; exit 2 ;;
hang) trap '' TERM HUP INT; exec sleep 30 ;;
slow) sleep 1; echo "slow done" >> "$STUB_TRACE" ;;
*) echo "bmcd: rewritten" ;;
esac
STUB
chmod +x "$work/bmcd"

cleanup() {
	[ ! -s "$STUB_PID" ] || kill -9 "$(cat "$STUB_PID")" 2>/dev/null
	rm -rf "$work"
}
trap cleanup EXIT INT TERM

# run STUB_DOES [ARGUMENT...]: sets rc, took and $work/out. To a file, not a
# pipe: a stub left running would keep a pipe open.
run() {
	does=$1
	shift
	: > "$trace"
	rm -f "$STUB_PID"
	began=$(date +%s)
	STUB_DOES=$does sh "$SCRIPT" "$@" > "$work/out" 2>&1
	rc=$?
	took=$(($(date +%s) - began))
}
said() { grep -q "$1" "$work/out"; }
show() { printf "rc %s, %ss, called '%s', output '%s'" "$rc" "$took" "$(cat "$trace")" "$(cat "$work/out")"; }

run fine start
if [ "$rc" -eq 0 ] && [ "$(cat "$trace")" = "--rewrite-interfaces" ] && said '^bmcd: rewritten$'; then
	ok "asks bmcd to rewrite, with that option alone, and shows what it says"
else
	bad "start: $(show)"
fi

run slow start
if [ "$rc" -eq 0 ] && grep -q 'slow done' "$trace" && ! said 'did not finish'; then
	ok "waits for bmcd to finish before the network starts"
else
	bad "slow: $(show)"
fi

run hang start
if [ "$rc" -eq 0 ] && [ "$took" -le 6 ] && said 'did not finish in 2s'; then
	ok "a bmcd that hangs does not hold up the boot"
else
	bad "hang: $(show)"
fi
sleep 1
# A killed child that nobody waited for may linger as a zombie: state Z.
state=$(sed 's/^.*) //;s/ .*//' "/proc/$(cat "$STUB_PID")/stat" 2>/dev/null)
if [ -z "$state" ] || [ "$state" = Z ]; then
	ok "and is stopped, even when it ignores TERM"
else
	bad "the hanging bmcd is still running, state $state"
fi

run unknown start
if [ "$rc" -eq 0 ] && said 'failed with status 2' && [ "$(cat "$trace")" = "--rewrite-interfaces" ]; then
	ok "a bmcd that does not know the option: the boot goes on"
else
	bad "unknown option: $(show)"
fi

for action in stop restart reload; do
	run fine "$action"
	if [ "$rc" -eq 0 ] && [ ! -s "$trace" ]; then
		ok "$action does nothing"
	else
		bad "$action: $(show)"
	fi
done

BMCD="$work/absent"
run fine start
if [ "$rc" -eq 0 ] && [ ! -s "$trace" ] && [ ! -s "$work/out" ]; then
	ok "no bmcd, nothing to do"
else
	bad "absent: $(show)"
fi

# rcS runs the S* scripts in the order of their names, and only executable ones.
name=$(basename "$SCRIPT")
if [ "$(printf '%s\nS40network\n' "$name" | sort | head -n 1)" = "$name" ]; then
	ok "$name runs before S40network"
else
	bad "$name does not run before S40network"
fi
if [ -x "$SCRIPT" ]; then
	ok "the script is executable"
else
	bad "the script is not executable"
fi

printf '\n%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
