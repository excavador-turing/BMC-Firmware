# Turing Pi 2 BMC firmware

This is community-maintained firmware for the BMC of the Turing Pi 2. The BMC
is the small management computer on the board. It powers, flashes and gives a
console to the four compute modules.

This is not a Turing Pi release. It is a fork of
[turing-machines/BMC-Firmware](https://github.com/turing-machines/BMC-Firmware),
whose last release was v2.1.0 (2025-02-05). Thank you to Turing Machines and
everyone who worked on the original firmware. The license is [GPL-2.0](LICENSE),
like upstream.

- [Latest release](https://github.com/excavador-turing/BMC-Firmware/releases/latest)
- [News](https://turingpi.xyz/news/): what each release changed
- [Changelog](CHANGELOG.md)
- [Roadmap](https://turingpi.xyz/roadmap/)
- [Documentation](https://turingpi.xyz/guides/)

What it adds, in short:

- A new firmware image boots on trial. If it does not pass a self-check, the
  board goes back to the previous one.
- A serial console for each module in the web interface.
- Board temperature, fan control and a `/metrics` endpoint.
- VLANs and link aggregation on the board's own switch.
- Your own HTTPS certificate.

## Which boards

Turing Pi 2, revision v2.4, v2.5, v2.5.1 and v2.5.2.

We test releases on two v2.5.2 boards. We have no v2.4 board, so v2.4 gets less
testing. The [changelog](CHANGELOG.md) says what was tested for each release.
Do you have a v2.4 board?
[Help us test](https://github.com/excavador-turing/BMC-Firmware/discussions/283).

What is different on v2.4:

- **Node power.** The BMC drives it directly. A restart that goes through U-Boot
  (the boot loader) cuts the power of the modules. A normal restart or update
  does not go through U-Boot, but it can fall back to it. See
  [Reboots](#reboots). Shut your modules down before an update until you have
  seen one keep them running.
- **Hardware watchdog.** It is on by default only on v2.5. On v2.4 it is off,
  because its reset cuts the power of the modules.
- **Updates without an SD card.** The image is downloaded into RAM. Run `free -m`
  first. About 50 MB "available" is enough.

## First install

Read the [install guide](https://turingpi.xyz/guides/install/) first. Do not do
this on a board that you cannot physically reach.

Download the `.tpu` file from the
[latest release](https://github.com/excavador-turing/BMC-Firmware/releases/latest)
and [verify it](#verify-a-download). Then use one of these:

- **Vendor web interface:** upload the file on the Firmware Upgrade tab. Put its
  SHA-256 in the checksum field.
- **Vendor command line:** copy the file to the board, then run
  `tpi firmware --file /mnt/sdcard/<file>.tpu --sha256 <hash>` there.
- **SD card:** write the `-sdcard-*.img` file to a card. It is an installer. It
  asks you to confirm before it writes anything.

The first two only stage the image. Reboot the BMC to start it. A vendor
firmware older than v2.0.0 needs an SD card first.

If the board still has the factory password, this firmware asks for a new one
before it lets you do anything else.

Guide: [Upgrading from stock](https://turingpi.xyz/guides/upgrade-from-stock/).

## Update

**Web interface:** open the Firmware page. Pick a version, or upload a `.tpu`
file. Then press "Reboot to apply".

**From your computer**, with [`tpi`](https://github.com/excavador-turing/tpi):

```sh
tpi firmware list                  # what the board can install
tpi firmware install vX.Y.Z        # download, verify, stage
tpi reboot
```

**On the board:**

```sh
tpi-selfupdate --check             # downloads nothing
tpi-selfupdate                     # download, verify, stage
reboot
```

`tpi-selfupdate` follows the `stable` channel: the release that GitHub marks
"Latest". With `--channel edge` it takes the highest version, pre-releases
included.

`tpi firmware unstage` cancels a staged update before you reboot.

More: [command reference](https://turingpi.xyz/reference/cli/) and
[updating and operations](docs/operations.md).

## Verify a download

Download the image and `SHA256SUMS` from the same release. Then run:

```sh
sha256sum -c SHA256SUMS --ignore-missing
```

`tpi-selfupdate` does this check itself.

## Go back

**Automatic.** The first boot of a new image is a trial. The board keeps the
image only if the self-check passes. For example, the web server must answer and
the switch ports of all four modules must exist. If the check fails, the board
reboots into the previous image. The reason is in
`/mnt/overlay/postupdate.log`.

**By hand**, to an older release:

```sh
tpi-selfupdate --tag vX.Y.Z --allow-downgrade
reboot
```

The self-check finds an image that does not work. It does not find every bug.
If the board does not come up, read
[Recover a bad flash](https://turingpi.xyz/guides/recover-a-bad-flash/).

## Reboots

A reboot of the BMC is normally a kexec: the new kernel starts without a reset
of the chip, so the compute modules keep their power. In some cases the reboot
goes through U-Boot instead. On a v2.4 board this cuts the power of the modules.
`kexec-reboot check`, run on the board, says which one the next reboot will be.
Details: [Reboots](docs/operations.md#reboots).

## Certificates

The board makes its own HTTPS certificate, so your browser warns you at first.
You can install your own on the Security page or with `tpi tls install`. This
also makes the serial console work, because a browser does not open it with an
untrusted certificate. Guide:
[Your own certificate](https://turingpi.xyz/guides/your-own-certificate/).

## Other repositories

- [bmcd](https://github.com/excavador-turing/bmcd): the daemon that serves the API.
- [BMC-UI](https://github.com/excavador-turing/BMC-UI): the web interface.
- [tpi](https://github.com/excavador-turing/tpi): the command line tool.
- [www](https://github.com/excavador-turing/www): the site, turingpi.xyz.

## Problems, ideas and changes

Report problems for the firmware, `bmcd`, the web interface and `tpi` here:

- [Issues](https://github.com/excavador-turing/BMC-Firmware/issues): something
  is wrong. Check [known faults](https://turingpi.xyz/reference/known-faults/)
  first.
- [Discussions](https://github.com/excavador-turing/BMC-Firmware/discussions):
  ask a question, propose a feature or vote for one.

To send a change, open a pull request against the `hive` branch (`master` follows
upstream). Add an entry under `[Unreleased]` in [CHANGELOG.md](CHANGELOG.md).
See [Contributing](https://turingpi.xyz/contributing/).

## Build

The firmware is built with [Buildroot](https://buildroot.org/) inside a
container made from the [Dockerfile](Dockerfile). You need Docker and
[`just`](https://github.com/casey/just) on a Linux x86_64 host.

```sh
git clone https://github.com/excavador-turing/BMC-Firmware.git
cd BMC-Firmware
just configure   # download and patch Buildroot; deletes an old buildroot/
just build       # build the images
```

The first build can take well over an hour. Later builds are much faster.

Output:

| file | what it is |
|---|---|
| `dist/tp2-bmc-firmware-ota-local.tpu` | update image |
| `dist/tp2-bmc-firmware-sdcard-local.img` | SD card installer |
| `dist/*.sha256` | checksums |
| `buildroot/output/images/` | raw build output, for example `rootfs.erofs` |

The build fails if the root filesystem uses 90 % or more of its flash volume.

`just --list` shows the other recipes, for example `just kernel`, `just shell`,
`just size` and `just lint`.

### Without `just`

```sh
docker build . -t bmc-firmware
docker run -it --rm -v $PWD:/src -w /src -u $(id -u):$(id -g) bmc-firmware
# inside the container:
./scripts/configure.sh
./scripts/build.sh
```

### Dev containers

There are dev containers in `.devcontainer/linux` and `.devcontainer/darwin`.
They add the git aliases `git configure`, `git build`, `git cleanup` and
`git sync`.

- **macOS:** use the darwin container. The default macOS filesystem is
  case-insensitive, so the build runs in a Docker volume. `git sync` copies
  changes between the volume and your checkout. It does not copy `.git`.
- **Windows:** use WSL or Docker Desktop, and check out with LF line endings.

For a [Coder](https://coder.com) workspace, run `.coder/bootstrap.sh`.

If you add a script, set its execute bit in git with
`git update-index --chmod=+x <file>`.

### A trap when a package's file set shrinks

Buildroot does not clean its target directory between builds. If a package stops
shipping a file, your local image still contains the old one. CI builds from an
empty tree and is not affected. For the web interface, remove the old files and
build again:

```sh
rm -rf buildroot/output/target/srv/bmcd/www \
       buildroot/output/per-package/bmc-ui/target/srv/bmcd/www
just build
```

### More for developers

- [Developing](https://turingpi.xyz/guides/development/): use your own copy of
  `bmcd` or the web interface in a build.
- [docs/architecture.md](docs/architecture.md): how the parts fit together.
- [docs/releasing.md](docs/releasing.md): how a release is made.
- [tests/](tests): contract tests that run without a board.
