#!/usr/bin/env bash
# lib/modules/security/menu.sh — Phase 1 Security TUI Menu & CLI subcommand router

[[ -n "${_ACMA_SECURITY_MENU_LOADED:-}" ]] && return 0
readonly _ACMA_SECURITY_MENU_LOADED=1

# shellcheck source=lib/modules/security/ssh_os_harden.sh
source "${ACMA_ROOT_DIR}/lib/modules/security/ssh_os_harden.sh"
# shellcheck source=lib/modules/security/firewall_ufw.sh
source "${ACMA_ROOT_DIR}/lib/modules/security/firewall_ufw.sh"
# shellcheck source=lib/modules/security/nginx_domain_sec.sh
source "${ACMA_ROOT_DIR}/lib/modules/security/nginx_domain_sec.sh"
# shellcheck source=lib/modules/security/php_wp_lockdown.sh
source "${ACMA_ROOT_DIR}/lib/modules/security/php_wp_lockdown.sh"
# shellcheck source=lib/modules/security/cloudflare_edge.sh
source "${ACMA_ROOT_DIR}/lib/modules/security/cloudflare_edge.sh"
# shellcheck source=lib/modules/security/ips_engine.sh
source "${ACMA_ROOT_DIR}/lib/modules/security/ips_engine.sh"
# shellcheck source=lib/modules/security/security_audit.sh
source "${ACMA_ROOT_DIR}/lib/modules/security/security_audit.sh"

sec_print_help() {
    cat <<'EOF'
Sử dụng: acma security <lệnh> [tham số]

Các lệnh khả dụng (Phase 1 — Bảo mật VPS & Domain):
  audit                             Chấm điểm & kiểm tra tổng thể bảo mật (0-100)
  harden-all                        Gia cố toàn diện một chạm (OS, SSH, UFW, Nginx, PHP, WP, IPS)
  ssh-harden [port] [--no-pass]     Gia cố SSHD (tùy chọn đổi cổng & tắt đăng nhập mật khẩu)
  sysctl                            Áp dụng cấu hình bảo mật Kernel & Network
  sinkhole                          Đồng bộ danh sách chặn tên miền C&C vào /etc/hosts
  ufw-status                        Xem trạng thái UFW & danh sách cổng đang mở
  ufw-enable | ufw-disable          Bật (chống khóa SSH) hoặc tắt tường lửa UFW
  ufw-allow <port> [tcp|udp|all]    Mở cổng trên UFW
  ufw-deny <port> [tcp|udp|all]     Đóng cổng trên UFW
  ufw-del <index>                   Xóa rule UFW theo số thứ tự
  nginx-harden                      Thiết lập Catch-All 80/443, Auto-heal logs & cách ly Vhosts
  php-harden                        Khóa disable_functions & expose_php cho mọi bản PHP-FPM
  wp-lock [domain|all]              Khóa quyền ghi WordPress Core sang root:root
  wp-unlock <domain>                Mở khóa quyền ghi tạm thời cho 1 site WordPress
  ban <IP> [domain|all]             Chặn IP đồng thời trên UFW & Cloudflare
  unban <IP>                        Gỡ chặn IP trên UFW & toàn bộ Cloudflare Zones
  list-bans                         Xem danh sách IP bị chặn & nhật ký bảo mật gần đây
  ips-scan                          Quét tăng dần Nginx access logs ngay lập tức
  ips-enable | ips-disable          Bật hoặc tắt bộ đếm quét tự động 30s (acma-ips.timer)
  cf-zones                          Liệt kê toàn bộ active zones trên các tài khoản Cloudflare
  cf-origin-lock                    Chỉ cho phép IP Cloudflare vào cổng 80/443 & bật Real-IP
  cf-origin-unlock                  Gỡ Origin Lock, mở lại cổng 80/443 trực tiếp
  cf-refresh-ips                    Làm mới danh sách IP Cloudflare cho UFW & Nginx Real-IP
  cf-waf-sync                       Đồng bộ WAF Probe Block & Rate Limit cho domain trỏ về VPS
EOF
}

sec_cli_dispatch() {
    local sub="${1:-help}"
    shift || true

    case "${sub}" in
        audit)             sec_run_audit ;;
        harden-all)        sec_harden_all ;;
        ssh-harden)
            local port="" no_pass="false" arg
            for arg in "$@"; do
                if [[ "${arg}" == "--no-pass" ]]; then
                    no_pass="true"
                elif [[ -z "${port}" ]]; then
                    port="${arg}"
                fi
            done
            sec_harden_sshd "${port}" "${no_pass}"
            ;;
        sysctl)            sec_apply_sysctl_hardening ;;
        sinkhole)          sec_sync_hosts_sinkhole ;;
        ufw-status)        sec_ufw_status ;;
        ufw-enable)        sec_ufw_enable_safe ;;
        ufw-disable)       sec_ufw_disable ;;
        ufw-allow)         sec_ufw_add_rule "allow" "${1:-}" "${2:-tcp}" ;;
        ufw-deny)          sec_ufw_add_rule "deny" "${1:-}" "${2:-tcp}" ;;
        ufw-del)           sec_ufw_delete_rule "${1:-}" ;;
        nginx-harden)
            sec_nginx_setup_default_catchall
            sec_nginx_harden_vhosts
            ;;
        php-harden)        sec_harden_php_fpm ;;
        wp-lock)           sec_wp_lock "${1:-all}" ;;
        wp-unlock)         sec_wp_unlock "${1:-}" ;;
        ban)               sec_ban_ip "${1:-}" "${2:-all}" "Manual CLI Ban" ;;
        unban)             sec_unban_ip "${1:-}" ;;
        list-bans)         sec_list_banned_ips ;;
        ips-scan)          sec_ips_scan_once ;;
        ips-enable)        sec_ips_install_timers ;;
        ips-disable)       sec_ips_disable_timers ;;
        cf-zones)          sec_cf_list_zones ;;
        cf-origin-lock)    sec_cf_origin_lock ;;
        cf-origin-unlock)  sec_cf_origin_unlock ;;
        cf-refresh-ips)    sec_cf_refresh_ips ;;
        cf-waf-sync)       sec_cf_waf_sync ;;
        help|-h|--help)    sec_print_help ;;
        *)
            log_err "Lệnh bảo mật không hợp lệ: '${sub}'"
            sec_print_help
            return 1
            ;;
    esac
}

sec_interactive_menu() {
    while true; do
        ui_header
        printf '  %sBẢO MẬT VPS & DOMAIN (PHASE 1)%s\n' "${C_BOLD:-}" "${C_RESET:-}"
        ui_line
        printf '   1) Kiểm toán & Chấm điểm bảo mật tổng thể (Audit 0-100)\n'
        printf '   2) Gia cố toàn diện một chạm (Harden All)\n'
        printf '   3) Trạng thái Tường lửa UFW & Cổng lắng nghe\n'
        printf '   4) Mở / Đóng cổng dịch vụ trên UFW\n'
        printf '   5) Chặn IP thủ công (UFW + Cloudflare)\n'
        printf '   6) Gỡ chặn IP (UFW + Cloudflare)\n'
        printf '   7) Xem danh sách IP bị chặn & Nhật ký bảo mật\n'
        printf '   8) Gia cố Nginx (Catch-All 80/443 + Cách ly Vhost)\n'
        printf '   9) Gia cố PHP-FPM & Khóa quyền ghi WordPress Core\n'
        printf '  10) Mở khóa tạm thời quyền ghi cho 1 site WordPress\n'
        printf '  11) Cloudflare Origin Lock (Chỉ nhận IP Cloudflare vào 80/443)\n'
        printf '  12) Đồng bộ Cloudflare WAF Probe Block & Rate Limit\n'
        printf '  13) Gia cố SSHD (Đổi cổng SSH / Khóa mật khẩu)\n'
        printf '   0) Quay lại Menu chính\n'
        ui_line

        local choice=""
        read -r -p "Chọn tác vụ [0-13]: " choice || return 0
        case "${choice}" in
            1)
                sec_run_audit
                ui_pause
                ;;
            2)
                if ui_confirm "Thực thi gia cố toàn diện VPS, Nginx, PHP-FPM và WordPress?" "Y"; then
                    sec_harden_all
                fi
                ui_pause
                ;;
            3)
                sec_ufw_status
                ui_pause
                ;;
            4)
                local act p_spec proto
                act="$(ui_prompt "Hành động (allow/deny)" "allow")"
                p_spec="$(ui_prompt "Số cổng hoặc dải cổng (ví dụ: 443 hoặc 8000:8010)")"
                proto="$(ui_prompt "Giao thức (tcp/udp/all)" "tcp")"
                sec_ufw_add_rule "${act}" "${p_spec}" "${proto}" || true
                ui_pause
                ;;
            5)
                local b_ip b_dom
                b_ip="$(ui_prompt "Nhập địa chỉ IP cần chặn")"
                b_dom="$(ui_prompt "Tên miền liên quan (hoặc 'all' để chặn mọi Zone Cloudflare)" "all")"
                sec_ban_ip "${b_ip}" "${b_dom}" "Manual TUI Ban" || true
                ui_pause
                ;;
            6)
                local u_ip
                u_ip="$(ui_prompt "Nhập địa chỉ IP cần gỡ chặn")"
                sec_unban_ip "${u_ip}" || true
                ui_pause
                ;;
            7)
                sec_list_banned_ips
                ui_pause
                ;;
            8)
                sec_nginx_setup_default_catchall || true
                sec_nginx_harden_vhosts || true
                ui_pause
                ;;
            9)
                sec_harden_php_fpm || true
                sec_wp_lock "all" || true
                ui_pause
                ;;
            10)
                local wp_dom
                wp_dom="$(ui_prompt "Nhập tên miền site WordPress cần mở khóa tạm thời")"
                sec_wp_unlock "${wp_dom}" || true
                ui_pause
                ;;
            11)
                if ui_confirm "Bật Cloudflare Origin Lock (chặn mọi kết nối trực tiếp không qua Cloudflare tới cổng 80/443)?" "N"; then
                    sec_cf_origin_lock || true
                fi
                ui_pause
                ;;
            12)
                sec_cf_waf_sync || true
                ui_pause
                ;;
            13)
                local cur_p new_p dis_pw="false"
                cur_p="$(acma_get_ssh_port)"
                new_p="$(ui_prompt "Nhập cổng SSH muốn sử dụng" "${cur_p}")"
                if ui_confirm "Tắt đăng nhập bằng mật khẩu (chỉ dùng SSH Key)?" "N"; then
                    dis_pw="true"
                fi
                sec_harden_sshd "${new_p}" "${dis_pw}" || true
                sec_setup_fail2ban_ssh || true
                ui_pause
                ;;
            0|"")
                return 0
                ;;
            *)
                log_warn "Lựa chọn không hợp lệ."
                sleep 1
                ;;
        esac
    done
}
