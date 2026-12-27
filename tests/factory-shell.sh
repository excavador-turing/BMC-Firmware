#!/bin/sh
#
# The factory card's scripts must run in the image's shell, checked offline.
#
# The image has BusyBox ash and no other shell. A script that asks for another
# one in its first line does not start at all, and the card tests nothing
# (#285). This reads and parses every script of the factory overlay; it runs
# none of them, because they switch power and write flash and EEPROM.
#
# Run:  sh tests/factory-shell.sh
#
# shellcheck disable=SC2015  # ok/bad never fail, so `A && ok || bad` is if/else
set -u
cd "$(dirname "$0")/.." || exit 1
UPPER=tp2bmc/board/tp2bmc/factory_overlay/upper
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

for script in "$UPPER"/factory/*.sh "$UPPER"/root/.profile "$UPPER"/etc/init.d/*; do
	[ -f "$script" ] || { bad "$script is missing"; continue; }
	name=${script#"$UPPER"/}

	grep -nw 'bash' "$script" && bad "$name names bash, which the image does not have" \
		|| ok "$name does not name bash"
	# `source x` searches PATH and, in ash, not the current directory.
	grep -nE '(^|[;&|({]|then|do|else)[[:space:]]*source[[:space:]]' "$script" \
		&& bad "$name uses source; write . ./file" \
		|| ok "$name does not use source"
	busybox ash -n "$script" && ok "$name parses in busybox ash" \
		|| bad "$name does not parse in busybox ash"
done

echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
