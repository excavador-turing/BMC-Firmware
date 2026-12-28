#!/bin/sh
#
# Parse the board's rsyslog configuration.
#
# rsyslogd -N1 loads the file and exits. A typo here would leave the board
# without a system log, which is only seen after a flash.
#
# Run:  sh tests/rsyslog-conf.sh
#
set -eu

conf=${CONF:-tp2bmc/board/tp2bmc/overlay/etc/rsyslog.conf}

if ! command -v rsyslogd >/dev/null 2>&1; then
	echo "rsyslogd is not installed" >&2
	exit 1
fi

# -N1 still wants a work directory and the drop-in directory. The board
# paths are absolute, so check a copy whose paths point at a scratch tree
# when we are not root on the board.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
mkdir -p "$work/run" "$work/log" "$work/rsyslog.d" "$work/sbin"
cp tp2bmc/board/tp2bmc/overlay/usr/sbin/rotate-log "$work/sbin/rotate-log"
chmod 755 "$work/sbin/rotate-log"

sed \
	-e "s|/run/rsyslog.d|$work/run.d|g" \
	-e "s|/run/rsyslog|$work/run|g" \
	-e "s|/var/log|$work/log|g" \
	-e "s|/usr/sbin/rotate-log|$work/sbin/rotate-log|g" \
	-e "s|/etc/rsyslog.d|$work/rsyslog.d|g" \
	"$conf" > "$work/rsyslog.conf"

rsyslogd -N1 -f "$work/rsyslog.conf"
echo "rsyslog.conf parsed"

# Includes must run before the stop rules, or a collector never sees
# auth, authpriv or local0.
etc_include=$(grep -n 'include(file="/etc/rsyslog.d/\*.conf"' "$conf" | head -n 1 | cut -d: -f1)
run_include=$(grep -n 'include(file="/run/rsyslog.d/\*.conf"' "$conf" | head -n 1 | cut -d: -f1)
first_stop=$(grep -n '^[[:space:]]*stop$' "$conf" | head -n 1 | cut -d: -f1)
if [ -z "$etc_include" ] || [ -z "$run_include" ] || [ -z "$first_stop" ]; then
	echo "rsyslog.conf is missing an include or a stop" >&2
	exit 1
fi
if [ "$etc_include" -ge "$first_stop" ] || [ "$run_include" -ge "$first_stop" ]; then
	echo "collector includes must appear before the stop rules" >&2
	exit 1
fi
echo "collector includes run before stop"
