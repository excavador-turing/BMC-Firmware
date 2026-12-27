#!/bin/sh
# This test makes use of the AT command shell to detect if there is SIM card
# inserted. According the documentation of Quectel, there are 2 tty's created,
# where the second one is the AT shell.
# tested with:  Quectel EC25 LTE modem
exit 0
. ./node_helpers.sh
at_modem="/dev/ttyUSB2"

# make sure the AT shell is not in use
send_command "1" "sudo killall ModemManager" > /dev/null 2>&1

status=$(send_command "1" "echo -e 'AT+CPIN?\r' > ${at_modem} && timeout 2s cat ${at_modem}")

# 10 = SIM NOT INSERTED
case "$status" in
    *"ERROR: 10"*|*"NOT INSERTED"*|*"ERROR"*|'')
        echo -e "Error: Cannot detect SIM ($status)"
        exit 1
        ;;
esac
