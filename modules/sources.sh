# Shared source selection for installation scripts; sourced by Bash.
case "${SOURCE_MODE}" in
    connected) ;;
    restricted)
        test -s /run/secrets/repositories.repo || {
            echo 'Restricted builds require the repositories.repo build secret.' >&2; exit 1;
        }
        test -n "${ARTIFACT_MIRROR:-}" || {
            echo 'Restricted builds require ARTIFACT_MIRROR; public fallback is disabled.' >&2; exit 1;
        } ;;
    *) echo "Unknown SOURCE_MODE: ${SOURCE_MODE}" >&2; exit 1 ;;
esac
dnf_options=(--setopt=install_weak_deps=false)
if [[ -s /run/secrets/repositories.repo ]]; then
    dnf_options+=(--setopt=reposdir=/run/secrets)
fi

# Callers own task_dir and its cleanup. Mirror names include version/revision.
fetch() {
    local name=$1 url=$2 checksum=$3
    if [[ -n ${ARTIFACT_MIRROR:-} ]]; then
        url="${ARTIFACT_MIRROR%/}/${name}"
    fi
    curl --fail --silent --show-error --location "$url" -o "${task_dir}/${name}"
    printf '%s  %s\n' "$checksum" "${task_dir}/${name}" | sha256sum --check --status
}
