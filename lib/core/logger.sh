#!/usr/bin/env bash
# lib/core/logger.sh — Structured operation and security event logging

[[ -n "${_ACMA_LOGGER_LOADED:-}" ]] && return 0
readonly _ACMA_LOGGER_LOADED=1

_acma_write_log() {
    local file="$1"
    local level="$2"
    local msg="$3"
    local ts
    ts="$(date '+%Y-%m-%d %H:%M:%S%z')"
    mkdir -p "$(dirname "${file}")" 2>/dev/null || true
    printf '[%s] [%s] %s\n' "${ts}" "${level}" "${msg}" >> "${file}" 2>/dev/null || true
}

log_info() {
    local msg="$*"
    printf '%s[INFO]%s %s\n' "${C_CYAN:-}" "${C_RESET:-}" "${msg}"
    _acma_write_log "${ACMA_OP_LOG}" "INFO" "${msg}"
}

log_ok() {
    local msg="$*"
    printf '%s[OK]%s   %s\n' "${C_GREEN:-}" "${C_RESET:-}" "${msg}"
    _acma_write_log "${ACMA_OP_LOG}" "OK" "${msg}"
}

log_warn() {
    local msg="$*"
    printf '%s[WARN]%s %s\n' "${C_YELLOW:-}" "${C_RESET:-}" "${msg}" >&2
    _acma_write_log "${ACMA_OP_LOG}" "WARN" "${msg}"
}

log_err() {
    local msg="$*"
    printf '%s[ERR]%s  %s\n' "${C_RED:-}" "${C_RESET:-}" "${msg}" >&2
    _acma_write_log "${ACMA_OP_LOG}" "ERROR" "${msg}"
}

# Log structured security event: action | ip | domain | detail
log_security_event() {
    local action="$1"
    local ip="${2:--}"
    local domain="${3:--}"
    local detail="${4:--}"
    local entry="action=${action} | ip=${ip} | domain=${domain} | detail=${detail}"
    _acma_write_log "${ACMA_SEC_LOG}" "SECURITY" "${entry}"
}
