# Where things live

The daemon, the interface and the listeners: what runs where on the board, why
it is arranged that way, and what was considered and declined. Decided on
2026-09-09. Every number below was read from board A running **v2.15.0** that
day, and the reasoning rests on those numbers; if they move, revisit it.

## The board, measured

| | measured | read from |
|---|---|---|
| RAM | 118,984 kB, of which ~88 MB available at idle; **no swap** | `/proc/meminfo` |
| bmcd | 13.0 MB binary; 18.4 MB resident fourteen minutes after boot | `/usr/bin/bmcd`, `/proc/<pid>/status` |
| interface bundle | 924 kB, served by bmcd from `/srv/bmcd/www` | `du` |
| `tpi` | 4.4 MB | `/usr/bin/tpi` |
| NAND | 2040 eraseblocks of 124 KiB; **5 free** (620 KiB) | `ubinfo /dev/ubi0` |
| UBI volumes | `uboot-env` 1, `rootfs` 370, `rootfs_prev` 370, `overlay` 1250 eraseblocks | `ubinfo -a` |
| rootfs slot | 46,981,120 bytes; the v2.15.0 OTA image is 37,773,312 bytes, **80 %**; the build fails at 90 % | release assets, `genimage.cfg` |
| overlay | 151 MiB, 116 KiB used | `df /mnt/overlay` |
| `/tmp` | 58 MB tmpfs | `df /tmp` |
| listeners | 22 (ssh), 80, 443 (bmcd: API and interface), 9110 (bmcd: metrics) | `netstat -tln` |
| a release build | 23, 18 and 24 minutes for v2.13.0, v2.14.0 and v2.15.0 | GitHub Actions |
| the promotion gate | **4 s** from tentative boot to verdict, over five consecutive promotions | `/mnt/overlay/postupdate.log` |

## What ships, and from where

One image carries everything. Nothing executable is installed outside it.

| component | repository | pinned in | on the board |
|---|---|---|---|
| the daemon, `bmcd` | `excavador-turing/bmcd` | `tp2bmc/package/bmcd/bmcd.mk` — by commit, plus the sha256 of the vendored crate archive | `/usr/bin/bmcd`, on the read-only erofs root |
| the interface | `excavador-turing/BMC-UI` | `tp2bmc/package/bmc-ui/bmc-ui.mk` — by release URL and sha256 | `/srv/bmcd/www`, served by bmcd on 443 |
| `tpi` | `excavador-turing/tpi` | `tp2bmc/package/tpi/tpi.mk` — by commit | `/usr/bin/tpi`, built with the `localhost` feature |
| the promotion gate | this repository | `tp2bmc/board/tp2bmc/overlay/etc/init.d/S99postupdate`, tested by `tests/gate.sh` | runs once per boot after bmcd: the daemon answers, every switch port exists, the version matches the staged note, `/metrics` answers on 9110, and a gateway that answered when the update was staged (`/sbin/stage-gateway-note`) answers again. A tentative boot with a note missing is rejected, unless the image it replaces is not this firmware (`/mnt/overlay/running-image`), whose installer writes none. Tested also by `tests/osupdate.sh`, `tests/osunstage.sh` and `tests/selfupdate-failure.sh` |
| the network file, before the network | this repository | `tp2bmc/board/tp2bmc/overlay/etc/init.d/S39interfaces`, tested by `tests/interfaces-rewrite.sh` | before `S40network`, runs `bmcd --rewrite-interfaces`, which brings an `/etc/network/interfaces` that an earlier bmcd wrote up to date; a file written by hand is left alone. Stopped after 10 seconds, and the boot goes on |
| the stagers | this repository | `tp2bmc/board/tp2bmc/overlay/sbin/{osupdate,osunstage,tpi-selfupdate}` | one at a time (`/run/firmware-stage.lock`, shared with bmcd); every note the gate reads is written and synced before `nextboot` is armed, which is the last step; `osunstage` takes a staged update back |
| settings, notes, anything that must survive a rollback | — | — | `/mnt/overlay`, the one UBI volume **both** A/B images mount |

v2.15.0 pins bmcd at v2.27.0, the interface at v3.17.0 and `tpi` at v1.4.0.
The interface's API types are generated from the bmcd release named in
`BMC-UI/bmcd-release.txt`, so a bmcd change that alters the API is followed by
an interface release, and the firmware pins both together.

## Decisions

**One daemon.** A second daemon beside bmcd — for metrics, for the console,
for anything — means inter-process communication, two authentication surfaces,
two audit paths and a second resident set on a board with 88 MB to spare.
Everything the board does goes through bmcd.

**One bundle.** The daemon and the interface ship inside the firmware image and
are tested together by the A/B gate; on a board there is no version skew
between them. An overlay-installed copy of either, updatable without a firmware
release, was considered and declined. It would trade about twenty minutes of CI
per release for three versions to reason about (the image's, the overlay's, the
one being installed), a writable executable path on the management plane, and a
gate that no longer covers the thing that changes most. Development iteration
is served another way: the daemon's `www:` setting points it at any directory,
and Buildroot's `local.mk` override builds the firmware from a working tree.

**No third slot.** Five free eraseblocks. A third rootfs volume would have to be
carved from the overlay, which is a reflash of every board and reinvents the
overlay under another name.

**One origin for the interface and the API.** A browser calling an API with
credentials must be same-origin, so the interface and `/api/bmc` share port
443. Splitting them would mean CORS for nothing. On the LAN the board serves
both; behind the tunnel the fleet UI (below) serves the interface and is itself
the API's client.

**Metrics on their own plain listener.** `/metrics` is on port 9110, plain
HTTP, no credential. The token it used to take existed so that a scrape config
could not also reach `/api/bmc`; a listener that serves nothing but `/metrics`
gives the same property without a secret to mint, store, rotate or leak. TLS
went with it: the board's certificate could never be verified, so it was a
handshake per scrape for nothing. The network is the boundary.

**On-board callers use a local token, not a loopback exemption.** Until bmcd
2.47.0 `/api/bmc` skipped authentication for `127.0.0.1`, which is how the
on-board `tpi` and the gate worked, and also how any process on the board could
power off a module. bmcd 2.48.0 removed the exemption. At every start the daemon
writes a 64-character token to `/run/bmcd/local-token` (directory 0700, file
0600) and accepts it as a Bearer token from a loopback peer only. The on-board
`tpi` (built with the `localhost` feature) reads it for `127.0.0.1` and `::1`;
`--host localhost` is a name and is not treated as loopback. The gate does not
call the API: it asks for the static page at `https://127.0.0.1/` and for
`/metrics` on port 9110. A new on-board script that needs the API uses `tpi`, or
sends the token as a Bearer. A Unix socket with peer credentials stays an
option, not a plan.

**The LACP uplink is a bond that is asked for, never a default.** The switch
can aggregate `ge0` and `ge1` in hardware, but only for a Linux bond: the
kernel carries the LAG patches (`net-dsa/0014` to `0016`) and bonding is built
in, with `bonding.max_bonds=0` on the command line so that no `bond0` exists at
boot. A bond appears only when bmcd writes one into `/etc/network/interfaces`
and ifupdown-ng's bond executor (`/usr/libexec/ifupdown-ng/bond`, installed by
the `ifupdown-ng` package) runs `ip link add type bond`. Without that stanza the
board is the flat `br0` it always was, and the single-uplink case runs none of
the LAG code. `tests/lag-parts.sh` keeps the four pieces in the tree.

**The toolchain is built once per change to it.** Every CI run spent its first
eleven minutes on binutils, gcc, glibc and the kernel headers — with a warm
ccache, since what remains is extraction, configure and link — and no target
package could start until it was done; the toolchain itself changes a few times
a year. Now `scripts/toolchain-id.sh` hashes everything that decides what
`make toolchain` produces (the container image, the Buildroot release and its
patches, the architecture and toolchain lines of the defconfig, the fragment
below), and a `toolchain` job builds the toolchain, packages it as a
relocatable SDK and pushes `ghcr.io/excavador-turing/bmc-toolchain:tc-<hash>`
only when no image exists for that hash. The build runs inside that image with
a CI-only config fragment (`tp2bmc/configs/ci-external-toolchain.fragment`)
that switches Buildroot to the external toolchain at `/opt/sdk`. Everything
else — every host tool, every target package, the image — is still built from
source in the run, so the artefact differs from a developer's build in nothing
but where the compiler came from, and the compiler is the same binary, built
from the same defconfig in the same container. Buildroot checks the fragment's
every claim against the toolchain at configure time and refuses on a
mismatch; `tests/toolchain-fragment.sh` checks them against the defconfig
offline. Declined: consuming the full SDK, host tools included — Buildroot can
take a toolchain from an SDK but not host packages; caching Buildroot's output
tree between runs — its stamps do not see a config change, and that is a
stale package in a release; Bootlin's prebuilt toolchains — none is EABI
soft-float with vfpv4-d16. The shape is OpenWrt's: tools and toolchain as
container images, rebuilt when their inputs change and pulled otherwise.

**Code-first API.** The Rust types are the contract; `bmcd --openapi` derives
the OpenAPI 3.1 document from them; the document is published with each bmcd
release; the interface's TypeScript types are generated from it, and CI fails
on drift. Never the other way round.

**The board renews its own certificate, inside bmcd.** *Decided 2026-12-25; it
arrives with the first release that has the ACME client.* A board can ask a
private CA for its certificate and renew it. The client is part of bmcd and not
a second program (see "One daemon"), and OpenSSL stays the only crypto library.
A renewal keeps the board's key, so a client that pinned the key keeps working.
When the CA does not answer, the board keeps the certificate it has, also an
expired one, reports the error and tries again: an old certificate can still be
accepted by hand, a board without one cannot be reached. Off by default.

**The hardware watchdog is on only where a reset keeps the modules running.**
*Decided 2026-12-24.* That is v2.5 and later. On v2.4 a reset cuts the power of
all four modules, so there it is off until the owner of the board switches it
on. [operations.md](operations.md#hardware-watchdog) has the switch.

**A release waits for our own boards, not for every revision.** *Decided
2026-12-25.* The maintainer has two v2.5.2 boards. A test version is
installed on both before the final release. Other revisions are tested by their owners when they
offer it; a release does not wait for that, and the changelog says which
revisions were tested and which were not.

## turing-fleet is the exposure surface

Exposing a board through the tunnel — a hostname, a certificate, an Envoy route
and two policies per board, for a thing that can flash every module — was the
plan until 2026-09-09. It is not any more.

**`turing-fleet`** is a second interface over every board, published under one
name of its own. No board is ever on the tunnel route, and no board gets a
public name.

It is a **static bundle** and nothing more. Envoy terminates the browser's
login, serves that bundle at `/`, and routes `/boards/<id>/…` to each board
over the management LAN, presenting a client certificate from the internal CA
on that leg. The bundle holds no credential and runs no server; the browser
does the fan-out across boards. bmcd verifies the certificate and only then
trusts the identity headers behind it, so what a compromised front end can
assert is bounded by what its certificate is allowed to say.

It ships from the same repository as the board's interface, sharing the
components by import, which is why the API client takes a base URL rather than
assuming `/api/bmc` on the same host.

It runs on control-plane nodes, spread across them, alongside the tunnel and
Envoy — never on workers. A thing that exists to flash and recover the workers
must not live on what it flashes.

What it does not change: one daemon, one bundle. The board keeps its whole
interface on the LAN as the break-glass path, because turing-fleet depends on
the cluster it exists to recover.

What it costs: version skew becomes designed-in. It talks to boards on
different firmware at once, so it tolerates absent and null alike on every
reading and states the range of bmcd releases it supports.

## Declined, with the reason

- **JSON-RPC.** Envoy authorises per path and JSON-RPC has one; per-operation
  authorisation would mean inspecting bodies. It also discards the HTTP status
  semantics and the aliased paths, while the legacy `?opt=&type=` form has to
  stay for upstream `tpi` regardless.
- **ConnectRPC.** Keeps per-route authorisation, but the legacy form must stay,
  so there would be three spellings of every operation; the Rust server
  ecosystem is thin; bmcd is an actix fork kept diffable against upstream. The
  two places REST is awkward — the console stream and the flash upload — do not
  justify a transport migration.
- **Spec-first server generation.** Generators produce axum, not actix; it
  would rewrite thirty-five working handlers to arrive at what code-first
  already gives.
- **An overlay-installed daemon or interface, or a third UBI slot.** Above.
- **A second daemon.** Above.
- **Four ports** (API, metrics, login, interface). Login is a POST on the same
  origin on the LAN and does not exist on the tunnel route; the interface and
  the API must share an origin. Only `/metrics` moved.

## When you change something

- **A bmcd or tpi change reaches a board only through a pin bump.** The
  workflow `component-pins.yaml` opens that pull request after a release of
  either, with the sum already measured ([releasing.md](releasing.md)). By hand,
  recompute the vendored archive's hash with `just bmcd-hash` or `just
  tpi-hash`, **before the first push**. It runs `make <package>-source` in the
  prebuilt toolchain image CI builds in
  (`ghcr.io/<owner>/bmc-toolchain:tc-<id>`, named by `scripts/toolchain-id.sh`),
  from a fresh Buildroot with **no `local.mk`** and no earlier download: the
  hash is toolchain-dependent, and one computed with an override or a stale
  archive in place describes your workstation. It prints the line for the
  `.hash` file; paste it under a comment for the release. The pull request then
  builds green on its first run instead of failing with `has wrong sha256 hash`.
  If no image exists for the current toolchain id (a toolchain input just
  changed and CI has not pushed the new image) the recipe stops and says so;
  the fallback is the old way: push with an all-zero placeholder line, let the
  first run fail, and paste the `got:` sum it reports.
- **A new listener is a change to the gate**: `S99postupdate` and
  `tests/gate.sh`, where the expected port is a literal so the test cannot
  follow the script it checks. Then the scrape and the network policy on the
  cluster side.
- **Anything that grows the image** is measured against the 90 % gate from a CI
  build. A local incremental build can carry files a package stopped shipping;
  see the README's "trap when a package's file set shrinks".
- **Anything that must survive a rollback** goes on `/mnt/overlay`, and must
  tolerate being read by the *previous* image after one.

## When you release

A change reaches a reader through up to eight places, in this order, and a
release is not done until each has moved or been checked. Written down on
2026-09-23 after the fleet was found four interface releases behind.

The versions, tags, pins and sums of steps 1 to 3 are done by workflows, and
[releasing.md](releasing.md) says which part is still a person's: writing the
changelog entry, choosing a minor or major version, merging, testing on a board,
and approving the final release. The steps below still say what each of them has
to be.

1. **bmcd** — a test that fails on the old code (put the old file back and
   watch it fail), `just check`, changelog, version, lockfile, tag; the squash
   commit on `hive` is the firmware pin.
2. **BMC-UI** — `npm ci` first, `tsc`/`eslint`/`prettier`, the screens and
   typing gates, changelog (the site reads it), tag; download the asset and
   sum the bytes yourself, with the release's `SHA256SUMS` as the cross-check.
3. **this repository** — pins, hashes (bmcd's vendored archive: `just
   bmcd-hash` before the first push; only if it cannot run, a placeholder line
   and the `got:` of CI's first run), changelog,
   `tests/pins-are-current.sh`, tag.
4. **the boards** — install the test version on one board, let the gate judge it
   (every module's uptime grew, the version is the new one, the update was
   promoted, the address was kept), then on the second. Then prove the fix on a
   board, not on the demo build.
5. **turing-fleet**, for those who run it — nothing moves it by itself. Set the
   chart version to the interface version, and `supportedBmcd.max` to the daemon
   version **before** the boards are updated. Verify the image that runs, not the
   merge.
6. **the site** — the editorial entry and whatever pages the change earns;
   only after the release exists `just refresh`, `just check`, merge; then check
   that the post is live and that `/demo/fork/VERSION` and `/demo/fleet/VERSION`
   name the latest interface tag (rebuilt on deploy and hourly).
7. **the people** — the issue and the thread, posted by the maintainer. An
   interim comment with the affected range and a workaround is worth it before
   the release; the last comment names the version and the hardware check.
