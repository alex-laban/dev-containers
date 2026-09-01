#!/usr/bin/env bash
# Collect all internet-dependent build artifacts into ./bundle for an OFFLINE,
# air-gapped build of ../jdk11-build.dockerfile.
#
# Run this ONCE on an internet-connected machine that has Docker + buildx.
# Then copy the whole repo (or at least ../jdk11-build.dockerfile + ./bundle)
# into the air-gapped environment.
#
# Everything is built for linux/amd64 (the RHEL target arch) regardless of the
# host arch, so this works from an Apple Silicon / arm64 machine too.
set -euo pipefail

cd "$(dirname "$0")"

PLATFORM="${PLATFORM:-linux/amd64}"
# UBI base used to RESOLVE rpm deps. Keep this tag identical to the ubi8 tag your
# air-gapped internal registry serves, or offline dep resolution may not match.
UBI_IMAGE="${UBI_IMAGE:-registry.access.redhat.com/ubi8/ubi:8.10}"

echo ">> vendoring for ${PLATFORM} using base ${UBI_IMAGE}"
rm -rf bundle
docker build \
    --platform "${PLATFORM}" \
    --build-arg "UBI_IMAGE=${UBI_IMAGE}" \
    --target export \
    -f vendor.dockerfile \
    -o "type=local,dest=bundle" \
    .

echo ">> generating checksums"
( cd bundle && find . -type f ! -name SHA256SUMS -print0 | sort -z \
    | xargs -0 shasum -a 256 > SHA256SUMS )

echo ">> done. bundle contents:"
du -ah bundle | sort -k2
