#!/usr/bin/env bash
# Build the corporate images on an online machine, then transfer/push them.
set -euo pipefail
cd "$(dirname "$0")"

IMAGE_TAG="${IMAGE_TAG:-2.1}"
DEV_USER="${DEV_USER:-dev}"
BUILD_JOBS="${BUILD_JOBS:-2}"

build_image() {
    local image="$1" recipe="$2"
    shift 2
    docker buildx build --load --platform linux/amd64 \
        --provenance=false --sbom=false \
        --build-arg "USERNAME=${DEV_USER}" \
        -f "$recipe" -t "${image}:${IMAGE_TAG}" "$@" .
}

build_image base-dev base.dockerfile \
    --build-arg "USER_UID=${DEV_UID:-1000}" \
    --build-arg "USER_GID=${DEV_GID:-1000}"
build_image dev-jdk21 dev-jdk21.df --build-arg "BASE_IMAGE=base-dev:${IMAGE_TAG}"
for variant in 3.14 3.14-nogil 3.15 3.15-nogil; do
    build_image "dev-py${variant}" "dev-py${variant}.df" \
        --build-arg "BASE_IMAGE=base-dev:${IMAGE_TAG}" \
        --build-arg "BUILD_JOBS=${BUILD_JOBS}"
done
build_image dev-all dev-all.df \
    --build-arg "PYTHON_IMAGE=dev-py3.15:${IMAGE_TAG}" \
    --build-arg "BUILD_JOBS=${BUILD_JOBS}"

IMAGE_TAG="$IMAGE_TAG" ./check-corporate-images.sh
