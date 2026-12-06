#!/usr/bin/env bash
# lib/modules/monitor/menu.sh — Phase 7 Resource Monitor & Cron TUI Menu & CLI router

[[ -n "${_ACMA_MONITOR_MENU_LOADED:-}" ]] && return 0
readonly _ACMA_MONITOR_MENU_LOADED=1

# shellcheck source=lib/modules/monitor/monitor_mgr.sh
source "${ACMA_ROOT_DIR}/lib/modules/monitor/monitor_mgr.sh"

monitor_print_help() {
    cat <<'EOF'
Sử dụng: acma monitor <lệnh>

Các lệnh khả dụng (Phase 7 — Giám sát & Bảo trì):
  overview                            Xem CPU, RAM, Disk, Uptime & Top TCP IPs
  check-alerts                        Kiểm tra ngưỡng Disk/TCP và gửi cảnh báo Telegram
  cron-list                           Xem danh sách cronjob hiện tại
EOF
}

monitor_cli_dispatch() {
    local sub="${1:-help}"
    shift || true
    case "${sub}" in
        overview)     monitor_overview ;;
        check-alerts) monitor_check_alerts ;;
        cron-list)    monitor_cron_list ;;
        help|-h|--help) monitor_print_help ;;
        *)
            log_err "Lệnh monitor không hợp lệ: '${sub}'"
            monitor_print_help
            return 1
            ;;
    esac
}

monitor_interactive_menu() {
    while true; do
        ui_header
        printf '  %sGIÁM SÁT & BẢO TRÌ HỆ THỐNG (PHASE 7)%s\n' "${C_BOLD:-}" "${C_RESET:-}"
        ui_line
        printf '   1) Tổng quan Tài nguyên & Top TCP IPs\n'
        printf '   2) Kiểm tra Ngưỡng cảnh báo (Disk / TCP -> Telegram)\n'
        printf '   3) Danh sách Cronjobs\n'
        printf '   0) Quay lại Menu chính\n'
        ui_line

        local choice=""
        read -r -p "Chọn tác vụ [0-3]: " choice || return 0
        case "${choice}" in
            1) monitor_overview; ui_pause ;;
            2) monitor_check_alerts; ui_pause ;;
            3) monitor_cron_list; ui_pause ;;
            0|"") return 0 ;;
            *) log_warn "Lựa chọn không hợp lệ."; sleep 1 ;;
        esac
    done
}
