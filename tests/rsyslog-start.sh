#!/bin/sh
#
# rsyslog's work directory at start: /etc/init.d/S01rsyslogd.
#
# /run is a tmpfs, so the directory named by /etc/rsyslog.conf is gone
# after every boot. rsyslogd -N1 refuses a missing work directory, and bmcd
# treats that refusal as a bad collector file. The start script has to
# create it before the daemon, and before a later check, runs.
#
# Run:  sh tests/rsyslog-start.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/etc/init.d/S01rsyslogd}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
bin="$work/bin"
mkdir -p "$bin"

cat > "$bin/start-stop-daemon" <<'STUB'
#!/bin/sh
exit 0
STUB
chmod +x "$bin/start-stop-daemon"

export PATH="$bin:$PATH"
export WORK="$work/rsyslog"
export IMPORT="$work/import"
export PIDFILE="$work/rsyslogd.pid"
printf '#!/bin/sh\nexit 0\n' > "$IMPORT"
chmod +x "$IMPORT"

rm -rf "$WORK"
if "$SCRIPT" start > "$work/out" 2>&1 && [ -d "$WORK" ]; then
	ok "start creates the rsyslog work directory"
else
	bad "start creates the rsyslog work directory: $(cat "$work/out")"
fi

rm -rf "$WORK"
if "$SCRIPT" restart > "$work/out" 2>&1 && [ -d "$WORK" ]; then
	ok "restart creates the rsyslog work directory again"
else
	bad "restart creates the rsyslog work directory again: $(cat "$work/out")"
fi

# stop leaves a live pidfile process; restart must wait until it is gone.
cat > "$bin/start-stop-daemon" <<'STUB'
#!/bin/sh
pidfile=
mode=
while [ $# -gt 0 ]; do
	case "$1" in
		-K) mode=stop ;;
		-S) mode=start ;;
		-p)
			shift
			pidfile=$1
			;;
	esac
	shift
done
if [ "$mode" = stop ]; then
	exit 0
fi
if [ "$mode" = start ]; then
	if [ -n "$pidfile" ] && [ -f "$pidfile" ]; then
		old=$(cat "$pidfile" 2>/dev/null || true)
		if [ -n "$old" ] && kill -0 "$old" 2>/dev/null; then
			echo "started while the old process was still running" >&2
			exit 1
		fi
	fi
	exit 0
fi
exit 0
STUB
chmod +x "$bin/start-stop-daemon"

sleep 30 &
oldpid=$!
printf '%s\n' "$oldpid" > "$PIDFILE"
(sleep 1; kill "$oldpid" 2>/dev/null || true; rm -f "$PIDFILE") &
if "$SCRIPT" restart > "$work/out" 2>&1; then
	ok "restart waits until the old rsyslog process is gone"
else
	bad "restart waits until the old rsyslog process is gone: $(cat "$work/out")"
fi
kill "$oldpid" 2>/dev/null || true

# A process that ignores the stop is killed, or two would run.
sh -c 'trap "" TERM; while :; do sleep 1; done' &
oldpid=$!
printf '%s\n' "$oldpid" > "$PIDFILE"
if "$SCRIPT" restart > "$work/out" 2>&1 && ! kill -0 "$oldpid" 2>/dev/null; then
	ok "restart kills an rsyslog that does not stop"
else
	bad "restart kills an rsyslog that does not stop: $(cat "$work/out")"
fi
kill -9 "$oldpid" 2>/dev/null || true

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
