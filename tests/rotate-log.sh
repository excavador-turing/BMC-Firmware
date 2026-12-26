#!/bin/sh
#
# Size rotation of one system-log file: /usr/sbin/rotate-log.
#
# rsyslog calls this when a file reaches 512 KiB. Two copies stay: .1 and .2.
#
# Run:  sh tests/rotate-log.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/usr/sbin/rotate-log}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
log="$work/syslog"

printf 'one\n' > "$log"
if "$SCRIPT" "$log" && [ ! -f "$log" ] && grep -q one "$log.1" && [ ! -f "$log.2" ]; then
	ok "the current file becomes .1"
else
	bad "the current file becomes .1"
fi

printf 'two\n' > "$log"
if "$SCRIPT" "$log" && grep -q two "$log.1" && grep -q one "$log.2"; then
	ok "the previous copy becomes .2"
else
	bad "the previous copy becomes .2"
fi

printf 'three\n' > "$log"
if "$SCRIPT" "$log" && grep -q three "$log.1" && grep -q two "$log.2" &&
	! grep -q one "$log.2"; then
	ok "the oldest copy is dropped"
else
	bad "the oldest copy is dropped"
fi

if ! "$SCRIPT" >/dev/null 2>&1; then
	ok "a missing file name is refused"
else
	bad "a missing file name is refused"
fi

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
