# Turing Pi 2 BMC firmware

The language of this fork: the board, the software that runs on it, and the words comments, issues, and pull requests use for both.

## The board

**board**:
A Turing Pi 2: the mini-ITX carrier with four slots, the switch, and the BMC.
_Avoid_: the Pi, the device, the machine, the host

**BMC**:
The management computer on the board. This firmware runs here. It powers the nodes, flashes the compute modules, and opens a console to each of them.
_Avoid_: the board, when only the management computer is meant; the controller

**node**:
One of the four positions on the board, numbered 1 to 4. Software, the API, and the interface name positions this way.
_Avoid_: slot, in software text; server; worker

**hard reset**:
The existing rail cycle of one node: bmcd cuts the rail, waits, and turns it back on. The OS is not asked. The wire path stays `POST /api/bmc/reset` and `tpi power reset`.
_Avoid_: restart, reset, when this rail cycle is meant

**restart**:
Ask the OS on a node to reboot. The rail stays on. Offered only when node management is enabled for that node and the node is reachable.
_Avoid_: hard reset, reset, when the OS reboot is meant

**shutdown**:
Ask the OS on a node to stop, wait until the node is down, then cut the rail.
_Avoid_: power off, when this OS stop is meant

**power off**:
Cut a node's rail at once. The OS is not asked. On a node with node management enabled, the interface calls this **cut the power now**.
_Avoid_: shutdown, when the rail cut is meant

**cut the power now**:
The interface name for power off on a node with node management enabled.
_Avoid_: shutdown

**node management**:
Optional in-band control of a compute module, over SSH or, on a Talos node, over the Talos API: OS state, versions, temperature, reachability, OS shutdown and OS restart. Off by default, for each node separately.
_Avoid_: node SSH, in-band management, when this feature is meant

**node script**:
The POSIX script on a compute module that answers `status`, `halt` and `reboot` for node management. The source of truth is BMC-Firmware. Suggested name `bmc-node`.
_Avoid_: agent, daemon, when this script is meant

**enabled node**:
A node for which node management is turned on.
_Avoid_: active node, managed node; a node that is only powered on

**Talos node**:
A node that runs Talos Linux. It has no SSH, so node management uses the Talos API.
_Avoid_: Kubernetes node

**compute module**:
The computer plugged into a node: a CM4, CM5, RK1, or Jetson.
_Avoid_: node, when the plugged-in computer is meant; blade; card

**slot**:
The physical connector a compute module sits in.
_Avoid_: node, when the connector itself is meant

**node name**:
The label you give a node.
_Avoid_: module name, hostname, when the node's own label is meant

**module name**:
The name of the compute module in a node.
_Avoid_: node name, when the plugged-in computer is meant

**rail**:
The switched power supply of one node. bmcd turns it on and off; the OS on the node is not involved.
_Avoid_: node power, when the OS state could be meant; power line

**power latch**:
The part on v2.5 and later that holds each rail as it was while the BMC restarts. v2.4 has none.
_Avoid_: latch, on its own

**power cut**:
The board losing its supply.
_Avoid_: cut the power now, power off, when the whole board loses power

**revision**:
The board hardware version: v2.4, v2.5, v2.5.1, or v2.5.2. Behaviour that differs by revision is named with that revision.
_Avoid_: model, generation, SKU

**v2.5-class**:
Any of the revisions v2.5, v2.5.1 and v2.5.2, when they behave the same.
_Avoid_: v2.5, when the later ones are meant too; new board

**board EEPROM**:
The chip that holds the board's own identity, such as its revision.
_Avoid_: NAND, flash

**NAND**:
The SPI flash on the BMC that holds U-Boot and the firmware volumes. A `.tpu` writes those volumes. Only the SD-card installer replaces U-Boot.
_Avoid_: flash, on its own; board EEPROM; SD card, when the built-in flash is meant

**serial console**:
The UART console of one node, including the browser view of it.
_Avoid_: the console, SSH, when a node's UART is meant

**USB_OTG**:
The node USB port: white USB-A on v2.4, USB-C on v2.5 and later. From v2.5 it is a hub with one port per node.
_Avoid_: BMC USB, USB-OTG console, OTG, when the node USB port is meant

**BMC USB**:
The BMC micro-USB gadget that presents the BMC serial console.
_Avoid_: USB_OTG, OTG, when the BMC serial gadget is meant

**USB-C UART**:
The v2.5 BMC serial port.
_Avoid_: USB_OTG, BMC USB, when the v2.5 serial jack is meant

**USB route**:
Whether a node's USB goes to the `USB_OTG` port or to the BMC.
_Avoid_: USB mode, when the destination is meant

**flashing mode**:
The USB state that lets a PC flash a compute module.
_Avoid_: flash, when only the USB state is meant; bootloader mode

**USB boot**:
The USB state that lets the BMC flash a compute module. The node is switched off, the USB boot pin is set, and the node is switched on again.
_Avoid_: flashing mode, which is for a PC; FEL, which is the BMC chip

**KEY1**:
The button on the board. Held at power-on, it starts safe mode. While the BMC runs, it switches nodes.
_Avoid_: the reset button, the power button, the safe-mode key, unless KEY1 is meant

**case buttons**:
The front-panel power button and KEY1, when they switch nodes.
_Avoid_: the power button, when KEY1 is meant too

**fan step**:
One of the fixed speeds the fan can be set to.
_Avoid_: fan speed, RPM: v2.5 does not measure it

**held fan**:
A fan an operator keeps at one step. The kernel does not regulate it until the hold ends.
_Avoid_: manual fan, fan override, in ordinary prose

**governor**:
The kernel control that sets the fan step from the BMC temperature and the trip points. A held fan pauses it.
_Avoid_: fan controller, when this kernel control is meant; bmcd, when the kernel is setting the step

**hardware watchdog**:
The timer in the BMC chip that resets the BMC when nothing feeds it. It does not notice a single service that died.
_Avoid_: watchdog, when a check of one service could be meant

**kexec reboot**:
A BMC restart that loads the next kernel without a full hardware reset.
_Avoid_: reboot, when the hardware-reset path is meant; warm reboot

## What ships

**this fork**:
The maintained firmware at excavador-turing, documented at [turingpi.xyz](https://turingpi.xyz/).
_Avoid_: our firmware, the new firmware, hive firmware

**upstream**:
Turing Machines' original BMC firmware, last released as v2.1.0.
_Avoid_: stock, when the publisher is meant; official

**vanilla U-Boot**:
U-Boot as the U-Boot project releases it.
_Avoid_: upstream U-Boot; upstream is Turing Machines' firmware

**old U-Boot**:
The U-Boot that boards have in NAND today. A `.tpu` does not replace it; only the SD-card installer does.
_Avoid_: stock U-Boot, legacy bootloader

**stock firmware**:
Firmware from upstream, as a board may still be running it.
_Avoid_: factory firmware; original OS

**factory firmware**:
The firmware a board shipped with, before anyone installed this fork or a later upstream release.
_Avoid_: stock firmware, unless the two are known to be the same

**firmware**:
The image this repository builds and a board stages. It carries bmcd, the interface, and tpi.
_Avoid_: OS, the build, the release, when the staged image is meant

**bmcd**:
The daemon on the BMC. It serves the API, the interface, and `/metrics`.
_Avoid_: the daemon, the backend, the server, when bmcd is meant

**interface**:
The board's own web interface, BMC-UI, served by bmcd.
_Avoid_: UI, frontend, dashboard, the website

**tpi**:
The command-line client for a board. The copy on the BMC and the workstation copy are the same program with different builds.
_Avoid_: the CLI, the tool, the client

**fleet interface**:
The page inside the cluster that drives every board and holds no credential of its own.
_Avoid_: turing-fleet, in user-facing text; the fleet page; the fleet UI; the portal

**node card**:
The interface card for one node: a dashboard tile or a Power Control card.
_Avoid_: slot card, module card

**fleet card**:
The card in the fleet interface for one board.
_Avoid_: board card, when a node card could be meant

## Updating

**image**:
One firmware root filesystem, written onto the BMC.
_Avoid_: ROM, blob, package, when the root filesystem is meant

**.tpu**:
The over-the-air firmware package a board stages.
_Avoid_: the update file, the zip, the firmware, when the package format is meant

**SD-card installer**:
The `.img` card that installs firmware onto the BMC. It is an installer, not a way to try a version.
_Avoid_: the SD image, the recovery stick, a live card

**card boot**:
Running firmware from the SD card without writing NAND. The board's settings stay on the board; the card gets its own overlay.
_Avoid_: live card, recovery stick, SD-card installer, when the card is only being booted

**NAND boot**:
Running the firmware that is installed in the board's own flash.
_Avoid_: normal boot, when card boot is the other case

**FEL**:
The USB boot mode built into the BMC chip.
_Avoid_: flashing mode, which is for a compute module; safe mode

**source**:
A place the board looks for firmware versions: this fork, upstream, or the SD card.
_Avoid_: repo, mirror, channel, when a catalogue source is meant

**catalogue**:
The versions a board can stage, gathered from its sources.
_Avoid_: the list, available firmware, the feed

**verified**:
A catalogue entry whose published checksum was checked on download.
_Avoid_: signed, trusted, official

**tls-only**:
A catalogue entry trusted only because the download used TLS. The publisher shipped no checksum.
_Avoid_: unverified, insecure

**unverified**:
A local firmware file. Its provenance is whatever put it there.
_Avoid_: unsigned, custom, local build, as the trust label

**upload**:
Put a firmware image onto the board, on the SD card or as a transfer, without staging it.
_Avoid_: stage, install, when the image is only being put on the board

**install**:
The operator action that stages firmware. The image is not running until a later reboot.
_Avoid_: flash, update, when firmware is being staged

**stage**:
Write an image into the spare slot and arm the next boot, without switching to it yet.
_Avoid_: flash, upload, when only staging is meant

**staged update**:
An image waiting in the spare slot for the next reboot.
_Avoid_: pending update, downloaded firmware

**staged note**:
The record a staged update leaves on the overlay, so that the promotion gate knows what to expect.
_Avoid_: marker, flag file

**tentative boot**:
The first boot of a staged image, before the promotion gate has kept it.
_Avoid_: trial boot, test boot, first boot

**promotion gate**:
The check after a tentative boot that keeps the new image only if the board comes back right.
_Avoid_: health gate, A/B gate, the gate, when the factory-password gate could be meant

**promote**:
Keep a tentatively booted image as the running firmware.
_Avoid_: accept, commit, activate

**rollback**:
Leave a rejected tentative image and return to the previous one.
_Avoid_: revert, undo, fallback, when the promotion gate's refusal is meant

**revert**:
Put back an unconfirmed switch, address, inbound allowlist, or QoS change.
_Avoid_: rollback, undo, when a confirm window expires or the operator puts the change back

**unstage**:
Take a staged update back before it is booted.
_Avoid_: cancel, abort, rollback, when the image has not been tried yet

**running slot**:
The firmware volume the BMC is running now.
_Avoid_: current partition, active bank, slot, when the connector is meant

**rollback slot**:
The previous firmware volume, kept until the next update overwrites it.
_Avoid_: backup slot, other bank, previous partition

**spare slot**:
The firmware volume a staged image is written to.
_Avoid_: other slot, inactive bank, spare volume, slot, when the connector is meant

**candidate**:
A firmware pre-release, `vX.Y.Z-rc.N`, published so it can be staged and checked before a final release.
_Avoid_: beta, nightly, snapshot, test version

**final release**:
The tagged firmware `vX.Y.Z` after a candidate has been tested on a board.
_Avoid_: candidate, test version, when the published release is meant

**stable channel**:
The update channel that follows the release GitHub marks Latest.
_Avoid_: production, main

**edge channel**:
The update channel that also follows candidates.
_Avoid_: unstable, testing, rc channel

**node image**:
The filesystem written onto a compute module.
_Avoid_: firmware, image, when the module's filesystem is meant; OS image

**flash**:
Write a node image onto a compute module.
_Avoid_: stage, install, update, when a module is being written

## System log

**system log**:
The lines the board records under `/var/log`, and the same lines sent to a collector.
_Avoid_: syslog, messages, when the whole is meant

**rsyslog**:
The logger that writes the system log and can send it to a collector. It replaces BusyBox `syslogd` and `klogd`.
_Avoid_: syslogd, BusyBox syslog, when this logger is meant

**audit line**:
One system-log line for a state change: who, what, from where, and the result.
_Avoid_: audit log, trail, event

**error line**:
One system-log line for a failed read.
_Avoid_: error log, access log

**state change**:
Anything that changes the board: an API call including login and logout, a front-panel button, or an automatic revert.
_Avoid_: mutation, write

**boot log**:
What the board printed while it started, kept in the system log.
_Avoid_: console log, dmesg

**collector**:
The host that receives the system log from the BMC.
_Avoid_: syslog server, log host

**log export**:
Sending the lines of bmcd and the kernel over OTLP/HTTP to a log server. It is separate from the system log and its collector, and is set up on its own.
_Avoid_: remote syslog, collector, when the OTLP path is meant

**log partition**:
The partition on a card that keeps the system log across reboots.
_Avoid_: log volume, data partition

**product card**:
The SD-card image of this firmware. With `install.txt` it is the SD-card installer. Without that file the board card-boots it.
_Avoid_: card, when a compute module could be meant; factory card; SD-card installer, when the card is only being booted

**factory card**:
The SD card that tests a board in production.
_Avoid_: factory image; product card; SD-card installer

## Storage and recovery

**overlay**:
The writable volume both firmware images mount. Settings, notes, and anything that must survive a rollback live here.
_Avoid_: the data partition, persistent storage, NAND, when this volume is meant

**settings storage**:
The overlay as the board uses it for saved settings.
_Avoid_: config disk, the overlay, in operator-facing text

**rootfs overlay**:
The files in this repository that the build copies into the image (`tp2bmc/board/tp2bmc/overlay`).
_Avoid_: overlay, on its own; that is the writable volume

**settings backup**:
The archive of the overlay that `POST /api/bmc/backup` returns. It holds the accounts and their SSH keys. It leaves out the password hashes and the known private keys, but keep it as private as the board. It is restored by hand.
_Avoid_: config export, backup, when both could be meant

**config export**:
The small settings file with the hostname, time servers, firmware sources and node names. The interface writes and reads it under "Backup and restore".
_Avoid_: settings backup, backup, when both could be meant

**safe mode**:
A boot that runs on temporary settings and the factory password, either because KEY1 was held at power-on or because the overlay could not be mounted.
_Avoid_: recovery mode, factory mode, rescue

**factory reset**:
An installer action that erases the overlay: the password returns to the factory password, and the settings go.
_Avoid_: wipe, reinstall, when only the overlay is erased

**storage repair**:
Removing an overlay that could not be mounted so the next boot can make a new one. The saved settings go.
_Avoid_: factory reset, format, wipe, when the unmountable overlay is being replaced

## Access

**factory password**:
The password the board shipped with, `turing`, the same on every board.
_Avoid_: default password, the stock password

**factory-password gate**:
The state in which the board still has the factory password. The interface shows one page, and the API refuses everything else except login, the password change, the storage report, and the storage repair.
_Avoid_: the gate, factory gate, password gate, first-boot lock

**session token**:
The bearer token a login issues for the API and the interface.
_Avoid_: API key, cookie, password

**local token**:
A token bmcd issues to one account for calls from the BMC itself. On-board `tpi` uses the token of the account that runs it. It is not a loopback exemption.
_Avoid_: loopback exemption, unauthenticated local, localhost bypass

**extra user**:
An account an administrator added to the board beside `root`. Every extra user is an administrator.
_Avoid_: admin user, operator account, second user

**admin group**:
The Unix group on the board whose members may use `sudo`. Every extra user is in it.
_Avoid_: administrators, when only the group is meant

**fleet operator**:
A person the trusted proxy names. They have no account on the board.
_Avoid_: fleet user, proxy user

**administrator**:
Anyone who may change the board: `root`, an extra user, or a fleet operator.
_Avoid_: admin, superuser, fallback user

**key-only SSH**:
The setting under which SSH accepts keys and refuses passwords. The consoles keep password login.
_Avoid_: switch, SSH lockdown, password SSH off

**SSH key**:
A public key in an account's `authorized_keys`. It lets the owner of the matching private key log in.
_Avoid_: host key; key, on its own, where a host key or a certificate key could be meant

**host key**:
The key with which an SSH server proves who it is. Say whose it is: the BMC's or a node's.
_Avoid_: SSH key, fingerprint, when the key itself is meant

**usable key**:
An SSH key on the board that lets its owner log in: its type is one the board's SSH server accepts, and its account is not locked. Key-only SSH needs at least one.
_Avoid_: valid key, any key

**trusted proxy**:
A proxy the board is configured to believe when it names the signed-in person. The fleet interface reaches a board this way.
_Avoid_: reverse proxy, gateway, when this trust relationship is meant

**client CA**:
The certificate authority whose client certificates make a proxy a trusted proxy.
_Avoid_: the CA, when the authority behind the board's own certificate could be meant

**metrics listener**:
`/metrics` on its own port. It serves nothing else and takes no credential. The network is the boundary.
_Avoid_: the metrics endpoint, Prometheus port, when the separate listener is meant

**self-signed certificate**:
The HTTPS certificate the board issues for itself and renews before it expires.
_Avoid_: the default cert, the snake-oil cert

**automatic certificate**:
An HTTPS certificate the board requests from your certificate authority over ACME, and renews itself. Off by default.
_Avoid_: self-signed certificate, Let's Encrypt, unless that issuer is meant

**installed certificate**:
A certificate an operator put on the board. The board replaces it only when automatic certificates are turned on.
_Avoid_: custom cert, user cert, Let's Encrypt, unless that issuer is meant

## Network

**switch**:
The board's Ethernet switch: four node ports, the BMC, and the two uplinks.
_Avoid_: the NIC, the router, the network

**br0**:
The board's default bridge: the BMC and the nodes on one flat network.
_Avoid_: the LAN, the bridge, when this interface is meant

**preset**:
A named starting switch layout the board expands itself: `flat`, `flat-lag`, `flat-active-backup`, `split`, `trunk`, or `trunk-lag`.
_Avoid_: mode, profile, template

**Flat**:
The switch layout a board ships with: one network, VLAN filtering off, spanning tree off. The `flat` preset.
_Avoid_: default network, unsegmented, bridge mode

**flat-lag**:
Flat with both uplinks bonded as `bond0`.
_Avoid_: LACP mode, bonded flat

**flat-active-backup**:
Flat with both uplinks in Active Backup.
_Avoid_: LACP, spanning tree, when this preset is meant

**Split**:
The switch layout that puts the BMC and the nodes on separate bridges. The `split` preset. There is no lag form.
_Avoid_: dual bridge, isolated mode

**Trunk**:
The switch layout that carries the management VLAN and the node VLAN tagged on one uplink, for a router that speaks VLANs. The `trunk` preset.
_Avoid_: tagged mode, VLAN mode

**trunk-lag**:
Trunk with the uplink on `bond0`.
_Avoid_: LACP trunk, bonded trunk

**management VLAN**:
The BMC's VLAN on a Trunk layout.
_Avoid_: BMC VLAN, admin VLAN, VLAN 1, unless that number is meant

**node VLAN**:
The compute modules' VLAN on a Trunk layout.
_Avoid_: worker VLAN, data VLAN

**VLAN filtering**:
The switch looking at VLAN tags. Off, every port shares one network.
_Avoid_: Look at VLANs, filtering, on its own

**board address**:
The BMC's IPv4 address on the network, from DHCP or a static setting.
_Avoid_: IP, hostname, when the address itself is meant

**management plane**:
The BMC's own network, as distinct from the compute modules.
_Avoid_: LAN, when the nodes' network could be meant

**LLDP**:
The protocol with which the board describes itself on each switch port, so a managed switch can show which port it is on.
_Avoid_: CDP, discovery, when LLDP is meant

**port limit**:
A cap on how much traffic one switch port may send or receive.
_Avoid_: QoS, bandwidth, when this cap is meant

**priority**:
Which switch port goes first when a link is full.
_Avoid_: QoS, when this order is meant

**learned address**:
A MAC address the switch has seen on a port.
_Avoid_: ARP entry, neighbour, when this switch table is meant

**port speed**:
The link speed of one switch port.
_Avoid_: bandwidth, when the negotiated speed is meant

**spanning tree**:
The protocol that lets the bridge block one of two uplinks so they cannot form a loop.
_Avoid_: STP, as the name in ordinary prose; loop protection

**confirm**:
Keep a waiting switch, address, inbound allowlist, or QoS change. The request must arrive from the path you reach the board by. One that comes from the board itself proves nothing.
_Avoid_: accept, commit, promote

**Try it**:
The address card's dry run of a new address, kept only if confirmed from that address.
_Avoid_: apply, test, preview

**confirm window**:
The timed apply-then-keep for a switch, address, inbound allowlist, or QoS change. A second request from the path you reach the board by keeps it; if that request never arrives, the board puts the previous configuration back.
_Avoid_: timeout, grace period, promotion gate

**inbound allowlist**:
The IPv4 and IPv6 networks that may reach the BMC's own services. It holds no host names. Empty means every source may.
_Avoid_: firewall, packet filter, ACL, when this list is meant

**Active Backup**:
The bond mode in which one uplink carries the traffic and the other takes over when it fails. The other end needs two ordinary ports, not an LACP group.
_Avoid_: LACP, redundancy, spanning tree, when this mode is meant; backup, on its own

**uplink**:
A rear Ethernet socket, `ge0` or `ge1`.
_Avoid_: WAN, the cable, the NIC

**bond**:
`bond0`, both uplinks joined into one interface. It runs as LACP or as Active Backup.
_Avoid_: teaming; LACP, when the interface or either mode could be meant

## API

**legacy form**:
The upstream spelling of an API operation: `?opt=` and `type=`.
_Avoid_: the old API, v1, query API

**path form**:
This fork's spelling of the same operation: a path and an HTTP method.
_Avoid_: REST API, v2, the new API

**legacy envelope**:
The success and refusal body of the legacy form: `{"response":[{"result":…}]}`.
_Avoid_: the wrapper, the old JSON

**problem+json**:
The refusal body of the path form.
_Avoid_: the error JSON, RFC 7807, in ordinary prose

## Development

**hive**:
The default branch of each excavador-turing repository. Pull requests merge here.
_Avoid_: main, master, trunk

**hive-accum**:
`hive` plus the open pull-request branches. The board image for local testing is built from this. It is never edited by hand.
_Avoid_: integration branch, staging, develop

**pin**:
The commit or release hash in the firmware that names which bmcd, tpi, or interface a firmware build carries.
_Avoid_: version bump, dependency, submodule

**component**:
One of the three programs with a repository and releases of their own that the firmware pins: bmcd, tpi, and the interface.
_Avoid_: package, module, when one of these three is meant

**behaviour change**:
Something an existing user or script notices after an update. Issues and pull requests name it, also when there is none.
_Avoid_: breaking change, unless something stops working

**board test**:
A check on real hardware. The record names the revision, and what was not tested.
_Avoid_: tested, on its own; a CI run

**stubbed**:
A bmcd build that drives a simulated board instead of hardware. No firmware contains it.
_Avoid_: mock, emulator; a board
