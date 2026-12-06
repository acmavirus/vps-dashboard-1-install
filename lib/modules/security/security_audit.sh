#!/usr/bin/env bash
# lib/modules/security/security_audit.sh — Full-stack one-click hardening & 100-point security posture audit

[[ -n "${_ACMA_SECURITY_AUDIT_LOADED:-}" ]] && return 0
readonly _ACMA_SECURITY_AUDIT_LOADED=1

# Execute complete Phase 1 VPS + Domain hardening workflow idempotently
sec_harden_all() {
    ui_section_title "Gia cố Bảo mật Toàn diện VPS & Domain (Phase 1)"

    acma_ensure_dirs

    # Copy default pattern/sinkhole configs into /etc/acma-vps if not present
    [[ -f "${ACMA_PROBE_FILE}" ]] || cp -f "${ACMA_ROOT_DIR}/config/probe_patterns.conf" "${ACMA_PROBE_FILE}"
    [[ -f "${ACMA_SINKHOLE_FILE}" ]] || cp -f "${ACMA_ROOT_DIR}/config/sinkhole_domains.conf" "${ACMA_SINKHOLE_FILE}"
    [[ -f "${ACMA_WHITELIST_FILE}" ]] || printf '# Danh sách IP/CIDR miễn trừ Auto-Ban (mỗi dòng 1 địa chỉ)\n' > "${ACMA_WHITELIST_FILE}"

    if [[ -f "${ACMA_CONF_FILE}" ]]; then
        chmod 0600 "${ACMA_CONF_FILE}"
    fi

    # 1. OS Kernel & SSH & Fail2ban & C&C Sinkhole
    sec_apply_sysctl_hardening
    sec_harden_sshd "" "false"
    sec_setup_fail2ban_ssh
    sec_sync_hosts_sinkhole

    # 2. Firewall UFW safe enable
    if acma_has_cmd ufw; then
        sec_ufw_enable_safe || true
    fi

    # 3. Nginx Default Catch-All, Auto-heal logs & Vhost isolation
    sec_nginx_setup_default_catchall
    sec_nginx_harden_vhosts

    # 4. PHP-FPM disable_functions & WordPress Core Write Lockdown
    sec_harden_php_fpm
    sec_wp_lock "all"

    # 5. Install Logrotate & Systemd IPS/CF Timers
    if [[ -f "${ACMA_ROOT_DIR}/templates/logrotate/acma-vps" && -d /etc/logrotate.d ]]; then
        cp -f "${ACMA_ROOT_DIR}/templates/logrotate/acma-vps" /etc/logrotate.d/acma-vps
        chmod 0644 /etc/logrotate.d/acma-vps
    fi
    sec_ips_install_timers

    log_ok "Đã hoàn tất quy trình gia cố bảo mật toàn diện cho VPS và toàn bộ Domain."
    log_security_event "HARDEN_ALL" "-" "-" "completed"
}

_audit_row() {
    local status="$1"
    local points="$2"
    local max_pts="$3"
    local label="$4"
    local detail="$5"

    printf '  [%-13s] (%2d/%2d) %-34s — %s\n' \
        "$(ui_badge_status "${status}")" "${points}" "${max_pts}" "${label}" "${detail}"
}

# Run comprehensive 100-point security audit across OS, Network, Nginx, PHP-FPM, WordPress, and Cloudflare
sec_run_audit() {
    ui_section_title "Kiểm toán Bảo mật Hệ thống & Tên miền (Thang điểm 100)"

    local score=0

    # 1. Config secrets permission (8 pts)
    if [[ -f "${ACMA_CONF_FILE}" ]]; then
        local perm
        perm="$(stat -c '%a' "${ACMA_CONF_FILE}" 2>/dev/null || echo 644)"
        if [[ "${perm}" == "600" ]]; then
            score=$((score + 8))
            _audit_row "PASS" 8 8 "Quyền tệp cấu hình acma.conf" "0600 (an toàn)"
        else
            _audit_row "WARN" 0 8 "Quyền tệp cấu hình acma.conf" "Hiện tại ${perm}, nên đặt chmod 600"
        fi
    else
        score=$((score + 4))
        _audit_row "WARN" 4 8 "Tệp cấu hình acma.conf" "Chưa khởi tạo ${ACMA_CONF_FILE}"
    fi

    # 2. SSH Hardening (10 pts)
    local ssh_port
    ssh_port="$(acma_get_ssh_port)"
    if [[ -f /etc/ssh/sshd_config.d/99-acma-hardening.conf ]]; then
        if [[ "${ssh_port}" != "22" ]]; then
            score=$((score + 10))
            _audit_row "PASS" 10 10 "Gia cố dịch vụ SSHD" "Đã áp dụng drop-in, cổng tùy chỉnh ${ssh_port}"
        else
            score=$((score + 8))
            _audit_row "PASS" 8 10 "Gia cố dịch vụ SSHD" "Đã gia cố (đang dùng cổng mặc định 22)"
        fi
    else
        _audit_row "WARN" 0 10 "Gia cố dịch vụ SSHD" "Chưa áp dụng 99-acma-hardening.conf"
    fi

    # 3. Kernel Sysctl Hardening (8 pts)
    if [[ -f /etc/sysctl.d/99-acma-hardening.conf ]]; then
        score=$((score + 8))
        _audit_row "PASS" 8 8 "Bảo mật Kernel & Network (sysctl)" "99-acma-hardening.conf đã cài đặt"
    else
        _audit_row "FAIL" 0 8 "Bảo mật Kernel & Network (sysctl)" "Chưa thiết lập sysctl hardening"
    fi

    # 4. UFW Firewall active (12 pts)
    if acma_has_cmd ufw && ufw status 2>/dev/null | grep -q "^Status: active"; then
        score=$((score + 12))
        _audit_row "PASS" 12 12 "Tường lửa UFW" "Đang bật (active)"
    else
        _audit_row "FAIL" 0 12 "Tường lửa UFW" "Đang tắt hoặc chưa cài đặt"
    fi

    # 5. Fail2ban SSH protection (8 pts)
    if [[ -f /etc/fail2ban/jail.d/acma-sshd.local ]]; then
        score=$((score + 8))
        _audit_row "PASS" 8 8 "Fail2ban chống dò mật khẩu SSH" "Đã cấu hình acma-sshd.local"
    else
        _audit_row "WARN" 0 8 "Fail2ban chống dò mật khẩu SSH" "Chưa kích hoạt jail acma-sshd.local"
    fi

    # 6. C&C Sinkhole in /etc/hosts (6 pts)
    if [[ -f "${ACMA_HOSTS_FILE}" ]] && grep -Fq "# BEGIN ACMA SINKHOLE" "${ACMA_HOSTS_FILE}"; then
        score=$((score + 6))
        _audit_row "PASS" 6 6 "Cô lập tên miền độc hại (Sinkhole)" "Đã kích hoạt trong ${ACMA_HOSTS_FILE}"
    else
        _audit_row "WARN" 0 6 "Cô lập tên miền độc hại (Sinkhole)" "Chưa đồng bộ sinkhole vào /etc/hosts"
    fi

    # 7. Nginx Default Catch-All 80/443 (10 pts)
    if [[ -f "${ACMA_NGINX_DIR}/sites-available/00-default.conf" && -e "${ACMA_NGINX_DIR}/sites-enabled/00-default.conf" ]]; then
        score=$((score + 10))
        _audit_row "PASS" 10 10 "Nginx Default Catch-All (80/443)" "Đang bảo vệ truy cập IP trực tiếp"
    else
        _audit_row "FAIL" 0 10 "Nginx Default Catch-All (80/443)" "Chưa bật 00-default.conf"
    fi

    # 8. Nginx Vhosts Isolation (10 pts)
    local total_php_vhosts=0 unisolated_vhosts=0 vf
    if [[ -d "${ACMA_NGINX_DIR}/sites-enabled" ]]; then
        for vf in "${ACMA_NGINX_DIR}/sites-enabled"/*; do
            [[ -e "${vf}" ]] || continue
            [[ "$(basename "${vf}")" == "00-default.conf" || "$(basename "${vf}")" == "default" ]] && continue
            if grep -Eq 'fastcgi_pass' "${vf}" 2>/dev/null; then
                ((total_php_vhosts += 1))
                if ! grep -Fq 'open_basedir' "${vf}" 2>/dev/null; then
                    ((unisolated_vhosts += 1))
                fi
            fi
        done
    fi
    if (( unisolated_vhosts == 0 )); then
        score=$((score + 10))
        _audit_row "PASS" 10 10 "Cách ly Nginx Vhost (open_basedir)" "${total_php_vhosts} PHP vhost tuân thủ chuẩn"
    else
        _audit_row "FAIL" 2 10 "Cách ly Nginx Vhost (open_basedir)" "${unisolated_vhosts}/${total_php_vhosts} PHP vhost thiếu open_basedir"
        score=$((score + 2))
    fi

    # 9. PHP-FPM disable_functions (10 pts)
    local total_ini=0 hardened_ini=0 ini_f
    if [[ -d "${ACMA_PHP_ETC_DIR}" ]]; then
        for ini_f in "${ACMA_PHP_ETC_DIR}"/*/fpm/php.ini; do
            [[ -f "${ini_f}" ]] || continue
            ((total_ini += 1))
            if grep -Eq '^[[:space:]]*disable_functions[[:space:]]*=.*shell_exec' "${ini_f}"; then
                ((hardened_ini += 1))
            fi
        done
    fi
    if (( total_ini == 0 || hardened_ini == total_ini )); then
        score=$((score + 10))
        _audit_row "PASS" 10 10 "Khóa hàm nguy hiểm PHP-FPM" "${hardened_ini}/${total_ini} phiên bản đã khóa"
    else
        _audit_row "FAIL" 0 10 "Khóa hàm nguy hiểm PHP-FPM" "Còn $((total_ini - hardened_ini)) phiên bản chưa khóa disable_functions"
    fi

    # 10. WordPress Core Lockdown (6 pts)
    local wp_total=0 wp_locked=0 wpr owner
    while IFS= read -r wpr; do
        [[ -n "${wpr}" ]] || continue
        ((wp_total += 1))
        owner="$(stat -c '%U' "${wpr}/wp-includes" 2>/dev/null || echo unknown)"
        [[ "${owner}" == "root" ]] && ((wp_locked += 1))
    done < <(_discover_wp_roots "all")

    if (( wp_total == 0 || wp_locked == wp_total )); then
        score=$((score + 6))
        _audit_row "PASS" 6 6 "Khóa quyền ghi WordPress Core" "${wp_locked}/${wp_total} site ở trạng thái root-locked"
    else
        _audit_row "WARN" 0 6 "Khóa quyền ghi WordPress Core" "${wp_locked}/${wp_total} site đã khóa (chạy wp-lock all)"
    fi

    # 11. IPS Scanner Timer (6 pts)
    if [[ -f /etc/systemd/system/acma-ips.timer ]]; then
        score=$((score + 6))
        _audit_row "PASS" 6 6 "Hệ thống quét IPS tự động (30s)" "acma-ips.timer đã được cài đặt"
    else
        _audit_row "WARN" 0 6 "Hệ thống quét IPS tự động (30s)" "Chưa cài đặt acma-ips.timer"
    fi

    # 12. Cloudflare Edge & Origin Protection (6 pts)
    if [[ -f "${ACMA_STATE_DIR}/cf_origin_lock.state" ]] && sec_cf_has_accounts; then
        score=$((score + 6))
        _audit_row "PASS" 6 6 "Cloudflare Edge & Origin Lock" "Đã cấu hình API & khóa cổng 80/443 Origin"
    elif sec_cf_has_accounts; then
        score=$((score + 3))
        _audit_row "WARN" 3 6 "Cloudflare Edge & Origin Lock" "Đã có API credentials, chưa bật cf-origin-lock"
    else
        _audit_row "WARN" 0 6 "Cloudflare Edge & Origin Lock" "Tùy chọn: Chưa cấu hình Cloudflare trong acma.conf"
    fi

    ui_line
    printf '  %sTổng điểm an toàn hệ thống: %d / 100%s\n' "${C_BOLD:-}" "${score}" "${C_RESET:-}"
    ui_line
}
