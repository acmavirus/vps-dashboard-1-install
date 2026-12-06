#!/usr/bin/env bash
# lib/modules/domain/menu.sh — Phase 2 Domain & SSL TUI Menu & CLI router

[[ -n "${_ACMA_DOMAIN_MENU_LOADED:-}" ]] && return 0
readonly _ACMA_DOMAIN_MENU_LOADED=1

# shellcheck source=lib/modules/domain/domain_mgr.sh
source "${ACMA_ROOT_DIR}/lib/modules/domain/domain_mgr.sh"
# shellcheck source=lib/modules/domain/ssl_mgr.sh
source "${ACMA_ROOT_DIR}/lib/modules/domain/ssl_mgr.sh"

domain_print_help() {
    cat <<'EOF'
Sử dụng: acma domain <lệnh> [tham số]

Các lệnh khả dụng (Phase 2 — Tên miền & SSL):
  list                                Liệt kê tất cả Nginx vhosts
  create <domain> <static|php|proxy> [php_ver|proxy_url]   Tạo website mới
  enable <domain>                     Bật website
  disable <domain>                    Tắt website
  delete <domain> [--with-files]      Xóa vhost (tùy chọn xóa thư mục mã nguồn)
  ssl-list                            Liệt kê chứng chỉ SSL & ngày hết hạn
  ssl-issue <domain> [email]          Cấp SSL Let's Encrypt qua Nginx
  ssl-wildcard <domain> [email]       Cấp Wildcard SSL qua Cloudflare DNS
  ssl-renew [domain]                  Gia hạn SSL (1 domain hoặc tất cả)
EOF
}

domain_cli_dispatch() {
    local sub="${1:-help}"
    shift || true
    case "${sub}" in
        list)         domain_list ;;
        create)       domain_create "${1:-}" "${2:-php}" "${3:-8.3}" ;;
        enable)       domain_toggle "${1:-}" "enable" ;;
        disable)      domain_toggle "${1:-}" "disable" ;;
        delete)
            local dom="${1:-}" with_files="false"
            [[ "${2:-}" == "--with-files" ]] && with_files="true"
            domain_delete "${dom}" "${with_files}"
            ;;
        ssl-list)     ssl_list ;;
        ssl-issue)    ssl_issue "${1:-}" "${2:-}" ;;
        ssl-wildcard) ssl_issue_wildcard_cf "${1:-}" "${2:-}" ;;
        ssl-renew)    ssl_renew "${1:-}" ;;
        help|-h|--help) domain_print_help ;;
        *)
            log_err "Lệnh domain không hợp lệ: '${sub}'"
            domain_print_help
            return 1
            ;;
    esac
}

domain_interactive_menu() {
    while true; do
        ui_header
        printf '  %sQUẢN LÝ TÊN MIỀN & SSL (PHASE 2)%s\n' "${C_BOLD:-}" "${C_RESET:-}"
        ui_line
        printf '   1) Danh sách Website (Nginx Vhosts)\n'
        printf '   2) Thêm Website mới (Static / PHP / Reverse Proxy)\n'
        printf '   3) Bật / Tắt Website\n'
        printf '   4) Xóa Website\n'
        printf '   5) Danh sách Chứng chỉ SSL\n'
        printf '   6) Cấp SSL Let'\''s Encrypt cho Domain\n'
        printf '   7) Cấp Wildcard SSL qua Cloudflare DNS\n'
        printf '   8) Gia hạn toàn bộ SSL\n'
        printf '   0) Quay lại Menu chính\n'
        ui_line

        local choice=""
        read -r -p "Chọn tác vụ [0-8]: " choice || return 0
        case "${choice}" in
            1) domain_list; ui_pause ;;
            2)
                local d t ex
                d="$(ui_prompt "Tên miền (vd: example.com)")"
                t="$(ui_prompt "Loại (static/php/proxy)" "php")"
                if [[ "${t}" == "php" ]]; then
                    ex="$(ui_prompt "Phiên bản PHP" "8.3")"
                elif [[ "${t}" == "proxy" ]]; then
                    ex="$(ui_prompt "Proxy URL (vd: http://127.0.0.1:3000)")"
                else
                    ex=""
                fi
                domain_create "${d}" "${t}" "${ex}" || true
                ui_pause
                ;;
            3)
                local d st
                d="$(ui_prompt "Tên miền")"
                st="$(ui_prompt "Trạng thái (enable/disable)" "enable")"
                domain_toggle "${d}" "${st}" || true
                ui_pause
                ;;
            4)
                local d wf="false"
                d="$(ui_prompt "Tên miền cần xóa")"
                if ui_confirm "Xóa luôn thư mục mã nguồn của ${d}?" "N"; then
                    wf="true"
                fi
                domain_delete "${d}" "${wf}" || true
                ui_pause
                ;;
            5) ssl_list; ui_pause ;;
            6)
                local d em
                d="$(ui_prompt "Tên miền cần cấp SSL")"
                em="$(ui_prompt "Email Let's Encrypt" "admin@${d}")"
                ssl_issue "${d}" "${em}" || true
                ui_pause
                ;;
            7)
                local d em
                d="$(ui_prompt "Tên miền gốc cần cấp Wildcard SSL")"
                em="$(ui_prompt "Email Let's Encrypt" "admin@${d}")"
                ssl_issue_wildcard_cf "${d}" "${em}" || true
                ui_pause
                ;;
            8) ssl_renew || true; ui_pause ;;
            0|"") return 0 ;;
            *) log_warn "Lựa chọn không hợp lệ."; sleep 1 ;;
        esac
    done
}
