#!/usr/bin/env bash
# lib/core/constants.sh — Core paths, version, colors, and safe config loader
# shellcheck disable=SC2034

[[ -n "${_ACMA_CONSTANTS_LOADED:-}" ]] && return 0
readonly _ACMA_CONSTANTS_LOADED=1

readonly ACMA_NAME="Acma VPS Manager"
readonly ACMA_VERSION="1.0.0"

# Base directories (allow environment overrides for containerized testing)
: "${ACMA_ROOT_DIR:=/opt/acma-vps}"
: "${ACMA_ETC_DIR:=/etc/acma-vps}"
: "${ACMA_LOG_DIR:=/var/log/acma-vps}"
: "${ACMA_STATE_DIR:=/var/lib/acma-vps}"
: "${ACMA_NGINX_DIR:=/etc/nginx}"
: "${ACMA_NGINX_LOG_DIR:=/var/log/nginx}"
: "${ACMA_PHP_ETC_DIR:=/etc/php}"
: "${ACMA_HOSTS_FILE:=/etc/hosts}"

readonly ACMA_CONF_FILE="${ACMA_ETC_DIR}/acma.conf"
readonly ACMA_PROBE_FILE="${ACMA_ETC_DIR}/probe_patterns.conf"
readonly ACMA_SINKHOLE_FILE="${ACMA_ETC_DIR}/sinkhole_domains.conf"
readonly ACMA_WHITELIST_FILE="${ACMA_ETC_DIR}/whitelist_ips.conf"

readonly ACMA_OP_LOG="${ACMA_LOG_DIR}/acma.log"
readonly ACMA_SEC_LOG="${ACMA_LOG_DIR}/security.log"
readonly ACMA_IPS_OFFSET_FILE="${ACMA_STATE_DIR}/ips_offsets.state"
readonly ACMA_CF_IPV4_CACHE="${ACMA_STATE_DIR}/cf_ips_v4.txt"
readonly ACMA_CF_IPV6_CACHE="${ACMA_STATE_DIR}/cf_ips_v6.txt"

# Terminal colors (disabled automatically when stdout is not a TTY or NO_COLOR is set)
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    readonly C_RESET=$'\033[0m'
    readonly C_BOLD=$'\033[1m'
    readonly C_DIM=$'\033[2m'
    readonly C_RED=$'\033[0;31m'
    readonly C_GREEN=$'\033[0;32m'
    readonly C_YELLOW=$'\033[0;33m'
    readonly C_BLUE=$'\033[0;34m'
    readonly C_CYAN=$'\033[0;36m'
else
    readonly C_RESET=""
    readonly C_BOLD=""
    readonly C_DIM=""
    readonly C_RED=""
    readonly C_GREEN=""
    readonly C_YELLOW=""
    readonly C_BLUE=""
    readonly C_CYAN=""
fi

# Default runtime configuration values
: "${IPS_AUTO_BAN:=true}"
: "${IPS_BAN_THRESHOLD:=1}"
: "${IPS_SPAM_MED_REQ:=50}"
: "${IPS_SPAM_HIGH_REQ:=150}"
: "${IPS_SPAM_CRIT_REQ:=300}"
: "${IPS_ALERT_COOLDOWN_SEC:=300}"
: "${CF_RATE_LIMIT_REQ:=200}"
: "${CF_RATE_LIMIT_PERIOD:=10}"

acma_ensure_dirs() {
    mkdir -p "${ACMA_ETC_DIR}" "${ACMA_LOG_DIR}" "${ACMA_STATE_DIR}"
    chmod 700 "${ACMA_ETC_DIR}" "${ACMA_STATE_DIR}" 2>/dev/null || true
    chmod 750 "${ACMA_LOG_DIR}" 2>/dev/null || true
}

# Safely parse KEY=VALUE configuration without executing arbitrary shell code
# shellcheck disable=SC2120
acma_load_config() {
    local conf_path="${1:-${ACMA_CONF_FILE}}"
    [[ -f "${conf_path}" ]] || return 0

    local line key val
    while IFS= read -r line || [[ -n "${line}" ]]; do
        # Strip leading/trailing whitespace
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -z "${line}" || "${line}" == \#* ]] && continue
        [[ "${line}" == *=* ]] || continue

        key="${line%%=*}"
        val="${line#*=}"

        key="${key#"${key%%[![:space:]]*}"}"
        key="${key%"${key##*[![:space:]]}"}"
        val="${val#"${val%%[![:space:]]*}"}"
        val="${val%"${val##*[![:space:]]}"}"

        # Strip matching surrounding quotes
        if [[ "${val}" == \"*\" && "${val}" == *\" ]]; then
            val="${val:1:${#val}-2}"
        elif [[ "${val}" == \'*\' && "${val}" == *\' ]]; then
            val="${val:1:${#val}-2}"
        fi

        # Accept only uppercase alphanumeric variable names
        if [[ "${key}" =~ ^[A-Z][A-Z0-9_]*$ ]]; then
            printf -v "${key}" '%s' "${val}"
            export "${key?}"
        fi
    done < "${conf_path}"
}
