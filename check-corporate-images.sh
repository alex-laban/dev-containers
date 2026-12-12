#!/usr/bin/env bash
# Integration checks run as the image's regular user, with the host Engine socket.
set -euo pipefail
cd "$(dirname "$0")"
IMAGE_TAG="${IMAGE_TAG:-2.1}"
task_root="$(pwd)"

check_image() {
    local image="$1" script="$2"
    shift 2
    docker run --rm --platform linux/amd64 \
        -v /var/run/docker.sock:/var/run/docker.sock \
        -v "${task_root}/tests:/checks:ro" \
        "${image}:${IMAGE_TAG}" sh "/checks/${script}" "$@"
}

check_image dev-jdk21 smoke-java.sh
check_image dev-py3.14 smoke-python.sh 3.14.10 1
check_image dev-py3.14-nogil smoke-python.sh 3.14.10 0
check_image dev-py3.15 smoke-python.sh 3.15.2 1
check_image dev-py3.15-nogil smoke-python.sh 3.15.2 0
check_image dev-all smoke-all.sh
