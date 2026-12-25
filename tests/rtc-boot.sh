#!/bin/sh
#
# The board's hardware clocks: /etc/init.d/S01rtc.
#
# It runs as root on every boot, before the network and before S94bmcd issues
# the board's certificate, so what matters is what it does NOT do: nothing at
# boot on a v2.4 board, which has no battery chip, and no kernel clock set from
# a chip that lost its battery or holds an impossible date.
#
# At shutdown it writes the SoC clock of a v2.4 board, and only of that board.
#
# A scratch /sys/class/rtc; stubs of date, hwclock and chronyc.
#
# Run:  sh tests/rtc-boot.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/etc/init.d/S01rtc}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
bin="$work/bin"
trace="$work/trace"
mkdir -p "$bin"

# `date -u +%s` answers STUB_NOW; every other call is traced.
cat > "$bin/date" <<'STUB'
#!/bin/sh
[ "$*" = '-u +%s' ] && { echo "$STUB_NOW"; exit 0; }
echo "date $*" >> "$STUB_TRACE"
STUB
cat > "$bin/hwclock" <<'STUB'
#!/bin/sh
echo "hwclock $*" >> "$STUB_TRACE"
[ -z "$STUB_HWCLOCK_FAIL" ] || { echo 'hwclock: cannot open' >&2; exit 1; }
STUB
# Not synchronised for the first STUB_UNSYNCED calls, then synchronised.
cat > "$bin/chronyc" <<'STUB'
#!/bin/sh
echo x >> "$STUB_TRACE.chronyc"
if [ "$(wc -l < "$STUB_TRACE.chronyc")" -le "$STUB_UNSYNCED" ]; then
	echo 'Leap status     : Not synchronised'
else
	echo 'Leap status     : Normal'
fi
STUB
chmod +x "$bin"/*

export SYS_RTC="$work/rtc" STUB_TRACE="$trace" STUB_UNSYNCED=0 SYNC_SLEEP=0
export STUB_NOW=0 STUB_HWCLOCK_FAIL=''
export DATE_BIN="$bin/date" HWCLOCK_BIN="$bin/hwclock" CHRONYC_BIN="$bin/chronyc"

# chip N NAME [SECONDS]: without SECONDS the time cannot be read, as when the
# PCF8563 driver sees the chip's low-voltage flag.
chip() {
	mkdir -p "$SYS_RTC/rtc$1"
	echo "$2" > "$SYS_RTC/rtc$1/name"
	[ -z "${3:-}" ] || echo "$3" > "$SYS_RTC/rtc$1/since_epoch"
}
reset() {
	rm -rf "$SYS_RTC" "$trace" "$trace.chronyc"
	mkdir -p "$SYS_RTC"
	: > "$trace"
	STUB_UNSYNCED=0
	STUB_NOW=0
	STUB_HWCLOCK_FAIL=''
}
# Sourced, so the script runs in the shell this suite runs in. The write-back is
# a background process; it inherits fd 3, so cat ends only when it is done.
boot() {
	(
		set -- start
		# shellcheck source=/dev/null
		. "$SCRIPT"
	) 3>&1 | cat > "$work/out"
}
# is DESCRIPTION EXPECTED: the trace is exactly EXPECTED, and nothing printed.
is() {
	boot
	if [ "$(cat "$trace")" = "$2" ] && [ ! -s "$work/out" ]; then
		ok "$1"
	else
		bad "$1: trace '$(cat "$trace")', output '$(cat "$work/out")'"
	fi
}
BATTERY='rtc-pcf8563 0-0051'
SOC='sun6i-rtc 7090000.rtc'
# 2026-12-19 01:02:51 UTC
GOOD=1797642171

echo "1. which chip"
reset
is 'no RTC at all: nothing is done' ''
reset; chip 0 "$SOC" "$GOOD"
is 'v2.4 (only the SoC clock): nothing is done' ''
reset; chip 0 "$BATTERY" "$GOOD"; chip 1 "$SOC" 5
is 'v2.5 (battery chip is rtc0): clock set, the kernel does the write-back' "date -u -s @$GOOD"
reset; chip 0 "$SOC" 5; chip 1 "$BATTERY" "$GOOD"
is 'battery chip is rtc1: clock set from it, and written back to it' \
	"date -u -s @$GOOD
hwclock --utc --systohc --rtc /dev/rtc1"

echo "2. a time that cannot be believed"
reset; chip 0 "$BATTERY"
is 'dead battery, the driver refuses the read: clock left alone' ''
reset; chip 0 "$BATTERY" 946684800
is 'dead battery, the chip says 2000: clock left alone' ''
reset; chip 0 "$BATTERY" 1640995199
is 'one second before 2022: clock left alone' ''
reset; chip 0 "$BATTERY" 1640995200
is '2022-01-01: accepted' 'date -u -s @1640995200'
reset; chip 0 "$BATTERY" 2147483647
is 'the last second the kernel accepts: accepted' 'date -u -s @2147483647'
reset; chip 0 "$BATTERY" 2147483648
is 'one second past it: clock left alone' ''
reset; chip 0 "$BATTERY" 4102444799
is '2099: clock left alone' ''
reset; chip 0 "$BATTERY" -5
is 'before 1970: clock left alone' ''

echo "3. the write-back to a chip that is not rtc0"
reset; chip 0 "$SOC" 5; chip 1 "$BATTERY"
is 'dead battery: the chip still gets the disciplined time' 'hwclock --utc --systohc --rtc /dev/rtc1'
reset; chip 0 "$SOC" 5; chip 1 "$BATTERY"; STUB_UNSYNCED=3
is 'waits until chrony is synchronised, then writes once' 'hwclock --utc --systohc --rtc /dev/rtc1'
[ "$(wc -l < "$trace.chronyc")" -eq 4 ] && ok 'asked chrony 4 times' || bad "asked chrony $(wc -l < "$trace.chronyc") times"
reset; chip 0 "$SOC" 5; chip 1 "$BATTERY"; STUB_UNSYNCED=1000
is 'never synchronised: gives up, the chip is not written' ''

# halts DESCRIPTION EXPECTED: `stop` exits 0, prints nothing, and the trace is
# exactly EXPECTED.
halts() {
	(
		set -- stop
		# shellcheck source=/dev/null
		. "$SCRIPT"
	) > "$work/out" 2>&1
	rc=$?
	if [ "$rc" -eq 0 ] && [ "$(cat "$trace")" = "$2" ] && [ ! -s "$work/out" ]; then
		ok "$1"
	else
		bad "$1: exit $rc, trace '$(cat "$trace")', output '$(cat "$work/out")'"
	fi
}
WRITE0='hwclock --utc --systohc --rtc /dev/rtc0'

echo "4. shutdown: the SoC clock of a board without a battery chip"
reset; chip 0 "$SOC"; STUB_NOW=$GOOD
halts 'v2.4: the kernel time is written to the SoC clock' "$WRITE0"
reset; chip 0 'rtc-other 1-0068'; chip 1 "$SOC"; STUB_NOW=$GOOD
halts 'found by name, not by number' 'hwclock --utc --systohc --rtc /dev/rtc1'
reset; chip 0 "$BATTERY" "$GOOD"; chip 1 "$SOC"; STUB_NOW=$GOOD
halts 'v2.5: nothing is written' ''
reset; chip 0 "$SOC"; chip 1 "$BATTERY"; STUB_NOW=$GOOD
halts 'battery chip is rtc1: nothing is written' ''
reset; STUB_NOW=$GOOD
halts 'no RTC at all: nothing is done' ''
reset; chip 0 "$SOC"; STUB_NOW=100
halts 'a board at 1970: not written' ''
reset; chip 0 "$SOC"; STUB_NOW=2147483648
halts 'past 2038-01-19: not written' ''
reset; chip 0 "$SOC"; STUB_NOW=''
halts 'date gives nothing: not written' ''
reset; chip 0 "$SOC"; STUB_NOW=$GOOD; STUB_HWCLOCK_FAIL=1
halts 'hwclock fails: still exit 0' "$WRITE0"
reset; chip 0 "$SOC"; STUB_NOW=$GOOD; HWCLOCK_BIN="$bin/missing"
halts 'no hwclock: still exit 0' ''
HWCLOCK_BIN="$bin/hwclock"

echo
printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
