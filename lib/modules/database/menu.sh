#!/usr/bin/env bash
# lib/modules/database/menu.sh — Phase 4 Database Manager TUI Menu & CLI router

[[ -n "${_ACMA_DB_MENU_LOADED:-}" ]] && return 0
readonly _ACMA_DB_MENU_LOADED=1

# shellcheck source=lib/modules/database/db_mgr.sh
source "${ACMA_ROOT_DIR}/lib/modules/database/db_mgr.sh"

db_print_help() {
    cat <<'EOF'
Sử dụng: acma database <lệnh> [tham số]

Các lệnh khả dụng (Phase 4 — Cơ sở dữ liệu MariaDB/MySQL):
  list                                Liệt kê các database hiện có
  create <dbname> [user] [pass]       Tạo database + user biệt lập (mật khẩu ngẫu nhiên)
  drop <dbname> [user]                Xóa database (và user nếu chỉ định)
  dump <dbname>                       Sao lưu database ra tệp .sql.gz
  import <dbname> <file.sql[.gz]>     Phục hồi database từ tệp .sql hoặc .sql.gz
EOF
}

db_cli_dispatch() {
    local sub="${1:-help}"
    shift || true
    case "${sub}" in
        list)   db_list ;;
        create) db_create "${1:-}" "${2:-}" "${3:-}" ;;
        drop)   db_drop "${1:-}" "${2:-}" ;;
        dump)   db_dump "${1:-}" ;;
        import) db_import "${1:-}" "${2:-}" ;;
        help|-h|--help) db_print_help ;;
        *)
            log_err "Lệnh database không hợp lệ: '${sub}'"
            db_print_help
            return 1
            ;;
    esac
}

db_interactive_menu() {
    while true; do
        ui_header
        printf '  %sQUẢN LÝ CƠ SỞ DỮ LIỆU (PHASE 4)%s\n' "${C_BOLD:-}" "${C_RESET:-}"
        ui_line
        printf '   1) Danh sách Databases\n'
        printf '   2) Tạo Database & User mới\n'
        printf '   3) Sao lưu (Dump .sql.gz) Database\n'
        printf '   4) Phục hồi (Import) Database\n'
        printf '   5) Xóa Database\n'
        printf '   0) Quay lại Menu chính\n'
        ui_line

        local choice=""
        read -r -p "Chọn tác vụ [0-5]: " choice || return 0
        case "${choice}" in
            1) db_list; ui_pause ;;
            2)
                local dn du dp
                dn="$(ui_prompt "Tên Database (chữ, số, _)")"
                du="$(ui_prompt "Tên User" "${dn}")"
                dp="$(ui_prompt "Mật khẩu (bỏ trống để tự sinh ngẫu nhiên)")"
                db_create "${dn}" "${du}" "${dp}" || true
                ui_pause
                ;;
            3)
                local dn
                dn="$(ui_prompt "Tên Database cần sao lưu")"
                db_dump "${dn}" || true
                ui_pause
                ;;
            4)
                local dn sf
                dn="$(ui_prompt "Tên Database đích")"
                sf="$(ui_prompt "Đường dẫn tệp .sql hoặc .sql.gz")"
                db_import "${dn}" "${sf}" || true
                ui_pause
                ;;
            5)
                local dn du
                dn="$(ui_prompt "Tên Database cần xóa")"
                du="$(ui_prompt "Tên User cần xóa kèm (bỏ trống nếu giữ lại)")"
                if ui_confirm "Xác nhận xóa vĩnh viễn database '${dn}'?" "N"; then
                    db_drop "${dn}" "${du}" || true
                fi
                ui_pause
                ;;
            0|"") return 0 ;;
            *) log_warn "Lựa chọn không hợp lệ."; sleep 1 ;;
        esac
    done
}
