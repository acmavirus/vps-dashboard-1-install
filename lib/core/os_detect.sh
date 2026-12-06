#!/usr/bin/env bash
# lib/core/os_detect.sh — OS detection, privilege check, SSH & network helpers

[[ -n "${_ACMA_OS_DETECT_LOADED:-}" ]] && return 0
readonly _ACMA_OS_DETECT_LOADED=1

acma_require_root() {
    if [[ "${ACMA_ALLOW_NON_ROOT:-0}" == "1" ]]; then
        return 0
    fi
    if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
        printf '%s[ERROR]%s Lệnh này yêu cầu quyền root (hãy chạy với sudo).\n' "${C_RED:-}" "${C_RESET:-}" >&2
        exit 1
    fi
}

acma_has_cmd() {
    command -v "$1" >/dev/null 2>&1
}

acma_detect_os() {
    OS_ID="unknown"
    OS_VERSION_ID=""
    OS_PRETTY_NAME="Linux"
    OS_ARCH="$(uname -m 2>/dev/null || echo unknown)"

    if [[ -r /etc/os-release ]]; then
        # Read safe fields from /etc/os-release without sourcing untrusted lines
        local line k v
        while IFS='=' read -r k v; do
            v="${v%\"}"
            v="${v#\"}"
            case "${k}" in
                ID) OS_ID="${v}" ;;
                VERSION_ID) OS_VERSION_ID="${v}" ;;
                PRETTY_NAME) OS_PRETTY_NAME="${v}" ;;
            esac
        done < /etc/os-release
    fi
    export OS_ID OS_VERSION_ID OS_PRETTY_NAME OS_ARCH
}

acma_is_supported_os() {
    acma_detect_os
    case "${OS_ID}" in
        ubuntu|debian) return 0 ;;
        *) return 1 ;;
    esac
}

acma_service_status() {
    local svc="$1"
    if acma_has_cmd systemctl && [[ -d /run/systemd/system ]]; then
        if systemctl is-active --quiet "${svc}" 2>/dev/null; then
            printf 'active'
            return 0
        fi
    fi
    printf 'inactive'
    return 1
}

# Detect the real listening SSH port to prevent accidental firewall lockout
acma_get_ssh_port() {
    local port=""

    # 1. Check sshd effective configuration if available
    if acma_has_cmd sshd; then
        port="$(sshd -T 2>/dev/null | awk '/^port / {print $2; exit}' || true)"
    fi

    # 2. Fallback to active socket inspection via ss
    if [[ -z "${port}" ]] && acma_has_cmd ss; then
        port="$(ss -tlnp 2>/dev/null | awk '/sshd/ {
            n=split($4, a, ":");
            p=a[n];
            if (p ~ /^[0-9]+$/) { print p; exit }
        }' || true)"
    fi

    # 3. Fallback to /etc/ssh/sshd_config
    if [[ -z "${port}" && -r /etc/ssh/sshd_config ]]; then
        port="$(awk 'tolower($1)=="port" && $2 ~ /^[0-9]+$/ {print $2; exit}' /etc/ssh/sshd_config || true)"
    fi

    [[ "${port}" =~ ^[0-9]+$ ]] || port="22"
    printf '%s' "${port}"
}

# Extract admin's current SSH client IP so IPS/manual ban never locks out the active session
acma_get_current_ssh_ip() {
    local client_ip=""
    if [[ -n "${SSH_CONNECTION:-}" ]]; then
        client_ip="${SSH_CONNECTION%% *}"
    elif [[ -n "${SSH_CLIENT:-}" ]]; then
        client_ip="${SSH_CLIENT%% *}"
    fi
    printf '%s' "${client_ip}"
}

# Retrieve public IPv4 of VPS (cached for 1 hour in state dir)
acma_get_public_ipv4() {
    if [[ -n "${VPS_PUBLIC_IP:-}" ]]; then
        printf '%s' "${VPS_PUBLIC_IP}"
        return 0
    fi

    local cache_file="${ACMA_STATE_DIR}/public_ipv4.cache"
    if [[ -f "${cache_file}" ]]; then
        local now mtime
        now="$(date +%s)"
        mtime="$(stat -c %Y "${cache_file}" 2>/dev/null || echo 0)"
        if (( now - mtime < 3600 )); then
            cat "${cache_file}"
            return 0
        fi
    fi

    local ip=""
    local endpoint
    for endpoint in "https://api.ipify.org" "https://ifconfig.me/ip" "https://icanhazip.com"; do
        if acma_has_cmd curl; then
            ip="$(curl -4 -fsSL --max-time 4 "${endpoint}" 2>/dev/null | tr -d '[:space:]' || true)"
            if [[ "${ip}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
                mkdir -p "${ACMA_STATE_DIR}" 2>/dev/null || true
                printf '%s' "${ip}" > "${cache_file}" 2>/dev/null || true
                printf '%s' "${ip}"
                return 0
            fi
        fi
    done

    return 1
}
