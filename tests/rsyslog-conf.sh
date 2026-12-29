#!/bin/sh
#
# Parse the board's rsyslog configuration.
#
# rsyslogd -N1 loads the file and exits. A typo here would leave the board
# without a system log, which is only seen after a flash.
#
# Then it runs the configuration with a collector, and checks that login lines
# (authpriv) and bmcd lines (local0) reach that collector.
#
# Run:  sh tests/rsyslog-conf.sh
#
set -eu

conf=${CONF:-tp2bmc/board/tp2bmc/overlay/etc/rsyslog.conf}

if ! command -v rsyslogd >/dev/null 2>&1; then
	echo "rsyslogd is not installed" >&2
	exit 1
fi

# -N1 still wants a work directory. The board
# paths are absolute, so check a copy whose paths point at a scratch tree
# when we are not root on the board.
work=$(mktemp -d)
pids=
cleanup() {
	# shellcheck disable=SC2086 # a list of numbers
	[ -z "$pids" ] || kill $pids 2>/dev/null || true
	rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 1' INT TERM
mkdir -p "$work/run" "$work/log" "$work/rsyslog.d" "$work/sbin"
cp tp2bmc/board/tp2bmc/overlay/usr/sbin/rotate-log "$work/sbin/rotate-log"
chmod 755 "$work/sbin/rotate-log"

sed \
	-e "s|/run/rsyslog|$work/run|g" \
	-e "s|/var/log|$work/log|g" \
	-e "s|/usr/sbin/rotate-log|$work/sbin/rotate-log|g" \
	-e "s|/etc/rsyslog.d|$work/rsyslog.d|g" \
	"$conf" > "$work/rsyslog.conf"

rsyslogd -N1 -f "$work/rsyslog.conf"
echo "rsyslog.conf parsed"

# The include must run before the stop rules, or a collector never sees
# auth, authpriv or local0.
etc_include=$(grep -n 'include(file="/etc/rsyslog.d/\*.conf"' "$conf" | head -n 1 | cut -d: -f1)
first_stop=$(grep -n '^[[:space:]]*stop$' "$conf" | head -n 1 | cut -d: -f1)
if [ -z "$etc_include" ] || [ -z "$first_stop" ]; then
	echo "rsyslog.conf is missing the include or a stop" >&2
	exit 1
fi
if [ "$etc_include" -ge "$first_stop" ]; then
	echo "the collector include must appear before the stop rules" >&2
	exit 1
fi
echo "the collector include runs before stop"

# The collector: a second rsyslogd on a local UDP port. The board's own import
# script writes the file that forwards to it.
port=15514
cat > "$work/collector.conf" <<EOF
global(workDirectory="$work/collector")
module(load="imudp")
input(type="imudp" address="127.0.0.1" port="$port")
action(type="omfile" file="$work/received")
EOF
mkdir -p "$work/collector"
printf 'SYSLOGD_ARGS="-R 127.0.0.1:%s"\n' "$port" > "$work/syslogd"
DEFAULT="$work/syslogd" DROPIN="$work/rsyslog.d/50-hand-set.conf" \
	SETTINGS="$work/none" COLLECTOR="$work/none" \
	sh tp2bmc/board/tp2bmc/overlay/usr/sbin/import-syslog-collector

# A socket of its own instead of /dev/log, and no kernel log: this machine has
# a logger already.
sed \
	-e "s|^module(load=\"imuxsock\")|module(load=\"imuxsock\" SysSock.Use=\"off\")\ninput(type=\"imuxsock\" Socket=\"$work/dev-log\")|" \
	-e '/^module(load="imklog"/d' \
	"$work/rsyslog.conf" > "$work/running.conf"

rsyslogd -n -f "$work/collector.conf" -i "$work/collector.pid" &
pids="$!"
rsyslogd -n -f "$work/running.conf" -i "$work/board.pid" &
pids="$pids $!"

n=0
while [ ! -S "$work/dev-log" ] || [ ! -f "$work/collector.pid" ]; do
	n=$((n + 1))
	[ "$n" -le 20 ] || { echo "rsyslogd did not start" >&2; exit 1; }
	sleep 1
done
sleep 1
logger -u "$work/dev-log" -p authpriv.info -t login "a login line"
logger -u "$work/dev-log" -p local0.info -t bmcd "a bmcd line"

for line in "a login line" "a bmcd line"; do
	n=0
	until grep -q "$line" "$work/received" 2>/dev/null; do
		n=$((n + 1))
		[ "$n" -le 10 ] || { echo "the collector did not receive: $line" >&2; exit 1; }
		sleep 1
	done
	[ "$(grep -c "$line" "$work/received")" = 1 ] ||
		{ echo "the collector received more than once: $line" >&2; exit 1; }
	echo "the collector received: $line"
done

# RFC 5424 carries the year. The local files keep the Debian form.
if grep -qE '202[0-9]-' "$work/received"; then
	echo "the collector received an RFC 5424 timestamp"
else
	echo "the collector did not receive an RFC 5424 timestamp" >&2
	cat "$work/received" >&2
	exit 1
fi
