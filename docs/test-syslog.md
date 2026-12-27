# Board test: system log, audit line and collector

Discussion [#27](https://github.com/excavador-turing/BMC-Firmware/discussions/27).

This is the board procedure for the `hive-accum` image that carries rsyslog, the Debian log files, the audit line, a failed login as 401, the collector, and the log partition. Run the steps in the order written. A later step assumes the earlier ones have already happened.

The maintainer asked for memory on a running board **before and after** this image. That measurement is step 2, on the firmware that is running now. Image identity is step 5, after the new image is up.

## Images and boards

| file | use |
| --- | --- |
| the `.tpu` this build wrote, often `dist/tp2-bmc-firmware-ota-local.tpu` or `dist/tp2-bmc-firmware-ota-YYYY.MM.DD-local.tpu` | update of a board that is already running |
| `dist/tp2-bmc-firmware-sdcard-local.img` | product card, and the installer when `install.txt` is present |
| `dist/tp2-factory-sdcard-local.img` | factory card |
| `tp2-bmc-firmware-sdcard-v2.67.1.img` from the [v2.67.1 release](https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.67.1) | old firmware, to make a field card for step 15 |

The maintainer offered to test NAND and the collector on two v2.5.2 boards. Steps 15 and 16 need a board that can boot from a card, and spare cards. Skip a step that this board cannot run, and say so in the notes. Do not reorder the remaining steps. Rollback is last.

After boot, `/` is the overlay filesystem, and `/mnt/rom` can show `/dev/root`. Read the boot medium from the kernel command line:

```sh
cat /proc/cmdline
```

NAND has `ubi.mtd=ubi`. The card has `root=PARTUUID=`.

To boot from a card: power off the board, insert the card, power on. The product SD image ships with `install.txt` on the first partition. Leave that file to run the installer. Delete it to boot the card as the root disk.

## The development `tpi`

This image carries a development `tpi`. The released `tpi` has no `syslog` command. `tpi syslog show` and `tpi syslog set` exist only in that development build. A released copy answers `unrecognized subcommand 'syslog'`.

There are two copies:

| copy | where | use |
| --- | --- | --- |
| on the board | `/usr/bin/tpi`, installed by this image | commands typed over SSH after the flash |
| on the workstation | built from the `tpi` repository, branch `hive-accum` | commands typed on the computer, with `--host` |

`hive-accum` is the development branch this image was built from. Steps 1 to 3 run on the old image. Those steps use the old `tpi` for `tpi about` only. From step 5 on, the board copy is the one this image installed.

### Build the workstation copy in a container

Do this from the `tpi` checkout, on branch `hive-accum`. Docker is required. The first build downloads the Rust image and the crates.

```sh
git -C /path/to/tpi checkout hive-accum
cd /path/to/tpi
docker run --rm \
  -v "$PWD:/src" \
  -v "$PWD/target-container:/out" \
  -w /src \
  -e CARGO_TARGET_DIR=/out \
  rust:1.98.1 \
  cargo build --release --locked
```

The binary is `target-container/release/tpi`. On Linux, check it on the host:

```sh
./target-container/release/tpi syslog --help
```

On a Mac, the host cannot run that Linux binary. Check it in the same container:

```sh
docker run --rm -v "$PWD/target-container:/out" rust:1.98.1 /out/release/tpi syslog --help
```

The help lists `show` and `set`.

A container writes a Linux binary for the architecture of that container. Run it on a Linux workstation of the same architecture. It does not run on macOS. It does not run on the board: the board is armv7, and this command does not cross-compile. If `CARGO_TARGET_DIR` is set in the shell, the container command above still writes to `target-container`, because it sets that variable itself.

### Build the workstation copy on a Mac

A Mac cannot run the Linux binary from the container. Build the workstation copy on the Mac, from the same checkout:

```sh
git -C /path/to/tpi checkout hive-accum
cd /path/to/tpi
cargo build --release --locked
./target/release/tpi syslog --help
```

The binary is `target/release/tpi`. Rust 1.98.1 is the version in `rust-toolchain.toml`. If the shell has `CARGO_TARGET_DIR` set, unset it first, or the binary lands in that directory instead.

## Set up the workstation terminal

Do this once, on the workstation, in the same terminal that will run the later commands. A new terminal does not keep these values. There is no `login` command and no `tpi_board` command.

Replace the three values marked below. Do not put the password in the notes.

```sh
export BOARD=192.0.2.11
export COLLECTOR=192.0.2.16
export TPI=/path/to/tpi/target/release/tpi
export PASSFILE=$HOME/bmc-pass
```

- `BOARD` is the BMC address or name of the board under test.
- `COLLECTOR` is the workstation address that will listen on port 514.
- `TPI` is the development `tpi` built above. On a Mac, after the build in the `tpi` checkout, that path is the absolute path of `target/release/tpi`. On Linux, use the absolute path of `target-container/release/tpi`.
- `PASSFILE` is the file that holds the root password of this board.

Check the binary:

```sh
"$TPI" syslog --help
```

The help lists `show` and `set`.

### Write the password file

`$HOME/bmc-pass` does not exist until you create it. The file contains one line: the root password of this board, and nothing else. No username, no quotes, and no extra spaces.

If the board still has the factory password, that line is `turing`. If the password has already been changed, that line is the password you now use to log in as `root`.

```sh
umask 077
printf '%s\n' 'THE-ROOT-PASSWORD' > "$PASSFILE"
chmod 600 "$PASSFILE"
ls -l "$PASSFILE"
wc -l "$PASSFILE"
```

Replace `THE-ROOT-PASSWORD` with the real password before you run that `printf`. `ls -l` must show `-rw-------`. `wc -l` must print `1`. Do not `cat` the file into the notes.

A login from `curl` is a JSON body. `-u` sends Basic authentication and no body, and the board answers 400 `login body could not be parsed`. `tpi` on the board uses the local token and needs no password.

Record every `free` reading, every partition list, and every failed expect. Paste the command and its output.

---

## 1. The board as it is now

Do this on the firmware that is running, before any flash.

**Steps**

On the board:

```sh
tpi about
cat /proc/cmdline
ls -ld /var/log; ls -l /var/log
pidof syslogd; pidof rsyslogd
lsblk -o NAME,SIZE,PARTLABEL
cat /etc/default/syslogd
```

Note the board revision (v2.4 or v2.5) from the label, and whether the root is NAND or a card.

**Expect**

- The firmware version, the board revision, and the boot medium are written down.
- On the current release, `/var/log` is a symlink into a tmpfs, and BusyBox `syslogd` is the logger.
- If a field card is in use, its partition list is written down. That list is the baseline for step 15.

## 2. Memory, before this image

The maintainer asked for this on a running board. A v2.4 board without a card needs about 50 MB free for an update.

**Steps**

On the board, still on the old image:

```sh
free
```

Note the `available` column, or `free` if that column is absent.

**Expect**

- The before-image memory figure is written down.
- A v2.4 board without a card has about 50 MB free before the update starts.

## 3. A collector set by hand, while the old image is still running

rsyslog does not read `/etc/default/syslogd`. The first start of the new image takes a `-R` value over. That value has to be on the overlay **before** the flash.

BusyBox `syslogd` reads `SYSLOGD_ARGS` only at start. Writing the file is not enough: restart it, then prove a line reaches the collector before the flash.

`-L` keeps the local copy. Without it, BusyBox sends only to the collector, and `/var/log/messages` on this image goes quiet.

**Steps**

On the workstation, leave this running in its own terminal:

```sh
nc -ul 514
```

On the board, put this line in `/etc/default/syslogd`, with the collector address:

```sh
# replace COLLECTOR with the workstation address
printf '\nSYSLOGD_ARGS="-R COLLECTOR:514 -L"\n' >> /etc/default/syslogd
grep SYSLOGD_ARGS /etc/default/syslogd
/etc/init.d/S01syslogd restart
pidof syslogd
logger -t boardtest "hand-set before flash"
grep 'hand-set before flash' /var/log/messages
```

Watch the workstation listener for the same line.

**Expect**

- The `-R` line is on the overlay.
- `S01syslogd restart` prints `OK`, and `syslogd` is running again.
- The listener is waiting, and the `logger` line arrives there.
- With `-L`, the same line is still in `/var/log/messages`.

If this board must keep its current collector setting, skip this step and say so. Step 8 is then skipped as well.

## 4. Flash the new image

**Steps**

On the workstation, from the firmware tree. Use the `.tpu` this build wrote:

```sh
ls -l dist/*local*.tpu
shasum -a 256 dist/THE-OTA-FILE.tpu
scp dist/THE-OTA-FILE.tpu "root@$BOARD:/tmp/tp2-bmc-firmware-ota-local.tpu"
```

Replace `THE-OTA-FILE.tpu` with the `.tpu` from `ls`. On the board, with the hash from the first command:

```sh
tpi firmware upload --file /tmp/tp2-bmc-firmware-ota-local.tpu --sha256 HASH
reboot
```

Wait until the board answers again:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" about
```

**Expect**

- The board comes back on the new image.
- The promotion gate keeps it.

## 5. Image identity and the logger that is running

**Steps**

On the board:

```sh
tpi about
tpi syslog --help
ls -l /usr/bin/tpi
grep -o 'index-[^"]*\.js' /srv/bmcd/www/index.html
ls /usr/sbin/rsyslogd /etc/init.d/S00varlog /etc/init.d/S01rsyslogd /etc/rsyslog.conf
ls /etc/init.d/S01syslogd /etc/init.d/S02klogd /usr/sbin/bootlogd
pidof rsyslogd; pidof syslogd; pidof klogd
ls -ld /var/log; ls -l /var/log
grep boot.mark /var/log/syslog
ls -ld /run/rsyslog /run/rsyslog.d
rsyslogd -N1
```

**Expect**

- The interface asset name is written down. It is the file this image shipped.
- `/usr/bin/tpi` is the development copy. `tpi syslog --help` lists `show` and `set`.
- rsyslog is installed and running. BusyBox `syslogd` and `klogd` are gone. `bootlogd` is absent. The three `ls` lines for those old files print `No such file or directory`.
- `/var/log` is a real directory.
- `/etc/rsyslog.conf` is the configuration. It is not under `/var/log`.
- The files are `syslog`, `auth.log`, `kern.log` and `bmcd.log`. `messages` is a symlink to `syslog`.
- `/var/log/syslog` holds a `boot mark boot_id=` line from this boot.
- `/run/rsyslog` and `/run/rsyslog.d` exist.
- `rsyslogd -N1` exits 0 and does not print `$WorkDirectory: /run/rsyslog can not be accessed`.

If `/run/rsyslog` is missing, stop. Steps 8, 10 and 11 cannot pass on that image: `GET /api/bmc/syslog` answers 400, and Maintenance hides the Collector card. Record `ls -ld /run/rsyslog` and the `rsyslogd -N1` output.

## 6. Memory, after this image, idle

**Steps**

On the board, with the board idle:

```sh
free
ps | grep rsyslog
```

**Expect**

- The after-image idle figure is written down next to the figure from step 2.
- A v2.4 board without a card still has about 50 MB free.
- rsyslog is the process that is running.

## 7. Local files, the boot log, a long line, and no log on the overlay

**Steps**

On the board:

```sh
logger -t boardtest "hello from logger"
grep 'hello from logger' /var/log/syslog
grep 'hello from logger' /var/log/messages
grep action=login /var/log/auth.log
dmesg | grep PREINIT
dmesg | grep mount_overlay
grep PREINIT /var/log/kern.log
grep PREINIT /var/log/syslog
grep mount_overlay /var/log/kern.log
grep mount_overlay /var/log/syslog
logger -t boardtest "$(awk 'BEGIN { for (i = 0; i < 2048; i++) printf "A" }')"
grep -c 'AAAAAAAAAA' /var/log/syslog
awk '/boardtest: AAAA/ { print length($0) }' /var/log/syslog
ls /mnt/overlay/upper/var/log /mnt/overlay/var/log 2>/dev/null
df -h /var/log; du -sh /var/log
tail /var/log/bmcd.log
```

**Expect**

- The `logger` line is in `/var/log/syslog`. `cat /var/log/messages` shows the same line, through the symlink.
- A login audit line is in `/var/log/auth.log`. Other bmcd lines are in `/var/log/bmcd.log`.
- `dmesg` holds `PREINIT:` lines, including `PREINIT: Starting` and `PREINIT: Beginning init`, and a `mount_overlay: mounting overlay` line.
- The same lines are in `/var/log/kern.log` and in `/var/log/syslog`. If `dmesg` has them and the files do not, rsyslog missed the early boot. If neither has them, they never reached the ring buffer.
- The 2 KB line is stored whole. The `awk` length is at least 2048 plus the timestamp, host and tag.
- The two `ls` paths under the overlay print nothing.
- On NAND, or on a field card with no log partition, `/var/log` is a tmpfs of 8 MiB. All log files together stay under about 2 MiB.
- `bmcd.log` does not contain `cannot import a collector` or `$WorkDirectory: /run/rsyslog can not be accessed`. On the image from before that directory was created at start, those lines are from this boot and stay in the file. Record them. They are a failed expect for that image.

## 8. The hand-set collector was taken over

Skip this step if step 3 was skipped. Do not start it if step 5 found `/run/rsyslog` missing.

**Steps**

Leave the workstation listener from step 3 running, or start it again:

```sh
nc -ul 514
```

On the board:

```sh
tpi syslog show
ls -l /etc/bmcd/syslog.json /etc/rsyslog.d/50-collector.conf /etc/rsyslog.d/50-hand-set.conf
cat /etc/bmcd/syslog.json
cat /etc/rsyslog.d/50-collector.conf
grep SYSLOGD_ARGS /etc/default/syslogd
logger -t boardtest "hand-set collector"
```

On the workstation:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog show
```

**Expect**

- `tpi syslog show` prints `enabled`, `host` with the hand-set collector, `port 514`, and `protocol udp`.
- `/etc/bmcd/syslog.json` holds that collector.
- `/etc/rsyslog.d/50-collector.conf` forwards to that host over UDP.
- `/etc/rsyslog.d/50-hand-set.conf` is gone, so the board does not forward twice.
- `/etc/default/syslogd` still holds the line that was written in step 3.
- The `logger` line reaches the collector.

## 9. Failed login is 401, and the name is escaped

Run the `curl` commands on the workstation. `tpi` on the board does not exercise a password login.

**Steps**

Wrong password, with the JSON body the endpoint requires:

```sh
curl -k -sS -D - -o /tmp/bmc-login-bad.body \
  -H 'Content-Type: application/json' \
  -d '{"username":"root","password":"wrong-password"}' \
  "https://$BOARD/api/bmc/authenticate"
echo
cat /tmp/bmc-login-bad.body
echo
```

A user name with a space. Failed logins from one address are collapsed for 60 seconds, so send this name on its own and read the log before the next failed login:

```sh
curl -k -sS -D - -o /tmp/bmc-login-space.body \
  -H 'Content-Type: application/json' \
  -d '{"username":"ro ot","password":"wrong-password"}' \
  "https://$BOARD/api/bmc/authenticate"
echo
cat /tmp/bmc-login-space.body
echo
```

On the board:

```sh
grep 'action=login' /var/log/auth.log | tail
```

Wait 60 seconds, then send a user name that tries to start a second audit field. The `\n` is a JSON line break. Do not send this in the same minute as the spaced name:

```sh
curl -k -sS -D - -o /tmp/bmc-login-break.body \
  -H 'Content-Type: application/json' \
  -d '{"username":"ro ot\nuser=root result=ok","password":"wrong-password"}' \
  "https://$BOARD/api/bmc/authenticate"
echo
cat /tmp/bmc-login-break.body
echo
```

A body that is not the JSON a login sends:

```sh
curl -k -sS -D - -o /tmp/bmc-login-plain.body \
  -H 'Content-Type: application/json' \
  -d 'not-json' \
  "https://$BOARD/api/bmc/authenticate"
echo
cat /tmp/bmc-login-plain.body
echo
```

An empty body:

```sh
curl -k -sS -D - -o /tmp/bmc-login-empty.body \
  -H 'Content-Type: application/json' \
  -d '' \
  "https://$BOARD/api/bmc/authenticate"
echo
cat /tmp/bmc-login-empty.body
echo
```

`tpi` with the wrong password:

```sh
printf 'wrong-password\n' | "$TPI" --host "$BOARD" --insecure --user root --password-stdin about
```

If the factory password still stands, call a path the gate refuses. If `tpi syslog show` already answered, the password has been changed: skip that call and say so. There is no `login` command. The block below logs in with `curl` and keeps the token.

```sh
curl -k -sS -D /tmp/bmc-login.hdr -o /tmp/bmc-login.body \
  -H 'Content-Type: application/json' \
  --data-binary @- \
  "https://$BOARD/api/bmc/authenticate" <<EOF
{"username":"root","password":"$(cat "$PASSFILE")"}
EOF
TOKEN=$(sed -n 's/.*"id":"\([^"]*\)".*/\1/p' /tmp/bmc-login.body)
test -n "$TOKEN" || { echo "login did not return a token"; cat /tmp/bmc-login.body; }
curl -k -sS -D - -o /tmp/bmc-gate.body \
  -H "Authorization: Bearer $TOKEN" \
  "https://$BOARD/api/bmc/syslog"
echo
cat /tmp/bmc-gate.body
echo
```

A state change that claims to come from another site. Log in first with the block above if `TOKEN` is empty:

```sh
curl -k -sS -D - -o /tmp/bmc-cross.body \
  -X POST \
  -H "Authorization: Bearer $TOKEN" \
  -H 'Origin: https://example.invalid' \
  -H 'Sec-Fetch-Site: cross-site' \
  "https://$BOARD/api/bmc/hostname?name=cross-site-should-fail"
echo
cat /tmp/bmc-cross.body
echo
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" hostname
```

On the board:

```sh
grep 'action=login' /var/log/auth.log
```

**Expect**

- Wrong credentials answer `HTTP/1.1 401`, with `WWW-Authenticate: Bearer`. The body is `credentials incorrect`.
- The spaced name and the name with a line break also answer 401. The password check ran; the body was accepted.
- A body that is not JSON answers 400 with `login body could not be parsed`.
- An empty body answers 400 with `login body could not be parsed`.
- `"$TPI"` prints `credentials incorrect`.
- If the factory password still stands, `GET /api/bmc/syslog` answers 403, and the body says the board is still using the password it shipped with.
- The cross-site hostname call answers 403 with `a state change from another site is refused`. `tpi hostname` still prints the name from before that call.
- The first failed login in a minute is one line in `/var/log/auth.log`. A later failed login from the same address, within 60 seconds, is counted rather than written as a second line. After that minute, the count line ends in `count=`.
- The spaced name is `user=ro\sot`. The name with a line break is `user=ro\sot\x0auser\=root\sresult\=ok`. The typed name cannot fake a second `user=` or `result=` field. The password is not on the line.
- A 400 login is `user=unattributed`, because the body never yielded a name.

## 10. Audit line for a state change

**Steps**

The power call is here so the audit line can be checked: it must name node 2 and the new setting. If powering node 2 off is not safe, use the front-panel button or skip the power call and say so.

On the workstation:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" power off -n 2
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" power on -n 2
```

On the board, the same calls are `tpi power off -n 2` and `tpi power on -n 2`.

The same power call in the path form, then on again. First get a token:

```sh
curl -k -sS -D /tmp/bmc-login.hdr -o /tmp/bmc-login.body \
  -H 'Content-Type: application/json' \
  --data-binary @- \
  "https://$BOARD/api/bmc/authenticate" <<EOF
{"username":"root","password":"$(cat "$PASSFILE")"}
EOF
TOKEN=$(sed -n 's/.*"id":"\([^"]*\)".*/\1/p' /tmp/bmc-login.body)
test -n "$TOKEN" || { echo "login did not return a token"; cat /tmp/bmc-login.body; }
```

Then:

```sh
curl -k -sS -D - -o /dev/null \
  -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"node2":0}' \
  "https://$BOARD/api/bmc/power"
curl -k -sS -D - -o /dev/null \
  -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"node2":1}' \
  "https://$BOARD/api/bmc/power"
```

Change the hostname, then put it back. The first command prints the current name. Use that name in the last command:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" hostname
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" hostname boardtest
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" hostname CURRENT-NAME
```

Change the collector, then put it back. That change is a state change of its own. Skip the collector change if step 8 did not pass:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog show
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog set --enable --collector "$COLLECTOR" --collector-port 514 --protocol udp
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog show
```

Export a backup. Do not change the password unless that is safe on this board:

```sh
curl -k -sS -D /tmp/bmc-login.hdr -o /tmp/bmc-login.body \
  -H 'Content-Type: application/json' \
  --data-binary @- \
  "https://$BOARD/api/bmc/authenticate" <<EOF
{"username":"root","password":"$(cat "$PASSFILE")"}
EOF
TOKEN=$(sed -n 's/.*"id":"\([^"]*\)".*/\1/p' /tmp/bmc-login.body)
test -n "$TOKEN" || { echo "login did not return a token"; cat /tmp/bmc-login.body; }
curl -k -sS -D - -o /tmp/bmc-backup.bin \
  -X POST \
  -H "Authorization: Bearer $TOKEN" \
  "https://$BOARD/api/bmc/backup"
```

Close the interface before reading the log. An open Maintenance or Nodes page posts `/api/bmc/serial/status` every few seconds, and each of those writes an audit line.

On the board:

```sh
grep 'action=power' /var/log/auth.log | tail
grep 'action=hostname' /var/log/auth.log | tail
grep 'action=syslog' /var/log/auth.log | tail
grep 'action=backup' /var/log/auth.log | tail
```

**Expect**

- Each state change writes one audit line: action, value when it is on the allowlist, user, peer, result.
- Power names the node and the new setting, in both the legacy form and the path form. The path form is `action=power value=node2=0` and then `value=node2=1`.
- `tpi hostname` uses the legacy path `/api/bmc`. That line is `action=hostname value=-`. The path form `/api/bmc/hostname` logs `value=name=boardtest`.
- A collector change logs `action=syslog`.
- A backup logs `action=backup value=-`. The backup body is not on the line.
- A password change, if it was done, logs no value.

## 11. Collector on and off, UDP and TCP, address and name

Do not start this step if step 5 found `/run/rsyslog` missing.

**Steps**

On the workstation:

```sh
nc -ul 514
```

On the workstation, against the board:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog show
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog set --enable --collector "$COLLECTOR" --collector-port 514 --protocol udp
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog show
```

On the board:

```sh
logger -t boardtest "udp collector"
tpi power off -n 2
tpi power on -n 2
grep 'udp collector' /var/log/syslog
grep 'action=power' /var/log/auth.log | tail
```

The listener should show both the `logger` line and the power audit line. Stop the UDP listener, then on the workstation:

```sh
nc -l 514
```

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog set --enable --collector "$COLLECTOR" --collector-port 514 --protocol tcp
```

On the board:

```sh
logger -t boardtest "tcp collector"
```

If the collector has a DNS name, repeat the UDP set with that name in place of the address, and send one more `logger` line.

Reboot with the collector set:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog set --enable --collector "$COLLECTOR" --collector-port 514 --protocol udp
```

On the board:

```sh
reboot
```

After the board is back, check the collector files and the work directory, then watch the UDP listener for kernel lines:

```sh
ls -l /etc/rsyslog.d/
ls -ld /run/rsyslog /run/rsyslog.d
pidof rsyslogd
```

`/etc/rsyslog.d/50-hand-set.conf` must be absent. If both that file and `50-collector.conf` are present, every forwarded line arrives twice. On the image from before `S01rsyslogd` created `/run/rsyslog`, that directory is gone again after the reboot, and `syslog set` fails until it is created by hand.

Then:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog set --disable
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog show
```

On the board:

```sh
logger -t boardtest "collector disabled"
```

The listener should stay quiet. Local files should still get the line:

```sh
grep 'collector disabled' /var/log/syslog
```

Open `https://BOARD/settings` in the interface, the Maintenance tab, and read the Collector card.

On an older daemon with no `/api/bmc/syslog`, run `"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog show` and open Maintenance. Skip that pair if no such board is at hand, and say so.

**Expect**

- A `logger` line and a bmcd audit line arrive while the collector is on.
- Local files still get the same lines.
- After a reboot, early kernel lines reach the collector once the network is up.
- With the collector off, nothing new is sent. `tpi syslog show` prints `disabled` and still names the last host.
- The card is on Maintenance. Its title is Collector. It and `tpi syslog show` state the limits: plaintext, a name typed at a failed login is in that log, UDP can lose boot lines.
- If `GET /api/bmc/syslog` fails, the card is absent. That is a failed step, not an older daemon.
- On an older daemon, the card is hidden and `"$TPI"` says the daemon has no `/api/bmc/syslog`.

## 12. Memory with a full queue, and a collector that does not answer

**Steps**

Point the collector at a host that does not answer. `192.0.2.1` is reserved for documentation and does not answer:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog set --enable --collector 192.0.2.1 --collector-port 514 --protocol udp
```

On the board, fill the queue. Run `grep` on this same boot. A later reboot empties `/var/log` on NAND. While the collector does not answer, rsyslog can still be writing after the loop ends. If the count is below 1200, wait and count again:

```sh
i=0
while [ "$i" -lt 1200 ]; do
  logger -t boardtest "queue-fill $i"
  i=$((i + 1))
done
grep -c 'queue-fill' /var/log/syslog
ls -l /var/log/syslog*
free
```

If that count is below 1200:

```sh
sleep 60
grep -c 'queue-fill' /var/log/syslog
grep 'queue-fill' /var/log/syslog | sed 's/.*queue-fill //' | tail
```

Point the collector at a name the DNS cannot resolve, then time an API call:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog set --enable --collector no-such-collector.invalid --collector-port 514 --protocol udp
time "$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" about
```

On NAND:

```sh
ls /mnt/overlay/upper/var/log /mnt/overlay/var/log 2>/dev/null
ls -la /etc/rsyslog.d /mnt/overlay/upper/etc/rsyslog.d
cat /etc/rsyslog.d/50-collector.conf
find /mnt/overlay -name '*queue*' 2>/dev/null
ls /var/spool/rsyslog /run/rsyslog 2>/dev/null
```

Put the collector back to the workstation, or disable it, before later steps:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog set --disable
```

**Expect**

- The full-queue memory figure is written down next to the idle figure from step 6.
- A long outage does not exhaust memory.
- A dead name server does not slow API calls. `tpi about` still returns in ordinary time.
- The queue stays in RAM. Nothing from rsyslog is written to NAND.
- `/etc/rsyslog.d` is the collector configuration. It lives on the overlay, so `ls` of `/mnt/overlay/upper/etc/rsyslog.d` shows that directory. `50-collector.conf` holds `queue.type="linkedList"` and no `queue.filename`. A `*queue*` file under `/mnt/overlay` is a failed expect.
- After waiting, `/var/log/syslog` holds `queue-fill 0` through `queue-fill 1199`. A count below 1200 immediately after the loop is not a failed expect if a later count on the same boot reaches 1200.

## 13. Rotation

`bmcd.log` is the `local0` facility. A plain `logger` line goes to `syslog`, not to `bmcd.log`.

This step needs the image whose `rotation.sizeLimitCommand` names the file. On the image from before that change, `bmcd.log` stops near 128 KiB and no `.1` file appears. Record that, and rerun this step after the later build.

**Steps**

On the board:

```sh
fill_bmcd() {
  i=0
  while [ "$i" -lt 400 ]; do
    logger -p local0.info -t boardtest "rotate $i $(awk 'BEGIN { for (n = 0; n < 300; n++) printf "x" }')"
    i=$((i + 1))
  done
}
fill_bmcd
ls -l /var/log/bmcd.log*
fill_bmcd
ls -l /var/log/bmcd.log*
fill_bmcd
ls -l /var/log/bmcd.log*
du -sh /var/log
```

**Expect**

- The current file rotates to `.1` and `.2`, and no further. There is no `bmcd.log.3`.
- On NAND, all log files together stay under about 2 MiB.

## 14. NAND reboot: the RAM log is gone

Run this on a NAND boot, or on a field card that has no log partition.

**Steps**

On the board:

```sh
logger -t boardtest "nand-before-reboot"
grep nand-before-reboot /var/log/syslog
reboot
```

After the board is back:

```sh
grep nand-before-reboot /var/log/syslog
grep boot.mark /var/log/syslog
df -h /var/log
```

**Expect**

- The line from before the reboot is gone. The second `grep` prints nothing.
- `/var/log` is a tmpfs again, with a new boot mark.

## 15. The old image from a card

This is step 1, booted from a card that carries the firmware from step 1. It records the card layout that old firmware creates: `boot`, `rootfs`, and `overlay` filling the card, with no `log` partition.

Step 1 ran on NAND, so use the SD image of that same release: `tp2-bmc-firmware-sdcard-v2.67.1.img`.

**Steps**

On the workstation, write the old SD image to a spare card. Replace `diskN` with the card from `diskutil list`:

```sh
diskutil list
diskutil unmountDisk /dev/diskN
sudo dd if=tp2-bmc-firmware-sdcard-v2.67.1.img of=/dev/rdiskN bs=1m
```

Delete `install.txt` from the first partition. Power off the board, insert the card, power on.

On the board:

```sh
tpi about
cat /proc/cmdline
ls -ld /var/log; ls -l /var/log
pidof syslogd; pidof rsyslogd
lsblk -o NAME,SIZE,PARTLABEL
cat /etc/default/syslogd
```

**Expect**

- The firmware is the same release as step 1.
- `root=PARTUUID=` is on the kernel command line.
- `/var/log` is a symlink into a tmpfs, and BusyBox `syslogd` is the logger.
- The card has `boot`, `rootfs`, and `overlay` filling the card. There is no `log` partition.

## 16. Cards from this develop image

The product card and the factory card both start from this develop build. Write the image, boot from the card, and read the partition list. A freshly written product image has only `boot` and `rootfs`. First boot from that card creates `log` and `overlay`.

On a Mac, replace `diskN` with the card from `diskutil list`.

### Product card

Write `dist/tp2-bmc-firmware-sdcard-local.img` to a spare card:

```sh
diskutil list
diskutil unmountDisk /dev/diskN
sudo dd if=dist/tp2-bmc-firmware-sdcard-local.img of=/dev/rdiskN bs=1m
```

Delete `install.txt` from the first partition. Power off the board, insert the card, power on.

On the board:

```sh
tpi about
cat /proc/cmdline
lsblk -o NAME,SIZE,PARTLABEL
df -h /var/log
```

Log in from the workstation, then on the board:

```sh
grep action=login /var/log/auth.log
logger -t boardtest "card-before-reboot"
grep card-before-reboot /var/log/syslog
reboot
```

After the board is back:

```sh
grep card-before-reboot /var/log/syslog
grep action=login /var/log/auth.log
```

Fill `/var/log` and save a setting:

```sh
i=0
while [ "$i" -lt 2000 ]; do
  logger -t boardtest "card-fill $i $(awk 'BEGIN { for (n = 0; n < 300; n++) printf "y" }')"
  i=$((i + 1))
done
df -h /var/log
tpi hostname
```

Damage the log partition only if that can be done without losing the overlay, and reboot. Then, on the repaired or remounted log partition:

```sh
fill_bmcd() {
  i=0
  while [ "$i" -lt 400 ]; do
    logger -p local0.info -t boardtest "rotate $i $(awk 'BEGIN { for (n = 0; n < 300; n++) printf "x" }')"
    i=$((i + 1))
  done
}
fill_bmcd
fill_bmcd
fill_bmcd
df -h /var/log
ls -l /var/log/bmcd.log*
logger -t boardtest "card-update-before"
```

Reboot, and:

```sh
grep card-update-before /var/log/syslog
```

### Factory card

Write `dist/tp2-factory-sdcard-local.img` to a spare card. Power off the board, insert the card, power on. Then on the board:

```sh
lsblk -o NAME,SIZE,PARTLABEL
reboot
```

After the board is back:

```sh
lsblk -o NAME,SIZE,PARTLABEL
```

### Installer

Write the product image again, leave `install.txt` in place. Power off the board, insert the card, power on. Confirm the installer still writes the firmware. After `DONE`, remove the card. `BMC_RESET` on the board should restart the BMC. If it does not, reconnect the board power and record that.

**Expect**

- First boot from the product card creates `log` at 16 MiB and `overlay` as the rest of the card. Nothing else is created.
- `/var/log` is the log partition. If the card has `log` and `/var/log` is still the tmpfs, that is a failed expect.
- The login line is in `/var/log/auth.log`, and `/var/log/messages` still reads through the symlink.
- Lines from before the reboot are still there after a normal reboot.
- A full `/var/log` still lets settings be saved. `tpi hostname` still answers.
- A damaged log partition boots on the tmpfs. The board does not enter safe mode for that.
- Rotation keeps `.1` and `.2`. The 16 MiB partition has room for the four files and their copies.
- First boot from the factory card moves the GPT, keeps `log` at 16 MiB, and grows `overlay` from 32 MiB to the end of the card. It creates nothing else. The second boot changes nothing.
- The installer still writes the firmware. The new log partition does not stop it.

## 17. Hardware validation

**Steps**

On the board, from a copy of the firmware tree, or with the script copied onto the board:

```sh
sh tests/hw-validate.sh
```

**Expect**

- The script ends in `RESULT: PASS`.
- D5 does not skip for a missing boot mark. A skip `D5 syslog boot mark gone` is a failed expect.

## 18. Local log, collector recovery, network loss, and no missing lines

Run this on the develop image, before rollback. While the cable is unplugged, use the serial console. SSH drops with the cable.

**Steps**

On the board:

```sh
i=0
while [ "$i" -lt 50 ]; do
  logger -t boardtest "noleak $i"
  i=$((i + 1))
done
grep -c 'noleak' /var/log/syslog
/etc/init.d/S01rsyslogd restart
logger -t boardtest "after-rsyslog-restart"
grep 'after-rsyslog-restart' /var/log/syslog
```

On the workstation:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog set --enable --collector 192.0.2.1 --collector-port 514 --protocol udp
```

On the board:

```sh
logger -t boardtest "collector-unreachable"
grep 'collector-unreachable' /var/log/syslog
```

On the workstation:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog set --enable --collector "$COLLECTOR" --collector-port 514 --protocol udp
```

Leave `nc -ul 514` running, then on the board:

```sh
logger -t boardtest "collector-recovered"
grep 'collector-recovered' /var/log/syslog
```

Stay on the serial console. Unplug the Ethernet cable from the BMC, then on the board:

```sh
logger -t boardtest "network-lost"
grep 'network-lost' /var/log/syslog
```

Plug the cable back in. Wait until the board has an address again, then on the board:

```sh
logger -t boardtest "network-back"
grep 'network-lost' /var/log/syslog
grep 'network-back' /var/log/syslog
```

The listener should show `network-back`. Then disable the collector:

```sh
"$TPI" --host "$BOARD" --insecure --user root --password-file "$PASSFILE" syslog set --disable
```

**Expect**

- `grep -c 'noleak'` prints `50`.
- After `S01rsyslogd restart`, `after-rsyslog-restart` is in `/var/log/syslog`.
- While the collector is unreachable, `collector-unreachable` is still in the local file.
- After the collector is set back to the workstation, `collector-recovered` arrives on the listener and is in the local file.
- While the cable is unplugged, `network-lost` is still in `/var/log/syslog`.
- After the cable is back, `network-lost` is still in the local file, and `network-back` is in the local file and on the listener.

## 19. Rollback

This is last, because it leaves the new image.

**Steps**

Roll back to the firmware that was running in step 1. After the board is back:

```sh
pidof syslogd
ls -ld /var/log
logger -t boardtest "after rollback"
```

Read the local log the old image uses:

```sh
grep 'after rollback' /var/log/messages
cat /etc/default/syslogd
```

**Expect**

- The board still logs locally.
- The overlay still holds the settings that were written while the new image ran.

---

## What to send back

For each step that ran: the commands, the output, and pass or fail. For each step that was skipped: the reason. Include the three memory figures from steps 2, 6 and 12.

The board run of 27 Dec 2026 is in the appendix below.

---

## Appendix. Board evidence, 27 Dec 2026

This appendix records the board run of this procedure. The operator ran the commands. Addresses, MAC addresses, and the card `PARTUUID` are written as `BOARD`, `COLLECTOR`, `WORKSTATION`, and `PARTUUID`.

**Board:** Turing Pi 2 (v2.5.1), NAND unless a step says card.

**Images**

| image | what it carried | size |
| --- | --- | --- |
| first develop image, U-Boot `02:40:48` | rsyslog, Debian files, audit, collector, log partition | OTA `32976896` bytes |
| later develop image, `dist/*local*` of 15:03 | the same, plus rotation `sizeLimitCommand`, `S00varlog` card boot, factory `ash` scripts | OTA `32976896` bytes, sha256 `82660b2e87a9c57fd07370b4bd1ab3b566995245f45ba9494dea7d03d99bb293` |

`hive-accum` at that later build: `58c5c904`.

### Result by step

| step | result | image |
| --- | --- | --- |
| 1. Board as it is | pass | v2.67.1, NAND |
| 2. Memory before | pass, `available` 88012 kB | v2.67.1 |
| 3. Hand-set collector | pass | v2.67.1 |
| 4. Flash | pass | first develop image |
| 5. Identity and logger | pass after `/run/rsyslog` existed | first develop image |
| 6. Memory after, idle | pass, `available` 90824 kB | first develop image |
| 7. Local files, boot log, long line | pass | first develop image |
| 8. Hand-set collector taken over | pass after `/run/rsyslog` existed | first develop image |
| 9. Failed login 401, name escaped | pass | first develop image |
| 10. Audit line | pass after `/run/rsyslog` existed | first develop image |
| 11. Collector UDP, TCP, off, reboot | pass; collector by DNS name not run | first develop image |
| 12. Full queue, collector that does not answer | pass; 1200 lines after a delayed recount | first develop image |
| 13. Rotation | fail on first image; pass on later image | both |
| 14. NAND reboot | pass | first develop image |
| 15. Old image from a card | pass | v2.67.1 card |
| 16. Product card | partition created; `/var/log` stayed tmpfs | first develop image |
| 16. Product card on later image | pass: `/var/log` on `mmcblk0p3`, lines survive reboot, rotation keeps `.1` and `.2` | later develop image |
| 16. Factory card | grow and second boot pass; scripts start under `ash` | later develop image |
| 16. Installer | pass, settings kept | first develop image |
| 17. Hardware validation | `RESULT: PASS` | later develop image |
| 18. Local log, collector, network loss | pass | later develop image |
| 19. Rollback | pass | v2.67.1 |
| Damaged log partition | not run | |
| `BMC_RESET` | fail: button did nothing after installer `DONE`, after BMC `poweroff`, and after rollback | |

### 1 to 4. Old image, memory, collector, flash

```text
firmware     v2.67.1
bmcd         2.55.1
kernel       6.18.67
/var/log -> ../tmp
pidof syslogd
793
Mem: 119600 total, available 88012
SYSLOGD_ARGS="-R COLLECTOR:514 -L"
hand-set before flash arrived on the collector
```

Step 4 flashed the first develop image. The operator recorded that flash as done.

### 5 to 8. New logger, memory, files, collector takeover

First boot of the first develop image: `/run/rsyslog` was missing, `rsyslogd -N1` refused the collector file, and `GET /api/bmc/syslog` answered 400. After `/run/rsyslog` and `/run/rsyslog.d` existed:

```text
firmware     local
buildroot    2025.02.21
bmcd         2.57.0
kernel       6.18.71
tpi 3.x development copy, tpi syslog --help lists show and set
index-DHKvq6li.js
rsyslogd running; syslogd, klogd, bootlogd absent
/var/log is a directory: syslog, auth.log, kern.log, bmcd.log, messages -> syslog
boot mark boot_id=ea548818-4798-474d-a68e-386b2fbb6beb
rsyslogd -N1: End of config validation run
Mem: available 90824
hello from logger in syslog and messages
PREINIT and mount_overlay in syslog
long line length 2084
no /mnt/overlay/upper/var/log
df /var/log: tmpfs 8.0M
tpi syslog show: enabled, COLLECTOR, 514, udp
hand-set collector arrived on the collector
```

### 9 and 10. Login 401 and audit lines

```text
POST /api/bmc/authenticate wrong password: 401 credentials incorrect
username "ro ot": 401, auth.log user=ro\sot
username with a line break: 401
body not-json or empty: 400 login body could not be parsed
cross-site hostname: 403 a state change from another site is refused
path-form power node2=0 and node2=1: 204
action=power value=node2=0 and node2=1 on /api/bmc and /api/bmc/power
hostname rename to boardtest then turingpi: action=hostname value=-
action=syslog value=changed result=ok
backup: 200, action=backup value=- result=ok
```

### 11 and 12. Collector and queue

```text
udp collector in local syslog; collector received the line
tcp collector arrived on the collector
collector disable: show prints disabled and keeps COLLECTOR 514 udp
after disable, collector disabled did not arrive
collector 192.0.2.1: local line still written
collector no-such-collector.invalid: tpi about returned in 0.104 s
queue-fill count 1200 after a delayed recount; syslog 100349 bytes
Mem: available 87980
50-collector.conf on the overlay, queue.type linkedList, no queue file
```

The first queue-fill paste started the loop without `i=0` and counted 684. A later fill with `i=0`, counted on the same boot, reached 1200.

### 13. Rotation

First develop image: `bmcd.log` stayed 131545 bytes, no `.1`.

Later develop image, NAND:

```text
after fill 1: bmcd.log 9396, bmcd.log.1 131752
after fill 2: bmcd.log 17052, .1 131434, .2 131752
after fill 3: bmcd.log 24708, .1 131434, .2 131434, no .3
du -sh /var/log: 348.0K
```

### 14. NAND reboot

```text
nand-before-reboot present before reboot
after reboot: grep found nothing
new boot mark boot_id=5345cb38-71cb-49d5-85dc-94dded7f8eaa
/var/log tmpfs 8.0M
```

### 15. Old image from a card

```text
firmware v2.67.1, kernel 6.18.67
lsblk: boot 16M, rootfs 44.8M, overlay 116.4G, no log
```

### 16. Cards and installer

Product card, first develop image:

```text
firmware local, kernel 6.18.71
cmdline: root=PARTUUID=…
lsblk: boot 16M, rootfs 44.8M, log 16M, overlay 116.4G
df /var/log: tmpfs 8.0M
card-before-reboot present before reboot, gone after reboot
fill_bmcd: bmcd.log 131452, no .1
```

That card created `log` at 16 MiB. `/var/log` stayed on the tmpfs, so the log-partition mount failed on that image.

Product card, later develop image:

```text
firmware local, kernel 6.18.71
cmdline: root=PARTUUID=…
lsblk: boot 16M, rootfs 44.8M, log 16M, overlay 116.4G
df /var/log: /dev/mmcblk0p3 13.7M
login lines in auth.log
card-before-reboot present before reboot, still present after reboot
after reboot df /var/log still /dev/mmcblk0p3
card-fill: df 456.0K used on mmcblk0p3; tpi hostname answered turingpi
fill_bmcd three times: bmcd.log 27492, .1 131434, .2 131434, no .3
card-update-before still present after reboot
```

Factory card, first develop image: first boot grew `overlay` from 32 MiB to 116.4G and kept `log` at 16 MiB. `./run_all_tests.sh` failed: `#!/bin/bash`, `/bin/bash` absent.

Factory card, later develop image:

```text
uname -r: 6.18.71
head -n 1 /factory/run_all_tests.sh: #!/bin/sh
TURING PI FACTORY TESTING STARTED
[001] PASSED  [002] PASSED  [003] PASSED
lsblk after grow, and again after reboot:
  boot 16M, rootfs 44.8M, log 16M, overlay 116.4G
```

`[005]` pinged the factory node addresses `192.168.0.101`–`104`. Those addresses are not set on this lab board. The operator recorded the script start as the factory-script check.

Installer, first develop image:

```text
CONFIRM
Settings: kept: volume overlay
DONE: Please remove the microSD card and reset the BMC
after boot: firmware local, kernel 6.18.71
cmdline: ubi.mtd=ubi … normalboot
```

`BMC_RESET` did not restart the BMC after `DONE`. The same button did nothing after BMC `poweroff`, and after rollback.

### 17 to 19. Validation, recovery, rollback

Later develop image, NAND:

```text
hw-validate: PASS=46 FAIL=0 WARN=3 SKIP=6, RESULT: PASS
D5 GS0 getty in inittab, no respawn spam
uname: 6.18.71
tpi info buildtime: 2026-12-27 14:01:59-00:00
noleak count 50
after-rsyslog-restart in syslog
collector-unreachable in local syslog while collector 192.0.2.1
collector-recovered in local syslog and on the collector
network-lost in local syslog while ge0 was down
network-back in local syslog and on the collector
```

The collector for this run was a node on the same board. `network-lost` still reached that collector while the BMC Ethernet cable was unplugged, because the node sits on the board switch. The local-file checks passed. The collector-disable command at the end of step 18 was not in the paste.

Rollback:

```text
pidof syslogd: 794
/var/log -> ../tmp
after rollback in /var/log/messages
SYSLOGD_ARGS="-R COLLECTOR:514 -L"
```

### Still open after this run

- Installer on the later image: optional. The earlier image already wrote NAND and kept settings.
- `BMC_RESET` does not restart this board. Cause not yet split between a running system and a halted one.

Damaged log partition and collector by DNS name were not required for this run.
