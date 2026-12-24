#!/bin/sh
#
# The hardware watchdog at boot: /etc/init.d/S03watchdog.
#
# Two mistakes matter. Starting it on a v2.4 board, where the reset it causes
# cuts the power of every node. And stopping it in a way that leaves it armed,
# which resets a healthy board 16 seconds later.
#
# A scratch model file, settings file and pid file; a stub feeder that records
# how it was called and how it ended. /dev/null stands in for the device.
#
# Run:  sh tests/watchdog.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/etc/init.d/S03watchdog}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

work=$(mktemp -d)
trace="$work/trace"
export STUB_TRACE="$trace"
export MODEL_FILE="$work/model" CONF="$work/conf" PIDFILE="$work/pid"
export WATCHDOG_BIN="$work/watchdog" DEV=/dev/null

# Named watchdog, so that its comm is the one the script looks for.
cat > "$work/watchdog" <<'STUB'
#!/bin/sh
echo "start $*" >> "$STUB_TRACE"
trap 'echo disarmed >> "$STUB_TRACE"; exit 0' TERM
n=0
while [ "$n" -lt 300 ]; do sleep 0.1; n=$((n + 1)); done
STUB
chmod +x "$work/watchdog"

cleanup() {
	[ ! -s "$PIDFILE" ] || kill -9 "$(cat "$PIDFILE")" 2>/dev/null
	rm -rf "$work"
}
trap cleanup EXIT INT TERM

run() { sh "$SCRIPT" "$@" > "$work/out" 2>&1; }

# Until the stub has written its first line: it starts in the background.
settle() {
	n=0
	while [ ! -s "$trace" ] && [ "$n" -lt 30 ]; do sleep 0.1; n=$((n + 1)); done
}
# reset MODEL [SETTINGS-LINE]
reset() {
	run stop
	rm -f "$CONF" "$PIDFILE"
	: > "$trace"
	printf '%s\0' "$1" > "$MODEL_FILE"
	[ $# -lt 2 ] || printf '%s\n' "$2" > "$CONF"
}
starts() {
	run start; rc=$?
	settle
	if [ "$rc" -eq 0 ] && [ "$(cat "$trace")" = "start -F -t 2 -T 16 $DEV" ]; then
		ok "$1"
	else
		bad "$1: rc $rc, trace '$(cat "$trace")', output '$(cat "$work/out")'"
	fi
}
stays_off() {
	run start; rc=$?
	sleep 0.3
	if [ "$rc" -eq 0 ] && [ ! -s "$trace" ] && [ ! -e "$PIDFILE" ] && grep -q ': off' "$work/out"; then
		ok "$1"
	else
		bad "$1: rc $rc, trace '$(cat "$trace")', output '$(cat "$work/out")'"
	fi
}

V24='Turing Pi 2 (v2.4)'
V25='Turing Pi 2 (v2.5)'
V251='Turing Pi 2 (v2.5.1)'

echo "1. which board"
reset "$V25";            starts    'v2.5: on'
reset "$V251";           starts    'v2.5.1 (and v2.5.2, which reports the same): on'
reset "$V24";            stays_off 'v2.4: off, its nodes would lose power'
reset 'Turing Pi 3';     stays_off 'a board it does not know: off'
reset '';                stays_off 'an empty model: off'
reset "$V251"; rm -f "$MODEL_FILE"
stays_off 'no model at all: off'

echo "2. the owner's choice"
reset "$V24" 'WATCHDOG=on';        starts    'v2.4 with WATCHDOG=on: on'
reset "$V24" 'WATCHDOG="on"';      starts    'v2.4 with quotes around it: on'
reset "$V251" 'WATCHDOG=off';      stays_off 'v2.5 with WATCHDOG=off: off'
reset "$V24" 'WATCHDOG=auto';      stays_off 'v2.4 with auto: off'
reset "$V24" '# WATCHDOG=on';      stays_off 'v2.4 with the line commented out: off'
reset "$V24" 'WATCHDOG=yes';       stays_off 'v2.4 with a word it does not know: off'
if grep -q 'using auto' "$work/out"; then ok 'and it says so'; else bad 'an unknown word is not reported'; fi
reset "$V251" 'WATCHDOG=yes';      starts    'v2.5 with a word it does not know: on'
reset "$V24" 'WATCHDOG=on
WATCHDOG=off';                     stays_off 'two lines: the last one counts'
reset "$V251" 'exit 1 ; (';        starts    'a settings file that is not shell: v2.5 still on'

echo "3. start, stop, status"
reset "$V251"; starts 'on'
run start; sleep 0.3
if [ "$(grep -c start "$trace")" -eq 1 ]; then ok 'a second start does not start a second feeder'; else bad "two feeders: $(cat "$trace")"; fi
if run status; then ok 'status says on'; else bad 'status does not say on'; fi
run stop; rc=$?
if [ "$rc" -eq 0 ] && grep -q '^disarmed$' "$trace"; then
	ok 'stop lets the feeder disarm the watchdog'
else
	bad "stop: rc $rc, trace '$(cat "$trace")'"
fi
if run status; then bad 'status says on after stop'; else ok 'status says off'; fi
if run stop; then ok 'stop when it is off: fine'; else bad 'stop when it is off fails'; fi

# A stale pid file must not make stop kill somebody else's process.
reset "$V251"
sleep 30 & other=$!
echo "$other" > "$PIDFILE"
run stop
if kill -0 "$other" 2>/dev/null; then ok 'a stale pid file: the other process is left alone'; else bad 'stop killed another process'; fi
starts 'a stale pid file: start still works'
kill "$other" 2>/dev/null

echo "4. no watchdog device"
reset "$V251"
DEV="$work/none" run start; rc=$?
if [ "$rc" -ne 0 ] && [ ! -s "$trace" ] && grep -q FAIL "$work/out"; then ok 'start fails and says so'; else bad "no device: rc $rc, $(cat "$work/out")"; fi

echo
printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
