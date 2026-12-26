#!/bin/bash
# Pass the patched rtl8365mb_main.c, after applying the net-dsa series.
set -euo pipefail
src=${1:?expected path to patched rtl8365mb_main.c}
work=$(mktemp -d)
trap 'rm -f "$work/callbacks.inc" "$work/test"; rmdir "$work"' EXIT
sed -n '/^static enum rtl8365mb_stp_state rtl8365mb_stp_value(/,/^}/p
        /^static void rtl8365mb_port_stp_state_set(/,/^}/p
        /^static int rtl8365mb_ab_.*(/,/^}/p
        /^static void rtl8365mb_lag_port_stp_state_set(/,/^}/p' "$src" > "$work/callbacks.inc"
gcc -Wall -Werror -g -fsanitize=undefined -I"$work" "$(dirname "$0")/active-backup.c" -o "$work/test"
"$work/test"
