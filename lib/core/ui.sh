#!/usr/bin/env bash
# lib/core/ui.sh — Clean terminal UI helpers & system status banner

[[ -n "${_ACMA_UI_LOADED:-}" ]] && return 0
readonly _ACMA_UI_LOADED=1

ui_line() {
    printf '%s------------------------------------------------------------%s\n' "${C_DIM:-}" "${C_RESET:-}"
}

ui_double_line() {
    printf '%s============================================================%s\n' "${C_CYAN:-}" "${C_RESET:-}"
}

ui_badge_status() {
    local status="$1"
    case "${status}" in
        active|enabled|PASS)
            printf '%s%s%s' "${C_GREEN:-}" "${status}" "${C_RESET:-}"
            ;;
        WARN|medium|high)
            printf '%s%s%s' "${C_YELLOW:-}" "${status}" "${C_RESET:-}"
            ;;
        *)
            printf '%s%s%s' "${C_RED:-}" "${status}" "${C_RESET:-}"
            ;;
    esac
}

ui_header() {
    acma_detect_os
    local kernel ssh_port load_avg mem_info disk_info nginx_st ufw_st ips_st

    kernel="$(uname -r 2>/dev/null | cut -d'-' -f1 || echo unknown)"
    ssh_port="$(acma_get_ssh_port)"

    if [[ -r /proc/loadavg ]]; then
        load_avg="$(awk '{print $1 ", " $2 ", " $3}' /proc/loadavg)"
    else
        load_avg="-"
    fi

    if acma_has_cmd free; then
        mem_info="$(free -h 2>/dev/null | awk '/^Mem:/ {print $3 "/" $2}')"
    else
        mem_info="-"
    fi

    disk_info="$(df -h / 2>/dev/null | awk 'NR==2 {print $5 " (" $3 "/" $2 ")"}' || echo "-")"
    nginx_st="$(acma_service_status nginx || true)"

    if acma_has_cmd ufw && ufw status 2>/dev/null | grep -q "^Status: active"; then
        ufw_st="active"
    else
        ufw_st="inactive"
    fi

    ips_st="$(acma_service_status acma-ips.timer || true)"

    if [[ -t 1 ]]; then
        clear 2>/dev/null || true
    fi

    ui_double_line
    printf '  %s%s v%s%s\n' "${C_BOLD:-}" "${ACMA_NAME}" "${ACMA_VERSION}" "${C_RESET:-}"
    printf '  OS: %s | Kernel: %s | SSH Port: %s\n' "${OS_PRETTY_NAME}" "${kernel}" "${ssh_port}"
    printf '  Load: %s | RAM: %s | Disk: %s\n' "${load_avg}" "${mem_info}" "${disk_info}"
    printf '  Nginx: %s | UFW: %s | IPS Timer: %s\n' \
        "$(ui_badge_status "${nginx_st}")" \
        "$(ui_badge_status "${ufw_st}")" \
        "$(ui_badge_status "${ips_st}")"
    ui_double_line
}

ui_section_title() {
    local title="$1"
    printf '\n%s▶ %s%s\n' "${C_BOLD:-}" "${title}" "${C_RESET:-}"
    ui_line
}

ui_confirm() {
    local prompt="${1:-Bạn có chắc chắn muốn tiếp tục?}"
    local default="${2:-N}"
    local hint="[y/N]"
    [[ "${default}" =~ ^[Yy]$ ]] && hint="[Y/n]"

    local reply=""
    read -r -p "${prompt} ${hint}: " reply || true
    reply="${reply:-${default}}"
    [[ "${reply}" =~ ^[Yy]$ ]]
}

ui_prompt() {
    local label="$1"
    local default_val="${2:-}"
    local result=""
    if [[ -n "${default_val}" ]]; then
        read -r -p "${label} [${default_val}]: " result || true
        printf '%s' "${result:-${default_val}}"
    else
        read -r -p "${label}: " result || true
        printf '%s' "${result}"
    fi
}

ui_pause() {
    printf '\n'
    read -r -p "Nhấn [Enter] để quay lại menu..." _ || true
}
