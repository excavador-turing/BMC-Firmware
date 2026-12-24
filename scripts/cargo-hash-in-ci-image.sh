#!/usr/bin/env bash
# shellcheck shell=bash
#
# Run scripts/cargo-hash.sh in the image CI builds in, and print the .hash line
# for the commit that bmcd.mk or tpi.mk pins.
#
#   scripts/cargo-hash-in-ci-image.sh bmcd|tpi
#
# `just bmcd-hash` and `just tpi-hash` call this, and so does the workflow
# component-pins.yaml, so a sum measured on a workstation and one measured by
# the bot come from the same place.
#
# The image is public and pulled anonymously, as CI pulls it. If no image
# exists for the current toolchain id (a toolchain input changed and no CI run
# has pushed the new image yet) this stops and does not build one.
#
# The container runs as your uid; CI runs as root. The archive is repacked with
# fixed owner and mtime, so that does not reach the sum. Everything it makes is
# gitignored (buildroot-*) and the build tree is removed again; the Rust
# download is kept for the next run.
#
# TOOLCHAIN_IMAGE   another registry path, for a fork that has its own
set -euo pipefail

pkg="${1:?usage: scripts/cargo-hash-in-ci-image.sh bmcd|tpi}"
cd "$(dirname "${BASH_SOURCE[0]}")/.."

id=$(sh scripts/toolchain-id.sh)
image="${TOOLCHAIN_IMAGE:-ghcr.io/excavador-turing/bmc-toolchain}:tc-${id}"
if ! docker image inspect "$image" > /dev/null 2>&1; then
    echo "cargo-hash: pulling $image" >&2
    if ! docker pull --quiet "$image" > /dev/null; then
        {
            echo "cargo-hash: cannot pull $image"
            echo "  Either docker or the registry is unreachable, or no image exists for"
            echo "  toolchain id $id yet: CI's \`toolchain\` job pushes it on the first run"
            echo "  after a toolchain input changed (scripts/toolchain-id.sh lists them)."
            echo "  This script does not build the toolchain. Fallback: push the pull"
            echo "  request with an all-zero placeholder in ${pkg}.hash and paste the 'got'"
            echo "  sum from the first CI run."
        } >&2
        exit 1
    fi
fi

mkdir -p .home
line=$(docker run --rm -v "$PWD:/work" -w /work --user "$(id -u):$(id -g)" \
    -e HOME=/work/.home -e BR2_DL_DIR=/work/buildroot-cargo-hash-dl \
    "$image" bash /work/scripts/cargo-hash.sh "$pkg")
echo "cargo-hash: measured in $image" >&2
echo "$line"
