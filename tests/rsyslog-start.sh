#!/bin/sh
#
# rsyslog's work directories at start: /etc/init.d/S01rsyslogd.
#
# /run is a tmpfs, so the directories named by /etc/rsyslog.conf are gone
# after every boot. rsyslogd -N1 refuses a missing work directory, and bmcd
# treats that refusal as a bad collector file. The start script has to
# create them before the daemon, and before a later check, runs.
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
export RUN_D="$work/rsyslog.d"
export IMPORT="$work/import"
printf '#!/bin/sh\nexit 0\n' > "$IMPORT"
chmod +x "$IMPORT"

rm -rf "$WORK" "$RUN_D"
if "$SCRIPT" start > "$work/out" 2>&1 && [ -d "$WORK" ] && [ -d "$RUN_D" ]; then
	ok "start creates the rsyslog work directories"
else
	bad "start creates the rsyslog work directories: $(cat "$work/out")"
fi

rm -rf "$WORK" "$RUN_D"
if "$SCRIPT" restart > "$work/out" 2>&1 && [ -d "$WORK" ] && [ -d "$RUN_D" ]; then
	ok "restart creates the rsyslog work directories again"
else
	bad "restart creates the rsyslog work directories again: $(cat "$work/out")"
fi

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
