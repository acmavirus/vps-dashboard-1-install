#!/usr/bin/env bash
# lib/modules/stack/stack_mgr.sh — LEMP Stack status, installation & whitelisted service control

[[ -n "${_ACMA_STACK_MGR_LOADED:-}" ]] && return 0
readonly _ACMA_STACK_MGR_LOADED=1

_is_whitelisted_service() {
    local svc="$1"
    case "${svc}" in
        nginx|mariadb|mysql|redis-server|fail2ban|ufw|ssh|sshd|docker) return 0 ;;
        php[0-9].[0-9]-fpm) return 0 ;;
        *) return 1 ;;
    esac
}

stack_status() {
    ui_section_title "Trạng thái Dịch vụ LEMP & Hệ thống"
    local -a services=(nginx mariadb mysql redis-server fail2ban docker)
    local ver_dir ver
    if [[ -d "${ACMA_PHP_ETC_DIR}" ]]; then
        for ver_dir in "${ACMA_PHP_ETC_DIR}"/*; do
            [[ -d "${ver_dir}/fpm" ]] || continue
            ver="$(basename "${ver_dir}")"
            services+=("php${ver}-fpm")
        done
    fi

    printf '%-22s %-14s\n' "SERVICE" "STATUS"
    ui_line
    local s st
    for s in "${services[@]}"; do
        if acma_has_cmd systemctl && systemctl list-unit-files "${s}.service" 2>/dev/null | grep -q "${s}"; then
            st="$(acma_service_status "${s}" || true)"
            printf '%-22s %s\n' "${s}" "$(ui_badge_status "${st}")"
        fi
    done
}

stack_service_control() {
    local svc="$1"
    local action="$2"

    if ! _is_whitelisted_service "${svc}"; then
        log_err "Dịch vụ '${svc}' không nằm trong danh sách cho phép."
        return 1
    fi

    case "${action}" in
        start|stop|restart|reload|status) ;;
        *)
            log_err "Hành động không hợp lệ '${action}' (start|stop|restart|reload|status)."
            return 1
            ;;
    esac

    if ! acma_has_cmd systemctl || [[ ! -d /run/systemd/system ]]; then
        log_warn "systemd không hoạt động trong môi trường hiện tại."
        return 1
    fi

    systemctl "${action}" "${svc}"
    log_ok "Đã thực thi: systemctl ${action} ${svc}"
}

stack_install_lemp() {
    local php_ver="${1:-8.3}"
    if [[ ! "${php_ver}" =~ ^(7\.4|8\.[0-4])$ ]]; then
        log_err "Phiên bản PHP không hợp lệ: '${php_ver}' (hỗ trợ 7.4, 8.0–8.4)."
        return 1
    fi

    log_info "Đang cài đặt LEMP Stack (Nginx, MariaDB, Redis, PHP ${php_ver}-FPM)..."
    export DEBIAN_FRONTEND=noninteractive
    apt-get update --allow-releaseinfo-change -qq || apt-get update -qq || true
    apt-get install -y -qq nginx mariadb-server redis-server certbot python3-certbot-nginx \
        "php${php_ver}-fpm" "php${php_ver}-mysql" "php${php_ver}-curl" "php${php_ver}-gd" \
        "php${php_ver}-mbstring" "php${php_ver}-xml" "php${php_ver}-zip" "php${php_ver}-intl" >/dev/null

    if acma_has_cmd systemctl && [[ -d /run/systemd/system ]]; then
        systemctl enable --now nginx mariadb redis-server "php${php_ver}-fpm" >/dev/null 2>&1 || true
    fi
    log_ok "Đã cài đặt LEMP Stack với PHP ${php_ver}-FPM."
}
