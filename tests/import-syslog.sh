#!/bin/sh
#
# Take over a hand-set -R from /etc/default/syslogd.
#
# Run:  sh tests/import-syslog.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/usr/sbin/import-syslog-collector}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM

export DEFAULT="$work/syslogd" DROPIN="$work/50-hand-set.conf"

# No file: nothing written.
rm -f "$DEFAULT" "$DROPIN"
if "$SCRIPT" && [ ! -e "$DROPIN" ]; then
	ok "a missing defaults file writes nothing"
else
	bad "a missing defaults file writes nothing"
fi

# Unset -R: nothing written.
printf '# SYSLOGD_ARGS="-R logs.example:514"\n' > "$DEFAULT"
if "$SCRIPT" && [ ! -e "$DROPIN" ]; then
	ok "a commented -R is left alone"
else
	bad "a commented -R is left alone"
fi

printf 'SYSLOGD_ARGS="-R logs.example:1514 -L"\n' > "$DEFAULT"
if "$SCRIPT" && grep -q 'target="logs.example"' "$DROPIN" &&
	grep -q 'port="1514"' "$DROPIN" && grep -q 'protocol="udp"' "$DROPIN"; then
	ok "a hand-set -R becomes a UDP collector"
else
	bad "a hand-set -R becomes a UDP collector: $(cat "$DROPIN" 2>/dev/null)"
fi

# Existing drop-in is kept.
printf 'keep\n' > "$DROPIN"
printf 'SYSLOGD_ARGS="-R other.example:514"\n' > "$DEFAULT"
if "$SCRIPT" && grep -q keep "$DROPIN"; then
	ok "an existing collector file is not overwritten"
else
	bad "an existing collector file is not overwritten"
fi

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
