# Changelog

Turing Pi 2 BMC firmware, as built by this fork. Upstream's own history is in
the git log; this file starts where the fork diverges.

Versions follow upstream's numbering and continue past it — upstream's last
release is v2.1.0 (2025-02-05). A release is cut whenever the **built image**
changes. Changes that touch only CI, tests or documentation get a commit and an
entry under Unreleased, but no tag: a two-hour Buildroot run for a file that
never reaches the board is waste.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Fixed

- **The buttons work again**: KEY1 on the board, and the power and reset buttons of the
  case. They did nothing since v2.67.1, and the BMC did not notice an SD card that was
  put in or taken out. That version moved the clock of the chip to a better source, and
  the old source, which was still needed to notice a button, was switched off. Found by
  [@danste22](https://github.com/danste22). Thank you!
- **A setting changed right before a restart is kept**: node power, USB mode, fan speed and
  node information. They were written three seconds after the change, and a restart of the
  BMC or of `bmcd` within that time lost them. `bmcd` now writes them when it is told to
  stop, and a reboot waits for that, for at most five seconds. A `bmcd` that hangs does
  not hold up the reboot
  ([#335](https://github.com/excavador-turing/BMC-Firmware/issues/335)). Found and fixed
  by [@danste22](https://github.com/danste22). Thank you!
- **An update source with an expired certificate says so**, on the Firmware page and in
  `tpi-selfupdate`. It said "cannot reach", as if the network was at fault. The message
  also gives the clock of the BMC, because a wrong clock looks the same.
- **The BMC_RESET button works while the BMC runs.** Since v2.67.1 it did nothing once
  Linux had started, so a BMC that hung could not be reset with it. The chip needs its
  internal oscillator for this button, and the kernel had switched that off. It now stays
  on. The clock keeps running from the 24 MHz crystal, so the clock fix of v2.67.1 is not
  affected. Tested on a v2.5.2 board; a v2.4 has the same setting and was not tested.
- **The fan follows the temperature again when you give it back to automatic.** It kept
  the step that was set by hand, too fast or too slow, until the BMC became much warmer or
  cooler. Now it changes back within a few seconds. A speed that is set without holding it,
  such as `tpi cooling set` without `--hold`, is taken back after a few seconds too, as its
  help always said. Only v2.5 boards have a fan that the BMC controls.

### Components

- **bmcd 2.62.1**, from 2.62.0 ([what changed](https://github.com/excavador-turing/bmcd/blob/v2.62.1/CHANGELOG.md)).

## [v2.73.0] — 2027-01-01

### Added

- **The API description now covers the parts that were missing.** It
  (`openapi.json`) includes the login, the upload, the serial console, the flash of a
  node and the firmware image, and says what each answer looks like. The console, the
  flash, the transfer state and the firmware image have addresses of their own, for
  example `GET /api/bmc/uart`. The old addresses stay. Found and written by
  [@danste22](https://github.com/danste22)
  ([#324](https://github.com/excavador-turing/BMC-Firmware/issues/324)). Thank you!

### Changed

- **The login and the start of a flash say what type of answer they send**: JSON for the
  token and the transfer number, plain text for a refused login. The answers themselves
  are the same. `tpi` and the web page work as before. Also by
  [@danste22](https://github.com/danste22).

### Fixed

- **You can send the list of firmware sources back as you got it.**
  `POST /api/bmc/firmware/sources` refused the JSON that `GET` gives. Also by
  [@danste22](https://github.com/danste22).

### Components

- **bmcd 2.62.0**, from 2.61.1 ([what changed](https://github.com/excavador-turing/bmcd/blob/v2.62.0/CHANGELOG.md)).

## [v2.72.1] — 2027-01-01

### Added

- **GLOSSARY.md names the language of this fork.** Comments, issues and pull
  requests use those terms. The file does not change the image.

### Fixed

- **The first line of the system log could reach your syslog server twice over TCP.** It
  happened when the server could not be reached at the moment of that line. The line now
  arrives once. Thanks to [@adberger](https://github.com/adberger), who found it on a
  v2.4 board.
- **A wrong USB mode or node number in an API call is refused now.** `POST /usb` with mode
  3 or 7 crashed the request, and node 256 was taken as node 1. Both now get an answer that
  says which values are possible. `tpi` and the web page never sent such values. Found and
  fixed by [@danste22](https://github.com/danste22)
  ([#325](https://github.com/excavador-turing/BMC-Firmware/issues/325)). Thank you!
- **The API description gives the right node numbers: 0 to 3.** It said 1 to 4, so a program
  that followed it acted on the next node. It now also lists every USB mode and the mode of
  the fan. Found and fixed by [@danste22](https://github.com/danste22)
  ([#323](https://github.com/excavador-turing/BMC-Firmware/issues/323)).

### Components

- **bmcd 2.61.1**, from 2.61.0 ([what changed](https://github.com/excavador-turing/bmcd/blob/v2.61.1/CHANGELOG.md)).

## [v2.72.0] — 2026-12-30

### Added

- **The BMC can send its logs to an OpenTelemetry collector, or to VictoriaLogs
  directly.** It sends the lines of its daemon and the messages of the kernel over
  OTLP/HTTP. It is off until you turn it on: with the card "Log export
  (OpenTelemetry)" on the Maintenance page, with `tpi otlp set`, or over the API. You can
  give a CA certificate and headers, and send a test line. Records wait only in memory,
  never on the flash. For the idea
  [#22](https://github.com/excavador-turing/BMC-Firmware/discussions/22).
- **You can log in over SSH with an ECDSA 384 key** (`ecdsa-sha2-nistp384`). The SSH
  server of the BMC now accepts it, next to the key types it accepted before. A
  certificate of this type is not accepted, and ECDSA 521 keys are still refused. The
  host keys of the BMC do not change.
- **The BMC can also send its system log to a syslog server**, over TCP or UDP. It is
  off until you turn it on: with the card "Collector" on the Maintenance page, with
  `tpi syslog set`, or over the API. It works next to the OpenTelemetry export, and you
  can use one of the two or both. The lines are not encrypted. Every change over the API
  now writes one audit line, with the user and the address it came from. The system log
  in this release is the work of [@danste22](https://github.com/danste22). Thank you!

### Changed

- **The system log is written by rsyslog.** BusyBox `syslogd` and `klogd` are
  gone; `logger` stays. Lines land in `/var/log/syslog`, `auth.log`,
  `kern.log` and `bmcd.log`; `messages` is a symlink to `syslog`. `/var/log`
  is a real directory. On NAND it is a tmpfs. On a new product card it is a
  16 MiB `log` partition. Each file rotates at 128 KiB and keeps two copies, so the
  RAM logs stay under 2 MiB. A collector set by hand in
  `/etc/default/syslogd` is taken over on the first start. `preinit` and
  `mount_overlay` write their lines to `/dev/kmsg` so they are in the log
  after rsyslog starts.
- **rsyslog's work directory is created at start.** `/run` is a tmpfs, so
  `/run/rsyslog` is gone after every boot.
  `S01rsyslogd` creates it before the daemon starts. Without it,
  `rsyslogd -N1` refuses the configuration, and the collector cannot be read
  or changed.
- **A collector bmcd already owns is not imported again.** After bmcd takes
  over a hand-set `-R`, the next boot used to write `50-hand-set.conf` again
  from `/etc/default/syslogd`. Both that file and `50-collector.conf` then
  forwarded, and every line arrived twice.
- **Log rotation names the file to rotate.** rsyslog 8.2412 calls
  `rotation.sizeLimitCommand` without the file name. `rotate-log` then
  exited, and a log file that reached 128 KiB stopped growing and was not
  rotated.
- **A card boot mounts the log partition.** After the overlay pivot, `/` is
  the overlay and `/mnt/rom` can be `/dev/root`. `S00varlog` looked only at
  `/` for `/dev/mmcblk*`, so `/var/log` stayed on the 8 MiB tmpfs even when
  the card had a `log` partition.
- **A factory card keeps the system log on a 16 MiB partition.** The image
  bakes `log` at 16 MiB and `overlay` at 32 MiB. First boot grows `overlay`
  to the end of the card, once. A second boot changes nothing.

### Fixed

- The rsyslog configuration check can read its temporary file on the Ubuntu
  runners. AppArmor otherwise refuses that path.
- **A collector now sees login and bmcd lines.** The drop-in includes sat
  after the `stop` rules for `auth`, `authpriv` and `local0`, so those lines
  never reached `/etc/rsyslog.d`. The includes now run first.
- **A hand-set `-R` without `-L` no longer keeps the closing quote.** The
  import used to write `port="514""`.
- **A power cut on the first boot of a card is repaired by the next boot.**
  `log` and `overlay` are added in one `sfdisk` call as `log-new` and
  `overlay-new`, and get their real names only after they are formatted. What
  still has the first name is formatted again.
- **An overlay partition is formatted only when it is really empty.** A
  damaged one, or one that cannot be read, is left alone, and the log says so.
- **The card-layout test repairs a damaged overlay from the backup superblock
  that matches the block size.** Ubuntu 26.04 `mke2fs` uses 4096-byte blocks,
  so the 1 KiB copy at 8193 is the wrong place.
- **The card-layout test waits until udev has finished with the disk.** The
  runner can take `/dev/loopNp4` away for a moment while it probes the card.
- **Partitions are looked up on the disk the board started from**, so a second
  disk with the same names is not touched. A gap in the partition numbers is
  no problem. A fault of the `log` partition does not keep `overlay` from
  mounting.
- **`S01rsyslogd restart` waits until the old process is gone** before it
  starts the new one, and kills it after 10 seconds. Two restarts at the same
  time run one after the other, so two daemons never write the same files.
- **A full collector queue drops rather than stalling local logging.** The
  hand-set drop-in sets `queue.timeoutEnqueue="0"`. A lost collector is tried
  again after 10 seconds, later at least once a minute.
- **A kernel line cannot choose another facility.** `imklog` keeps the
  kernel timestamp, so a second `<PRI>` in the text stays text
  (GHSA-vj8g-x55g-mp3x). A line written to `/dev/kmsg` still keeps the
  facility the kernel parsed.
- **rsyslog starts only when `/var/log` is a mount point.** If the log
  partition, the tmpfs and the bind mount all fail, the daemon stays
  stopped, and no log file grows on the overlay.
- **The collector queue holds 10000 lines**, and forwarded lines use
  RFC 5424, so they carry the year and the time zone.
- **A hand-set `-R` can name an IPv6 address** in brackets, with or
  without a port.
- `mount_overlay` passes the shell checker.
- **The image has `resize2fs`.** It was missing, so only the partition of a
  factory overlay grew, and the filesystem stayed at 32 MiB. The build now
  fails without it.
- **A factory overlay grows by filesystem size, not only partition size.**
  If power fails after `sfdisk` and before `resize2fs`, the next boot
  finishes the work. `e2fsck` checks the filesystem first. A card whose
  filesystem already fills its partition, up to 8 MiB, is left alone, and
  so is a partition that is not on the root disk.
- **The factory `log` image keeps the default ext4 journal**, matching a
  product card formatted with `mke2fs -t ext4`.
- **A failed grow is written to the log**, with the step that failed. The
  board still starts with the overlay it has.
- **A factory overlay can grow past 32 GiB.** A 32 MiB ext4 reserved too few
  group-descriptor blocks, so `resize2fs` stopped on a 128 GB card and left
  the filesystem damaged. The factory overlay is created with room to grow
  to 2 TiB.
- **`mount_overlay` finds `overlay` on the disk the board started from.**
  `blkid` without a disk walks every device. The grow path already refused a
  partition that was not on that disk. The factory-card test keeps a second
  overlay on another loop, and waits until udev has finished with the disk.

### Components

- **bmcd 2.61.0**, from 2.59.1 ([what changed](https://github.com/excavador-turing/bmcd/blob/v2.61.0/CHANGELOG.md)).
- **tpi 3.7.0**, from 3.5.0 ([what changed](https://github.com/excavador-turing/tpi/blob/v3.7.0/CHANGELOG.md)).
- **BMC-UI 4.18.0**, from 4.16.1 ([what changed](https://github.com/excavador-turing/BMC-UI/blob/v4.18.0/CHANGELOG.md)).

## [v2.71.1] — 2026-12-28

**Updates with DHCP and VLANs.**
mdella ([@mdella](https://github.com/mdella)) reported this with the logs, the cause and a
workaround, and Cheshire reported on Discord that updates went back with DHCP. Thank you
both.

Tested by us in a container with two DHCP servers on two VLANs: before the fix the address
came from the wrong network, with the fix from the right one. **We have no board with two
VLANs on its two network ports.**

### Fixed

- **With VLANs and DHCP, the BMC no longer takes its address from the wrong network.**
  The lease request could go out before the VLANs of your switch layout were set, so a
  DHCP server on another VLAN could answer. The BMC was then unreachable until the lease
  ran out, and an update could go back to the old firmware. This also holds for the
  first boot after the update: the network settings file is brought up to date before
  the network starts. A file that you wrote by hand is not touched. Thank you to mdella
  ([@mdella](https://github.com/mdella)), who reported it and found the cause
  ([#312](https://github.com/excavador-turing/BMC-Firmware/issues/312)).
- **With failover, a network setting that fails at boot no longer leaves the BMC without an
  address.** The BMC then only loses the preference for GE0. We found this in the code; nobody
  reported it.

### Components

- **bmcd 2.59.1**, from 2.59.0 ([what changed](https://github.com/excavador-turing/bmcd/blob/v2.59.1/CHANGELOG.md)).

## [v2.71.0] — 2026-12-28

**SSH keys and the password, on one board or on many at once.**
danste22 ([@danste22](https://github.com/danste22)) made this a part of the plan for
hardening ([discussion 173](https://github.com/excavador-turing/BMC-Firmware/discussions/173)),
wrote the new login answers, and brought Linux and Buildroot up to date.
KellenRenshaw ([@KellenRenshaw](https://github.com/KellenRenshaw)) and logic
([@logic](https://github.com/logic)) gave the ideas for the two new notes in the web
page. maximede reported on Discord, from a v2.4 board, that the restart text was wrong
and that names were missing. Cheshire found on Discord why updates went back on a board
with slow DHCP. Thank you all.

Tested by us on one v2.5.2 board with four running nodes, with the release candidates:
three updates in a row and a full restart through U-Boot. The nodes kept running, their
network was away for about half a minute, and the settings, the keys and the certificate
were the same after it. The page for keys and passwords was tried on two v2.5.2 boards at
once. The new restart text and the node names were tested in a browser. The longer wait
for DHCP was tested with the scripts of the image, not on a board with a slow DHCP
server. **We did not test this version on a v2.4 board.**

### Added

- **`tpi password`** changes the password of the board. It asks for the new password,
  or reads it from a file or a pipe, never from an argument. The README of `tpi` shows
  how to do it on several boards in a loop.
- **The fleet page changes SSH keys and the password on all your boards at once**
  ([discussion 29](https://github.com/excavador-turing/BMC-Firmware/discussions/29)).
  Every board gives its own result, and a warning names the boards that would lose
  their last key. The fleet page is not in this firmware: it is a container of its own,
  [`turing-fleet`](https://github.com/excavador-turing/BMC-UI/releases/tag/v4.16.1).
- Two notes in the web page: which key an automatic certificate is asked for, and why
  the RX drops of GE0 and GE1 can go up slowly on a healthy board.

### Changed

- **A wrong password now gets the answer 401, no longer 403.** A script that looks for
  403 after a failed login must now accept 401, and 400 for a request that the board
  cannot read. `tpi` 3.4.0 and older prints "Unexpected status code 401" when the
  password is wrong; `tpi` 3.5.0 prints the reason. By danste22
  ([bmcd #146](https://github.com/excavador-turing/bmcd/pull/146),
  [tpi #58](https://github.com/excavador-turing/tpi/pull/58),
  [BMC-UI #101](https://github.com/excavador-turing/BMC-UI/pull/101)).
- **Linux 6.18.71**, from 6.18.67: the newest point release of the 6.18 longterm
  series. By danste22 ([#300](https://github.com/excavador-turing/BMC-Firmware/pull/300)).
- **Buildroot 2025.02.21**, from 2025.02.20. It updates packages in the image, with
  security fixes for glibc, OpenSSL, OpenSSH and libcurl. By danste22
  ([#301](https://github.com/excavador-turing/BMC-Firmware/pull/301)).

### Fixed

- **An update no longer goes back only because DHCP is slow.** After an update the board
  checks that your router still answers, and goes back to the old firmware if it does not.
  The 60 seconds for this check also ran while the board still waited for its address, so
  a board with a slow DHCP server lost every update. The board now waits up to five
  minutes for its address first. Thank you to Cheshire, who reported it on Discord and
  found the reason.
- **The web page now says what a restart of the BMC does to the nodes.** On every board
  the nodes lose their network for about half a minute, because the on-board switch
  restarts too; the text did not say so. On a v2.4 board the page said that every restart
  cuts the power of the nodes. With firmware v2.65.0 or newer they normally keep it, but
  this is not certain: shut them down first if a power loss would do harm. Thank you to
  maximede.
- **The names of your nodes are on all tabs of the page Network > Switch**, no longer on
  the first tab only. Thank you to maximede.

### Components

- **bmcd 2.59.0**, from 2.58.0 ([what changed](https://github.com/excavador-turing/bmcd/blob/v2.59.0/CHANGELOG.md)).
- **tpi 3.5.0**, from 3.4.0 ([what changed](https://github.com/excavador-turing/tpi/blob/v3.5.0/CHANGELOG.md)).
- **BMC-UI 4.16.1**, from 4.15.0 ([what changed](https://github.com/excavador-turing/BMC-UI/blob/v4.16.1/CHANGELOG.md)).

## [v2.70.0] — 2026-12-28

**The on-board switch gets limits, priority and failover, and shows its traffic.**
BolverBlitz ([@BolverBlitz](https://github.com/BolverBlitz)) built all of it: the
driver ([#270](https://github.com/excavador-turing/BMC-Firmware/pull/270)), the daemon
([bmcd #139](https://github.com/excavador-turing/bmcd/pull/139)) and the web page
([BMC-UI #94](https://github.com/excavador-turing/BMC-UI/pull/94)).
j0ju ([@j0ju](https://github.com/j0ju)) tried the driver in their own image.
danste22 ([@danste22](https://github.com/danste22)) found that the factory card did not
start its tests. logic ([@logic](https://github.com/logic)) tested the release candidate on
a v2.4 board and on a v2.5.2 board
([discussion 283](https://github.com/excavador-turing/BMC-Firmware/discussions/283)).
Thank you all.

Tested by us on one v2.5.2 board with four running nodes, with a test version of the
switch work: limits in both directions, priority on a full uplink, failover with each
cable's port down in turn, trials that go back by themselves, and a restart of the BMC.
The nodes lose their network for about seven seconds when you change the uplink mode, and
for about 20 seconds when the BMC restarts; they keep running.
The release candidate then ran on the same board. It came back by itself after the update
and after the board was without power, with the same settings.

**On a v2.4 board**, logic updated from v2.69.0 to the release candidate: the board started
well, the four nodes stayed on, and the new tabs show what they should. The limits, the
priority and the failover were not tested on a v2.4 board.

### Added

- **Limits and priority for each port of the switch**, on the page Network > Switch, tab
  "QoS & limits". You set how much goes into and out of the switch, and which port goes
  first when a link is full. A new setting is on trial for two minutes and goes back by
  itself unless you press "Keep it".
- **Failover between the two network ports** ("Active Backup"). One cable carries the
  traffic and the other takes over; in our test the nodes were away for 0.7 to 1.7
  seconds. It needs two ordinary ports on your own switch, not a LACP group.
- **Traffic, errors and learned addresses for each port**, on three more tabs of the same
  page. You can also set the speed of a port.

### Fixed

- The tests on the factory card start again. Their scripts needed `bash`, which the
  image no longer has; they now run in the shell of the image
  ([#285](https://github.com/excavador-turing/BMC-Firmware/issues/285)). Not yet tried
  on a board.

### Components

- **bmcd 2.58.0**, from 2.57.0 ([what changed](https://github.com/excavador-turing/bmcd/blob/v2.58.0/CHANGELOG.md)).
- **BMC-UI 4.15.0**, from 4.14.0 ([what changed](https://github.com/excavador-turing/BMC-UI/blob/v4.15.0/CHANGELOG.md)).

## [v2.69.0] — 2026-12-27

**The board can get its HTTPS certificate from your own certificate authority, and
renews it by itself.** Kellen Renshaw ([@KellenRenshaw](https://github.com/KellenRenshaw))
told us how their setup with OpenBao works and offered to test
([discussion 46](https://github.com/excavador-turing/BMC-Firmware/discussions/46)).
machinchose asked for it on Discord, and told us about their own way: `acme.sh` in a
cron job on the board. BolverBlitz ([@BolverBlitz](https://github.com/BolverBlitz)) wrote the checksum check
for uploads ([BMC-UI #95](https://github.com/excavador-turing/BMC-UI/pull/95)).
Thank you all.

The update file is 32.3 MB; v2.68.0 was 32.0 MB. Linux 6.18.67 and Buildroot
2025.02.20 are unchanged.

Tested by us on two v2.5.2 boards, both updated from v2.68.0: the image passed every
check of the promotion gate, and all eight nodes kept their power. With `tpi` we
turned on automatic certificates on both boards, with OpenBao as the certificate
authority. Each board got a certificate for two names and its address, then renewed it
when we asked, kept its key and did not restart. On one board we also restarted the
BMC: the certificate and the settings were still there. A renewal that the board
starts by itself, an authority that is away, and step-ca were tested in containers,
not on a board. The certificate card and the checksum check were tested in a browser,
not on a board. **We did not test this firmware on a v2.4 board.**

### Added

- **Automatic certificates (ACME) from your own certificate authority**, for example
  step-ca or OpenBao. It is off until you turn it on, in the certificate card of the
  Security page or with `tpi tls acme set`. You give the address of the CA's
  directory, its root certificate and the names. The board renews at two thirds of the
  lifetime, keeps its key, and does not restart for it. If the CA is away, the old
  certificate stays, the page shows the error and the board tries again. The CA must
  reach the board on port 80. A certificate that you installed yourself is replaced
  only if you say so.
- **The Firmware page calculates the SHA-256 checksum of a file before it uploads it.**
  Paste the checksum that you expect, and the page compares the two.

### Fixed

- **A certificate that the board cannot serve is refused.** One with a signature or a
  key that is too weak was stored. After that HTTPS failed, and the daemon did not
  start again.
- **A compressed image that you save to the SD card now shows up in the card's list.**
- **The check for free space no longer underestimates a compressed image.** The disk
  or the memory could run out halfway.

### Components

- **bmcd 2.57.0**, from 2.56.0 ([what changed](https://github.com/excavador-turing/bmcd/blob/v2.57.0/CHANGELOG.md)).
- **tpi 3.4.0**, from 3.3.0 ([what changed](https://github.com/excavador-turing/tpi/blob/v3.4.0/CHANGELOG.md)).
- **BMC-UI 4.14.0**, from 4.13.0 ([what changed](https://github.com/excavador-turing/BMC-UI/blob/v4.14.0/CHANGELOG.md)).

## [v2.68.0] — 2026-12-26

**You can manage the board's SSH keys on the Security page and with `tpi`, without
editing a file on the board.** Daniel Steinhauf ([@danste22](https://github.com/danste22))
made it a part of the hardening plan
([discussion 173](https://github.com/excavador-turing/BMC-Firmware/discussions/173)),
agreed with us how it should work, and left the building to us. Thank you.

The update file is 32.0 MB; v2.67.1 was 31.9 MB. Linux 6.18.67 and Buildroot
2025.02.20 are unchanged.

Tested by us on two v2.5.2 boards, both updated from the test version of v2.67.1: the
image passed every check of the promotion gate, and all eight nodes kept their power.
On both boards we added an Ed25519 and an RSA key with `tpi` and logged in with each.
A removed key was refused, and so was an ECDSA 384 key. The other key still worked
after a restart, and the keys that were there before did not change. The card on the
Security page was tested in a browser against the same daemon with simulated board
hardware, not on a board. **We did not test this firmware on a v2.4 board.**

### Before you update

- **If the board still has its factory password, change it first.** Until then the
  board takes no SSH key over the network.

### Added

- **Hardware active-backup for ge0 and ge1.** The RTL8370MB forwards on
  the member selected by Linux bonding and blocks the standby port. The
  daemon can detect this support through `tp2_active_backup`.
- **Switch traffic counters and port QoS on the RTL8370MB.** The driver
  exposes timestamped byte counters and a timed trial for rate limits and
  priorities. At boot, the board restores the last confirmed six-port policy
  from `/etc/tp2/qos.conf`.
- **SSH keys can be managed without editing a file on the board.** The Security page
  has an "SSH keys" card, and `tpi` has `tpi ssh-key list`, `add` and `remove`. A
  key in the list logs in as `root`. Lines that you wrote by hand into
  `/root/.ssh/authorized_keys` stay as they are. A key type that the board's SSH
  server would refuse is refused at once, with the reason. While the factory
  password is still set, the board takes no key over the network: change the
  password first.
- **`tpi` on the board has three new commands that only read**: `tpi firmware slots`
  (what runs, and what a rollback goes back to), `tpi nodes` (names, and how long
  each node has been powered on) and `tpi eth status` (link and speed of every
  switch port).

### Fixed

- **The fleet page says when a board still has its factory password**, and leads to
  the form that changes it. Before, it said that the board did not answer.

### Components

- **tpi 3.3.0**, from 3.1.1 ([what changed](https://github.com/excavador-turing/tpi/blob/v3.3.0/CHANGELOG.md)).
- **BMC-UI 4.13.0**, from 4.11.0 ([what changed](https://github.com/excavador-turing/BMC-UI/blob/v4.13.0/CHANGELOG.md)).
- **bmcd 2.56.0**, from 2.55.1 ([what changed](https://github.com/excavador-turing/bmcd/blob/v2.56.0/CHANGELOG.md)).

## [v2.67.1] — 2026-12-25

**A v2.4 board keeps its clock across a restart, and an update that does not fit in
memory is refused.** Adrian Berger ([@adberger](https://github.com/adberger)) found
why the clock of a v2.4 board runs slow, and wrote the fix
([#267](https://github.com/excavador-turing/BMC-Firmware/pull/267)). Thank you.

The update file is 31.9 MB, the same as v2.67.0. BMC-UI 4.11.0, tpi 3.1.1, Linux
6.18.67 and Buildroot 2025.02.20 are unchanged.

Tested by us on two v2.5.2 boards, both updated from v2.67.0: the image passed every
check of the promotion gate, all eight nodes kept their power, and the clock ran
from the crystal and kept time. We did not see an update being refused on a board:
ours had enough memory. **We did not test this firmware on a v2.4 board.** The author
of the clock fix measured it on a v2.4 with v2.66.0, not with this image.

### Before you update

- **On a v2.4 board, shut the nodes down cleanly first if you can.** If the restart
  into the new kernel fails, the board restarts through U-Boot, and a v2.4 then cuts
  the power of its nodes.
- **The new memory check starts with the update after this one**, because the old
  version does this update. On a v2.4 board without an SD card, look at `free -m` first:
  about 50 MB in the column `available` is enough.

### Fixed

- **An update is refused when there is not enough memory to hold the image.** It
  matters on a v2.4 board without an SD card, which has no other place than RAM
  for the download. If memory was already short, the update could use up the rest:
  every service stopped while the board still answered ping. Now `tpi-selfupdate`
  stops before the download and says how much memory it needs and how much is
  available. Restart the BMC, or insert an SD card. The daemon now does the same
  for an image that you upload or give as a URL.
- **LLDP announces the short host name of the board, whatever the DNS says.** A
  board that the DNS knew announced its full name (`bmc-1.example.lan`), and one
  that it did not know logged "unable to get system name" again and again. A
  changed host name is still announced without a restart. To announce another
  name, put `configure system hostname <name>` in a file in `/etc/lldpd.d/`.
- **The BMC closes its storage cleanly at a restart, power off and halt.** Before,
  every next boot had to recover it (`UBIFS (ubi0:2): recovery needed` in
  `dmesg`). No data was lost, because everything was written out first. The first
  boot into this release still shows the line: the old firmware does that shutdown.
- **The clock of a v2.4 board keeps time across a restart.** It ran 22 % slow on the
  board we measured, because the chip took it from its internal oscillator, so each
  restart left the board seconds behind until NTP corrected it. It now comes from
  the 24 MHz crystal. After a power loss a v2.4 board still waits for NTP.

### Components

- **bmcd 2.55.1**, from 2.55.0 ([what changed](https://github.com/excavador-turing/bmcd/blob/v2.55.1/CHANGELOG.md)).

## [v2.67.0] — 2026-12-25

**The board tells your switch what it is, and a v2.5 board that hangs restarts by
itself.** LLDP is the work of David Flemström
([@dflemstr](https://github.com/dflemstr)); thank you.

The update file is 31.9 MB, 0.6 MB more than v2.66.0. bmcd 2.55.0, BMC-UI 4.11.0,
Linux 6.18.67 and Buildroot 2025.02.20 are unchanged. tpi is still 3.1.1; its pin
moved to a commit that changes only its workflows and texts.

Tested by us on two v2.5.2 boards, one updated from v2.66.0 and one from a test
build of this release: the image passed every check of the promotion gate, and all
eight nodes kept running. With a test build we also crashed the kernel of one board
on purpose: the watchdog reset the board, SSH answered again after 38 seconds, and
its four nodes kept running. **We did not test this firmware on a v2.4 board.** An
earlier build of the LLDP change ran on four v2.4 boards of its author; the
watchdog has not run on a v2.4 at all.

### Before you update

- **On a v2.4 board, shut the nodes down cleanly first if you can.** The update
  starts the new kernel from the running one (kexec), so the nodes keep their
  power. It did so on our v2.5.2 boards, and on the v2.4 board of
  [@logic](https://github.com/logic), who went from v2.62.0 to v2.66.0
  ([#199](https://github.com/excavador-turing/BMC-Firmware/issues/199)). If it
  fails, the board restarts through U-Boot, and a v2.4 then cuts the power of its
  nodes.
- **A node that runs an LLDP daemon now sees the board as its neighbour**, not
  the switch upstream. The entry below says how to get the old behaviour back.
- **On a v2.5 board the watchdog is on after the update.** `WATCHDOG=off` in
  `/etc/default/watchdog` switches it off.

### Added

- **The board speaks LLDP on every switch port.** LLDP (IEEE 802.1AB) is the
  protocol with which a device describes itself to whatever is at the other
  end of one cable. A managed switch upstream reads it to learn what is on
  each of its ports, and a controller that draws a topology (UniFi, for one)
  draws from it. The image now carries `lldpd` 1.0.22, started at boot by
  `S60lldpd`. On `ge0`, `ge1` and `node1` to `node4` it announces the board's
  hostname, its management address and that it is a bridge, and it lists the
  neighbour on each port: `lldpcli show neighbors`.

  Two settings in `/etc/lldpd.d/tp2bmc.conf` are for this board. lldpd uses
  only the six switch ports, not `dsa`, the conduit between the SoC and the
  switch chip. And the port ID is the interface name (`ge0`), not the MAC
  address: the six ports share one MAC address, so by MAC every port would
  carry the same ID. Only LLDP is built in, with the 802.1 and 802.3
  extensions. CDP, FDP, EDP, SONMP, LLDP-MED and custom TLVs are left out.

  **The switch chip no longer passes LLDP frames from port to port**
  (`net-dsa/0019`). The chip treated a frame to the LLDP address
  `01:80:c2:00:00:0e` as any other multicast frame and flooded it. The switch
  upstream of `ge0` thus saw each node that runs an LLDP daemon as its own
  direct neighbour and never saw the board, and a node saw the upstream
  switch as its neighbour. The driver now traps these frames to the CPU, as
  it does BPDUs and LACP frames. Each frame arrives on the port it came in
  on and stops there, which is what 802.1AB asks of a bridge. **A node that
  runs an LLDP daemon now has the board as its neighbour, not the upstream
  switch.** To get the old pass-through back, have `br0` forward LLDP in
  software: `ip link set dev br0 type bridge group_fwd_mask 0x4000`, and stop
  lldpd so the board does not also answer.

  To switch LLDP off for good, also across updates:

      /etc/init.d/S60lldpd stop
      echo 'exit 0' > /etc/default/lldpd

  The code that reads frames from the network does not run as root: lldpd is
  built with privilege separation, which Buildroot leaves out, and that part of
  it runs as `nobody` in a chroot (`tp2bmc/external.mk`).

  Confirmed on six boards, four v2.4 and two v2.5.1, with an image built
  from v2.62.1 plus this change. Each board lists the upstream switch and its
  port as the neighbour on `ge0`, and a UniFi controller shows the boards in
  its console. Written by David Flemström
  ([@dflemstr](https://github.com/dflemstr),
  [#258](https://github.com/excavador-turing/BMC-Firmware/pull/258)).

- **A v2.5 board that hangs now restarts by itself**
  ([#189](https://github.com/excavador-turing/BMC-Firmware/issues/189)). The new
  `S03watchdog` feeds the T113's hardware watchdog. When a kernel panic or a hard
  hang stops it for 16 seconds, the chip resets the board; before, the board
  stayed dead until someone cut its power. The nodes of a v2.5 board keep running
  through the reset.

  **On a v2.4 board it is off**, because there the reset cuts the power of all
  four nodes. `WATCHDOG=on` in `/etc/default/watchdog` switches it on, and
  `WATCHDOG=off` switches it off on a v2.5; the file is kept across updates.

  It also covers a new image on trial: if that hangs after `S03watchdog` and
  before the promotion gate has judged it, the reset returns the board to the
  previous image. It does not notice a single service that died.

## [v2.66.0] — 2026-12-24

**A smaller kernel, without the parts this board never used.** The update file is
31.3 MB, 1.9 MB less than v2.65.0. The work is Daniel Steinhauf's
([@danste22](https://github.com/danste22)); thank you.

Pins are those of v2.65.0: bmcd 2.55.0, tpi 3.1.1 and BMC-UI 4.11.0. Linux
6.18.67 and Buildroot 2025.02.20 are the same versions, but the kernel is built
with a different configuration.

Tested by us on two v2.5.2 boards, updated from v2.65.0: the image passed every
check of the promotion gate, and all eight nodes kept running. On one of them we
also made the board refuse the new image, and it went back to v2.65.0 by itself;
restarted through U-Boot; and wrote to the eMMC of an RK1 over USB and read the
same data back. **We did not test this firmware on a v2.4 board, and we did not
flash a complete image to a module with it.**

### Before you update

- **On a v2.4 board, wait, or shut the nodes down cleanly first.** The update
  starts the new kernel from the running one (kexec). That works on our v2.5.2
  boards. If it fails, the board restarts through U-Boot, and a v2.4 then cuts the
  power of its nodes.
- **The BMC can no longer use swap, load a kernel module, open an IPv6 tunnel
  (SIT included), or use a USB keyboard or mouse.** IPv6 itself and the serial
  console stay. If a script of yours on the board runs `swapon` or `modprobe`,
  it will stop working. Mounting an NFS or CIFS (SMB) share did not work
  before either.

### Changed

- **The kernel is smaller.** It is compressed with xz instead of gzip, and the
  parts listed above are gone, with the kernel crypto API for programs
  (`AF_ALG`) and System V IPC, which nothing in the image needs. Written by
  Daniel Steinhauf ([@danste22](https://github.com/danste22),
  [#169](https://github.com/excavador-turing/BMC-Firmware/pull/169)).
- **`rockusb`, the driver that writes an RK1's eMMC over USB, is built into the
  kernel.** It was the only module, so the kernel no longer loads modules at
  all, and `/lib/modules`, `/etc/modules` and `S92modules` are gone. The driver
  is the same code. `post_build_nomodprobe.sh` takes `modprobe` out of
  `S10mdev` and fails the build if that script is left wrong. Written by
  Daniel Steinhauf
  ([#170](https://github.com/excavador-turing/BMC-Firmware/pull/170)).
- **The kexec reboot hook no longer requires the inittab `swapoff` line.**
  `post_build_swap.sh` deletes that line, and the next build used to stop.
  The exec step now sits just before `umount -a -r`.
- **The shipped network file no longer runs `/etc/network/nfs_check`.** It only
  mattered to a board whose root is on NFS. The script itself stays in the
  image, because a network file saved by an earlier version still calls it.

### Fixed

- **`osupdate` refuses an argument that is not an image.** `osupdate --help`, a
  wrong path or an empty file used to stage an empty update for the next boot.
- **An update can be staged again after it was cancelled.** In the boot right
  after an update, a second staging failed with "File exists" until the BMC was
  rebooted.

## [v2.65.0] — 2026-12-24

**A CM5 can be flashed, and a v2.4 board keeps its nodes running when the BMC
restarts.** Both come from the community and were tested on v2.4 boards there.
Restarting the daemon over SSH returns again, and the checksum file next to each
image works.

Pins **bmcd 2.55.0** (v2.64.0 had 2.54.0) and **tpi 3.1.1** (3.1.0). BMC-UI
4.11.0, Linux 6.18.67 and Buildroot 2025.02.20 are unchanged.

Tested by us on two v2.5.2 boards, updated from v2.64.0: the image passed every
check of the promotion gate, and all eight nodes kept running. On one of them,
restarting the daemon over SSH returned after 2 seconds with its four nodes
running. **We did not test this firmware on a v2.4 board**, and we have no CM5.
[@adberger](https://github.com/adberger) tested both on a v2.4 board with their
own build, and [@Ayuei](https://github.com/Ayuei) flashed two CM5s on another one.

Thank you, Ayuei, for the CM5 flashing and the v2.4 fix, and adberger, for
testing them and for the fix to the restart over SSH.

### Before you update

- **Flashing a CM5 needs files that are not in the image.** They are about 12 MB.
  [`tools/cm5-payload`](https://github.com/excavador-turing/bmcd/tree/v2.55.0/tools/cm5-payload)
  in bmcd builds and installs them. A CM4 needs none of them.
- **Not tested with a CM5:** a v2.5 board, a CM5 Lite, and whether those files
  survive a factory reset. A module with secure boot is not supported.
- **A v2.4 board still cuts the power of its nodes when the BMC resets through
  U-Boot.** The nodes that were on are then switched on again. An update from
  v2.61.0 or older goes that way, and so does any restart that falls back to
  U-Boot. Shut the nodes down cleanly before you update, until you have seen one
  update keep them running ([Reboots](https://github.com/excavador-turing/BMC-Firmware/blob/hive/README.md#reboots)).

### Fixed

- **Restarting bmcd over SSH no longer ties it to that session.** `S94bmcd`
  gives the daemon the console, as at boot, instead of the caller's pipes. Before,
  the SSH command did not return, and after it was ended a firmware update could
  fail to stage with exit 141. By adberger
  ([@adberger](https://github.com/adberger),
  [#249](https://github.com/excavador-turing/BMC-Firmware/pull/249)).
- **`sha256sum -c` works on the `.sha256` file next to each image.** The file
  named a path on the build machine, so the check failed on every download.
  `SHA256SUMS` was right all along.

### Components

- **bmcd 2.55.0**, from 2.54.0 ([what changed](https://github.com/excavador-turing/bmcd/blob/v2.55.0/CHANGELOG.md)).
- **tpi 3.1.1**, from 3.1.0 ([what changed](https://github.com/excavador-turing/tpi/blob/v3.1.1/CHANGELOG.md)).

## [v2.64.0] — 2026-12-24

**Logins that stay open under attack, and less code.** Somebody who guesses
passwords can no longer sign you out or keep a new device out, a settings backup
finds SSH keys behind more links, and the libraries with security notices are up
to date. The rest is a clean-up of all three programs: code that existed two or
three times exists once.

Pins **bmcd 2.54.0** (v2.63.0 had 2.53.0), **tpi 3.1.0** (3.0.0) and **BMC-UI
4.11.0** (4.10.1). Linux 6.18.67 and Buildroot 2025.02.20 are unchanged.

Tested on two v2.5.2 boards, updated from v2.63.0: the image passed every check
of the promotion gate, and all eight nodes kept running. On one of them, a switch
and an address change that nobody confirmed went back by themselves, a confirm
window of 5 seconds was refused, the fifth wrong password blocked its address for
a minute, and of twelve wrong logins sent at once, two were told to try again in
a second. That an open session keeps working during a block is covered by bmcd's
own tests and was not tried on a board. Not tested on a v2.4 board.

Thank you, Daniel Steinhauf ([@danste22](https://github.com/danste22)), for the
whole clean-up: twelve pull requests in bmcd, tpi and BMC-UI.

### Before you update

- **A login from a new device can take up to a minute** while somebody is
  guessing passwords from many addresses. It waits its turn; it used to be
  refused. The web interface waits long enough. A script should follow
  `Retry-After` on a 429. An address that logged in within a day does not wait.
- **More than eight password checks at the same time from one address** get a
  429 for the rest. Use a session token in a script that sends many requests; a
  token has no such limit.
- **The fleet view opens a board on Dashboard**, the first page of the sidebar,
  and no longer on Power Control.
- **A confirm window for the switch outside the allowed range is refused** and
  not pulled into the range.

### Components

- **bmcd 2.54.0**, from 2.53.0 ([what changed](https://github.com/excavador-turing/bmcd/blob/v2.54.0/CHANGELOG.md)).
- **tpi 3.1.0**, from 3.0.0 ([what changed](https://github.com/excavador-turing/tpi/blob/v3.1.0/CHANGELOG.md)).
- **BMC-UI 4.11.0**, from 4.10.1 ([what changed](https://github.com/excavador-turing/BMC-UI/blob/v4.11.0/CHANGELOG.md)).

### Changed

- **bmcd 2.54.0**
  ([notes](https://github.com/excavador-turing/bmcd/blob/v2.54.0/CHANGELOG.md)):
  people behind one address no longer sign each other out, one password hash
  runs at a time, a login under way ends when the password changes, and a login
  forgives only the misses of its own account.
- **tpi 3.1.0**: `TPI_OUTPUT_JSON=1` works. Only `true` and `false` were
  accepted before.
- **BMC-UI 4.11.0**
  ([notes](https://github.com/excavador-turing/BMC-UI/blob/v4.11.0/CHANGELOG.md)):
  signing in waits as long as the board may make it wait, the Temperature card
  no longer speaks of a fan the board does not have, and the switch and the
  address show a refusal in the same way.

### Security

- **A settings backup finds SSH keys behind more links**, and leaves out the
  file such a link points at. Keep a backup as private as the board itself.
- **actix-files 0.7.10 and axios 1.22.0**, the two libraries with security
  notices. No way to use either notice on a board is known.

## [v2.63.0] — 2026-12-24

**Fixes, most of them from the community.** A metrics scrape no longer reads the
flash each time, the kernel leaves off a flash read mode that is under
suspicion, logins are harder to guess, and a staged update can be cancelled in
one case where it could not.

Pins **bmcd 2.53.0** (v2.62.1 had 2.52.1), **tpi 3.0.0** (2.1.0) and **BMC-UI
4.10.1** (4.10.0). Linux 6.18.67, with one change to its SPI NAND driver, and
Buildroot 2025.02.20 are unchanged.

Thank you, Daniel Steinhauf ([@danste22](https://github.com/danste22)), who
reported and fixed most of what is in this release, in all four repositories.
Thank you, Mike Nason ([@nason](https://github.com/nason)), for the
measurements in
[#244](https://github.com/excavador-turing/BMC-Firmware/issues/244). Thank you,
Ayuei ([@Ayuei](https://github.com/Ayuei)), for the CM5 measurements. Thank
you, "Tea, Earl Grey, Hot" from the Turing Pi Discord, for the question about
the case fan.

Tested on a v2.5.1 board, updated from v2.61.0: the image passed every check of
the promotion gate, and all four nodes kept running. With a scrape every minute,
the old firmware read the flash each time; the new one did not read it once in
102 seconds. Not tested on a v2.4 board.

### Before you update

- **`tpi` 3.0.0 can break a script, on the board too.** A command the board
  refuses now exits 1, where it used to exit 0. From a computer, `-a v1` with a
  login needs `--allow-cleartext-auth`, and `--insecure` no longer uses the
  saved login. The
  [tpi notes](https://github.com/excavador-turing/tpi/blob/hive/CHANGELOG.md)
  have the full list.
- **API flags read their value.** `force=0` and `allow_downgrade=0` now mean no.
  They used to mean yes. A value the board does not know is refused.
- **Changing the password signs out every open session**, the browser you did
  it from included.
- **A node stays off for five seconds on a reset and around a flash**, so that
  a CM5 starts again.
- **A settings backup still needs care.** It now leaves out the usual SSH
  private keys and shell history, but it cannot recognise every key. Keep a
  backup as private as the board itself.

### Changed

- **bmcd 2.53.0**
  ([notes](https://github.com/excavador-turing/bmcd/blob/hive/CHANGELOG.md)):
  a scrape of `/metrics` no longer runs `fw_printenv`, wrong passwords share
  one limit across addresses, a new password cannot carry a second line into
  `chpasswd`, settings files survive a power cut while they are written, and an
  upload longer than it declared is refused.
- **tpi 3.0.0**: `--password-file` and `--password-stdin`, refusals that exit
  non-zero, and control characters from a server no longer reach the terminal.
- **BMC-UI 4.10.1**
  ([notes](https://github.com/excavador-turing/BMC-UI/blob/hive/CHANGELOG.md)):
  changing the factory password opens the board's pages at once, a clock offset
  of microseconds is shown as such, and the Cooling page says so when the board
  has no fan it can control.

### Fixed

- **An update staged after a promotion can be cancelled without a reboot.**
  `osunstage` (and with it "Cancel staged update" and `tpi firmware unstage`)
  refused with status 4, "the new firmware is being checked", whenever the
  kernel command line said `postupdate` and a staged note existed. The
  command line does not change when `S99postupdate` promotes the image, so on
  a board that had just been updated and not rebooted since, an update staged
  next could not be cancelled until a reboot, and that reboot booted it. The
  gate now writes `/run/postupdate-verdict` once it has kept the image, and
  `osunstage` refuses only while `postupdate` is on the command line and that
  file is absent. If either cannot be read, it still refuses. The mark lives
  on a tmpfs, so every boot starts without one. The suites cover the
  promoted, pending and unreadable cases, and the mutation step now checks
  that a gate which never writes the mark, or an `osunstage` that ignores it,
  is caught.

- **The battery-backed clock is read at boot under whatever number it has.**
  On a v2.5 board the kernel already set its clock from the PCF8563 at boot,
  because that chip is `rtc0` in the Linux device tree; both our boards log it
  on v2.61.0. The kernel options behind that are now named in the defconfig, so
  a later default cannot drop them. New is an init script that looks for the
  PCF8563 by name. If the chip comes up under another number, the script still
  reads it, and once chrony is synchronised it writes the time back to that
  chip, in UTC. It ignores a time before 2022 (a dead battery) or past January
  2038, the limit the kernel applies too. A v2.4 board has no PCF8563, so there
  the clock still starts in 1970 until chrony answers. Thank you, Daniel
  Steinhauf ([@danste22](https://github.com/danste22)), for the report and the
  change
  ([#241](https://github.com/excavador-turing/BMC-Firmware/issues/241),
  [#242](https://github.com/excavador-turing/BMC-Firmware/pull/242)).

- **The kernel no longer uses continuous read on the Macronix SPI NAND of a
  v2.5 board.** On one v2.5.1 board every uncached flash read began to time out
  (`ubi_io_read: error -110`) twice in a week, and only cutting board power
  cleared it. **The cause is suspected, not proven**: the failing reads used
  the chip's continuous read mode, and nobody has reproduced the fault on
  demand. The mode is now off for MX35LF2GE4AD, and for MX35UF2GE4AC, the
  only other Macronix chip with the same size, page and OOB that had it on.
  The kernel still clears the mode at
  boot, because these chips keep it across a reset. **Large flash reads are
  about four times slower** on a board with one of these chips: reading the whole
  47 MB firmware volume took 6.8 s, from 1.75 s. The boot took 0.3 s longer. The 128 MiB chip of a v2.4 board never used the mode. If you see
  the error on this release, please say so in
  [#244](https://github.com/excavador-turing/BMC-Firmware/issues/244). Thank
  you, [@nason](https://github.com/nason), for the report and the
  measurements that point at it.

## [v2.62.1] — 2026-12-18

Pins **bmcd 2.52.1** (v2.62.0 had 2.52.0). BMC-UI 4.10.0, tpi 2.1.0, Linux
6.18.67 and Buildroot 2025.02.20 are unchanged. A patch release.

Thank you, Ed Marshall ([@logic](https://github.com/logic)), for finding and
fixing the lost certificate chain
([bmcd#106](https://github.com/excavador-turing/bmcd/pull/106)).

### Fixed

- **A certificate installed with its chain keeps that chain after a reboot.**
  Installing a CA-issued certificate (Let's Encrypt, for example) with its
  intermediates served the whole chain straight away and saved all of it, but
  bmcd read back only the first certificate when it started. After any reboot
  of the BMC the board served its certificate with no intermediate, and
  clients that do not fetch intermediates themselves (curl, `tpi`, most
  libraries) refused the connection. bmcd now loads the whole chain at
  startup, and when the board goes back to its own certificate. Nothing needs
  doing after the update: the saved file already holds the chain.

### Security

- **bmcd's `serde_json` is 1.0.157, from 1.0.154**
  ([bmcd#107](https://github.com/excavador-turing/bmcd/pull/107)). Three
  advisories against the older version, among them a stack overflow when
  parsing untrusted input
  ([RUSTSEC-2026-0659](https://rustsec.org/advisories/RUSTSEC-2026-0659)).
  bmcd parses the JSON bodies of API requests with it.

## [v2.62.0] — 2026-12-18

A firmware update, and its rollback, are now kexecs like any other reboot of
the BMC, so a v2.4 board no longer switches its nodes off for them, starting
with the update after this one. Only `/sbin/kexec-reboot` changes. bmcd 2.52.0,
BMC-UI 4.10.0, tpi 2.1.0, Linux 6.18.67 and Buildroot 2025.02.20 are
unchanged. A minor release, not a patch: updates take a new boot path.

Tested on a v2.5 board over six reboots. An update staged and then rebooted
into was a kexec, including one staged in the same boot that promoted the
previous update. A rejected update rolled back by kexec too. Every node's
uptime kept growing throughout. Not yet tested on a v2.4 board, where it
matters: reports are welcome.

Thank you, dojo-major, for the report from the Turing Pi Discord that started
this ([#199](https://github.com/excavador-turing/BMC-Firmware/issues/199)).
Thank you, [@j0ju](https://github.com/j0ju), for the kexec reboot of v2.58.0
that this builds on, and to everyone with a v2.4 board who offered to test.

### Fixed

- **A firmware update and its rollback are kexecs too, so a v2.4 board keeps
  its nodes powered through them
  ([#199](https://github.com/excavador-turing/BMC-Firmware/issues/199)).**
  `/sbin/kexec-reboot` used to refuse whenever `nextboot` was armed or the
  boot was a tentative one, and leave those reboots to U-Boot; on a v2.4 board
  the reset of U-Boot's path switches every node off. It now boots what U-Boot
  would boot next. With a staged update it attaches `rootfs_new` read-only,
  takes the kernel and device tree from its FIT and checks both against the
  FIT's hashes, builds the command line that image's own boot script builds
  (`ubi.block=0,rootfs_new` and `postupdate`), and deletes `nextboot` with
  `fw_setenv` right before `kexec -e`, where U-Boot deletes it right before it
  boots: a power cut in the tentative boot still brings back the old firmware
  (#131). The reboot after a tentative boot, the rollback or any later reboot
  of a promoted image, boots `rootfs` with `normalboot` the same way.
  Everything it cannot read or does not expect falls back to U-Boot, as
  before, and says why in `/mnt/overlay/kexec-reboot.log`: a `nextboot` other
  than the one `osupdate` arms, a boot script of another shape, a running
  command line its own boot script does not build, a hash mismatch, a delete
  it cannot read back (the value is put back), a `kexec -e` that returns (put
  back too, so U-Boot still boots the update).

  The reboot into an update is run by the firmware being replaced, so this
  takes effect from the update *after* this release: the update into this
  release still goes through U-Boot, and on a v2.4 board still power-cycles
  the nodes. Its rollback, if it is rejected, is already a kexec. A v2.5 board
  kept its nodes powered either way. Not yet tested on a v2.4 board; until it
  is, shutting the nodes down before an update on v2.4 stays the safe advice.
  The comment in `S99postupdate` that said a rollback never power-cycles the
  nodes now says when it does. Thanks to dojo-major for the report.

### Documented

- **A firmware update still power-cycles the nodes on a v2.4 board.** v2.58.0
  made a reboot of the BMC a kexec, so the nodes keep their power, but an
  update is not covered: the reboot into the staged firmware, and the rollback
  reboot if it is rejected, both go through U-Boot, and on a v2.4 board that
  reset switches every node off. v2.58.0's entry did not say so. A v2.5 board
  keeps its nodes powered through both. The README's Reboots section said it,
  with the advice to shut the nodes down before an update on v2.4; it now
  describes the kexec of the Fixed entry above, which ends this for updates
  from the next release on. Thank you for the report from the Turing Pi
  Discord: an update from v2.59.0 to v2.61.0 rebooted all four RK1 nodes.

## [v2.61.0] — 2026-12-15

The kernel gains one patch, `net-dsa/0018`. bmcd 2.52.0, BMC-UI 4.10.0, tpi
2.1.0, Linux 6.18.67 and Buildroot 2025.02.20 are unchanged. A minor release,
not a patch: spanning tree starts to work where it did nothing before.

Thank you, [@danste22](https://github.com/danste22) (Daniel Steinhauf). The
LACP bond is his work, from v2.52.0. This release documents the bond next to
spanning tree. Thank you,
[@CharlesPerrotMinot](https://github.com/CharlesPerrotMinot), for the report
of a BMC that hung after a network change
([#189](https://github.com/excavador-turing/BMC-Firmware/issues/189)). The
report made us look at what two cables to one switch do.

### Fixed

- **Spanning tree on `br0` now works (#191).** `br0` is the Linux bridge
  over the board's switch ports: the two RJ45 ports (`ge0`, `ge1`) and the
  four node ports. Spanning tree (STP) is the protocol that finds a loop
  between bridges and blocks one port of the loop. STP bridges send frames
  named BPDUs to the multicast address `01:80:c2:00:00:00`.

  Before this fix, the switch chip had that address set to "forward". The
  chip passed each BPDU from port to port untouched, and `br0` never
  received one. Thus STP on `br0` protected nothing. bmcd turns STP on with
  the command `ip link set dev br0 type bridge stp_state 1`, when a switch
  configuration asks for STP.

  The kernel patch `net-dsa/0018` (in `tp2bmc/patches/linux/`) sets that
  address to "trap to CPU" in the switch driver's `rtl8365mb_setup()`. Trap
  means that the chip sends the frame only to the CPU and does not forward
  it. A trapped frame carries no `offload_fwd_mark`. That kernel flag tells
  the bridge that the chip already forwarded the frame. Without the flag,
  `br0` handles each BPDU in software. With STP on, `br0` takes part in the
  spanning tree. With STP off, `br0` still forwards each BPDU to its other
  ports. Thus an upstream switch that runs RSTP (rapid spanning tree) still
  receives its own BPDUs back through the board, as before.

  Nothing else changes. A preset is a named switch configuration. STP stays
  off in the `flat` preset and in the stock `/etc/network/interfaces`, as
  before. In `flat`, `ge0` and `ge1` are separate ports of `br0`. There are
  two ways to turn STP on for `flat`:

  - In the web interface, open the Switch page and press Edit. Turn on
    "Spanning tree (STP)", and apply.
  - With `tpi`, write a switch configuration that has `"stp": true` to a
    file. Then run `tpi network switch apply --table FILE`.

  The board keeps the change only after you confirm it. bmcd then writes
  the `stp_state` command to `/etc/network/interfaces`, as a `post-up` line
  of `br0`. Thus a reboot keeps STP on. bmcd does not change a hand-written
  `/etc/network/interfaces`. For such a file, bmcd sets STP when bmcd
  starts.

  The `trunk` preset with a redundant second uplink already asked for STP.
  That request now takes effect. The presets with an LACP bond (`flat-lag`,
  `trunk-lag`) leave STP off. Their bond of `ge0` and `ge1` is one bridge
  port, so there is no loop to break.

  We measured this on 2026-12-15, on a release candidate image. The board
  had both cables to one switch that runs spanning tree. STP was on in the
  switch configuration of the board. The board elected the switch as root
  bridge. The board forwarded on one port and blocked the other port. When
  the forwarding cable went down, the other cable took over after about
  30 s. In that time, pings sent every 0.2 s got no reply. We also rebooted
  a board that had STP turned on with `--table`. After the reboot, STP was
  on and the switch was root bridge. One port forwarded and one port
  blocked.

  The 30 s come from the kernel bridge, which runs classic STP, not RSTP.
  Before a port forwards, it goes through two states: listening and
  learning. In these states the port passes no traffic. Each state lasts
  one forward delay, a timer that the root bridge sets. The default forward
  delay is 15 s. This wait applies to **every** port of `br0`, the node
  ports included. The wait starts each time the link of a port comes up
  while STP is on.

### Documented

- **Two RJ45 cables to one switch: use an LACP bond, or do not do it
  (#191, #189).** This entry describes firmware v2.60.0 and older. The
  entry also applies to newer firmware while spanning tree (STP) is off on
  the board. The fix above adds one more safe arrangement, which this entry
  gives after the list below.

  In v2.60.0 and older, `br0` bridges `ge0`, `ge1` and the four node ports
  with STP off. A second cable to the same switch is thus a loop through
  the board. STP on the board does not help in these versions. The Fixed
  entry above gives the cause. The chip register that holds the setting for
  the BPDU address is `RMA_CTRL00`. Only LACP frames go to the CPU
  (`net-dsa/0014`).

  Three arrangements are safe with and without the fix:

  - One RJ45 cable.
  - Both cables to different switches that are not connected to each
    other.
  - The LACP bond that v2.52.0 added. Do these steps in this order. Keep
    only one cable plugged in. Run
    `tpi network switch apply --preset flat-lag`. Set 802.3ad on both ports
    of the switch at the other end. Plug in the second cable. Run
    `tpi network switch confirm TOKEN`, with the token that the apply
    command printed. `ge0` and `ge1` are then one bridge port, and no loop
    can form. The guide
    [Use both cables of a board](https://turingpi.xyz/guides/use-both-cables/)
    gives each step in full.

  From v2.61.0, with STP on, both cables to one switch are a fourth safe
  arrangement (see Fixed above). A failover then takes about 30 s.

  The README no longer says the board has no LACP. The hang in #189 is
  still not proven to be the loop.

  We tested the bond on 2026-12-15, on firmware v2.60.0. Two boards each
  had an 802.3ad bond to one MikroTik CRS326, with fast LACP (one LACP
  frame each second) and the hash policy layer 2+3. On each side, both
  members were in one aggregator. We disabled one switch port of a bond for
  about four seconds. Pings to the BMC, one every 0.5 s, got 14 replies out
  of 14.

- **Both cables of a bond carry traffic.** We measured two boards on
  2026-12-15. Each board had its `ge0` and `ge1` bonded to one MikroTik
  CRS326 (1 GbE ports). The test ran `iperf3` between pods of a Kubernetes
  cluster on the eight modules. One transfer between two modules ran at
  940 Mbit/s. A transfer stays on one cable, because the hash uses the MAC
  and IP addresses of the two ends. Then the four modules of one board sent
  to the four modules of the other board at the same time, in three runs of
  20 s. A local build of a release candidate gave 1.85, 1.70 and 1.83 Gbit/s
  in total. In its first run, each cable of both boards carried 948 to
  969 Mbit/s. The released v2.61.0 on both boards gave 1.70, 1.69 and
  1.67 Gbit/s. In those runs, one cable of each bond carried about 880 to
  965 Mbit/s and the other about 720 to 790 Mbit/s. In both sets, three of
  the four transfers shared one cable into the second board, which no choice
  of pairs avoids.

## [v2.60.0] — 2026-12-09

Pins **BMC-UI 4.10.0** (v2.59.1 had 4.9.1); bmcd 2.52.0, tpi 2.1.0, Linux
6.18.67 and Buildroot 2025.02.20 are unchanged. A minor release, not a patch:
the web interface gains a feature.

### Added

- **Node names next to node numbers on Console, Flash Node, USB and Switch**
  (BMC-UI#78). The node picker on Console, Flash Node and USB shows the name
  you gave each node under Power Control (for example "rk1-ubuntu-node-01")
  under its number, and the Switch page shows it beside `node1` to `node4`. A
  node without a name stays "Node N". Suggested by maximede on Discord, with a
  mock-up.

## [v2.59.1] — 2026-12-08

Linux **6.18.67** (was 6.18.63) and Buildroot **2025.02.20** (was 2025.02.17).
bmcd 2.52.0, tpi 2.1.0 and BMC-UI 4.9.1 are unchanged.

### Fixed

- **Node serial consoles pass data again** (Daniel Steinhauf
  ([@danste22](https://github.com/danste22)), #187). Since v2.51.0 (Linux
  6.18.63) a node console could stay silent in both directions: the 6.18
  DesignWare UART driver lost register writes while the line was busy, so a
  port whose node was off when bmcd opened it was left in divisor mode, then at
  9600 instead of 115200. Two kernel patches restore the retry the 6.12 driver
  had and size the busy wait for the rate the line is actually running at. It
  affected v2.4 and v2.5 boards alike. Reported by
  [@UpPingwin](https://github.com/UpPingwin) on v2.5.1 (#178) and confirmed on
  v2.4 by [@CharlesPerrotMinot](https://github.com/CharlesPerrotMinot).

### Security

- **Linux 6.18.67 and Buildroot 2025.02.20** (Daniel Steinhauf, #188): the
  newest point release of each series, for their security fixes. Of the
  packages in this image, Buildroot 2025.02.18 to .20 update glibc, OpenSSL,
  OpenSSH and libcurl. No kernel change between 6.18.64 and 6.18.67 touches
  this board's SoC, its UART driver or the switch driver.

### Documented

- Installing this firmware over stock firmware through the stock web UI skips
  the version check on its first boot (there is no staged note to compare
  with), and `/mnt/overlay/rollback-version` is not written until the first
  update made through this firmware's own installer. Reported by
  [@CharlesPerrotMinot](https://github.com/CharlesPerrotMinot), #189.

## [v2.59.0] — 2026-12-06

Pins **bmcd 2.52.0** (v2.58.0 had 2.51.3); tpi 2.1.0 and BMC-UI 4.9.1 are
unchanged. A minor release, not a patch: the web API and UI no longer accept
TLS 1.2.

### Changed

- **The web API and UI accept TLS 1.3 only** (bmcd 2.52.0, by Daniel Steinhauf
  ([@danste22](https://github.com/danste22)),
  [bmcd#102](https://github.com/excavador-turing/bmcd/pull/102)). A client
  pinned to TLS 1.2 can no longer connect: that includes OpenSSL older than
  1.1.1, and Windows PowerShell 5.1 `Invoke-WebRequest` on Windows 10, whose
  Schannel has no TLS 1.3. There is no setting to turn TLS 1.2 back on; the way
  back is an older firmware.
- **OpenSSL is built without the weak protocols, and sshd's algorithms are
  pinned** (Daniel Steinhauf, #167). SSLv3, the weak ciphers and digests (RC2,
  RC4, DES, MD2, MD4, MDC2, IDEA, SEED, Whirlpool, Blowfish, CAST), compression
  and the engine loaders are off, and the legacy provider is removed from the
  image. sshd offers only curve25519 and post-quantum hybrid key exchange,
  ChaCha20-Poly1305 and AES-GCM ciphers, SHA-2 ETM MACs, and an ed25519 or RSA
  host key. User keys are still accepted as ed25519, RSA-SHA2, ECDSA P-256,
  FIDO/YubiKey (`sk-`) and their certificate forms, so an update does not lock
  those logins out.
- The first line of `/etc/fw_env.config` is a comment that describes the
  columns, where it was a bare ` volume`, a leftover header from 2023. A
  cleanup only: libubootenv already tolerated the line (staged updates work),
  and the data line is byte-identical.

### Fixed

- A first boot from an SD card creates the overlay partition again. The overlay
  setup called `sgdisk`, which the image never shipped (gptfdisk needs C++), so
  the board came up without an overlay and the web UI could not save settings.
  It now appends the partition with util-linux `sfdisk` on GPT, named `overlay`
  as before. Thanks to Daniel Steinhauf (@danste22, #165); hit on hardware by
  Joerg Jungermann (@j0ju).
- `S00dsa` no longer prints `Usage: /etc/init.d/S00dsa {start}` when `rcK`
  calls it with `stop` at shutdown. `stop`, and any argument other than
  `start`, is now a quiet no-op that exits 0; `start` is unchanged.

### Documented

- `touch /run/nokexec && reboot` gives one normal reboot through U-Boot: on a
  v2.4 board the nodes are power-cycled, and U-Boot can pick up an SD card (an
  installer or a fresh image).
- A kexec reboot runs only when the BMC booted normally from the NAND `rootfs`
  volume; from an SD card a reboot always goes through U-Boot.
- Recovery: boot the NAND system by hand from an SD card's U-Boot with
  `ubi part ubi`, never `ubi part spi-nand0`, which attaches UBI to the whole
  chip and overwrites U-Boot and SPL in the `boot` area. Running the SD-card
  installer again (`install.txt`) is the way out.

### Tested

- The kexec reboot keeps node power on a Turing Pi v2.4 board booted from NAND,
  confirmed by Joerg Jungermann ([@j0ju](https://github.com/j0ju)) on
  2026-12-06. The control run, with `/run/nokexec` set, cut the nodes' power
  immediately, before the U-Boot banner, as expected.

## [v2.58.0] — 2026-12-06

**Update safety.** Five reports against the update path: an interrupted
staging could promote an image the gate should reject, two installs could race,
`firmware_install` offered `force=1` and then refused it, a power cut left a
staged version on the page for ever, and there was no way to cancel a staged
update short of a shell. Thanks to Adrian Berger
([@adberger](https://github.com/adberger)), whose deterministic simulation of a
board under power cuts, reboots and concurrent installs found #126, #127, #128
and #131, each with a reproduction; and to Daniel Steinhauf
([@danste22](https://github.com/danste22)), who asked for the cancel in #124.
This is the firmware's half; the daemon's, `tpi`'s and the interface's are in
bmcd, tpi and BMC-UI, and ship together with it in v2.58.0.

Pins **bmcd 2.51.3** (v2.57.0 had 2.50.2), **tpi 2.1.0** (2.0.1) and **BMC-UI
4.9.1** (4.8.1). The kernel stays at 6.18.63.

**Not yet tested with real power cuts**, which a simulation cannot replace: the
window in #126 depends on how long the NAND takes to write. It ships in firmware
v2.58.0, with bmcd 2.51.x and tpi 2.1.0; `tpi firmware unstage` needs bmcd 2.51.0
or newer, and the new bmcd needs the new scripts.

### Added

- **A reboot of the BMC is a kexec, so the nodes keep their power on a v2.4
  board.** Ported from Joerg Jungermann ([@j0ju](https://github.com/j0ju))'s
  kexec reboot in
  [j0ju/sbc-fw-alchemy](https://github.com/j0ju/sbc-fw-alchemy/blob/4ded58b4c4cea8c954555a833c151960faf19000/docs/TuringPi2-Alpine/BMC-KExec.md),
  which he tested on v2.4 and v2.5.1 boards; its device tree work is his.
  `/sbin/kexec-reboot` loads the kernel and device tree of the running FIT
  (with `regulator-boot-on` on every node rail that is on) after `rcK`, and
  starts them at runlevel 6 only. It
  falls back to a normal reset when `/run/nokexec` exists, when `nextboot` is
  armed or unreadable (a staged update must boot through U-Boot), on a
  safe-mode or postupdate boot, off any root but `rootfs`, and on any error. A
  kexec boot has `/proc/device-tree/chosen/bmc-kexec`. Also from him: the
  RTL8201F reset is held released by a gpio-hog instead of the PHY's
  `reset-gpios` (else "EMAC reset timeout" after a kexec), and the realtek-smi
  command lock is a mutex ("scheduling while atomic" under GPIO traffic). Adds
  kexec-tools, dtc programs and dumpimage to the image.

  The exec step runs after `swapoff -a` and before the inittab's
  `umount -a -r`, and runs that umount itself just before `kexec -e`: BusyBox
  `umount -a -r` unmounts every filesystem that is not busy, `/proc` and `/sys`
  among them, so the step mounts both again for `kexec -e`.

  Each reboot leaves a log that survives it, `/mnt/overlay/kexec-reboot.log`
  (the last 300 lines), with a copy of each line on `/dev/kmsg`: the runlevel,
  why a kexec is or is not allowed, every tool with its exit status, and
  `exec: starting kexec -e after sync and umount -a -r` as the last line
  before the kexec. At boot `S95kexec-status` adds one verdict: `boot: kexec
  boot OK`, `boot: normal U-Boot boot`, or which step failed (the kexec did not
  reach the new kernel, `kexec -e` returned, or the exec step left no trace).
  `kexec-reboot status` prints it, `kexec-reboot check` says whether a reboot
  now would be a kexec.

  Tested with v2.58.0-rc.7 on two v2.5 boards (2026-12-06), a U-Boot reboot
  and a kexec reboot each: `/chosen/bmc-kexec` and the `memreserve@47fb9000`
  node are there, PSCI brings the second CPU back, the verdict is `kexec boot
  OK`, the nodes keep their power (their uptimes run on), bmcd adopts the live
  power state, and there is no "EMAC reset timeout" or "scheduling while
  atomic". The network is cut for 14–15 s instead of 24–28 s: the new kernel
  starts about 2 s after `kexec -e`, and most of the rest is the rtl8365mb
  probe, which still resets the switch (its ports are up at about 9.5 s).
  **Not tested on a v2.4 board**, where the kexec matters most (the node rails
  hang on PD4–PD7); ours is out of service.
- **A node in mass-storage mode gets a stable `/dev/disk/by-tpi/nodeN` link**
  ([#145](https://github.com/excavador-turing/BMC-Firmware/pull/145), landed as
  [#148](https://github.com/excavador-turing/BMC-Firmware/pull/148), Refs #140).
  A node attached with `tpi advanced msd -n N` showed up as `/dev/sdX`, a name
  that changes between attaches. The new `mdev-tpi-msd-symlink` helper maps a
  whole-disk `sd[a-z]` on hub port `1-1.N` or `2-1.N` to
  `/dev/disk/by-tpi/nodeN` and removes the link when the disk or the hub port
  goes away. Written by Daniel Steinhauf
  ([@danste22](https://github.com/danste22)), who ran it on node 1 of one board;
  we will check nodes 2 to 4 on ours.
- **`/sbin/osunstage` cancels a staged update**
  ([#124](https://github.com/excavador-turing/BMC-Firmware/issues/124), Daniel
  Steinhauf). Under the staging lock it clears `nextboot` first (the commit
  point of a cancel), then removes both notes and what an interrupted stager
  left in the staging directories. It leaves the `rootfs_new` volume, which
  nothing boots without `nextboot` and the next staging removes, and the images
  parked on the SD card. With nothing staged it says so and succeeds. Refused
  with exit status 4 while a tentative boot is being judged, and 75 while a stager
  holds the lock. bmcd runs it for `POST opt=set&type=firmware_unstage`, `tpi
  firmware unstage` calls that, and the Firmware page has a "Cancel staged
  update" button.
- **`firmware_unstage` in the daemon, `tpi firmware unstage`, and "Cancel staged
  update" on the Firmware page** (bmcd 2.51.0 and bmcd#92, tpi 2.1.0 and tpi#36,
  BMC-UI 4.9.0 and BMC-UI#74; BMC-Firmware#124, asked for by Daniel Steinhauf,
  [@danste22](https://github.com/danste22)). `POST opt=set&type=firmware_unstage`
  (also `POST /api/bmc/firmware/unstage`) runs `osunstage`. The command names what
  it cancelled, says so when nothing was staged (not an error), and says when it
  removed the note of an update that was never armed. The page asks for a
  confirmation that names the version and what stays. `tpi` and the page need
  bmcd 2.51.0 or newer on the board; an older one is told so.
- **One staging lock in the daemon**, shared with the firmware's scripts (bmcd
  2.51.0, bmcd#92, BMC-Firmware#127): a second stager gets a 409 `an update is
  being staged; try again when it has finished`, before any byte is sent.
- **The Console says when its output looks like the wrong speed, and shows each
  node's speed** (BMC-UI 4.9.1, BMC-UI#75). A module whose console runs faster than
  the node's stored speed shows replacement characters and control bytes, and
  nothing on the page said why. When a high share of the last 4 KiB is unreadable,
  a notice says "This looks like the wrong console speed. RK1 uses 1500000, CM4
  and most others 115200.", names the speed the node is set to, and links to Power
  Control. Reported by DingoDogz on Discord.

### Fixed

- **A node in mass-storage mode got no `/dev/disk/by-tpi/nodeN` link on a v2.4
  board** (Refs #145, #148, #225). Measured on our own v2.4 board with firmware
  v2.58.0-rc.2: `tpi advanced msd -n 1` on a Raspberry Pi CM4 attached the disk
  (`/dev/sda`, the Raspberry Pi boot loader's mass-storage device, below
  `2-1`), and no link appeared. The helper `mdev-tpi-msd-symlink`, written by
  Daniel Steinhauf ([@danste22](https://github.com/danste22)) and credited under
  Added, names the node from the hub port, `1-1.N` or `2-1.N`, which is the v2.5
  layout. v2.4 has no hub: the BMC multiplexes one node at a time onto the root
  port, so the disk is on `2-1` (or `1-1`), the path says nothing about the node,
  and the helper ignored it. On a board whose device tree model is
  `Turing Pi 2 (v2.4)` the helper now takes the node from the USB mux itself:
  bmcd holds the four select lines (`PG0`..`PG3` of `gpiochip0`) as outputs, and
  the kernel lists a claimed line with its level in `/sys/kernel/debug/gpio`.
  The image did not mount debugfs, so a new `S00debugfs` mounts it at boot (the
  helper mounts it too if it is missing), and the helper reads the header
  `gpiochip0: 224 GPIOs, ...` this kernel prints. Exactly one enable line low is
  a route, and the select line of that mux says which of its two nodes. It needs
  no token and no change in bmcd. When the lines
  cannot be read or make no sense, there is no link, not a guess. The link goes
  when the disk does, as on v2.5, and the USB remove of `1-1` or `2-1` also
  sweeps one whose disk is gone. v2.5 and v2.5.1 behave as before: the hub port
  names the node and the mux is not read. The new `tests/mdev-tpi-msd-symlink.sh`
  runs the helper against a scratch tree for both layouts (all four nodes on
  both root ports, removal, the mux moving between nodes, unreadable states) and
  runs in CI under dash and busybox ash, with debugfs lines copied from the
  board. The line levels for nodes 1 to 4 were read on the v2.4 board and match
  the table; the link itself is not yet checked there with the new image.

- **v2.58.0-rc.1 could not be installed from stock upstream firmware: the gate
  rejected the missing note** (Refs #126). Found on our own v2.4 board during a
  migration test, with stock v2.1.0 (bmcd 2.3.4) installing the release through
  its web interface. The stock installer writes `rootfs_new` and arms `nextboot`
  and has never heard of our notes, so the tentative boot found no staged note,
  logged `FAILED: no staged note on a tentative boot`, and the board rolled back
  to stock. The rule was right for an interrupted fork staging and wrong for
  any stager of another firmware, a third one this gate cannot ask to change.
  v2.57.0 and earlier had no such rule, so the migration worked until now.
  The gate now records, on every normal boot of this firmware and at every
  promotion, which UBI volume is running (`/mnt/overlay/running-image`: the
  volume id and `data_bytes` of the volume named `rootfs`). On a tentative boot
  with no staged note it compares that marker with the volume it replaces. A
  match means the old image was this firmware and the missing note is still a
  rejection, as in #126. No marker, or a marker for a volume that is gone (a
  board that went from this fork to stock and back), means the old image never
  recorded one: the boot is accepted, the log says why, and the version and
  gateway comparisons are skipped as they were before #126. Everything else the
  gate asks (bmcd, switch ports, uplinks, EEPROM, RTC, `/metrics`) still applies.
  The first update from a fork older than this marker (v2.57.0 and earlier) is
  read the same way, since those images wrote none; the update after that is
  protected again. `tests/gate.sh` covers both directions.

- **Every note the promotion gate reads is written, and synced, before
  `nextboot` is armed** ([#126](https://github.com/excavador-turing/BMC-Firmware/issues/126),
  Adrian Berger). `osupdate` armed `nextboot` first and the notes after. A power
  cut or a reboot from another client in that window produced a tentative boot
  with neither note, the gate logged "no staged note; version check skipped" and
  "no gateway answered before the update; gateway check skipped", and an image
  whose switch registers its ports and carries no frame was made permanent.
  `osupdate IMAGE [NOTE]` now takes the staged-version note from the stager
  (`tpi-selfupdate` and bmcd write it before they call it), writes the gateway
  note, writes both through a rename, syncs, and arms `nextboot` as its last
  step. If anything fails before that, the notes are removed again.
- **`S99postupdate` rejects a tentative boot with no staged note** (#126). A
  staged note that says the gateway note was written first
  (`GATE_NOTES=1`, written by the new `osupdate`) and finds none is rejected
  too. A staged note from an older stager does not carry the mark, so the first
  update *from* an older firmware keeps the old reading of a missing gateway
  note, which is "recorded nothing" on a board with no default route; and a board
  with no overlay directory, which cannot hold a note, is not refused.
- **`stage-gateway-note` tries five times before it records `none`** (#126). A
  network blip during one 2 s ping recorded `GATEWAY_PING=none` right after a
  download through the same gateway had worked, and the gate then skipped its
  network check for that image. It also always leaves a note now: a board with no
  default route records `GATEWAY_PING=none` and an empty gateway, so a *missing*
  note is only ever an interrupted staging.
- **Installs are serialised** ([#127](https://github.com/excavador-turing/BMC-Firmware/issues/127),
  Adrian Berger). One `flock` on `/run/firmware-stage.lock`, held for the whole
  of an upload through bmcd, of `firmware_install`, of `tpi-selfupdate` and of
  `osupdate` run by hand. A second stager is told `an update is being staged;
  try again when it has finished` and nothing is touched (bmcd answers 409).
  The lock is taken before the "already staged" question, which is only a true
  answer while no other stager is between "started" and "armed", and before
  anything is downloaded.
- **`tpi-selfupdate` no longer says "power-cycle the board" for a busy volume**
  (#127). `ubirmvol: error 16 (Device or resource busy)` now says the volume is
  busy, that nothing was changed, and not to power-cycle for it; a power cycle
  hard-cuts all four compute modules. The advice stays for the write errors that
  switch UBI read-only.
- **A power cut during the first boot of an update no longer leaves a staged
  version on the page for ever**
  ([#131](https://github.com/excavador-turing/BMC-Firmware/issues/131), Adrian
  Berger). U-Boot deletes `nextboot` before it boots the staged volume, so a cut
  before the gate decided left the old image running with the notes still on the
  overlay. On a boot that is not tentative, with `nextboot` unset, `S99postupdate`
  now removes the notes and logs `tentative boot did not complete; staged vX
  discarded` to `postupdate.log`. It leaves them alone when `nextboot` cannot be
  read, and when a stager holds the lock (it has written its notes and not armed
  yet).
- **`tpi-selfupdate` says what to do with an update that is already staged**
  ([#128](https://github.com/excavador-turing/BMC-Firmware/issues/128), Adrian
  Berger): reboot to take it, or `tpi firmware unstage`, instead of the
  `fw_setenv nextboot` it used to ask people to type.
- **The web serial console stays open when the browser falls behind the UART**
  (bmcd 2.51.1, bmcd#96). At 1500000 baud it ended with `close code 1011: channel
  lagged by 2`: the read fan-out held 8 chunks. A client that lags now stays
  attached and the stream carries a line where the output was lost; the fan-out
  holds 256 chunks, 2 MiB at most per node. Reported by DingoDogz on Discord, from
  an RK1 running Talos.
- **The "last power on" time restarts when the BMC reboots and powers the nodes
  back on** (bmcd 2.51.2, bmcd#98). On a v2.4 board a BMC reboot cuts the power of
  the nodes and the daemon switches them back on at start, but left the time of
  the last switch from the UI or the API, so the page showed a stale one. A cold
  boot stamps every node it powers on; a restart of the daemon under running nodes
  keeps the stamps. Reported by DingoDogz on Discord, from a v2.4 board.
- **A node's power-on time is no longer inflated, or cut short, by a step of the
  clock** (bmcd 2.51.3, bmcd#100). The time was the difference of two readings of
  the wall clock, and a v2.4 board has no battery: after a BMC reboot the kernel
  starts from a stale time and chronyd steps the clock about two minutes later.
  On our own v2.4 board (firmware v2.58.0-rc.2, bmcd 2.51.2) chronyd stepped it by
  130.4 s and node 1 reported 139 s and then 153 s after about 30 to 45 s on. The
  stamp now also records the boot clock, which a step of the wall clock does not
  move, and the time within one boot is its difference. The original report was
  DingoDogz's, on Discord.
- **A node that was running is switched back on after a flash**, and `type=reset`
  goes through the same path as a power request, so the state the API reports and
  the rails agree (bmcd 2.51.0, bmcd#88, BMC-Firmware#122 and #129; #122 reported
  by Daniel Steinhauf, the power-state problem found by Adrian Berger's
  simulation). See Changed for what a client may notice.
- **Every request of the web interface has a limit, so a lost board shows within
  seconds** (BMC-UI 4.9.0, BMC-UI#71, BMC-Firmware#121). Reads time out after 8
  seconds, state changes after 15, long operations after 2 minutes; a change that
  got no answer says "The board did not answer. The change may or may not have
  been applied", and the page never reloads itself during an upload, install,
  flash or backup. Found by Daniel Steinhauf in Safari 26.6.2.
- **The serial console shows its last line** (BMC-UI 4.9.0, BMC-UI#72,
  BMC-Firmware#125). The terminal was fitted one row too tall, so the line with the
  cursor ran under the clipped edge. Found by Daniel Steinhauf in Safari.
- **The install dialog no longer allows a second install, and closes when you
  confirm** (BMC-UI 4.9.1, BMC-UI#76). It stayed open until the board answered and
  "Continue" stayed enabled, so pressing it twice started a second install while
  the first was still writing the spare slot. Progress, a failure that stays until
  dismissed and the "Staged" notice with "Reboot to apply" show on the page.
  Reported by DingoDogz on Discord.

### Changed

- **`force=1` means "cancel what is staged, then stage this"**, on both the upload
  and `firmware_install`
  ([#128](https://github.com/excavador-turing/BMC-Firmware/issues/128), Adrian
  Berger). `firmware_install` answered 409 "pass force=1 to replace it" and then
  refused `force=1`: bmcd skipped its own check and ran `tpi-selfupdate`, which
  has no force option. The upload path honoured it by writing over the staged
  volume with `nextboot` still pointing at it. Both now unstage first, under the
  lock. If the install that follows fails, nothing is staged and the board boots
  what it runs. The 409 names the three ways out: reboot, unstage, `force=1`.
- **A firmware transfer is refused while another transfer runs**, instead of
  replacing it (#127, in bmcd).
- **The promotion history counts "tentative boot; checking" lines**, not any line
  with "tentative boot" in it, so the new discard line is not an attempt (bmcd).
- **The kernel no longer probes the unused display pipeline**
  ([#143](https://github.com/excavador-turing/BMC-Firmware/pull/143), landed as
  [#146](https://github.com/excavador-turing/BMC-Firmware/pull/146), Refs #138).
  The BMC has no panel, but the display mixers and timing controllers were
  enabled in the kernel's device tree and printed `Fixed dependency cycle(s)`
  at boot. Five nodes are now disabled for the kernel; U-Boot's device tree is
  unchanged. Written by Daniel Steinhauf
  ([@danste22](https://github.com/danste22)).
- **The kernel mounts the EROFS root without probing every filesystem first**
  ([#144](https://github.com/excavador-turing/BMC-Firmware/pull/144), landed as
  [#147](https://github.com/excavador-turing/BMC-Firmware/pull/147), Refs #139).
  `boot.scr` passed `root=` without `rootfstype`, so the kernel tried each
  built-in filesystem and logged exFAT and F2FS errors against the root device.
  It now passes `rootfstype=erofs`; the NAND and the SD root are both EROFS,
  and an F2FS or exFAT card still mounts. Written by Daniel Steinhauf
  ([@danste22](https://github.com/danste22)); an SD-card boot is still to be
  confirmed.
- **A reset of a node that is off is refused with a 409**, where it used to power
  the node on, and **a node that was running is switched back on after a flash**
  (bmcd 2.51.0, bmcd#88). **Behaviour change:** a client that used `type=reset` to
  switch a node on must use `type=power`, and anyone who relied on a flashed node
  staying off must switch it off before flashing.
- **`tpi firmware install --force` cancels what is staged, then installs**
  (tpi 2.1.0, tpi#36, BMC-Firmware#128, found by Adrian Berger). The flag is
  unchanged; its help now says what it means.
- **tpi's AUR workflow is removed and its install instructions point at this
  fork** (tpi 2.1.0, tpi#35, BMC-Firmware#123, found by Daniel Steinhauf). The
  workflow never ran, could not have published, and would have built the wrong
  thing.

### Tests

`tests/osupdate.sh` (the order, with a trace of every tool and what was on disk
when `nextboot` was armed; the lock), `tests/osunstage.sh`,
`tests/selfupdate-failure.sh` (the note is handed over before `osupdate` runs;
the lock; EBUSY) and `tests/gate.sh` (notes missing, notes stale, the lock held,
`start()` end to end, the stager's retries). The CI mutation step has a mutation
for each of these, so a suite that cannot say no fails.

- `tests/hw-validate.sh` is a script to run on a flashed board (it is not
  installed in the image). It compares `br0` with the EEPROM MAC, fails the USB
  getty check only when the getty is respawning, and takes `dsa` as the CPU
  conduit
  ([#142](https://github.com/excavador-turing/BMC-Firmware/pull/142), by Daniel
  Steinhauf, [@danste22](https://github.com/danste22)). The three changes above
  each add a check to it.
- `tests/kexec-reboot.sh` checks the kexec reboot's decisions with stubs for
  kexec, fw_printenv, mount, umount and the device tree tools: every refusal
  ends in a normal reboot, `exec` starts only what was loaded, in the order
  sync, `umount -a -r`, `/proc` and `/sys` again, `kexec -e`; the log's lines,
  its cap and every `status` verdict. It runs in CI under dash and busybox
  ash.

## [v2.57.0] — 2026-11-25

v2.56.0 was never published; its changes ship in v2.57.0, together with the
security fixes below.

Pins **bmcd 2.50.2** (v2.55.0 had 2.49.0), **tpi 2.0.1** (2.0.0) and **BMC-UI
4.8.1** (4.8.0). The kernel stays at 6.18.63. Three security fixes in the
daemon (two reported by adberger), the RK1 flash path moves to `rockusb` 0.4,
the hashing and checksum loops are built for speed, and the console node picker
is readable under the pointer. There is nothing to do on a board or in a script: no
behaviour a client relies on changes.

Thanks to adberger ([@adberger](https://github.com/adberger)) for
[BMC-Firmware#132](https://github.com/excavador-turing/BMC-Firmware/issues/132)
and
[BMC-Firmware#130](https://github.com/excavador-turing/BMC-Firmware/issues/130),
found with a deterministic simulation test of the board and by reading the code.
Thanks to Daniel Steinhauf ([@danste22](https://github.com/danste22)) for
bmcd [#85](https://github.com/excavador-turing/bmcd/pull/85) (his commit kept),
for the `opt-level` suggestion in
[BMC-Firmware#93](https://github.com/excavador-turing/BMC-Firmware/issues/93),
and for tpi [#33](https://github.com/excavador-turing/tpi/pull/33) (his commit
kept, for [BMC-Firmware#115](https://github.com/excavador-turing/BMC-Firmware/issues/115)).

### Upgrading

Nothing changes for whatever talks to a board: scripts, `tpi` 2.0 and BMC-UI 4.8
keep working as they did with v2.55.0. A client that percent-encodes the path of
an API request (no client we know of does) now gets 400.

### Security

- **A percent-encoded path no longer slips past the GET and cross-site
  refusals** (bmcd 2.50.1, bmcd#90, Refs #132, reported by adberger). The
  daemon's refusal of a state change over GET or HEAD (405) and of a cross-site
  one (403) read the raw request path, while the router matches the decoded
  one, so spellings such as `/api/b%6dc` reached the same handlers without
  either refusal. Authentication still applied; what was lost is the protection
  for a credential the browser attaches by itself (a client certificate, a
  trusted proxy's identity header). The policy now reads the path the router
  matched, a request under `/api/bmc` with percent-encoding in its path is
  refused with 400, and the `?opt=set` handler itself refuses GET and HEAD.
- **`bmcd.bin` is replaced durably** (bmcd 2.50.1, bmcd#89, Refs #130, reported
  by adberger). The store of the power state, USB mode and node information was
  renamed into place without flushing its data, so a power cut on UBIFS could
  leave bmcd starting on new, default storage. It is written through
  `write_durably` now: data flushed before the rename, directory after.
- **The serial console WebSocket refuses a handshake opened from another site**
  (bmcd 2.50.2, bmcd#93, found in our own review). The console reads and writes
  a node's UART. A handshake is a `GET`, so the cross-site refusal for state
  changes did not see it, and a browser does not hold a WebSocket to the
  same-origin policy. Behind a reverse proxy that authenticates with a client
  certificate the browser sends no token of its own, so a page on another site
  could open the console; directly on the board it was not reachable this way.
  A handshake whose `Sec-Fetch-Site` is not `same-origin` or `none` is now 403,
  and without that header one whose `Origin` is not the `Host`. `tpi`, `curl`
  and BMC-UI, which opens the socket on its own host, are served as before.

### Changed

- **The RK1 flash path uses `rockusb` 0.4** (bmcd 2.50.0, bmcd#85, step 3 of
  BMC-Firmware#93). `rockusb` 0.2.0 to 0.4.0 is the library that puts an RK1
  (RK3588) into USB download mode and loads its SPL loader before the eMMC is
  written; the bytes it sends are the same. Written by Daniel Steinhauf, who
  flashed an RK1 three times with it on a board (our own RK1s all run a live
  cluster, so we did not reflash one for this). Its new crates
  (`maybe-async-cfg` and the proc-macro crates it builds with,
  `strum` 0.28) all come from crates.io and passed `cargo deny`. The RK1 flash
  path is tested by him, not by us.
- **`sha2`, `crc` and `crc32fast` are built at `opt-level = 3`** (bmcd 2.50.0,
  bmcd#86, suggested by Daniel Steinhauf in BMC-Firmware#93). The rest of bmcd
  stays at `"z"`; these three run the per-byte loops of a flash (the SHA-256 of
  the image, the CRC-64 of what is written to the node, the CRC-32 of the board
  EEPROM) and cost a few KB. Since #117 the daemon is built to its own
  `[profile.release]`, so this is what reaches the image.
- **The token and certificate-pin file helpers exist once in `tpi`** (tpi 2.0.1,
  tpi#33, BMC-Firmware#115). A refactor by Daniel Steinhauf with no change in
  behaviour: the same files, paths and modes.
- **BMC-UI 4.8.1: the selected node stays readable on hover** (BMC-UI#69). In the
  node picker of the Console, Flash Node and USB pages, hovering the selected
  segment turned its text to the page colour, dark on dark in the light theme and
  light on light in the dark theme. It keeps its own colours now.

### Tested

- On two Turing Pi 2 v2.5 boards, eight compute nodes, with v2.57.0-rc.2
  (2026-11-24): both boards updated over the network, board B first, then board
  A; every gate passed and no compute node lost power. A BMC reboot adopts the
  live power state, the switch VLAN configuration is unchanged and the power
  latch shadow is valid.
- The security fixes, on the hardware:
  - a percent-encoded path under `/api/bmc` (`/api/b%6dc`) answers 400;
  - the serial console WebSocket handshake answers 403 when `Sec-Fetch-Site` is
    `cross-site` or `same-site`, and 403 for a foreign `Origin`;
  - it answers 101 (the socket opens) when `Origin` equals the `Host`, and 101
    with no `Origin` at all (`tpi`, `curl`);
  - a state change sent as GET answers 405 with `Allow: POST`, while the same
    change sent as POST works.
- The serial console connects in a browser (confirmed 2026-11-25).
- Components in the image: bmcd 2.50.2, tpi 2.0.1, BMC-UI 4.8.1.
- BMC-UI 4.8.1: the selected node stays readable on hover (confirmed in a
  browser).
- Response times did not change with the earlier v2.56.0 pre-release: about
  0.135 s per request on the board.
- The RK1 flash path (`rockusb` 0.4) was tested by Daniel Steinhauf
  ([@danste22](https://github.com/danste22)), three flashes on an RK1. Our eight
  RK1s all run a live cluster, so we did not reflash one to test it.
- The speed of a node flash's checksums was not measured by us. The three
  checksum crates are built at full speed; everything else is unchanged.

## [v2.55.0] — 2026-11-24

Pins **bmcd 2.49.0** (it was 2.48.0); tpi stays at 2.0.0 and BMC-UI at 4.8.0.
The kernel stays at 6.18.63. The daemon now refuses every state change over GET,
and the daemon and tpi are built smaller. Read "Breaking changes" before you
update a board that a script or an older client talks to.

Thanks to Daniel Steinhauf ([@danste22](https://github.com/danste22)) for
[BMC-Firmware#109](https://github.com/excavador-turing/BMC-Firmware/issues/109)
and its fix, bmcd [#73](https://github.com/excavador-turing/bmcd/pull/73)
(carried on as [#83](https://github.com/excavador-turing/bmcd/pull/83), his
authorship kept), and for the review that found the rest
([#93](https://github.com/excavador-turing/BMC-Firmware/issues/93),
[#99](https://github.com/excavador-turing/BMC-Firmware/issues/99)).

### Upgrading

This is the release that ends v2.54.0's transition for state changes over GET.
Three things change for whatever talks to a board. The details are under
"Breaking changes".

1. **Scripts and integrations that change state with GET must use POST**
   (`curl -X POST`), with a Bearer token as before. A Bearer token no longer
   saves a GET: it answers 405 with `Allow: POST`.
2. **A workstation `tpi` must be 2.0 or newer.** Older `tpi` sends GET for a
   state change and is refused. `tpi` 2.0.0 sends POST (and still needs its
   one-time `--pin` for a self-signed board, see v2.54.0).
3. **A web UI served separately from the board** (for example behind a reverse
   proxy) **must be BMC-UI 4.8.0 or newer**. The one this firmware ships is
   4.8.0. A custom `www` bundle that needs an inline script or an external host
   has to be built to the new Content-Security-Policy.

### Breaking changes

- **Every state change over GET is refused, whatever the credential** (bmcd
  2.49.0, bmcd#73/#83, BMC-Firmware#109). v2.54.0 still served the GET forms of
  a state change (every `opt=set` type, the upload cancel and the backup) with a
  Bearer token, so that older clients kept working. That transition is over:
  those requests answer 405 with `Allow: POST`, with a Bearer token, with Basic
  or with none. A workstation `tpi` must be 2.0 or newer, a separately served
  BMC-UI must be 4.8.0 or newer (the BMC-UI this firmware ships is 4.8.0), and
  scripts must use `curl -X POST`. The backup, the cancel and the transfer are
  routed on POST only, and the OpenAPI document no longer lists their GET forms.

### Security

- **The web interface is served with a Content-Security-Policy** (bmcd 2.49.0,
  bmcd#81, BMC-Firmware#99). `script-src 'self'`, no inline script and no
  `eval`, so an injected `<script>` does not run, and a page cannot post a form
  elsewhere. It was written against the BMC-UI 4.8.0 bundle. Safari before 15.4
  does not match a same-host WebSocket against `connect-src 'self'`, so the
  serial console needs Safari 15.4 or newer.
- **Two dependency decisions are written down** (bmcd 2.49.0, bmcd#80, #82): the
  `cookie` 0.16 advisory is accepted because the affected code is not compiled
  in, and bincode 1 stays for `bmcd.bin` on purpose, each with its reason in
  `deny.toml`.

### Changed

- **bmcd and tpi are built with their own release profile.** Buildroot's cargo
  infrastructure sets `CARGO_PROFILE_RELEASE_OPT_LEVEL`, `_LTO` and
  `_CODEGEN_UNITS` for every package, and environment variables outrank the
  manifest, so the `[profile.release]` of bmcd and tpi (fat LTO, one codegen
  unit, `opt-level = "z"`) never reached the image: both were built at `-O2`
  with no LTO and 16 codegen units. `tp2bmc/external.mk` now unsets those three
  variables for the two packages, and the profile in their `Cargo.toml` decides.
  The build log also prints the installed size of both binaries. Spotted by
  Daniel Steinhauf ([@danste22](https://github.com/danste22)) in his review.
  Measured in two full CI builds of the same tree: `/usr/bin/bmcd` 14.3 MB to
  9.1 MB (-36.5 %), `/usr/bin/tpi` 5.0 MB to 2.8 MB (-44.0 %); the build takes
  about four minutes longer. (#117)
  Refs [#93](https://github.com/excavador-turing/BMC-Firmware/issues/93).

### Tested

- On two Turing Pi 2 v2.5 boards, eight compute nodes, with v2.55.0-rc.1
  (2026-11-24): the update over the network with `tpi-selfupdate`; a BMC reboot
  adopts the live power state with no node power-cycled; the switch VLAN
  configuration is unchanged; the power latch shadow is valid.
- Every state change sent as GET answers 405 with `Allow: POST`, while the same
  change sent as POST works.
- Response times do not change with the smaller build: about 0.13 s per request
  on the board, the same as with v2.54.0-rc.1.

## [v2.54.0] — 2026-11-24

A security release, from a careful review of the BMC by Daniel Steinhauf
([@danste22](https://github.com/danste22)). It pins **bmcd 2.48.0**,
**tpi 2.0.0** and **BMC-UI 4.8.0** (they were 2.47.0, 1.11.1 and 4.7.0), and the
board keeps its TLS key when it renews its own certificate. The kernel stays at
6.18.63. Several changes below break a script or an older client; read
"Breaking changes" before you update a board that something else talks to.

Thanks to Daniel Steinhauf ([@danste22](https://github.com/danste22)) for a
careful security review of the BMC —
[BMC-Firmware#88](https://github.com/excavador-turing/BMC-Firmware/issues/88)–[#101](https://github.com/excavador-turing/BMC-Firmware/issues/101),
[#109](https://github.com/excavador-turing/BMC-Firmware/issues/109),
[#110](https://github.com/excavador-turing/BMC-Firmware/issues/110),
[#112](https://github.com/excavador-turing/BMC-Firmware/issues/112) — and for
the fixes across bmcd, tpi, BMC-UI and this firmware. His pull requests, with
the replacement pull requests that carried his commits (his authorship is kept):

- **bmcd:** [#64](https://github.com/excavador-turing/bmcd/pull/64),
  [#65](https://github.com/excavador-turing/bmcd/pull/65),
  [#66](https://github.com/excavador-turing/bmcd/pull/66),
  [#70](https://github.com/excavador-turing/bmcd/pull/70) (merged through #76),
  [#71](https://github.com/excavador-turing/bmcd/pull/71) (through #78),
  [#72](https://github.com/excavador-turing/bmcd/pull/72) (through #77) and
  [#74](https://github.com/excavador-turing/bmcd/pull/74). His
  [#73](https://github.com/excavador-turing/bmcd/pull/73) (refuse every state
  change on GET, BMC-Firmware#109) waits for the release after this one, so
  the clients move first.
- **tpi:** [#23](https://github.com/excavador-turing/tpi/pull/23),
  [#21](https://github.com/excavador-turing/tpi/pull/21) (carried on as
  [#27](https://github.com/excavador-turing/tpi/pull/27)),
  [#22](https://github.com/excavador-turing/tpi/pull/22) (as
  [#29](https://github.com/excavador-turing/tpi/pull/29)),
  [#24](https://github.com/excavador-turing/tpi/pull/24) (as
  [#30](https://github.com/excavador-turing/tpi/pull/30)),
  [#25](https://github.com/excavador-turing/tpi/pull/25) (as
  [#28](https://github.com/excavador-turing/tpi/pull/28)) and
  [#26](https://github.com/excavador-turing/tpi/pull/26) (as
  [#31](https://github.com/excavador-turing/tpi/pull/31)).
- **BMC-UI:** [#62](https://github.com/excavador-turing/BMC-UI/pull/62),
  [#63](https://github.com/excavador-turing/BMC-UI/pull/63) (landed as
  [#66](https://github.com/excavador-turing/BMC-UI/pull/66)),
  [#64](https://github.com/excavador-turing/BMC-UI/pull/64) (landed as
  [#67](https://github.com/excavador-turing/BMC-UI/pull/67)) and
  [#65](https://github.com/excavador-turing/BMC-UI/pull/65).
- **BMC-Firmware:** [#108](https://github.com/excavador-turing/BMC-Firmware/pull/108).

### Upgrading

Four things change for whatever talks to a board. The details are under
"Breaking changes".

1. **Workstation `tpi` 2.0.0 verifies certificates.** Pin a self-signed board
   once with `tpi --host <board> --pin <sha256>` (or `TPI_PIN`), or use
   `--insecure`.
2. **Scripts that change state with GET and Basic auth must switch to POST or a
   Bearer token.** GET with a Bearer token still works in this release only.
3. **A web UI served separately from the board** (for example behind a reverse
   proxy) **must be BMC-UI 4.8.0 or newer**, because state changes now need
   POST.
4. **On-board scripts reach the API with `/run/bmcd/local-token`**
   (`Authorization: Bearer $(cat /run/bmcd/local-token)`).

### Breaking changes

- **tpi 2.0.0 checks the board's certificate** (tpi#21, #27). A self-signed
  board is refused until you tell tpi which certificate is yours, once per
  board: run any command, compare the fingerprint it prints with the board's
  own (BMC-UI, Security, Certificates, or `openssl x509 -in
  /etc/ssl/certs/bmcd_cert.pem -noout -fingerprint -sha256` on the serial
  console), then run once with `--pin <fingerprint>` (or `TPI_PIN`). `--insecure`
  (or `TPI_INSECURE=1`) skips the check, for a lab. On the board itself,
  `tpi` still skips the check for `127.0.0.1` and `::1`, and only for those:
  `--host localhost` is a name, not a loopback address, and is verified like
  any other host. Use `--host 127.0.0.1` or no `--host`.
- **Scripts on the board need the local token** (bmcd 2.48.0, bmcd#72/#77).
  The loopback exemption is gone: a request from `127.0.0.1` with no credential
  answers 401. At every start bmcd writes a 64-character token to
  `/run/bmcd/local-token` (directory 0700, file 0600) and accepts it as a
  Bearer token from a loopback peer only:
  `Authorization: Bearer $(cat /run/bmcd/local-token)`. The on-board `tpi` does
  this by itself for `127.0.0.1` and `::1` when no credentials are given. The
  firmware's own scripts were checked: the promotion gate asks for the static
  page at `https://127.0.0.1/` and for `/metrics` on port 9110, neither of which
  is the API, and no script calls the API otherwise.
- **A state change over GET needs a Bearer token** (bmcd#72 through #77). Every
  `opt=set` type on `/api/bmc`, the upload cancel and the backup are POST now.
  Their GET forms are served for one more release, with a Bearer token only, so
  older `tpi` and BMC-UI keep working; with Basic or no credential they answer
  405 with `Allow: POST`. Scripts should use `curl -X POST`. tpi 2.0.0 and
  BMC-UI 4.8.0 send POST, and fall back to GET on a 405 from an older board.
- **A firmware file name must be one safe path component** (bmcd#64). A `file`
  outside `[A-Za-z0-9._-]`, or `.` or `..`, is refused with 400 for
  `type=firmware`; a browser download named `tp2-bmc-firmware (1).tpu` has to be
  renamed first.
- **The login body is capped** (bmcd#65): over 4 KiB answers 413, and one that
  is not complete within 5 seconds answers 408.
- **Basic is refused on a browser's request, and a cross-site state change
  answers 403** (bmcd#72 through #77). A request that carries `Origin`,
  `Referer` or `Sec-Fetch-*` and authenticates with Basic is refused; a state
  change whose `Sec-Fetch-Site` is `cross-site` or `same-site` is refused
  whatever the credential.
- **A password change ends every session, the caller's included** (bmcd#72).
  BMC-UI tabs and cached `tpi` tokens sign in again. `POST /api/bmc/logout`
  revokes just the token that sends it, and BMC-UI 4.8.0 uses it on logout.
- **A backup no longer holds secrets** (bmcd#72). It leaves out `etc/shadow*`,
  `etc/gshadow*`, every `.pem` or `*key*` under `etc/ssl`, and the SSH host
  keys. A restore only writes what the archive holds, so the board it goes back
  onto keeps its own password, certificate and host keys.
- **HTTP/2 is gone** (bmcd#71 through #78). Browsers and `curl` are unaffected;
  `curl --http2-prior-knowledge` fails.
- **tpi caches its login token per board**, mode 0600, and sends it only back to
  the board that issued it (tpi#22, #29). Log in once again after the update. A
  failed `tpi flash` now exits 1 (tpi#24, #30).
- **A flash starts about one second later** (bmcd#74). A node that was running
  is held off for one second before it is switched on to flash; a node that had
  not powered down in a fraction of a second never read the USB boot pin.

### Changed

- **bmcd 2.48.0** is a security release. A caller-chosen firmware name no
  longer reaches a shell (`osupdate` runs with the path as one argument); login
  no longer holds the one authentication lock while the body is read or the
  password is hashed; the UI sends `frame-ancestors 'none'`, `nosniff` and
  `X-Frame-Options: DENY`; the serial history leaves the unsound ring buffer.
  A switch command no longer blocks a worker, and a client that goes away
  mid-change no longer lets the next one interleave; a stopped firmware copy
  deletes its staging directory; the shadow watcher no longer panics or stops;
  a persistency value that cannot be read or written is an error the API
  reports. (bmcd#64, #65, #66, #70 through #78.) The release profile change in
  bmcd#78 does not reach the board: Buildroot overrides the cargo release
  profile.
- **tpi 2.0.0** verifies the board's certificate and remembers its key per host,
  keeps the cached token private, aborts a non-ASCII password edit, sends state
  changes as POST and uses the board's local token on loopback. It is built on
  reqwest 0.13 with ring, and its releases carry a `SHA256SUMS`.
- **BMC-UI 4.8.0**: the power switch waits for the board's answer, a change made
  offline fails at once, logout revokes the token on the board, a failed node
  flash or firmware upload no longer logs an unhandled promise, and the backup
  is taken only if the answer is a gzip archive. Building needs Node 26.
  (BMC-UI#62 through #65.)
- **bmcd 2.48.0, tpi 2.0.0 and BMC-UI 4.8.0** are the pinned versions (the
  latest of each).

### Fixed

- **The board keeps its TLS key when it renews its own certificate**
  ([#108](https://github.com/excavador-turing/BMC-Firmware/pull/108), by
  [@danste22](https://github.com/danste22); BMC-Firmware#90). A renewal 30 days
  before expiry and a reissue after a rename both made a new key, so every
  renewal would have broken the pin tpi 2.0.0 keeps. Both paths now sign the new
  certificate with the key already on disk; a new key is made only when there is
  none or the key is not the certificate's own. The SHA-256 of the certificate
  changes, the key does not. A board whose key must be replaced needs
  `/etc/ssl/certs/bmcd_key.pem` deleted before the generator runs.

### Tested

- On both of our v2.5 boards with v2.54.0-rc.1: the over-the-air update; a BMC
  reboot adopts the live power state with no node reset; the on-board `tpi`
  works without a password; the API refuses unauthenticated loopback calls; the
  TLS key is unchanged across a reboot; the fleet UI works through a gateway.

## [v2.53.0] — 2026-11-21

A small, careful release. The kernel now tells bmcd which nodes are powered
through sysfs, so the daemon no longer needs `/dev/mem` for it, and the API and
`tpi reboot` help say plainly what a BMC reboot does on each board revision.
Pins **bmcd 2.47.0**, **tpi 1.11.1** and **BMC-UI 4.7.0** (they were 2.46.0,
1.11.0 and 4.7.0); the kernel stays at 6.18.63.

Thank you, [@danste22](https://github.com/danste22) (Daniel Steinhauf) and
Sven Rademakers. The shadow-word contract that this release exports through
sysfs is the one Daniel carried to the 6.18 kernel (`tp2/power/0002`), from the
original idea in Sven's 2024 patch in turing-machines/BMC-Firmware; thanks to
both.

### Added

- **The latch shadow word and the boot cookie in sysfs.** A new kernel patch,
  `tp2/power/0003`, makes the gpio-latch driver export two read-only
  attributes on its platform device: `/sys/bus/platform/devices/gpio-latch/shadow`
  (the shadow word, `0x%08x`) and `.../shadow_valid` (`1` when the bootloader's
  boot cookie is present). A daemon no longer needs `/dev/mem` to learn which
  nodes are powered. The words stay in SoC SRAM and `/dev/mem` reads them as
  before, so bmcd 2.46.0 keeps working. The shadow-word contract is the one
  [@danste22](https://github.com/danste22) carried to 6.18 (`tp2/power/0002`,
  from Sven Rademakers' 2024 patch); that patch is untouched. The attributes are
  documented in `Documentation/ABI/testing/sysfs-platform-gpio-latch`
  ([#104](https://github.com/excavador-turing/BMC-Firmware/pull/104)).

### Changed

- **bmcd 2.47.0 reads which nodes are powered from `shadow` and `shadow_valid`
  in sysfs, and no longer needs `/dev/mem` for it
  ([bmcd#61](https://github.com/excavador-turing/bmcd/pull/61)).** On
  firmware without `tp2/power/0003` it falls back to `/dev/mem`, and on a v2.4
  board, which has no latch, to the node enable lines. What counts as a powered
  node does not change.
- **A v2.4 board power-cycles its modules on a BMC reboot, and bmcd says so
  ([bmcd#62](https://github.com/excavador-turing/bmcd/pull/62)).** The
  `/reboot` API text and the README now say that a BMC reboot keeps the modules
  running on a v2.5 board and power-cycles them on a v2.4 board.
- **tpi 1.11.1: `tpi reboot --help` is correct for v2.4 and v2.5
  ([tpi#19](https://github.com/excavador-turing/tpi/pull/19)).** It says the
  same as the API, for both board revisions. Help text only.
- **bmcd 2.47.0, BMC-UI 4.7.0 and tpi 1.11.1** are the pinned versions (the
  latest of each).

### Tests

- bmcd has new tests that pin how a switch change handles failure at the
  confirm, apply and revert steps
  ([bmcd#60](https://github.com/excavador-turing/bmcd/pull/60)).

### Tested

- On two v2.5 boards with v2.53.0-rc.1: a BMC reboot and a restart of bmcd both
  adopt the live power state, with no node reset.
- Earlier the same day, on the same two boards with v2.52.0, which reads the
  same shadow contract from `/dev/mem`: a BMC reboot with one node off kept it
  off, and a real power pull restored the saved state (a node that was off
  stayed off).

### Known issue

- **One over-the-air write was seen to fail, on one board (v2.52.0).** Writing
  the image with `tpi-selfupdate` failed with a UBI write timeout on the final
  block (`ubiupdatevol: error 110`). The firmware the board was running is
  untouched and still boots. If an over-the-air write fails, power-cycle the
  board, then retry or flash from the SD card. The cause is not found yet.

## [v2.52.0] — 2026-11-21

LACP on the two uplink ports, and the nodes' power state kept across a BMC
reboot on Linux 6.18. Pins **bmcd 2.46.0**, **BMC-UI 4.7.0** and **tpi 1.11.0**
(they were 2.44.0, 4.6.1 and 1.10.0); the kernel stays at 6.18.63.

LACP is off unless you turn it on: a board that does not use it changes in
nothing.

Thank you, [@danste22](https://github.com/danste22) (Daniel Steinhauf). The
whole LACP work in this release is his: the kernel's hardware LAG patches for
the RTL8370MB-CG, the bonding, the SMI arbiter driver, the bmcd LACP uplink,
the BMC-UI Switch page and the `tpi` commands. He also tested it on a board
against a Zyxel LACP switch and wrote up the result
([#79](https://github.com/excavador-turing/BMC-Firmware/pull/79),
[#87](https://github.com/excavador-turing/BMC-Firmware/pull/87),
[bmcd#50](https://github.com/excavador-turing/bmcd/pull/50) →
[bmcd#56](https://github.com/excavador-turing/bmcd/pull/56),
[BMC-UI#58](https://github.com/excavador-turing/BMC-UI/pull/58) →
[#60](https://github.com/excavador-turing/BMC-UI/pull/60),
[tpi#16](https://github.com/excavador-turing/tpi/pull/16) →
[#17](https://github.com/excavador-turing/tpi/pull/17)). His commits keep his
authorship, and the copyright and `Signed-off-by` lines are his.

### Added

- **LACP uplink: `ge0` and `ge1` as one 802.3ad `bond0` on the RTL8370
  hardware LAG, by @danste22 (#79, #87, bmcd#50, BMC-UI#58, tpi#16), thanks!**
  Three kernel patches (`net-dsa/0014` to `0016`) offload a Linux bond onto the
  switch chip's own trunk hardware, `CONFIG_BONDING` is built in, and the
  kernel command line carries `bonding.max_bonds=0`, so no `bond0` exists until
  ifupdown-ng creates the configured one. bmcd 2.46.0 creates `bond0` (802.3ad,
  `layer2+3` hash, fast LACP) over `ge0` and `ge1` when the switch asks for
  `second_uplink: lag`, and writes it into `/etc/network/interfaces` so the bond
  is up before the daemon starts. BMC-UI 4.7.0 has the LACP switch and the
  `flat-lag` and `trunk-lag` presets on the Switch page, and tpi 1.11.0 has
  `tpi network switch apply --preset flat-lag` (or `trunk-lag`, or
  `--second-uplink lag`). A change goes through the usual confirm window and is
  put back automatically if it is not confirmed; if the uplink never forwards
  after an apply, bmcd reverts anyway, 60 s after the window would have ended. A
  hand-written `/etc/network/interfaces` needs an explicit opt-in (the checkbox,
  `--replace-hand-written`, or `replace_hand_written: true`), and only when the
  change turns LACP on. A `bond0` that bmcd did not create is refused. The
  switch at the other end needs LACP on both ports. Nothing creates a bond by
  itself: without one in `/etc/network/interfaces` the board stays the flat
  `br0` it is today. `tests/lag-parts.sh` checks the kernel pieces offline. The
  patches keep their `From:` and `Signed-off-by:` headers.

  Tested by @danste22 on a Zyxel LACP switch: both ports in one aggregator,
  `ge0` alone (the bond keeps its carrier and nothing is sent to the dead
  port), the automatic revert in both directions, and an upstream without LACP.
  We tested it on two boards with LACP off, which is how every board runs it by
  default. Each part was carried on from his pull request with his commits kept
  under his authorship ([bmcd#56](https://github.com/excavador-turing/bmcd/pull/56),
  [BMC-UI#60](https://github.com/excavador-turing/BMC-UI/pull/60),
  [tpi#17](https://github.com/excavador-turing/tpi/pull/17)).

### Fixed

- **A reboot of the BMC on the 6.18 kernel is read as a warm boot again
  (bmcd 2.46.0).** bmcd up to 2.45.0 logged `cold boot: restoring persisted
  power state` after every reboot of the BMC on 6.18 (v2.51.0), with all four
  modules running, where on 6.12 it adopted the live state. The saved state was
  then restored over the live one, so a node that was off in the database but on
  in fact was switched off. bmcd now reads which nodes are powered from the
  latch shadow word that the kernel's gpio-latch patch keeps in SoC SRAM (the
  cooperative contract with the bootloader that
  [@danste22](https://github.com/danste22) carried to 6.18, with the original
  idea from Sven Rademakers, whose 2024 patch in turing-machines/BMC-Firmware
  started it; thanks to both), and requests the node enable lines with that
  value, so starting the daemon no longer pulses running modules either
  ([bmcd#58](https://github.com/excavador-turing/bmcd/pull/58)). A cold boot
  still restores the persisted state. No kernel change.
- **`tpi-selfupdate` cleans up after a failed update and says what to do
  ([#102](https://github.com/excavador-turing/BMC-Firmware/pull/102)).** A
  write that failed on the last partial LEB (`ubiupdatevol: ... error 110`)
  left the ~39 MB download in `/mnt/overlay`, which has very little room, and
  printed nothing about the state the board was in. After a write error other
  than EIO UBI goes read-only until the next boot, so retrying is useless and
  even `tpi reboot` can fail. The download is now removed on every exit
  (failure, checksum mismatch, interrupted transfer, SIGINT/SIGTERM) and only
  that file, under a name carrying the PID so a file already in the directory
  is never touched. A failed write exits 1 and states that the running firmware
  is untouched and will boot, that UBI may be read-only, and to power-cycle the
  board and retry or flash from the SD card. `--keep` keeps the image only
  after a successful write.
- **Staging says when it is not on the SD card.** The card was already
  preferred; it is now also required to be writable (a card remounted read-only
  after an error used to be picked and then failed), and the script names the
  reason when it falls back to the overlay or `/tmp`.

### Changed

- **bmcd 2.46.0, BMC-UI 4.7.0 and tpi 1.11.0** are the pinned versions (the
  latest of each).

### Known issue

- **One over-the-air write was seen to fail, on one board.** Writing the image
  with `tpi-selfupdate` failed with a UBI write timeout on the final block
  (`ubiupdatevol: error 110`). The firmware the board was running is untouched
  and still boots. Power-cycle the board, then retry or flash from the SD card
  (`tpi-selfupdate` now says so itself). The cause is not found yet.

### Tests

- `tests/selfupdate-failure.sh` covers the failure paths with stubbed `curl`,
  `df` and `osupdate`, under dash and busybox ash; the mutation check in
  `checks.yml` fails if the cleanup, the advice or the writability test is
  removed.

## [v2.51.0] — 2026-11-20

Linux 6.18.63. bmcd 2.44.0, BMC-UI 4.6.1 and tpi 1.10.0 are unchanged.

### Changed

- **Linux 6.18.63 LTS and the mainline rtl8365mb switch driver over SMI, by
  @danste22 (#85), thanks!** The kernel moves from 6.12.109 to 6.18.63. The
  Realtek switch is now driven by the mainline `rtl8365mb` code (VLAN, FDB and
  bridge offload, backported commit by commit) on a GPIO SMI bus, and a new
  arbiter, written by @danste22, shares the two pins with the EEPROM and the
  RTC. The node power rails still hold across a BMC reboot through a rewritten
  `preserve-boot-state` patch. The default flat `br0` behaviour is unchanged.
  It ran on a board for 30 minutes as v2.51.0-rc.1 before this release. The
  hardware LAG patches of #79 are not part of it and follow in a separate change.

  Credit where it is due: the preserve-boot-state patch builds on work by Sven
  Rademakers, and the RTL8370MB-CG chip row, the mv64xxx bus-error fix and the
  Turing Pi 2 GPIO aggregator compatible on work by Sam Edwards, all from
  turing-machines/BMC-Firmware; the PWM fan driver is Aleksandr Shubin's and
  the switch driver is mainline Linux by its authors, Alvin Šipraga and Luiz
  Angelo Daros de Luca. Copyright lines are kept.

### Added

- **The promotion gate also requires `ge0` and `ge1`, a readable EEPROM and a
  bound RTC driver.** After a new image boots, the switch, the EEPROM and the
  RTC now share two pins, so a broken hand-over between them has to stop the
  update. Interfaces are checked for existence, never for carrier: a board with
  an uplink unplugged still passes.
- **The promotion gate also requires the default gateway to answer again, if
  it answered when the update was staged.** `osupdate` (so both `tpi-selfupdate`
  and an upload through the web interface) now runs `/sbin/stage-gateway-note`,
  which records the default gateway and whether it answered a ping in
  `/mnt/overlay/staged-gateway`. On the tentative boot the gate retries for up
  to 60 s and rolls back if the gateway stays silent, so a switch driver that
  probes but carries no traffic can no longer make a board permanent and
  unreachable. A board with no gateway, or one that never answered, is not
  blocked. The check needs the staging tools of the image that is *running*, so
  it first protects the update after the one that installs it.

## [v2.50.0] — 2026-11-20

bmcd 2.44.0 and BMC-UI 4.6.1; tpi 1.10.0 is unchanged.

Fixes <https://github.com/excavador-turing/BMC-Firmware/issues/81> (a power cut
could leave a settings file empty) and
<https://github.com/excavador-turing/BMC-Firmware/issues/82> (Split and Trunk
cut the BMC off), and lets a node's console speed go back to its default.

Thanks to the people outside the project whose work is in this release:
[@danste22](https://github.com/danste22) found both problems by reading the
code, reported them as #81 and #82, and wrote the first fixes
([bmcd#48](https://github.com/excavador-turing/bmcd/pull/48) and
[bmcd#49](https://github.com/excavador-turing/bmcd/pull/49), carried on as
[bmcd#51](https://github.com/excavador-turing/bmcd/pull/51) and
[bmcd#52](https://github.com/excavador-turing/bmcd/pull/52));
[@cloudlabworks](https://github.com/cloudlabworks) wrote the fix for a
forgotten session token counting as a wrong password
([bmcd#39](https://github.com/excavador-turing/bmcd/pull/39)) and corrected the
toolchain note in the daemon's Justfile
([bmcd#40](https://github.com/excavador-turing/bmcd/pull/40)).

### Fixed

- **A power cut just after confirming a change could leave a settings file empty
  (bmcd 2.44.0, [#81](https://github.com/excavador-turing/BMC-Firmware/issues/81)).**
  The switch table, `/etc/network/interfaces`, the access overrides, the
  managed client CA and the TLS key and certificate were written to a temporary
  file and renamed, but never flushed to flash. On the board's flash a power
  cut right after confirm could leave a file with the right name and nothing in
  it: the switch fell back to Flat with no message, or the board came up with
  no network. Each of them is now flushed, and so is its directory, before the
  change counts as saved. Thanks @danste22
  ([bmcd#48](https://github.com/excavador-turing/bmcd/pull/48) →
  [#51](https://github.com/excavador-turing/bmcd/pull/51)).
- **Going from Flat to Split or Trunk cut the BMC off and the change was
  reverted (bmcd 2.44.0, [#82](https://github.com/excavador-turing/BMC-Firmware/issues/82)).**
  The switch plan took the front ports out of VLAN 1 but left the BMC's own
  bridge address in it, so the board became unreachable and the confirm window
  undid the change. The plan now puts the BMC in the VLAN the table gives it,
  joining the new one before leaving the old, so it is never in none. Thanks
  @danste22 ([bmcd#49](https://github.com/excavador-turing/bmcd/pull/49) →
  [#52](https://github.com/excavador-turing/bmcd/pull/52)).
- **A session token the board had forgotten counted as a wrong password (bmcd
  2.44.0).** A browser tab left open across a reboot sent its old token on
  every request, and each refusal counted toward banning that address, so the
  right password typed from the same machine could then be refused. An unknown
  token is still refused, but no longer counts. Thanks @cloudlabworks
  ([bmcd#39](https://github.com/excavador-turing/bmcd/pull/39)).
- **Setting a node's console speed to `null` did nothing (bmcd 2.44.0).** A
  node's speed starts as `null`, meaning 115200, but sending `null` again
  answered 200 and kept the speed that was stored. `null` now clears it and
  the open port goes back to 115200 at once, without disconnecting the web
  console. Leaving the speed out of a request still keeps it.

### Changed

- **BMC-UI 4.6.1** takes its API types from bmcd 2.44.0. Nothing in the
  interface changes.

## [v2.49.0] — 2026-11-14

bmcd 2.43.0 and BMC-UI 4.6.0; tpi 1.10.0 is unchanged.

Answers <https://github.com/excavador-turing/BMC-Firmware/issues/76>: the
console speed you set for a node now applies, and tools on the BMC can share a
node's console with the web page.

### Added

- **A console speed for each node, in Power Control (BMC-UI 4.6.0).** Each
  node's speed shows beside its name and Edit offers the usual rates, from 9600
  up to 1500000. The default stays 115200. The Console page now tells you where
  the local console devices are.
- **Shared console devices `/dev/ttyNode1` to `/dev/ttyNode4` (bmcd 2.43.0).**
  On the BMC, open `/dev/ttyNodeN` with `microcom` or `picocom` instead of
  `/dev/ttyS*`. It shows what the web console shows, and what you type reaches
  the node, so the terminal and the web console no longer split a line between
  them. Nobody has to be reading: output nobody takes is dropped and never
  holds up the node. The speed of these devices is the node's setting; a speed
  chosen in the terminal program has no effect on them. `/dev/ttyS*` stays
  locked by the daemon, so a program opened on it still reports that it cannot
  lock the port.

### Fixed

- **The console speed set for a node was stored and never used (bmcd 2.43.0).**
  Every port opened at 115200 whatever the setting said, so a node at 1500000
  showed garbage until a terminal program changed the speed. The port now opens
  at the stored speed and follows a change at once, without restarting the
  daemon or disconnecting the web console. A speed that is not a standard rate
  (300 to 3000000) is refused and nothing in that request is saved.
- **`tpi about` showed `board` followed by garbage on a board whose information
  EEPROM was never programmed (bmcd 2.43.0).** The board name, and the hardware
  revision (`v31.31.63` on an erased EEPROM), are now blank, as they are when
  the EEPROM cannot be read.

## [v2.48.0] — 2026-11-01

BMC-UI 4.5.0; bmcd 2.42.2 and tpi 1.10.0 are unchanged.

Console, Flash Node and USB show the four nodes side by side, so choosing one
is a single click instead of opening a dropdown first. Nothing else changes.

### Changed

- **Choosing a node is one click (BMC-UI 4.5.0).** The three pages that asked
  which node to act on now share one control: a row of Node 1 to Node 4 you can
  click, or move through with the arrow keys. The node you arrived with from
  another page (`?node=`) is still preselected, and what each page sends to
  the board is unchanged.

## [v2.47.0] — 2026-11-01

bmcd 2.42.2 and BMC-UI 4.4.0; tpi 1.10.0 is unchanged.

New firmware releases now show up in the Firmware page's list, the "Update
available" badge installs what it names, an upload works on a board without an
SD card, a board without a card stops showing an SD warning, and the (i) help
links reach turingpi.xyz.

If your Firmware page does not show v2.47.0 (boards on v2.46.1 or earlier can
take minutes to list it): on the BMC over SSH run
`tpi-selfupdate --tag v2.47.0 --reboot`. It downloads the image, checks its
checksum, stages it and reboots; if the new image fails its health gate, the
board goes back to the previous one by itself. Or leave the Firmware page open
for about four minutes and reload. On a Turing Pi 2 v2.4 a BMC reboot
power-cycles the nodes; on a v2.5 they keep running.

### Added

- **The "Update available" badge installs the version it names (BMC-UI
  4.4.0).** Pressing it opens the same confirmation as the list's Install
  button, which says which source and repository it installs from. If no
  configured source is the repository the update check named, the badge is
  information only and says why. It is disabled while an install, an upload
  or a flash runs, or an update is already staged.

### Fixed

- **The Firmware page keeps checking until the list arrives (BMC-UI 4.4.0).**
  The page polled the catalogue for two minutes and then stuck on "checking
  the sources now" with a greyed-out Check now, until it was reloaded. It now
  keeps asking while the daemon says it is refreshing, for up to eleven
  minutes (every 2 s at first, then every 5 s after 30 s and every 10 s after
  two minutes, and not at all while the tab is hidden). If it does give up it
  says "Still checking — the list may be out of date. Reload later." and
  Check now works again.
- **One slow or hung firmware source no longer costs the others (bmcd
  2.42.2).** Each source has its own 360 s deadline instead of the whole check
  being cut off after ten minutes with nothing kept. A source that overruns
  reports `timed out after 360 s` and the rest are cached as usual; the
  updater and its `curl` are killed as a group, so hung downloads do not pile
  up on the board. When the only errors are slow sources (or a card that is
  inserted but not mounted), the retry waits 15 minutes instead of 2, so a
  slow board does not hammer GitHub's 60 requests an hour. Concurrent
  requests with nothing cached now share one refresh instead of each
  starting their own.
- **Uploading a `.tpu` to a board with no SD card works (BMC-UI 4.4.0, bmcd
  2.42.2).** The dialog always asked to park the image on the card, and a
  card-less board refused with a toast and nothing else. When the board has
  no card the dialog now says so and installs directly, written to the spare
  slot and staged for the next boot, with the same reboot warning as the
  slots panel. With a card nothing changes. If the daemon still refuses, the
  reason stays in the dialog with "Install directly instead" beside it. The
  daemon's message no longer tells the web interface to "insert one, or
  upload without parking", and a successful park now shows up in the list
  straight away instead of up to 30 minutes later.
- **A board without an SD card no longer shows an SD warning (bmcd 2.42.2).**
  The `SD card` source answered an error when no card was mounted (or the
  card had no `firmware` folder), which shortened the catalogue's cache to two
  minutes, kept it off the flash, and left "SD card: This source returned
  nothing usable" on the page for ever. It now reports nothing. A card that
  is there and unreadable, or inserted but not mounted (unsupported or damaged
  filesystem), is still reported. `GET /api/bmc/info` also says whether the
  card is mounted (`mounted` on the "SD card" entry); the interface no longer
  draws an unmounted card as a second storage row.
- **The (i) notes reach turingpi.xyz (BMC-UI 4.4.0).** Every "Read more" link
  on the Firmware, Fan, Console and Nodes pages went to the dead docs host
  and ended in an error; they now go to `https://turingpi.xyz`, and the two
  Console notes land on the right section.
- **New releases never appeared in the Firmware page's list on a board.**
  Listing the 44 releases of this repository took about three minutes on a
  real board (170 s for `tpi-selfupdate --list`, measured 2026-11-01 on
  v2.46.1), and the page stops waiting after two, so the list came back
  without the GitHub source and the newest releases were never shown.
  `tpi-selfupdate` split the response on `},{`, which only exists in compact
  JSON; GitHub sends it pretty-printed (about 690 KB and 11,000 lines), so
  every line became its own piece and cost five forks, and the time grew with
  every release published. It is now one `awk` pass over the whole response
  (0.12 s against 6.1 s before on a workstation, same 44 releases), and the
  same pass now reads `prerelease`, which sits on a line the old code never
  looked at, so a pre-release is finally listed as one. Output and ordering
  are unchanged. `tests/listing.sh` now runs against a trimmed copy of the
  real response (`tests/fixtures/github-releases.json`) and fails if a
  listing scales with the number of lines.

- **The Grafana dashboard's description linked to the dead docs host.**
  `dashboards/turingpi-bmc.json` sent readers to the metrics catalogue at
  the site's old address, which answers a Cloudflare 502; it now points at
  `https://turingpi.xyz/reference/metrics/`. The dashboard is not part of the
  image.

## [v2.46.1] — 2026-10-31

bmcd 2.42.1; BMC-UI 4.3.0 and tpi 1.10.0 are unchanged.

### Fixed

- **The settings-storage repair added in v2.46.0 is now offered on a real
  board.** bmcd 2.42.0 never offered it, because the board's root device
  shows up as `/dev/root` and bmcd could not tell what it was backed by
  (`backing: unknown`). bmcd 2.42.1 resolves it from the kernel's `root=`
  argument. Nothing else changed.

## [v2.46.0] — 2026-10-31

bmcd 2.42.0 and BMC-UI 4.3.0; tpi 1.10.0 is unchanged.

A reader's board kept forgetting its settings after every reboot. The kernel
log showed `UBIFS error (ubi0:2): ubifs_recover_leb: LEB 16 scanning failed`:
the flash volume that holds the board's settings had a damaged journal, so
the board started on a temporary, in-memory copy instead -- and said nothing.

### Changed

- **If the board's settings storage cannot be mounted, it now records why.**
  The board still starts on temporary settings (every reboot is then a
  factory reset, as before), but it writes `/etc/safemode.reason` once it is
  running: the first line is `reason=requested` (KEY1 held at power-on) or
  `reason=mount_failed`, followed by what the mount step printed and the
  related `ubi`/`ubifs`/`mtd` kernel lines. The file lives in memory and is
  gone after a reboot; a normal start writes nothing, so there is no extra
  flash wear. Failing to write the note never stops the boot. The reason is
  also printed on the serial console.
- **The kernel log keeps 8x more.** The in-memory kernel log grows from 16 KiB
  to 128 KiB, so the messages that explain a failed start (which come early
  and used to be pushed out by later chatter) are still there when you run
  `dmesg`. The serial console during early boot now shows errors and worse
  (`loglevel=4` prints levels below 4) instead of everything, matching the SD
  installer; the full log is still in `dmesg`. This only changes that early
  window: `S93startup` already sets the console level to 3 later in boot.
- **mDNS (the `.local` name) now works on boards whose bridge is not `br0`.**
  The name service is still bound to exactly one interface -- binding several
  was measured to cause a reload storm (825 reloads in 12 s) because the
  switch ports share one address. It now picks that interface when it
  starts: `br0` if there is one, otherwise the default route's interface if
  that is a bridge, otherwise the first bridge, otherwise a single plain
  default-route interface, otherwise `br0` as before. A network split by hand
  into, for example, `br-wan` and `br-lan` is covered. If the default route
  only comes up after mDNS has started, the existing five-minute check
  moves it to the right bridge (at most about five minutes later).
- **The web interface says when the board is not keeping its settings, and
  can repair it (bmcd 2.42.0, BMC-UI 4.3.0).** A banner appears when the
  settings storage could not be mounted, or when safe mode was requested with
  KEY1 (the two reasons the firmware now records). For a storage fault it
  offers "Repair settings storage": this permanently erases the settings
  volume and reboots the BMC into factory settings, so it asks for
  confirmation and suggests a plain reboot first. KEY1 always wins: a board
  held in safe mode by the button is reported as requested. The
  factory-password gate lets exactly these two storage requests through, so a
  board on the factory password can see the banner and repair itself.

### Fixed

- **The reboot dialog no longer tells v2.4 owners their nodes keep running.**
  On a v2.4 board a BMC reboot power-cycles all four compute nodes; the dialog
  said otherwise. It now says to shut the nodes down first (BMC-UI 4.3.0).

## [v2.45.0] — 2026-10-31

bmcd 2.41.0 and BMC-UI 4.2.0; tpi 1.10.0 is unchanged.

The network page assumed the board's only bridge is `br0`. A user report on
Discord came from a board whose `/etc/network/interfaces` was split by hand
into `br-wan` and `br-lan`, with no `br0`: the page showed no address, every
change failed with a 500, and `tpi info` printed "Unknown" for the IP.

### Changed

- **The dashboard, the Network page and `tpi info` work on any bridge
  layout.** The board's address is read from its primary interface: `br0`
  when it exists and has an address, otherwise the interface holding the
  default route, otherwise the first up interface with a global IPv4 address.
  The dashboard lists each interface with an address (default route first),
  and the Network page lists every interface with its addresses, MAC and
  default route, read-only.
- **A board without `br0` gets an explanation, not a 500.** The Network
  page manages `br0` only; on a board without it the card is read-only,
  says so, lists the interfaces the board has and points to SSH for changes.
  The daemon refuses the change with a clear message and touches nothing.
- **A hand-written `/etc/network/interfaces` is replaced only after you
  agree.** The card explains that a confirmed change replaces the whole file
  and asks first; the old file is kept as
  `/etc/network/interfaces.hand-written.<time>` (the newest five copies), and
  the page says where. If the copy cannot be made, the file is not touched.
- **The red "put back" banner says when and why, and goes away.** It shows
  the time of the failure and the daemon's reason, and clears after ten
  minutes (or after the next successful change) instead of staying until the
  daemon restarts.
- **A file restored by hand is noticed.** The daemon re-reads the interfaces
  file when it changes, so restoring it over SSH needs no restart.
- **A refused change shows the daemon's own message** (the command that
  failed and what it printed) instead of "Request failed with status code
  500"; reverting, which had no error message at all, has one now.

### Fixed

- **Confirming an address change no longer silently destroys a hand-edited
  `/etc/network/interfaces`.** It used to rewrite the file with only `lo` and
  `br0`, losing any second bridge, VLAN or `post-up` hook for good. A confirm
  whose file write failed also no longer reports success: the change stays
  pending and the window puts the old address back.

Reported by a user on Discord.

## [v2.44.0] — 2026-10-15

bmcd 2.40.0; BMC-UI 4.1.0 and tpi 1.10.0 are unchanged.

### Changed

- **Flashing a node waits up to 15 s for the module's USB boot device** instead
  of looking once, a second after power-on, and giving up. A module that
  enumerates slowly, or that fails high-speed enumeration and is retried by the
  kernel, was refused with "Compute module's USB interface not found or
  supported"; the daemon now looks every 250 ms. Found from a user report on
  Discord.
- **When the boot device does not appear, the error names what is in the
  way.** It lists the other USB devices seen on the node's lines (root hubs
  excluded), with a hint: a USB device in the mini-PCIe slot of node 1 or 2
  shares the USB lines used for flashing, so remove it, or flash the module in
  slot 3 or 4.

### Fixed

- **A failed or cancelled flash now powers the node off and restores the USB
  route,** and cancelling stops the wait for the boot device at once.

## [v2.43.0] — 2026-10-15

bmcd 2.39.0 and BMC-UI 4.1.0; tpi 1.10.0 is unchanged.

### Fixed

- **Flashing a node from an image on the SD card works from the web
  interface.** It never did since BMC-UI 3.25.0: choosing an image on the card
  and pressing flash was refused with 411 "Invalid `length` query parameter".
  The interface now asks the daemon to read the file from the card, and the
  progress bar shows a real percentage. Reported by a user on Discord.
- **The web interface skipped the image CRC check on every node flash since
  BMC-UI 3.25.0.** It sent `skip_crc=false`, and the daemon read the key's
  presence rather than its value. The check now runs unless "Skip CRC" is
  ticked (BMC-UI 4.1.0 sends `skip_crc` only then; bmcd 2.39.0 reads the
  value).
- **A sha256 given for an image on the BMC or the SD card is now verified.** It
  was accepted and ignored; only uploads and URLs were checked.
- **The SD-card picker's "Choose" button stays visible,** on desktop and phone;
  a long filename no longer pushes it out of the dialog.
- **A failed flash says why in words** instead of showing the daemon's raw JSON.

### Added

- bmcd: `sdcard=1&file=<path>` flashes a node (or upgrades the firmware) from a
  file on the card, confined to the card; an absolute path, a `..` or symlink
  leaving the card, a missing file, a directory and an unmounted card are
  refused with a 400 that says which.

## [v2.42.0] — 2026-10-06

bmcd 2.38.4, BMC-UI 4.0.1 and tpi 1.10.0 are unchanged; what changed is the
SD-card installer and the scripts around it.

### Changed

- **Installing from the SD card now keeps the board's settings.** A user
  reported on Discord that after an upgrade the root password was back at
  `turing` and the certificate was new. That is exactly what an install from
  the card did: the installer formatted the whole flash, overlay included, so
  every card install was a factory reset, and nothing said so beforehand.

  The installer (now our fork, `excavador-turing/BMC-Installer`) keeps the
  overlay: the password, the certificate, the network and node settings. It
  keeps them only when it can verify they are intact; if it cannot, it erases
  them as before and says why on the serial console, rather than carry
  something it cannot vouch for into the new image.

  **To force a factory reset,** put a file named `factory-reset.txt` next to
  `install.txt` on the card (its contents are ignored). The installer's
  serial prompt still accepts ERASE as well.

  The `.tpu` over-the-air upgrade is still the normal way to upgrade; the
  card is for recovery and first installs.

  The staged-firmware and rollback notes on the overlay are now dropped at
  boot when the volume they describe no longer exists, which is the state a
  card install leaves behind.

## [v2.41.0] — 2026-10-06

Pins **bmcd 2.38.4** and **BMC-UI 4.0.1**; tpi stays at 1.10.0. One fix,
from a reader on the Turing Pi Discord.

### Fixed

- **After an upgrade the browser could keep running the old interface.** A
  reader upgraded to v2.40.0 and saw the upgrade page report a problem, the
  password page appear, and the nodes shown as off, until they cleared their
  browser's cache. The board served its web pages without saying how long a
  browser may keep them, so browsers kept the old page by their own guess,
  and when that old page asked for its files, which the new firmware no
  longer has, the board answered with the new page instead of "not found".
  The old interface ran half-broken against the new board.

  bmcd 2.38.4 tells the browser to check the page on every visit (cheaply,
  with an ETag), lets it keep the numbered files under `/assets/` for a year,
  and answers a missing file with "not found". BMC-UI 4.0.1 reloads itself
  once when one of its files fails to load, so a browser holding an old copy
  lands on the current interface, and shows a Reload button rather than
  looping if that is not enough. The fleet's web server gets the same rules.

  **Upgrading from v2.40.0 or older:** your browser may still hold the old
  page once more after this upgrade, because that old page was cached under
  the old rules. If anything looks wrong, reload the page once
  (Ctrl+Shift+R, or Cmd+Shift+R on a Mac). From this version on, upgrades
  do not need that.

## [v2.40.0] — 2026-10-03

Pins **BMC-UI 4.0.0**; bmcd stays at 2.38.3 and tpi at 1.10.0. The web
interface, redesigned.

### Changed

- **A new web interface, by Sven van Ginkel
  ([@svenvg93](https://github.com/svenvg93)).** The tab strip across the top
  is replaced by a sidebar — Board, Configuration and System — with a
  breadcrumb above every page, and every page is redrawn in stock shadcn/ui
  on Base UI. The Dashboard now carries the board's facts, its health and
  the four node tiles, and takes in what the separate About page used to
  say; Cooling and Switch are pages of their own; on a phone the sidebar is
  a sheet. The fleet gains a Switch tab to match. Contributed in
  [BMC-UI#46](https://github.com/excavador-turing/BMC-UI/pull/46) — thank
  you, Sven.

  Nothing the interface asks the daemon changed, so a board's behaviour is
  the same; only how it is shown moved. Two addresses are gone: a bookmark
  to `/nodes` or `/about` now shows "page not found" — Power Control and the
  Dashboard replace them.

## [v2.39.0] — 2026-09-23

Pins **bmcd 2.38.3** and **BMC-UI 3.38.0**; tpi stays at 1.10.0. One bug,
from a reader who named a VLAN.

### Fixed

- **Naming a VLAN greyed out *Try it* and *Apply*, under a line blaming the
  board.** Type a word beside a VLAN number in the switch card and the
  buttons went grey with *"This board cannot check a configuration before
  it is applied."* — a sentence true of neither the board nor the layout.
  The daemon had refused the request over a corner of how it reads one:
  `validate` and `PUT` accept either a preset or a whole document, and the
  type that says "either" buffers the body before deciding; in the buffered
  form a map key `"50"` never becomes the number the names table is keyed
  by. So a document with no names read fine and a document with one name
  was refused, on both endpoints, on every release since names existed
  (v2.33.0). Reported as
  [#59](https://github.com/excavador-turing/BMC-Firmware/issues/59) and
  reproduced on a board with the same document twice.

  bmcd 2.38.3 reads the names by their wire form, so both paths agree, with
  a test that fails on the old code with the reporter's exact message. And
  BMC-UI 3.38.0 stops standing one sentence in for two failures: a rejected
  request now shows the daemon's own words — *"The board refused the
  question rather than the layout: …"* — and *cannot check* is kept for the
  one case it was written for, no answer at all.

## [v2.38.0] — 2026-09-23

Pins **BMC-UI 3.37.0**. bmcd stays at 2.38.2 and tpi at 1.10.0. One change,
from a reader who had just done an update for the first time.

### Changed

- **The Firmware tab now says what the board is doing while it installs.**
  Installing from a source took about half a minute of silence — a greyed
  button and nothing else — because the daemon does the whole job inside one
  request (download the image, check its sum, write it to the spare slot,
  arm the next boot) and answers when it is done. A reader wondered whether
  to refresh; he did not need to, and now the page says so: the button reads
  *Installing…* and a status line counts "about 26 s, now at N", the number
  measured on a real board like the reboot banner's. Past it the line says
  the board is still working and that a slow link takes longer. Nothing is
  armed until the board says staged, and the page says that too.

  This is also the first release built with the new CI: the cross-toolchain
  comes prebuilt from an image, the Rust packages from a compiler cache, and
  a firmware build takes about eleven minutes instead of twenty-four. Nothing
  in the image changes because of that — the compiler is the same binary,
  built from the same defconfig in the same container — and both boards
  here are the check.

## [v2.37.0] — 2026-09-22

Pins **BMC-UI 3.36.0**. bmcd stays at 2.38.2 and tpi at 1.10.0. One fix, and
it is the one a new board meets first.

### Fixed

- **The password form would not accept typing, in any of its three boxes.**
  The interface's shared text field dropped the change handler for password
  inputs, and a React field that holds its value but cannot report a change
  is read-only: every keystroke was reverted, silently, with markup that
  looks perfect. It hit the password card on Access **and the page a board
  still on its shipped password shows instead of everything else** — so such
  a board could not be taken off that password from a browser at all, only
  over SSH. Logging in was unaffected, which is why it went unnoticed: that
  form reads the page on submit rather than holding state.

  Reported as [#48](https://github.com/excavador-turing/BMC-Firmware/issues/48)
  by a user on v2.34.0, and present since long before this fork. The release
  also adds the gate that would have caught it: the interface's CI now types
  into every visible box of every tab and fails on one that does not keep
  what was typed. Nothing that existed could see it — it builds, it lints,
  it renders, and the page-length gate measures height.

## [v2.36.0] — 2026-09-22

Pins **bmcd 2.38.2** and **BMC-UI 3.35.0**; tpi stays at 1.10.0. Two fixes,
both from one report the day after v2.35.0 shipped, by the same reader whose
report shaped it, on the same 2.4 board: a static address that lost its
resolvers at every reboot, and a firmware check that said "nothing new" on a
board that could not resolve anything at all. They share a cause — the board
had no DNS — and neither of them said so.

### Fixed

- **A static address came back from every reboot with no resolvers.** The
  stanza the address card writes carried a `#` — the tag the DHCP client
  puts on its own resolv.conf lines, kept so a later lease can replace them
  — and the board's `ifup` reads `#` anywhere on a line as a comment. The
  hook that rebuilds `/etc/resolv.conf` (a link into memory on this image,
  empty at every boot) was cut off, the shell refused it, and `ifup br0`
  failed at every boot after the address was already on the bridge. The
  board came up reachable, with a clock that could not find its server. The
  hook now spells the character so it survives; a board the old stanza was
  already written to is repaired the first time this daemon starts, without
  waiting for the address to be changed again.

- **A firmware source it could not reach said "nothing new".**
  `tpi-selfupdate --list` calls `die` when curl cannot reach the source, and
  `die` exits — but on the left of a pipe it exits only its own subshell.
  The JSON array had already been opened, the loop then read nothing, and
  the script closed the array and exited 0: a well-formed `"releases":[]`
  with the real reason on stderr, which nobody was reading. bmcd took that
  as "this source offers nothing" and the firmware page said there was no
  update, on a board that simply had no DNS. Reported alongside the clock,
  from the same board; reproduced on board B with an empty `resolv.conf` —
  four sources, no candidates, no errors.

  Both listing branches now collect into a variable first, where a non-zero
  exit is visible, and print nothing on stdout unless they succeeded.
  `tests/listing.sh` stubs `curl` and covers it in dash, busybox ash and
  sh; run against the original script it reports five failures, which is
  how it was checked. bmcd 2.38.2 is the other half: it reads the exit
  status before the output, so the next script that fails cheerfully cannot
  put the page back to lying.

### Changed

- **BMC-UI 3.35.0 changes nothing on a board.** It teaches the site's demo
  to run the address flow — apply, the window, confirm, revert — so a
  reader can try it. Pinned because a release ships the latest of every
  component, the rule this image has kept since v2.26.0.

## [v2.35.0] — 2026-09-21

Pins **bmcd 2.38.0**, **BMC-UI 3.34.1** and **tpi 1.10.0**. All three come
from one Discord report on 2026-09-21: a user on a 2.4 board — the second
2.4 board confirmed on this fork — had set the Split layout up, given the
BMC a fixed address over SSH, and then found the clock saying "NOT
synchronised" with nothing to act on. Every component's own changelog has
the detail; what follows is what this image adds on top of them.

### Added

- **The board's own address, from the Network tab.** DHCP or a static
  address with its prefix, gateway, resolvers and search domain, beside the
  hostname. The rules are the board's: it refuses what could never be reached
  (a gateway off the subnet, the network or broadcast address) and warns
  about what is merely unwise — a static address with no resolver, which is
  exactly the state the reporter's board was in. **Apply** puts the address
  on the bridge and keeps it only when a confirmation reaches the board *at
  the new address*; otherwise the old one comes back by itself after the
  window. The bridge is never brought down, so the modules' ports stay in it
  throughout. `tpi network address` does the same from a shell. Only a
  confirmed address is written to `/etc/network/interfaces` — in the same
  stanza this image ships and migrates, so nothing about boot changed.

- **The clock says why.** The Time card, `tpi ntp` and `GET ?type=ntp` carry
  chrony's verdict on every source — selected, combined, excluded,
  unreachable, falseticker — and, when chrony has nothing at all, the
  configured names as *unresolved*. That last state is what "no resolver"
  looks like from the outside, and it is what an empty `chronyc sources`
  had been hiding.

### Changed

- **"Reset network" is now "Reset the switch chip"**, which is what it does
  and always did; it never touched the address.

### Fixed

- **The Time and Hostname boxes are no longer blank on a second visit** to
  the tab; both cards seed from the query now. Reported from the same 2.4
  board.
- **A countdown that could not count**: the switch card read the daemon's
  `{secs_since_epoch, nanos_since_epoch}` as a date and showed NaN.

## [v2.34.0] — 2026-09-21

Pins **BMC-UI 3.32.0**. bmcd stays at 2.37.0 and tpi at 1.9.0.

### Changed

- **Which module: four pills, not a drop-down.** Console, USB and Flash each
  opened with a list that unfolded to show four fixed entries, one already
  chosen. The three tabs now share one picker, Node 1 to 4 side by side with
  the chosen one green — the same change the fleet shows, because it is one
  component serving both.

## [v2.33.0] — 2026-09-20

Pins **bmcd 2.37.0**, **BMC-UI 3.30.0** and **tpi 1.9.0** — the first release
carrying the on-board switch, the certificate endpoint and the forced password
change. Every component's own changelog has the detail; what follows is what
this image adds on top of them.

### Added

- **A Certificates section in the README**: what the board issues itself, that
  it renews and now reissues on rename, that it never touches a certificate it
  did not issue, the three ways to install your own, and why the serial console
  is the one tab that breaks on an untrusted certificate.

### Fixed

- **A renamed board reissues its own certificate.** The self-signed generator
  reissued on four conditions — no certificate, a mismatched pair, expiry
  within the renewal window, and never for a certificate it did not issue —
  and none of them was *the board is not called that any more*. The names were
  computed and used only when issuing, never compared against what was on
  disk.

  So renaming a board with `tpi hostname`, or letting its address move, left
  the old names in the certificate **for up to 825 days** while every browser
  rejected it for a name mismatch, on a board that was otherwise perfectly
  healthy. It is the one trigger a "reissue now" button would have been for,
  and it is detectable, so it should never have needed a button.

  The comparison asks openssl one name at a time with `-checkhost` and
  `-checkip`, and reads **what it says** rather than what it returns: this
  workstation's openssl exits 1 for a name that is not in the certificate, and
  the one on GitHub's runners exits 0 and says so only in its output. A check
  built on the status passed here and did nothing there — the same bug being
  fixed, inside the fix. There is a test that proves the primitive on whatever
  openssl is present before the rest of the suite trusts it.

  It reads the extension through openssl rather than comparing it as text. Text cannot be made
  to work: the SAN is written `DNS:board,IP:fd00:0:0:0:0:0:1533:6065` and
  printed back as `DNS:board, IP Address:FD00:0:0:0:0:0:1533:6065` — a
  different separator, a different label, and an IPv6 address expanded and
  upper-cased. Normalising that by hand means writing an IPv6 canonicaliser in
  POSIX sh, and getting it subtly wrong means reissuing on **every run**: a new
  key at every boot and every pinned client broken daily, which is a far worse
  failure than the one being fixed. There is a test for that failure as well as
  for the fix.

  The predicate is *every name the board has now is in the certificate*, not
  *the two lists are equal*. An address the board has dropped leaves a stale
  name that asserts something untrue but breaks nothing and is gone at the next
  renewal; a name the board has gained is what breaks browsers, and it is
  caught.

## [v2.32.0] — 2026-09-13

Pins BMC-UI 3.29.0. bmcd stays at 2.36.3 and tpi is unchanged.

### Added

- **A node armed for USB boot says so, on its own liveness line.** A module
  whose USB-boot pin is held will not boot from its own eMMC. The daemon
  persists that configuration and re-applies it on every start, so a power
  cycle does not clear it, and the reboot that reveals it can be weeks after
  whatever armed it. What you get then is indistinguishable from dead
  hardware: silent on the serial console, off the network, and the board
  still reporting its rail on. Twenty minutes went into exactly that on
  2026-09-12.

  bmcd 2.36.3 already exported `bmcd_node_usb_boot_armed`, which reaches
  whoever armed a module while they still remember doing it. This is the half
  for the other person — the operator already staring at a node that will not
  come up. It leads the liveness line, in red, ahead of power state and link
  state, because both of those read perfectly normal in this failure.

  The USB selector on the same card already showed `Flash` for that node. A
  select says what you may *set*, not what is *wrong*, and says nothing about
  the consequence or the remedy; the note beside the warning names both.

### Changed

- **A toast names the board it is about.** With a fleet on one screen,
  "Flashing started" told you an operation began somewhere, and a
  notification from one board was indistinguishable from the same
  notification from another. Toasts raised inside a board's scope now carry
  that board's name.

## [v2.31.0] — 2026-09-12

Pins BMC-UI 3.28.0. bmcd stays at 2.36.3 and tpi is unchanged.

### Fixed

- **The console wrote a second copy of its scrollback on every reconnect.**
  Pressing Reconnect keeps the terminal, as it is meant to, and then replayed
  the daemon's whole 16 KiB ring buffer underneath what was already on screen
  — the same lines carrying the same kernel timestamps, twice.

  The replay exists because the daemon forwards only what arrives after a
  subscriber joins; without it a console opened on a module that has been up
  for hours shows nothing at all. It just never asked whether the terminal
  already had that output.

  Clearing first would have fixed the duplication and cost the thing the
  scrollback is for: the daemon keeps only the last 16 KiB and one module boot
  is about 82 KB, so the terminal is the only place a full boot survives.
  Instead the replay works out where what it has already shown ends inside the
  buffer it has just been handed, and writes only what follows. A reconnect
  with nothing new writes nothing; one after a gap writes exactly the gap.

  Redraw is unchanged and still clears first. It answers a different question.

## [v2.30.0] — 2026-09-12

Pins bmcd 2.36.3. BMC-UI stays at 3.27.0 and tpi is unchanged.

### Fixed

- **The board refused every attempt to resume a TLS session, fatally, and that
  was the intermittent console failure.** A serial console or an API call
  through the fleet gateway would occasionally fail outright, on both boards,
  with nothing in the daemon's log and the board healthy either side of it.

  Envoy keeps one TLS session per upstream cluster and offers it on the next
  connection it opens. On the gateway, a third of all new connections to the
  two boards died that way — 8 of 28 to one, 19 of 45 to the other — while
  every connection taken from the pool was fine, which is what made it look
  random from a browser. Reproduced from a pod on the gateway's own node: 30
  fresh connections all succeeded, and 30 offering back a saved session all
  failed with `tlsv1 alert internal error`.

  OpenSSL will not resume a session on a server that asks for client
  certificates unless the context carries a session id context, and the
  refusal is not a quiet cache miss — it is `internal_error`, fatal, sent
  before a byte of HTTP. The error is raised on the server, which never logged
  it. So the fault arrived with client certificates in 2.30.0 and was
  invisible for six releases, and it was never specific to the gateway: any
  client that resumes hit the same wall.

### Added

- **`/metrics` says which module is armed for USB boot.** Two families:
  `bmcd_node_usb_boot_armed`, one sample per module, and `bmcd_usb_config`,
  which names the node, mode, route and bus type of the *persisted*
  configuration.

  `tpi flash` and `tpi advanced msd` leave that configuration at
  `Flashing(NodeN, …)`, and the daemon re-applies it on every start, which
  asserts the module's USB-boot pin and stops it booting from its own eMMC.
  The module keeps running, because it is already booted — so the fault
  appears at its **next** reboot, possibly weeks later.

  Until now nothing exported that. A module in flash mode is indistinguishable
  from dead hardware from every remote angle: nothing at all on the serial
  console, not even a bootloader banner, because the loader does not use the
  console; nothing on the network; and the BMC reporting the rail on. `tpi usb
  status` cannot separate the two either — it prints the same route for `UsbA`
  and `Flashing`. Measured on one of our nodes on 2026-09-12: twenty minutes
  spent on a module that looked dead, with the answer sitting unexported in the
  daemon's own database.

## [v2.29.0] — 2026-09-12

Pins bmcd 2.36.1. BMC-UI stays at 3.27.0 and tpi is unchanged.

### Fixed

- **Every refusal from the access endpoints answered 500.** Found on one of
  our boards within the hour of flashing v2.28.0, by asking the board the
  questions its new guards are supposed to refuse: they all refused, with the
  right message, and all of them came back `500 Internal Server Error`.

  500 is the canonical retryable status, so a client told 500 for "that
  password is wrong" is invited to retry an answer that will never change, and
  a person reading it is told the board is broken when the request was. The
  guards themselves were correct throughout; only the number on them was
  wrong.

## [v2.28.0] — 2026-09-12

Pins bmcd 2.36.0 and BMC-UI 3.27.0; tpi is unchanged and already current.

### Added

- **Who may reach a board, from the interface that asks for the password.**
  Settings gains a card for the two things that decide who gets in and which
  until now existed only on the filesystem: the local password, and the
  certificate authority whose client certificates may name an operator. It
  shows how *you* got here first, because an operator arriving through the
  fleet is not holding the board's password and the rest of the card reads
  differently depending on which you are.

  The daemon's rules appear as disabled controls rather than refusals after
  the fact: the current password is required even from an operator a proxy
  vouched for, twelve characters counted as characters, and "stop trusting any
  proxy" is unavailable when you are authenticated by that proxy.

### Fixed

- **The fleet's serial console could not connect.** It refused before opening
  a socket, demanding a session token the fleet has no reason to hold, while
  every other tab on the same page answered normally. The certificate was
  never involved: the browser talks to its own origin and never to a board.
  Through the gateway the browser presents nothing, and the identity is
  attached on a hop it is not part of.

  Proved against one of our boards through a stand-in for the gateway — `101
  Switching Protocols`, subprotocol `bmcd.serial.v1` — and then "connected" in
  a real browser with zero console errors.

### Note

v2.26.0 and v2.27.0 were released without entries here. What they carried is
recorded in the package hash files, which document every pin bump with its
measurement: BMC-UI 3.25.0 (the SD card picker and two dead flash buttons) and
3.26.0 (temperature on Board Health, an honest console hint), and bmcd 2.35.0
(the catalogue refresh that could wedge for ever, and the on-disk listing).

## [v2.27.0] — 2026-09-12

The first release that carries the latest of all three: BMC-UI 3.26.0, bmcd
2.34.0 and tpi 1.8.0.

### Fixed

- **The pin gate moved to the workflow that publishes**, so it can actually
  refuse. It ran where it could report a stale pin and not stop the release,
  which is how v2.26.0 shipped a `tpi` two versions behind the daemon it was
  packaged with.

## [v2.26.0] — 2026-09-12

Pins BMC-UI 3.25.0: the SD card picker, and the flash button that threw
instead of flashing.

### Known at the time

- This release shipped a stale `tpi`. The gate that should have refused it ran
  in a workflow that could not stop a release; v2.27.0 moved it and carries
  the right one.

## [v2.25.0] — 2026-09-11

### Fixed

- **BMC-UI v3.23.0 → v3.24.0: the firmware install confirmation is a modal.**
  It rendered inline, after every candidate. A board with several sources has
  a long catalogue, so pressing INSTALL scrolled the question off the bottom
  of the window — the button appeared to do nothing, and the obvious response
  is to press it again. It now uses the same modal the reboot and node-power
  confirmations use, and its drawer form fixes the phone case the inline panel
  was worst on. Reported from use.

### Changed

- **tpi → v1.7.0**, which releases the fix already on the branch: renaming a
  board no longer claims to move its metrics history, because the series never
  carried a board name.

  Bumped because the pin check added in v2.24.0 caught it — it flagged tpi as
  stale the moment the interface was bumped, which is exactly the drift it was
  written for, on its first real use.

## [v2.24.0] — 2026-09-11

Everything current: the daemon, the interface and the CLI.

### Fixed

- **bmcd v2.32.0 → v2.34.0.** Two releases.

  **v2.33.0 — a node's USB bus number is not part of its identity, and pinning
  it refused every flash**. The port check that stops a flash of
  node 2 writing node 1 compared the whole path, bus included, against a bus
  hardcoded to 1. This board pairs an OHCI and an EHCI controller as
  **companions for the same physical ports**, so which bus a device lands on is
  decided by its *speed*: the same hub port is `1-1.2` for a full-speed device
  and `2-1.2` for a high-speed one. A Rockchip in maskrom is high-speed, so the
  daemon refused every RK1 it was asked to flash or expose as mass storage,
  with `node 2 requested on 1-1.2; found Rockusb on 2-1.2 instead`, about
  modules that were entirely healthy. **Nothing on this board could be flashed
  through the daemon until this release.**

  **v2.34.0 — the daemon can say what is on the microSD card**. Name,
  size, modified time, and whether each entry could be written to a node.
  `tpi flash --local` already reads images off that card; there was simply no
  way to see what was there, so an operator had to know the path and type it.
  A non-candidate is listed with its reason rather than hidden. Every path is
  confined to the card by one function with its own tests, catching `../..` and
  a symlink off the card with the same rule.

- **BMC-UI v3.21.0 → v3.23.0.** v3.22.0 stopped the daemon's messages being
  escaped twice — i18next escapes interpolated values and React escapes again,
  so a path arrived as `&#x2F;` in the page.

  v3.23.0 is the fleet gaining every control the board interface has, built
  from the **same components** rather than copies. That reaches this package
  too, because those components are the board's own bundle: toasts were capped
  at one and carried no board name, "don't ask again" for node power was a
  single setting shared by every board, and logout walked out of the
  application under a sub-path. All three are fixed here as well. Export and
  Import configuration is now **Backup and restore**.

- **tpi → 79ff091: the rename does not move your metrics history.** Renaming a
  board was described as carrying its metrics with it. The series carry no
  board name at all, so nothing moves, and the CLI stops claiming otherwise.

## [v2.23.0] — 2026-09-11

TLS, made usable rather than merely present.

### Changed

- **bmcd v2.30.0 → v2.32.0: the daemon offers TLS 1.3, with 1.2 as the
  fallback**. Its acceptor was built from Mozilla's version 4
  intermediate profile, which pins the maximum protocol version to TLS 1.2.
  The board's OpenSSL is 3.5.7 and was capable of 1.3 the whole time.

  Not housekeeping. Under TLS 1.2 a client's `supported_groups` extension
  constrains the curve of the **server's** certificate as well as the key
  exchange, so a client whose list stops at P-256 — Envoy's default — cannot
  use a P-384 certificate at all. Every certificate in the estate these boards
  run in is P-384, so the gateway in front of them failed every handshake and
  both boards showed as unreachable behind a login page that worked perfectly.

- **The self-signed certificate is one a client can actually trust, and it
  renews itself.** The script that issues it, when nobody has installed a real
  certificate, had four problems, each now fixed:

  - It set **no subjectAltName**. Every browser since 2017 matches on the SAN
    and ignores the common name, so that certificate could not be accepted by
    any of them. A self-signed certificate nobody can choose to trust is
    decoration. It now names the board's hostname, its `.local` name and every
    global address it holds.
  - It was valid for **30 days** — openssl's default, never passed — and only
    ever regenerated when a file was missing. A board left running served an
    expired certificate for as long as it stayed up; one here did for over a
    year. It now issues for 825 days and reissues 30 days before
    expiry, so neither a long uptime nor a month powered off produces an
    expired certificate.
  - It generated **RSA 4096** on a board with about 87 MB of usable RAM. Now
    EC P-384, the estate's standing key type: stronger per bit, faster, smaller.
  - Its pair check ran `openssl rsa -noout -modulus`, which **fails on any key
    that is not RSA** — and the failure branch deletes both files and
    regenerates. An operator installing an EC or Ed25519 certificate could have
    it destroyed at the next boot. It now compares public keys, which works for
    every key type, and **refuses to touch any certificate it did not issue**:
    a certificate from a real CA is left exactly where it is, expired or not,
    with a warning rather than a replacement.

  Fifteen assertions cover this in CI, including the two that matter most: a
  certificate this script did not issue comes out byte for byte unchanged.

### Added

- **`/metrics` says when the serving certificate expires** —
  `bmcd_tls_certificate_expiry_timestamp_seconds` — and which key it is built
  on, `bmcd_tls_certificate_info{key="ecdsa-p384"}`. A number a scrape can
  alert on is the difference between noticing an expiry and a calendar
  reminder somebody stops reading. A date the daemon cannot parse reports no
  series at all rather than a zero, which would read as 1970 and fire every
  rule written against it.

### Confirmed

- **Every key an operator might install is served**, over TLS 1.3 and 1.2
  alike: RSA, EC P-256, P-384 and P-521, and Ed25519. Already true, now a test
  that performs a real handshake per key type against the real acceptor.

## [v2.22.0] — 2026-09-11

### Added

- **bmcd v2.29.0 → v2.30.0: a proxy holding a certificate from a trusted CA
  can name the human it authenticated**. `tls.client_ca` turns it
  on and is absent by default, so a board that never gets one behaves exactly
  as before. `tls.identity_header` says which header carries the name. A name
  without a certificate is nobody, and that rule has a test.

  This is what makes a fleet interface possible without giving anything a
  password to every board.

## [v2.21.0] — 2026-09-10

### Changed

- **BMC-UI v3.19.0 → v3.21.0**, two interface releases in one pin. v3.20.0
  put the Nodes page on a two-by-two grid — four full-width rows scrolled on
  a 1080-pixel screen with a third of the width empty beside each — and added
  the demo mode that answers from captured fixtures, which is what
  turingpi.xyz serves as its live demo. v3.21.0 tightened that grid until it
  also fits the demo's frame: measured at 868 pixels in the 1664 by 879 frame
  the site gives it.
- **The Grafana dashboard names the board on every series.** With two boards
  reporting, a panel that did not carry the instance label was drawing both
  as one line.

## [v2.20.0] — 2026-09-10

### Added

- **bmcd v2.28.0 → v2.29.0: `bmcd_firmware_last_promotion_timestamp_seconds`**.
  The counter beside it says how often the gate reached a verdict;
  this says when the last one was, which is what an alert on "no promotion
  since" needs. Absent rather than wrong when the board's clock cannot be
  trusted, and only UTC is accepted.

### Removed

- **BMC-UI v3.18.0 → v3.19.0: the red maskrom warning on the flash page**.
  It said the daemon writes to whichever module is in
  maskrom first, whatever the picker says. That was true and is not any more.

  Proven on the board on 2026-09-10 before the warning came down: with **two**
  modules in maskrom at once, flashing node 2 left node 4 answering `talosctl`
  with the cluster's certificate authority while node 2 rejected it as unknown.
  A node that was overwritten cannot present the cluster CA; one that was not
  cannot fail to. The write landed where it was aimed, and node 2 was
  reprovisioned back into the cluster afterwards.

  A warning that is no longer true is worse than no warning: it teaches people
  to ignore the red ones.

## [v2.19.0] — 2026-09-10

### Changed

- **`tpi` v1.5.1 → v1.6.0: the check that caused all of this is gone.**

  Three releases in a row carried attempts to make `firmware install` resolve
  a version correctly against the board's cached listing. The listing lags a
  release by up to half an hour, so `firmware check` would print
  `install it with: tpi firmware install <v>` and the next command would
  reject it. v2.17.0's attempt was inert; v2.18.0's worked by waiting up to
  three minutes.

  Both were the wrong shape. The resolution existed because of a comment
  claiming the board would otherwise fail "in the middle of a download".
  Measured: the daemon answers **400 in 0.48 s** with
  `tpi-selfupdate: cannot fetch SHA256SUMS for v9.9.9`, before any download,
  staging nothing. There was nothing to protect against.

  So the listing now informs the confirmation line and cannot refuse, and the
  board — which is what downloads the image — decides. On a version that
  exists nowhere: 140 s and a possibly-wrong refusal before, 1 s and the
  board's own message now.

### Fixed

- **`tpi firmware list --refresh` could confirm that a release did not
  exist.** It waited 60 s for a poll, then gave up and printed the previous
  listing with nothing said, indistinguishable from a current one. Polls
  measured on this board took 74 s, 78 s and 140 s. Now four minutes, it says
  when it gives up, and `list` prints how old the listing is on every run —
  the daemon had always sent that, and the client discarded it.

## [v2.18.0] — 2026-09-09

### Fixed

- **`tpi` v1.5.0 → v1.5.1: the fix v2.17.0 shipped did not work.** `firmware
  install` still refused the command `firmware check` had just printed.

  v1.5.0 asked the board to re-poll its firmware sources and resolved against
  the answer — but `firmware_available&refresh=1` does not fetch. The daemon
  *spawns* the poll and returns the cached list immediately with `refreshing`
  set, so the second resolution ran against the same stale list as the first.
  Confirmed on the board: a forced request came back in one second carrying
  the same `checked_at` it had before the call.

  v1.5.1 waits for the poll to land before re-resolving, keyed on
  `checked_at`, which advances exactly once a poll completes. Bounded at 180 s,
  and a refusal that hits the bound says the poll did not finish rather than
  claiming no source has the version.

  Proved on the board before this release rather than after, with a version
  that exists nowhere so nothing could install either way:

  | build | elapsed | `checked_at` |
  |---|---|---|
  | 1.5.0 | 1 s | unchanged |
  | 1.5.1 | 58 s | 20:50:57 → 20:52:11 |

## [v2.17.0] — 2026-09-09

> **The `tpi` change below is inert.** It describes behaviour v1.5.0 did not
> have; v2.18.0 carries the version that does. Kept as written, because a
> release note that quietly becomes true later teaches nobody anything.

### Changed

- **`tpi` v1.4.0 → v1.5.0.** `firmware install` no longer refuses the command
  `firmware check` just printed.

  The two read different caches with independent timing: `check` asks the
  board's update checker, which reaches GitHub, while `install` resolved the
  requested version against the firmware catalogue, whose entries are fresh
  for half an hour. Reproduced on a board twenty-seven seconds after v2.16.0
  published — `check` said `install it with: tpi firmware install v2.16.0` and
  exited 10; the next command said `no source offers v2.16.0` and exited 1.

  `install` now re-resolves against a forced poll before believing no source
  has the version. The successful path pays nothing. The refusal itself stays:
  posting an unresolved version would fail in the middle of a download rather
  than before it starts.

## [v2.16.0] — 2026-09-09

### Changed

- **bmcd v2.27.0 → v2.28.0.** The ten handlers that assembled their answer
  with `json!` now serialise named types, so every read operation in the
  OpenAPI document describes what it answers with and none is left as "not
  described here". The shapes are reconstructions of what the daemon already
  sent, odd corners preserved and explained: power, USB and SD card answer a
  one-element array because that is upstream's shape; node power reports
  strings because an unreadable rail is `Unknown` and a boolean could not say
  so; the SD card's used-bytes field is `use` on the wire because `use` is
  what upstream sent and a Rust keyword.

  **Naming a cooling device that does not exist now answers 400, not 500.**
  A client branches on status, and 500 is the retryable one — so the old
  answer asked callers to retry something that could never change.

- **BMC-UI v3.17.0 → v3.18.0.** Twenty-three hand-written response interfaces
  become aliases onto types generated from the `openapi.json` bmcd publishes,
  and CI regenerates and diffs, so a hand edit or a pin moved without
  regenerating fails there rather than on a board. Nothing changes on screen.

  Two things this shook out. The generated types are stricter than the
  hand-written ones — schemars cannot tell a field always sent as `null` from
  one omitted when empty — so a reading is now recognised by a type guard
  rather than by a runtime check the compiler could not see. And BMC-UI's
  quality workflow had been `pull_request` only, in a fork that never opens
  one, so its lint, build and tests had never run in CI at all.

### Added

- **`docs/architecture.md`** — where the daemon, the interface and the
  listeners live, the board measurements the arrangement rests on, and what
  was declined along the way. Linked from the README.

### Fixed

- **CI's shell install no longer fails on a third-party apt repository it does
  not use.** A hash mismatch in the runner image's Google Chrome repository
  failed the promotion-gate job on a documentation-only change. The step now
  drops the runner's third-party `.list` files before updating.

## [v2.15.0] — 2026-09-09

### Changed

- **`/metrics` is served on port 9110, plain HTTP, with no credential**.
  It used to sit on `:443` beside the API and the web interface,
  behind TLS and a token of its own.

  The token existed for one reason: so that a credential in a scrape config
  could not also reach `/api/bmc` and power four compute modules off. On a
  listener that serves nothing but `/metrics` there is nothing else to reach,
  so the property survives and the mechanism is a port instead of a secret.
  The TLS was always scraped with verification disabled, because this board's
  certificate is expired and carries no SAN, so it bought nothing and cost a
  handshake per scrape on a Cortex-A7.

  **A scrape config pointed at `:443` will stop working.** Point it at 9110,
  drop the basic auth and drop the TLS block.

- **The promotion gate no longer depends on the `/api/bmc` loopback bypass.**
  It used to reach through it to mint itself a metrics token before it could
  check the endpoint; it now makes one plain request. The on-board `tpi` is
  the only remaining user of that bypass.

  `tests/gate.sh` shrank with it — the stub's token behaviour and the three
  cases exercising token retrieval are gone, replaced by one case for an
  endpoint that answers with the wrong body. Ten cases, all passing, and
  proven to fail by accepting any body at all.

- **bmcd v2.23.0 → v2.27.0**, **`tpi` v1.3.0 → v1.4.0**, **BMC-UI v3.15.0 →
  v3.17.0**. Beyond the metrics change: the OpenAPI document now describes
  what its operations answer with and is checked against what the daemon
  sends, `bmcd --openapi` prints it without a board, and the interface folded
  its standing explanations behind (i) popovers linking to the docs site.

### Removed

- **`/mnt/overlay/metrics-token`.** Nothing writes or reads it. An existing
  file is harmless and is simply ignored; the daemon will not recreate one.

## [v2.14.0] — 2026-09-09

### Changed

- **bmcd v2.19.0 → v2.23.0**, four releases:

    - **A fan can be held at a step**. `opt=set&type=cooling` takes
      `mode=manual` to pause the zone's governor and `mode=auto` to hand the
      fan back. Until now a written step was returned to the governor's own
      choice within a poll, which is what made the interface's slider a
      control that lied. A held fan is taken back above the zone's hottest
      `active` trip, because this board declares no `critical` trip and
      nothing else would intervene.

    - **A flash targets the module that was asked for**. All four
      modules sit behind one hub on a v2.5 board, and the daemon used to take
      whichever answered first — a flash of node 2 could write node 1 and
      report success. The node-to-port mapping is read from this board's own
      device tree rather than assumed.

    - **An audit line per mutating call**, naming the action, node,
      caller, address and outcome, and naming the loopback bypass explicitly
      when there was no credential at all. Sent to the system log as well as
      the rotating file, because `/tmp` and `/var/log` are both tmpfs here.

    - **`bmcd_process_threads`**, the companion to the resident-set metric.

- **`tpi` v1.2.2 → v1.3.0**: `cooling set --hold` and `--auto`, and a Governor
  column that says `-` rather than `running` on a daemon that does not report
  it.

- **BMC-UI v3.14.0 → v3.15.0**: the fan slider now sits behind an explicit
  Override switch, offered only where the daemon reports it can actually hold
  a step.

### Added

- **`/etc/default/syslogd`**, carrying the remote-logging knob documented and
  deliberately unset. `syslogd -R <host>:<port>` sends this board's
  kernel and daemon logs somewhere that survives a reboot; `/var/log` is a
  tmpfs and the overlay is the wrong answer, on a NAND with five free
  eraseblocks and a workload guaranteed to grow. A default pointing at a host
  nobody configured would make every boot wait on a DNS lookup.

## [v2.13.0] — 2026-09-09

### Changed

- BMC-UI **v3.10.1 → v3.14.0**, four releases of interface work:

  - The console replays the module's scrollback when you open it, instead of
    showing a blank terminal however long the module has been running, and
    gains a **Redraw** button.
  - The reboot dialogs stop claiming the compute modules lose power. They do
    not, and this fork's not cutting them is one of the things it exists for.
    Both live places said otherwise, in all six languages.
  - Rebooting from Settings now says when a firmware is staged, so a reboot for
    an unrelated reason no longer silently applies an update.
  - An upload no longer offers a reboot that would do nothing. It parks the
    image on the SD card, and the message says so.
  - **Install OS** is red, like every other consequential action, and the
    shared confirmation dialog commits in red rather than in the colour of
    Save.
  - The firmware sources editor no longer breaks at 390 px.

### Fixed

- **mDNS was eating the board**. This is the cause of both outages on
  2026-09-09, and it was ours.

  `mdnsd` binds every interface it can see. On this board that means the DSA
  switch ports — `node1`..`node4`, `ge0`, `dsa` — which share one MAC and one
  link-local address, because they are ports of a single switch rather than
  separate hosts. mdnsd announced on each, saw its own announcement arrive on
  the others, and called that a name conflict. Every conflict triggers a config
  reload, and mdnsd 0.12 leaks on reload.

  Measured on the board: **825 reloads in twelve seconds**, and the process
  growing **956 kB a minute** on a machine with 118 MB of RAM and no swap. That
  is ninety minutes from boot to a board that answers ping and nothing else.
  The same storm wrote those 825 log lines into `/var/log`, which is on the
  58 MB tmpfs, so it was consuming memory from both ends.

  `/etc/default/mdnsd` now binds it to `br0`, the only interface with an
  address and the one the default route uses. After the change, on the same
  board: **zero reloads in ninety seconds, and 8 kB of growth.**

### Added

- **`mdnsd-guard`**, run every five minutes from cron. Restarts mdnsd if its
  resident set passes 20 MB, and logs the size that triggered it.

  A net under the fix above, not a substitute for it. The leak is upstream's
  and still present; only its trigger has been removed. On a board with no
  watchdog, where the failure mode is losing the machine entirely, a threshold
  check that does nothing on a healthy system is cheap insurance — and if it
  ever fires, the log line is the field evidence that something still reloads.

## [v2.12.0] — 2026-09-09

### Fixed

- **A serial console could reboot the board by accident.** The kernel boots
  with `console=ttyS0` and a BREAK on that line triggers SysRq, with the next
  byte taken as the command. USB-serial adapters assert BREAK whenever a port
  is opened, closed or reconfigured, and nothing guarded it. The kernel's own
  help for `MAGIC_SYSRQ_SERIAL` describes the hazard exactly: *"a disconnected
  TTL level serial which can generate some garbage that can lead to spurious
  false sysrq detects."*

  The first instinct was to mask the dangerous commands off. That was the wrong
  trade: this board has **no watchdog**, so a serial reset is the only remedy
  short of walking to the rack, and it is worth keeping.

  So the trigger is guarded rather than the commands removed.
  `MAGIC_SYSRQ_SERIAL_SEQUENCE="sysrq"` means a BREAK on its own now does
  nothing; the sequence must follow it before any command is accepted. Garbage
  cannot produce that and a person typing it means it. The full command set
  stays available:

      BREAK, then "sysrq", then the key
        b  reboot        o  power off      s  sync
        w  blocked tasks m  memory         t  all tasks

  `S00sysrq` sets the runtime value to match, so the intent is visible in the
  init scripts and not only in a kernel config.

## [v2.11.0] — 2026-09-09

Built but **not installed**: the board wedged before this could be flashed and
needs a physical power cycle first. This is the image to install when
it comes back.

### Changed

- bmcd **2.19.0**: the health gate's history as a metric
  (`bmcd_firmware_promotion_total`), the daemon's own resident set
  (`bmcd_process_resident_bytes`), a `refreshing` flag that can no longer stick
  through a panic, and a rollback slot whose version can finally be named.
- BMC-UI **3.10.1**: a red warning on v2.5 boards that flashing may not target
  the module you chose, a bounded poll on the firmware page, and Reset network
  made destructive with a confirmation that says what it costs.
- `tpi` **1.2.2**: `firmware install` works — it had never worked in any
  release — and `firmware list --refresh` waits for the daemon's re-poll.

### Added

- The gate records what a promoted image replaced, so a rollback can be named
  rather than reported as "version not readable".

## [v2.10.0] — 2026-09-09

### Changed

- bmcd **2.16.0**: every API operation has a path of its own —
  `GET /api/bmc/thermal`, `POST /api/bmc/hostname` — over the same dispatcher
  as the `?opt=&type=` form, which stays as it is; refusals on the new paths
  are RFC 9457 problem documents; and the daemon describes itself at
  `/api/bmc/openapi.json` (OpenAPI 3.1, response bodies not yet typed).
- `tpi` **1.2.2**: `firmware install` works — it had never worked in any
  release — and `firmware list --refresh` waits for the daemon's re-poll
  instead of printing the previous list.

## [v2.9.2] — 2026-09-09

### Changed

- BMC-UI **3.9.2**: each firmware source lists its newest three versions,
  always, with the rest behind "show N more". The previous rule showed only
  versions at or above the running one, which left an empty card the moment
  the board ran something no source had published yet.

## [v2.9.1] — 2026-09-09

### Changed

- `tpi` **1.2.1** and BMC-UI **3.9.1**. The CLI in v2.9.0 was the one whose
  every fork command failed against a real board — the first release of the
  tool ever run against one found five bugs, all fixed here. The interface's
  USB selector no longer prints its label through its value, and every
  candidate from a GitHub source has a link to its release notes beside
  Install.

## [v2.9.0] — 2026-09-09

### Changed

- bmcd **2.15.1**, `tpi` **1.2.0**, BMC-UI **3.9.0**. Between them this release
  carries: a firmware catalogue that answers from cache and refreshes behind
  itself instead of blocking the page for sixteen seconds; park mode, so an
  uploaded image lands on the SD card and installing stays a separate choice;
  the hostname and the time servers as settings; configuration export and
  import before board B; the thermal zone's trip points, so the fan's step has
  a reason attached; a seven-tab interface reorganised around what a person is
  doing; and a command line that reaches all of it.

### Added

- **Contract tests for the promotion gate** (`tests/gate.sh`). The gate decides
  whether a freshly booted image is kept or rejected, and nothing checked it: a
  change that promoted everything would have been found by a flash, or not at
  all. The harness sources `S99postupdate`, points its paths at scratch files,
  stubs `curl`, and asserts both the verdict and the reason for twelve cases —
  four of which must be **rejections**. It runs under `dash` and under
  `busybox ash`, the board's own shell.
- A `checks` workflow that runs those tests and `shellcheck` on every push, in
  under a minute, separately from the two-hour image build. It also **mutates
  the gate twice and requires the suite to catch both**: a suite that stays
  green when a rejection is removed is decorative.

### Changed

- **A release candidate no longer outranks its own release**.
  `is_newer` in `tpi-selfupdate` used GNU `sort -V` alone, which puts
  `v2.8.1-rc1` *after* `v2.8.1` — so a board on the finished release was
  offered its own candidate as an upgrade, and `--check` would have exited 10
  for ever. It now compares the numeric part first and only then the suffix,
  where carrying one loses to carrying none. `v2.2.0-unstable-hive.12` is
  likewise work towards v2.2.0 rather than after it.
- `tests/version.sh` covers that ordering — eighteen cases including the tenth
  minor release, which a lexical compare gets wrong — and CI mutates the
  function back to the old behaviour and requires the suite to notice.
- `tpi-selfupdate` can be sourced with `TPI_SELFUPDATE_LIB=1` to get its
  functions without running the update. That is what makes the above testable
  without a network or a board.
- `S99postupdate` takes the path to `curl` from `CURL_BIN` rather than a
  literal, so the harness can exercise the `-x` check and the argument handling
  instead of bypassing them.

## [v2.8.1] — 2026-09-09

### Added

- **`turingpi.local` resolves again**. Dropping avahi for rootfs
  headroom also removed the board's mDNS advertisement, and nothing
  replaced it — so `tpi` with no `--host` has failed since v2.3.0, because its
  default host is literally `turingpi.local`, and upstream's documentation
  tells people to reach the board that way. Nobody noticed here because this
  estate always passes an address.

  `mdnsd` replaces avahi: BSD-3, about 40 KB, and no D-Bus, expat or libdaemon
  behind it — which is what made avahi expensive, not avahi itself. The board
  advertises its own hostname, so a default image is `turingpi.local` again and
  a renamed board is whatever it was renamed to.
- The web interface is advertised as `_https._tcp` on 443, so a Bonjour browser
  finds the board. Port 443 rather than the port-80 redirect: advertising the
  redirect costs a client two round trips to reach a page that was always going
  to be served over TLS.
- **The promotion gate checks that the image is the one that was staged, and
  that it serves metrics**. The two existing checks prove the image
  is *alive* — the daemon answers, the switch ports exist — and neither proves
  it is *correct*: a build whose `/metrics` was completely broken would have
  been promoted. `release_matches()` now also requires that `/etc/os-release`
  agrees with the version named in the staged note, and that `/metrics`
  answers with `bmcd_build_info`.

  Verified on hardware: a note tampered to `v0.0.1` rolled the board back to
  v2.8.0 in about 35 seconds with the disagreement in `postupdate.log` — the
  first rollback this firmware has ever performed — and the same image,
  installed untampered, promoted. Every compute module's uptime continued
  uninterrupted through both reboots.

  Two details the board taught this change. `/metrics` has **no loopback
  exception** — only `/api/bmc` does — so the gate asks the daemon for a token
  via `type=metrics_token`, which mints one if none exists; reading the overlay
  file instead would have rolled back every good image on a fresh board. And a
  staged note that names a file but no version now says so, rather than
  claiming there was no note at all.

### Changed

- bmcd **2.10.1** and `tpi` **1.1.1**. Between them: a parked image is ordered
  against the running version instead of showing as `unknown`, and
  `tpi firmware install` can actually install one — 1.1.0 posted it to an
  endpoint the daemon refuses for local sources, so the resolution succeeded
  and the install failed with a 400.

## [v2.8.0] — 2026-09-08

### Changed

- First release built entirely in `excavador-turing`. Firmware sources point at
  this fork; `tpi-selfupdate` follows.
- bmcd 2.10.0, `tpi` 1.1.0, BMC-UI 3.7.0.

## [v2.7.0] — 2026-09-08

### Added

- Re-cut of the fork's work under the new organisation, carrying the versions
  the board was already running so that no board-visible version goes
  backwards.

### Changed

- Kernel 6.12.109 LTS (upstream: 6.8, never a longterm release).
- Buildroot 2025.02.17 LTS (upstream: 2024.05.1, end of life).
- Health-gated A/B promotion: a new image boots tentatively and is kept only
  if the daemon answers and every compute module's switch port is present.
  Otherwise the board reboots onto the image it had.
- A firmware update no longer power-cycles the compute modules.
- The board temperature is exposed through `thermal_zone0`, and the kernel
  drives the fan from it instead of a fixed persisted speed.
- `SHA256SUMS` published per release and verified on download.

[Unreleased]: https://github.com/excavador-turing/BMC-Firmware/compare/v2.62.1...hive
[v2.62.1]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.62.1
[v2.62.0]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.62.0
[v2.61.0]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.61.0
[v2.60.0]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.60.0
[v2.59.1]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.59.1
[v2.59.0]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.59.0
[v2.58.0]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.58.0
[v2.11.0]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.11.0
[v2.10.0]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.10.0
[v2.9.2]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.9.2
[v2.9.1]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.9.1
[v2.9.0]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.9.0
[v2.8.1]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.8.1
[v2.8.0]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.8.0
[v2.7.0]: https://github.com/excavador-turing/BMC-Firmware/releases/tag/v2.7.0
