# Updating and operations

How updates and restarts work on the BMC, and what to do when a board is stuck.
For first install and normal updates, start with the [README](../README.md).

## Other ways to update

With the image already on your computer:

```sh
scp firmware.tpu root@BMC:/mnt/sdcard/
ssh root@BMC "tpi firmware upload --file /mnt/sdcard/firmware.tpu --sha256 HASH"
ssh root@BMC reboot
```

Without the daemon, for example when the daemon is what you do not trust:

```sh
ssh root@BMC "/sbin/osupdate /mnt/sdcard/firmware.tpu"
ssh root@BMC reboot
```

`osupdate` does not check a checksum. [Verify the file](../README.md#verify-a-download)
first.

## What happens on the next boot

The first boot after an update is a trial. `/etc/init.d/S99postupdate` checks
that:

- the daemon answers on `https://127.0.0.1/`;
- the switch ports `node1` to `node4`, `ge0` and `ge1` exist (a cable is not
  needed);
- the board EEPROM can be read and the clock chip has a driver;
- the running version is the version that was staged;
- `/metrics` answers;
- the default gateway answers, if it answered before the update.

Only then does it rename the UBI volumes and make the new image permanent. If a
check fails, the board reboots. That is the whole rollback: nothing was renamed,
and the one-shot `nextboot` variable is already used up, so the board starts the
previous image.

The script writes its reasons to `/mnt/overlay/postupdate.log`. Both images
mount `/mnt/overlay`, so the log survives a rollback. `/var/log` is in RAM on
NAND and does not.

```sh
ssh root@BMC "cat /mnt/overlay/postupdate.log"
ssh root@BMC "sed -n 's/^VERSION=//p' /etc/os-release"   # what is running now
```

**An image installed by another firmware**, for example by the vendor's web
interface, has no staged note. The first boot accepts it without the version and
gateway checks, and says so in the log. The other checks still apply. After
that, a missing note means the staging did not finish, and the image is
rejected.

## Cancel a staged update

```sh
tpi firmware unstage                    # from your computer
ssh root@BMC "/sbin/osunstage"          # on the board, even if the daemon is down
```

The Firmware page has the same button, "Cancel staged update". The next boot
starts the firmware that is running now. The staged image stays in the spare
volume until the next install replaces it. Cancel is refused while an install is
still writing, and while a new image is on its trial boot.
`tpi firmware install --force` cancels and then installs.

## Staging: one at a time, in a fixed order

An upload in the web interface, `tpi firmware install`, `tpi-selfupdate` and
`osupdate` all take the same lock, `/run/firmware-stage.lock`. A second one is
told that an update is being staged. Wait. Do not cut the power.

The stager writes the image first, then the notes for the self-check, and sets
`nextboot` last. If the power fails before that, the board boots what it ran
before, and the notes are discarded. A trial boot with a note missing is
rejected.

## Reboots

A reboot of the BMC is normally a kexec: the next kernel starts without a reset
of the chip. The compute modules keep their power. `/sbin/kexec-reboot` does
this and logs to `/mnt/overlay/kexec-reboot.log`. `kexec-reboot check` says
whether a reboot now would be a kexec.

The kexec starts what U-Boot would start next:

| the BMC booted | `nextboot` | the kexec starts |
|---|---|---|
| normally, from the NAND | not set | the running firmware again |
| normally or on trial, from the NAND | set by this firmware's installer | the staged update, on trial |
| on trial | not set | `rootfs`: the old firmware after a rollback, the new one after it is accepted |

For a staged update it takes the kernel and device tree from the new image and
checks their hashes. It deletes `nextboot` right before the new kernel starts,
so a power cut during the trial still brings back the old firmware.

The reboot goes through U-Boot when something cannot be read or is not expected,
for example: safe mode, a `nextboot` set by other firmware, an unknown boot
script, a wrong hash, or a failed kexec. The log says which. The SD card
installer always reboots through U-Boot.

**On a v2.4 board** the BMC chip drives the node power, so any reboot through
U-Boot switches the modules off.

- The reboot into an update is run by the firmware that you replace. It is a
  kexec only from v2.62.0 on.
- The daemon of v2.65.0 and later also leaves running modules alone when it
  starts. An older one can switch them off and on again.
- We have no v2.4 board. A user measured that a module kept running through an
  update and other reboots. One earlier kexec into an update failed there. See
  [issue #199](https://github.com/excavador-turing/BMC-Firmware/issues/199).

Shut the modules down before an update until you have seen one keep them
running.

**A v2.5 board** keeps the modules powered through every BMC reboot. Its power
latch holds them across a reset.

To force one reboot through U-Boot, for example to boot from an SD card:

```sh
touch /run/nokexec && reboot
```

The flag covers this one reboot. On a v2.4 board it cuts the power of the
modules.

## Hardware watchdog

The BMC chip resets itself when nothing writes to `/dev/watchdog` for 16
seconds. `S03watchdog` does the writing, so a kernel panic or a hard hang ends
in a restart.

| board | default | why |
|---|---|---|
| v2.5, v2.5.1, v2.5.2 | on | the modules keep their power through the reset |
| v2.4 | off | the reset cuts the power of all four modules |

To choose yourself, write one line and restart the script. The file is kept
across updates.

```sh
echo WATCHDOG=on > /etc/default/watchdog     # or off, or auto
/etc/init.d/S03watchdog restart
/etc/init.d/S03watchdog status
```

The watchdog does not notice one service that died. It does not cover the first
seconds of a boot or the last seconds of a shutdown.

## When the board is stuck

A trial image that hangs before the self-check is not judged by it. On a v2.5
board the watchdog resets the board after 16 seconds, if `S03watchdog` has
already run. Otherwise cut the power. In both cases the image was never
accepted, so the board starts the previous one. Cutting the power also cuts the
power of the modules.

If that does not help, write a released `-sdcard-*.img` to an SD card, insert it
and power-cycle. The installer asks you to confirm: type `CONFIRM` on the serial
console, or press POWER, RESET or KEY1 three times. When it is done, remove the
card and power-cycle again.

The other recovery paths, including safe mode and booting from the card without
installing, are in
[Recover a bad flash](https://turingpi.xyz/guides/recover-a-bad-flash/).

**If you boot the NAND system by hand from U-Boot on an SD card:** attach UBI to
the `ubi` partition (`ubi part ubi`), never to `spi-nand0`. `ubi part spi-nand0`
attaches UBI to the whole chip, including the 1 MiB `boot` area with U-Boot and
SPL. UBI then overwrites them and the board no longer boots from the NAND. To
repair it, run the SD card installer again.
