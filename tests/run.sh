#!/usr/bin/env bash
# Host-side runner: six image/script pairs, on both supported architectures.
set -euo pipefail
release=${1:?Usage: bash tests/run.sh IMAGE_TAG [all|arm64|amd64]}
case "${2:-all}" in
    all) architectures=(arm64 amd64) ;;
    arm64|amd64) architectures=("$2") ;;
    *) echo 'Architecture must be all, arm64 or amd64.' >&2; exit 2 ;;
esac
repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
log_dir=${TEST_LOG_DIR:-"$repo_dir/dist/test-results"}
mkdir -p "$log_dir"
engine_arch=$(docker version --format '{{.Server.Arch}}')
checks=(
    "dev-base:$release base.sh"
    "dev-python:3.14-$release python.sh"
    "dev-python:3.14-nogil-$release python.sh"
    "dev-python:3.15-$release python.sh"
    "dev-python:3.15-nogil-$release python.sh"
    "dev-python:3.14-boost1.90-$release python.sh"
)
passed=0
failed=0
for architecture in "${architectures[@]}"; do
    mode=native
    suffix=
    if [[ $architecture != "$engine_arch" ]]; then
        mode=emulated
        suffix="-$architecture"
    fi
    for check in "${checks[@]}"; do
        image="${check%% *}${suffix}"
        script=${check#* }
        log_name=${image//:/_}
        log_name=${log_name//\//_}
        log_file="$log_dir/$architecture-$log_name.log"
        actual_arch=$(docker image inspect --format '{{.Architecture}}' "$image" 2>/dev/null) || actual_arch=missing
        if [[ $actual_arch != "$architecture" ]]; then
            printf 'FAIL %s %s (%s): local image architecture is %s\n' "$architecture" "$image" "$mode" "$actual_arch"
            failed=$((failed + 1))
            continue
        fi
        status=0
        docker run --rm --pull never --platform "linux/$architecture" --network none \
            --mount "type=bind,source=$repo_dir/tests,target=/checks,readonly" \
            "$image" bash "/checks/$script" > "$log_file" 2>&1 || status=$?
        if [[ $status == 0 && $script == python.sh ]]; then
            # A separate disposable container imports a test CA into its own
            # system store. Client checks still run as the image's normal user.
            docker run --rm --pull never --platform "linux/$architecture" --network none --user root \
                --mount "type=bind,source=$repo_dir/tests,target=/checks,readonly" \
                "$image" python-tools /checks/corporate-ca.py >> "$log_file" 2>&1 || status=$?
        fi
        if [[ $status == 0 ]]; then
            printf 'PASS %s %s (%s)\n' "$architecture" "$image" "$mode"
            passed=$((passed + 1))
        else
            printf 'FAIL %s %s (%s); log: %s\n' "$architecture" "$image" "$mode" "$log_file"
            tail -n 40 "$log_file"
            failed=$((failed + 1))
        fi
    done
done
printf 'Matrix: %s passed, %s failed. Logs: %s\n' "$passed" "$failed" "$log_dir"
test "$failed" -eq 0
