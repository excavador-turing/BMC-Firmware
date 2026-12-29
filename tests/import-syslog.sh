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
export SETTINGS="$work/syslog.json" COLLECTOR="$work/50-collector.conf"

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
	grep -q 'port="1514"' "$DROPIN" && grep -q 'protocol="udp"' "$DROPIN" &&
	grep -q 'queue.timeoutEnqueue="0"' "$DROPIN" &&
	grep -q 'queue.size="10000"' "$DROPIN" &&
	grep -q 'template="RSYSLOG_SyslogProtocol23Format"' "$DROPIN"; then
	ok "a hand-set -R becomes a UDP collector"
else
	bad "a hand-set -R becomes a UDP collector: $(cat "$DROPIN" 2>/dev/null)"
fi

# IPv6 in brackets, with and without a port. The drop-in writes the address
# without brackets, as bmcd does.
rm -f "$DROPIN"
printf 'SYSLOGD_ARGS="-R [2001:db8::1]:5514"\n' > "$DEFAULT"
if "$SCRIPT" && grep -q 'target="2001:db8::1"' "$DROPIN" &&
	grep -q 'port="5514"' "$DROPIN"; then
	ok "a hand-set IPv6 -R with a port is imported"
else
	bad "a hand-set IPv6 -R with a port is imported: $(cat "$DROPIN" 2>/dev/null)"
fi

rm -f "$DROPIN"
printf 'SYSLOGD_ARGS="-R [2001:db8::1]"\n' > "$DEFAULT"
if "$SCRIPT" && grep -q 'target="2001:db8::1"' "$DROPIN" &&
	grep -q 'port="514"' "$DROPIN"; then
	ok "a hand-set IPv6 -R without a port uses 514"
else
	bad "a hand-set IPv6 -R without a port uses 514: $(cat "$DROPIN" 2>/dev/null)"
fi

# Quoted -R without -L: the closing quote must not stay on the port.
rm -f "$DROPIN"
printf 'SYSLOGD_ARGS="-R 10.0.0.1:514"\n' > "$DEFAULT"
if "$SCRIPT" && grep -q 'target="10.0.0.1"' "$DROPIN" &&
	grep -q 'port="514"' "$DROPIN" && ! grep -q 'port="514""' "$DROPIN"; then
	ok "a quoted -R without -L drops the closing quote"
else
	bad "a quoted -R without -L drops the closing quote: $(cat "$DROPIN" 2>/dev/null)"
fi

# bmcd already owns the collector: do not write the hand-set file again.
rm -f "$DROPIN" "$SETTINGS" "$COLLECTOR"
printf 'SYSLOGD_ARGS="-R logs.example:514"\n' > "$DEFAULT"
printf '{}\n' > "$SETTINGS"
if "$SCRIPT" && [ ! -e "$DROPIN" ]; then
	ok "a collector bmcd already owns is not imported again"
else
	bad "a collector bmcd already owns is not imported again"
fi

rm -f "$DROPIN" "$SETTINGS" "$COLLECTOR"
printf 'SYSLOGD_ARGS="-R logs.example:514"\n' > "$DEFAULT"
printf 'action()\n' > "$COLLECTOR"
if "$SCRIPT" && [ ! -e "$DROPIN" ]; then
	ok "an existing bmcd collector file is left alone"
else
	bad "an existing bmcd collector file is left alone"
fi

# Existing drop-in is kept.
rm -f "$SETTINGS" "$COLLECTOR"
printf 'keep\n' > "$DROPIN"
printf 'SYSLOGD_ARGS="-R other.example:514"\n' > "$DEFAULT"
if "$SCRIPT" && grep -q keep "$DROPIN"; then
	ok "an existing collector file is not overwritten"
else
	bad "an existing collector file is not overwritten"
fi

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
