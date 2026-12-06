#!/usr/bin/env bash
# lib/modules/stack/menu.sh — Phase 3 LEMP Stack & Multi-PHP TUI Menu & CLI router

[[ -n "${_ACMA_STACK_MENU_LOADED:-}" ]] && return 0
readonly _ACMA_STACK_MENU_LOADED=1

# shellcheck source=lib/modules/stack/stack_mgr.sh
source "${ACMA_ROOT_DIR}/lib/modules/stack/stack_mgr.sh"
# shellcheck source=lib/modules/stack/php_mgr.sh
source "${ACMA_ROOT_DIR}/lib/modules/stack/php_mgr.sh"

stack_print_help() {
    cat <<'EOF'
Sử dụng: acma stack <lệnh> [tham số]

Các lệnh khả dụng (Phase 3 — LEMP & Multi-PHP):
  status                              Xem trạng thái Nginx, MariaDB, Redis, PHP-FPM
  install [php_ver]                   Cài đặt LEMP Stack (mặc định PHP 8.3)
  service <name> <start|stop|restart|reload>   Điều khiển dịch vụ
  php-list                            Liệt kê các phiên bản PHP-FPM
  php-set <ver> <key> <val>           Chỉnh php.ini (memory_limit, upload_max_filesize...)
  php-ext <ver> <ext> <enable|disable> Bật/tắt PHP extension
EOF
}

stack_cli_dispatch() {
    local sub="${1:-help}"
    shift || true
    case "${sub}" in
        status)   stack_status ;;
        install)  stack_install_lemp "${1:-8.3}" ;;
        service)  stack_service_control "${1:-}" "${2:-status}" ;;
        php-list) php_list_versions ;;
        php-set)  php_set_ini_option "${1:-}" "${2:-}" "${3:-}" ;;
        php-ext)  php_toggle_extension "${1:-}" "${2:-}" "${3:-enable}" ;;
        help|-h|--help) stack_print_help ;;
        *)
            log_err "Lệnh stack không hợp lệ: '${sub}'"
            stack_print_help
            return 1
            ;;
    esac
}

stack_interactive_menu() {
    while true; do
        ui_header
        printf '  %sQUẢN LÝ LEMP & MULTI-PHP (PHASE 3)%s\n' "${C_BOLD:-}" "${C_RESET:-}"
        ui_line
        printf '   1) Trạng thái Dịch vụ (Nginx / MariaDB / Redis / PHP-FPM)\n'
        printf '   2) Điều khiển Dịch vụ (Start / Stop / Restart / Reload)\n'
        printf '   3) Cài đặt LEMP Stack\n'
        printf '   4) Danh sách Phiên bản PHP-FPM\n'
        printf '   5) Tinh chỉnh php.ini (memory_limit, upload_max_filesize...)\n'
        printf '   6) Bật / Tắt PHP Extension\n'
        printf '   0) Quay lại Menu chính\n'
        ui_line

        local choice=""
        read -r -p "Chọn tác vụ [0-6]: " choice || return 0
        case "${choice}" in
            1) stack_status; ui_pause ;;
            2)
                local svc act
                svc="$(ui_prompt "Tên dịch vụ (vd: nginx, mariadb, php8.3-fpm)")"
                act="$(ui_prompt "Hành động (start/stop/restart/reload)" "restart")"
                stack_service_control "${svc}" "${act}" || true
                ui_pause
                ;;
            3)
                local pver
                pver="$(ui_prompt "Phiên bản PHP muốn cài" "8.3")"
                if ui_confirm "Tiến hành cài đặt LEMP Stack (PHP ${pver})?" "N"; then
                    stack_install_lemp "${pver}" || true
                fi
                ui_pause
                ;;
            4) php_list_versions; ui_pause ;;
            5)
                local pv pk pval
                pv="$(ui_prompt "Phiên bản PHP" "8.3")"
                pk="$(ui_prompt "Tham số (upload_max_filesize/post_max_size/memory_limit/max_execution_time)" "memory_limit")"
                pval="$(ui_prompt "Giá trị mới" "256M")"
                php_set_ini_option "${pv}" "${pk}" "${pval}" || true
                ui_pause
                ;;
            6)
                local pv ext mode
                pv="$(ui_prompt "Phiên bản PHP" "8.3")"
                ext="$(ui_prompt "Tên extension (vd: imagick, redis)")"
                mode="$(ui_prompt "Chế độ (enable/disable)" "enable")"
                php_toggle_extension "${pv}" "${ext}" "${mode}" || true
                ui_pause
                ;;
            0|"") return 0 ;;
            *) log_warn "Lựa chọn không hợp lệ."; sleep 1 ;;
        esac
    done
}
