#!/usr/bin/env bash
# lib/modules/app/menu.sh — Phase 5 App Installer & Docker TUI Menu & CLI router

[[ -n "${_ACMA_APP_MENU_LOADED:-}" ]] && return 0
readonly _ACMA_APP_MENU_LOADED=1

# shellcheck source=lib/modules/app/wp_installer.sh
source "${ACMA_ROOT_DIR}/lib/modules/app/wp_installer.sh"
# shellcheck source=lib/modules/app/docker_mgr.sh
source "${ACMA_ROOT_DIR}/lib/modules/app/docker_mgr.sh"

app_print_help() {
    cat <<'EOF'
Sử dụng: acma app <lệnh> [tham số]

Các lệnh khả dụng (Phase 5 — Ứng dụng & Docker):
  wp-install <domain> [php_ver]       Cài nhanh WordPress kèm DB & khóa bảo mật Core
  docker-ps                           Liệt kê toàn bộ Docker containers
  docker <start|stop|restart|rm|logs> <container>   Điều khiển container
EOF
}

app_cli_dispatch() {
    local sub="${1:-help}"
    shift || true
    case "${sub}" in
        wp-install) app_install_wordpress "${1:-}" "${2:-8.3}" ;;
        docker-ps)  docker_list ;;
        docker)     docker_control "${1:-}" "${2:-}" ;;
        help|-h|--help) app_print_help ;;
        *)
            log_err "Lệnh app không hợp lệ: '${sub}'"
            app_print_help
            return 1
            ;;
    esac
}

app_interactive_menu() {
    while true; do
        ui_header
        printf '  %sCÀI ĐẶT ỨNG DỤNG & DOCKER (PHASE 5)%s\n' "${C_BOLD:-}" "${C_RESET:-}"
        ui_line
        printf '   1) Cài nhanh WordPress (Auto DB + Vhost + Security Lock)\n'
        printf '   2) Danh sách Docker Containers\n'
        printf '   3) Điều khiển Docker Container (Start / Stop / Restart / Logs / Remove)\n'
        printf '   0) Quay lại Menu chính\n'
        ui_line

        local choice=""
        read -r -p "Chọn tác vụ [0-3]: " choice || return 0
        case "${choice}" in
            1)
                local d pv
                d="$(ui_prompt "Tên miền cài WordPress")"
                pv="$(ui_prompt "Phiên bản PHP" "8.3")"
                app_install_wordpress "${d}" "${pv}" || true
                ui_pause
                ;;
            2) docker_list; ui_pause ;;
            3)
                local act cid
                cid="$(ui_prompt "Tên hoặc ID container")"
                act="$(ui_prompt "Hành động (start/stop/restart/logs/rm)" "restart")"
                docker_control "${act}" "${cid}" || true
                ui_pause
                ;;
            0|"") return 0 ;;
            *) log_warn "Lựa chọn không hợp lệ."; sleep 1 ;;
        esac
    done
}
