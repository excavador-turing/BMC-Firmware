#!/bin/sh
#
# `S94bmcd stop` waits until bmcd has ended, but not for ever.
#
# bmcd writes what has just changed when it is told to stop, and a shutdown
# makes the storage read-only soon after. Stopping must therefore take as long
# as bmcd does, no longer, and never more than the limit. The daemons here are
# small shell scripts; start-stop-daemon is the real one.
#
# Run:  sh tests/bmcd-stop.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/package/bmcd/S94bmcd}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }
check() { what=$1; shift; if "$@"; then ok "$what"; else bad "$what ($said)"; fi; }

work=$(mktemp -d)
daemon=
trap 'kill -9 $daemon 2>/dev/null; rm -rf "$work"' EXIT INT TERM
pidfile="$work/bmcd.pid"

# The script with its PID file here, and a start that only notes what it saw.
sed -e "s|^PIDFILE=.*|PIDFILE=\"$pidfile\"|" \
	-e "s|^restart() {|start() { [ -e \"$work/saved\" ] \&\& echo after > \"$work/started\" \|\| echo before > \"$work/started\"; }\n&|" \
	"$SCRIPT" > "$work/S94bmcd"

# bmcd SECONDS: a daemon that takes that long to save after the signal. Started
# by a shell that is gone, so that nobody has to wait for it, as on a board.
bmcd() {
	rm -f "$work/saved" "$work/started" "$work/up"
	cat > "$work/bmcd" <<DAEMON
trap 'sleep $1; : > "$work/saved"; exit 0' TERM
: > "$work/up"
while :; do sleep 0.1; done
DAEMON
	sh -c "sh '$work/bmcd' > /dev/null 2>&1 & echo \$! > '$pidfile'"
	daemon=$(cat "$pidfile")
	while [ ! -e "$work/up" ]; do sleep 0.1; done
}

# script WORD: runs it, sets said, status and took (seconds)
script() {
	before=$(date +%s)
	said=$(sh "$work/S94bmcd" "$1" 2>&1)
	status=$?
	took=$(($(date +%s) - before))
	said="$said; status $status, $took s"
}

echo "1. a bmcd that saves for two seconds"
bmcd 2
script stop
check "stop returns after it has saved" [ -e "$work/saved" ]
check "and not much later" [ "$took" -le 4 ]
check "stop succeeds" [ "$status" -eq 0 ]
check "the PID file is gone" [ ! -e "$pidfile" ]

echo "2. a bmcd that ends at once"
bmcd 0
script stop
check "stop does not wait for the limit" [ "$took" -le 2 ]
check "stop succeeds" [ "$status" -eq 0 ]

echo "3. a bmcd that hangs"
bmcd 60
script stop
check "stop gives up within seven seconds" [ "$took" -le 7 ]
check "but waits longer than the three seconds bmcd gives its last write" [ "$took" -ge 4 ]
check "and says so" [ "$status" -eq 2 ]
check "it does not kill it" kill -0 "$daemon"
check "the PID file is gone, so the next start is not refused" [ ! -e "$pidfile" ]
kill -9 "$daemon" 2> /dev/null

echo "4. no bmcd"
script stop
check "stop fails at once" [ "$status" -ne 0 ]
check "without waiting" [ "$took" -le 1 ]

echo "5. a restart"
bmcd 2
script restart
check "the next bmcd starts after the old one has saved" [ "$(cat "$work/started" 2> /dev/null)" = after ]

echo
echo "  $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
