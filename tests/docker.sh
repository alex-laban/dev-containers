#!/usr/bin/env bash
# Host-side opt-in integration check. Requires a local Unix-socket Docker daemon.
set -euo pipefail
image=${1:?Usage: bash tests/docker.sh IMAGE}
repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
architecture=$(docker image inspect --format '{{.Architecture}}' "$image")
image_user=$(docker image inspect --format '{{.Config.User}}' "$image")
endpoint=${DOCKER_HOST:-$(docker context inspect --format '{{(index .Endpoints "docker").Host}}')}
case "$endpoint" in
    unix://*) upstream_socket=${endpoint#unix://} ;;
    *) echo "This test requires a local Unix Docker socket; got $endpoint" >&2; exit 1 ;;
esac
test -S "$upstream_socket"
case_name="docker-check-$$-$RANDOM"
volume="$case_name-socket"
build_image="$case_name:fixture"
proxy_id=
client_id=
volume_created=0
test_dir=$(mktemp -d)
cleanup() {
    status=$?
    trap - EXIT
    if [[ -n $client_id ]]; then docker rm --force "$client_id" >/dev/null 2>&1 || true; fi
    docker ps --all --quiet --filter "label=dev-environment.test=$case_name" | while read -r container_id; do
        docker rm --force "$container_id" >/dev/null 2>&1 || true
    done
    if [[ -n $proxy_id ]]; then docker rm --force "$proxy_id" >/dev/null 2>&1 || true; fi
    if [[ $volume_created == 1 ]]; then docker volume rm "$volume" >/dev/null 2>&1 || true; fi
    if [[ $(docker image inspect --format '{{index .Config.Labels "dev-environment.test"}}' "$build_image" 2>/dev/null || true) == "$case_name" ]]; then
        docker image rm "$build_image" >/dev/null 2>&1 || true
    fi
    rm -rf "$test_dir"
    exit "$status"
}
trap cleanup EXIT
if docker volume inspect "$volume" >/dev/null 2>&1; then
    echo "Test volume already exists: $volume" >&2; exit 1
fi
if docker image inspect "$build_image" >/dev/null 2>&1; then
    echo "Test image already exists: $build_image" >&2; exit 1
fi
docker volume create "$volume" >/dev/null
volume_created=1
fixture_gid=29001
primary_gid=$(docker run --rm --pull never --platform "linux/$architecture" --network none "$image" id -g)
if [[ $fixture_gid == "$primary_gid" ]]; then fixture_gid=29002; fi
proxy_id=$(docker run --detach --pull never --platform "linux/$architecture" --network none --user root \
    --mount "type=bind,source=$upstream_socket,target=/upstream/docker.sock,readonly" \
    --mount "type=volume,source=$volume,target=/fixture" \
    --mount "type=bind,source=$repo_dir/tests,target=/checks,readonly" \
    "$image" python3 /checks/docker-proxy.py "$fixture_gid")
for attempt in {1..100}; do
    if docker exec "$proxy_id" test -e /fixture/ready; then break; fi
    sleep 0.1
done
docker exec "$proxy_id" test -e /fixture/ready
upstream_before=$(docker exec "$proxy_id" stat -c '%u:%g:%a' /upstream/docker.sock)

# Missing supplementary group must fail, even though the upstream may be permissive.
if docker run --rm --pull never --platform "linux/$architecture" --network none \
    --mount "type=volume,source=$volume,target=/fixture,readonly" \
    --env DOCKER_HOST=unix:///fixture/docker.sock "$image" docker info > "$test_dir/denied.log" 2>&1; then
    echo 'Docker unexpectedly worked without the required socket group.' >&2; exit 1
fi
grep -q 'permission denied' "$test_dir/denied.log"
printf 'Missing socket group correctly denied access.\n'

client_id=$(docker run --detach --pull never --platform "linux/$architecture" --network none \
    --group-add "$fixture_gid" \
    --mount "type=volume,source=$volume,target=/fixture,readonly" \
    --mount "type=bind,source=$repo_dir/tests,target=/checks,readonly" \
    --env DOCKER_HOST=unix:///fixture/docker.sock \
    --env DOCKER_API_VERSION \
    --env "FIXTURE_IMAGE=$image" --env "FIXTURE_PLATFORM=linux/$architecture" \
    --env "FIXTURE_GID=$fixture_gid" --env "BUILD_IMAGE=$build_image" --env "CASE_NAME=$case_name" \
    "$image" sleep infinity)
# Explicit exec user also checks how Dev Containers starts the remote user's tools.
docker exec "$client_id" id
docker exec --user "$image_user" "$client_id" id
docker exec --interactive --user "$image_user" "$client_id" bash -s <<'CHECKS'
set -euo pipefail
trap 'printf "Docker client check failed at line %s: %s\n" "$LINENO" "$BASH_COMMAND" >&2' ERR
test "$(id -u)" -ne 0
test "$(stat -c %a /fixture/docker.sock)" = 660
test "$(stat -c %u /fixture/docker.sock)" != "$(id -u)"
test "$(stat -c %g /fixture/docker.sock)" != "$(id -g)"
id -G | tr ' ' '\n' | grep -qx "$FIXTURE_GID"
docker info --format '{{.OSType}}' | grep -qx linux
docker ps --format '{{.ID}}' >/dev/null
if [[ -n ${DOCKER_API_VERSION:-} ]]; then
    test "$(docker version --format '{{.Client.APIVersion}}')" = "$DOCKER_API_VERSION"
fi
docker compose --file /checks/fixtures/docker/compose.yaml config --format json > /tmp/compose.json
python3 - <<'PY'
import json, os
v = json.load(open('/tmp/compose.json'))['services']['smoke']
assert v['image'] == os.environ['FIXTURE_IMAGE']
assert v['network_mode'] == 'none' and v['pull_policy'] == 'never'
PY
docker run --rm --pull never --platform "$FIXTURE_PLATFORM" --network none \
    --name "$CASE_NAME-sibling" --label "dev-environment.test=$CASE_NAME" \
    "$FIXTURE_IMAGE" sh -c 'test "$(id -u)" -ne 0; printf "sibling-ready\n"' | grep -qx sibling-ready
docker buildx build --network none --pull=false --load --platform "$FIXTURE_PLATFORM" \
    --label "dev-environment.test=$CASE_NAME" --tag "$BUILD_IMAGE" /checks/fixtures/docker
docker image inspect "$BUILD_IMAGE" >/dev/null
CHECKS
test "$(docker exec "$proxy_id" stat -c '%u:%g:%a' /upstream/docker.sock)" = "$upstream_before"
printf 'Docker integration passed: %s, user %s, socket 0660/GID %s, upstream permissions unchanged.\n' \
    "$image" "$image_user" "$fixture_gid"
