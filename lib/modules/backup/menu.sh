#!/usr/bin/env bash
# lib/modules/backup/menu.sh — Phase 6 Backup TUI Menu & CLI router

[[ -n "${_ACMA_BACKUP_MENU_LOADED:-}" ]] && return 0
readonly _ACMA_BACKUP_MENU_LOADED=1

# shellcheck source=lib/modules/backup/backup_mgr.sh
source "${ACMA_ROOT_DIR}/lib/modules/backup/backup_mgr.sh"

backup_print_help() {
    cat <<'EOF'
Sử dụng: acma backup <lệnh> [tham số]

Các lệnh khả dụng (Phase 6 — Sao lưu & Phục hồi):
  list                                Liệt kê các tệp sao lưu tại máy chủ
  site <domain>                       Nén sao lưu mã nguồn website (.tar.gz)
  prune [days]                        Xóa bản sao lưu cũ hơn N ngày (mặc định 7)
  sync [rclone_remote]                Đồng bộ thư mục backup lên Cloud qua rclone
EOF
}

backup_cli_dispatch() {
    local sub="${1:-help}"
    shift || true
    case "${sub}" in
        list)  backup_list ;;
        site)  backup_site "${1:-}" ;;
        prune) backup_prune "${1:-7}" ;;
        sync)  backup_cloud_sync "${1:-}" ;;
        help|-h|--help) backup_print_help ;;
        *)
            log_err "Lệnh backup không hợp lệ: '${sub}'"
            backup_print_help
            return 1
            ;;
    esac
}

backup_interactive_menu() {
    while true; do
        ui_header
        printf '  %sSAO LƯU & PHỤC HỒI (PHASE 6)%s\n' "${C_BOLD:-}" "${C_RESET:-}"
        ui_line
        printf '   1) Danh sách Bản sao lưu hiện có\n'
        printf '   2) Sao lưu Mã nguồn Website (.tar.gz)\n'
        printf '   3) Dọn dẹp Bản sao lưu cũ (Retention)\n'
        printf '   4) Đồng bộ lên Cloud (Rclone S3 / Google Drive)\n'
        printf '   0) Quay lại Menu chính\n'
        ui_line

        local choice=""
        read -r -p "Chọn tác vụ [0-4]: " choice || return 0
        case "${choice}" in
            1) backup_list; ui_pause ;;
            2)
                local d
                d="$(ui_prompt "Tên miền cần sao lưu")"
                backup_site "${d}" || true
                ui_pause
                ;;
            3)
                local days
                days="$(ui_prompt "Giữ lại bản sao lưu trong bao nhiêu ngày" "7")"
                backup_prune "${days}" || true
                ui_pause
                ;;
            4)
                local rem
                rem="$(ui_prompt "Rclone remote (vd: gdrive:vps-backups)" "${RCLONE_REMOTE:-}")"
                backup_cloud_sync "${rem}" || true
                ui_pause
                ;;
            0|"") return 0 ;;
            *) log_warn "Lựa chọn không hợp lệ."; sleep 1 ;;
        esac
    done
}
