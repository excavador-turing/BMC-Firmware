#!/usr/bin/env bash
# shellcheck shell=bash
#
# Measure the sha256 of the cargo-vendored archive of the bmcd commit that
# tp2bmc/package/bmcd/bmcd.mk pins, and print the exact bmcd.hash line for it.
#
# Run it through `just bmcd-hash`, which starts it in the prebuilt toolchain
# image CI builds in (ghcr.io/<owner>/bmc-toolchain:tc-<id>, named by
# scripts/toolchain-id.sh). The sum depends on the Rust toolchain that runs
# `cargo vendor`, and that toolchain is Buildroot's host-rust-bin of the
# Buildroot release scripts/configure.sh names -- so what this script measures
# is only as good as the container around it. Outside CI's image it is not
# the number CI will compute.
#
# What it does is what the first CI run does, minus the build:
#
#   1. extract a fresh Buildroot (scripts/configure.sh, buildroot_patches/
#      applied), as the CI step "build firmware" does;
#   2. configure it as CI does: the defconfig, then the same external
#      toolchain fragment (tp2bmc/configs/ci-external-toolchain.fragment);
#   3. ask for `make bmcd-source` against a bmcd.hash that holds an all-zero
#      placeholder for the archive, so Buildroot's hash check reports the sum
#      it got.
#
# Nothing in the tracked tree is touched. The placeholder lives in a COPY of
# tp2bmc/ (BR2_EXTERNAL points at the copy), the Buildroot tree has its own
# name, and its downloads are in a directory of their own, so neither a
# buildroot/local.mk (a dev override would make the sum describe a working
# tree) nor a stale archive in dl/ (the archive is named after the commit
# alone, and a Rust bump keeps the name) can reach the number. All three are
# gitignored (`buildroot-*`).
#
# stdout: the one bmcd.hash line. stderr: everything else.
# Run from anywhere; it works in the repository that holds it.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

mk=tp2bmc/package/bmcd/bmcd.mk
ver=$(sed -n 's/^BMCD_VERSION[[:space:]]*=[[:space:]]*\([0-9a-f]\{40\}\)[[:space:]]*$/\1/p' "$mk")
if [[ -z "$ver" ]]; then
    echo "bmcd-hash: no 40-hex-digit BMCD_VERSION in $mk" >&2
    exit 1
fi
archive="bmcd-${ver}-cargo2.tar.gz"
zero=$(printf '%064d' 0)

tree=buildroot-bmcd-hash
ext=buildroot-bmcd-hash-ext
export BR2_DL_DIR="${BR2_DL_DIR:-${root}/buildroot-bmcd-hash-dl}"
log="${root}/${tree}.log"

echo "bmcd-hash: ${archive}" >&2

# The measured archive is never reused: drop it, and keep the rest of the
# downloads (the Rust toolchain is the large part) between runs.
rm -rf "${BR2_DL_DIR:?}/bmcd"
rm -f "${BR2_DL_DIR:?}/${archive}"
mkdir -p "$BR2_DL_DIR"

# The external tree, with the placeholder in place of whatever bmcd.hash says.
rm -rf "${ext:?}"
cp -a tp2bmc "$ext"
printf 'sha256  %s  %s\n' "$zero" "$archive" > "${ext}/package/bmcd/bmcd.hash"

# A fresh Buildroot every time: patches are applied at extract time, and a
# tree extracted before the patches changed carries the old toolchain.
"${root}/scripts/configure.sh" --target "$tree" >&2

cd "${root}/${tree}"
make BR2_EXTERNAL="${root}/${ext}" tp2bmc_defconfig >&2
cat "${root}/tp2bmc/configs/ci-external-toolchain.fragment" >> .config
make olddefconfig >&2

# make is EXPECTED to fail here: the placeholder cannot match. Its output is
# the measurement, so it goes to a log as well as the terminal.
set +e
make bmcd-source 2>&1 | tee "$log" >&2
set -e

if ! grep -qF "ERROR: ${archive} has wrong sha256 hash:" "$log"; then
    echo "bmcd-hash: Buildroot did not report a wrong hash for ${archive}; see ${log}" >&2
    exit 1
fi
got=$(sed -n 's/^ERROR: got *: *\([0-9a-f]\{64\}\)$/\1/p' "$log" | head -n 1)
if [[ -z "$got" ]]; then
    echo "bmcd-hash: no 'got' sum in the output of make; see ${log}" >&2
    exit 1
fi

# The sum is a function of this, so the record names it.
# (With per-package directories the host tools are under per-package/.)
for rustc in output/per-package/*/host/bin/rustc output/host/bin/rustc; do
    if [[ -x "$rustc" ]]; then
        echo "bmcd-hash: vendored under $("$rustc" --version)" >&2
        break
    fi
done

cd "$root"
rm -rf "${tree:?}" "${ext:?}" "$log"
printf 'sha256  %s  %s\n' "$got" "$archive"
