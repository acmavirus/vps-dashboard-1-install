#!/usr/bin/env bash
# lib/modules/security/ssh_os_harden.sh — SSH hardening, Fail2ban SSH jail, Kernel sysctl, and /etc/hosts C&C sinkhole

[[ -n "${_ACMA_SSH_OS_HARDEN_LOADED:-}" ]] && return 0
readonly _ACMA_SSH_OS_HARDEN_LOADED=1

_has_valid_ssh_authorized_key() {
    local key_file="/root/.ssh/authorized_keys"
    [[ -s "${key_file}" ]] || return 1
    grep -Eq '^(ssh-(rsa|ed25519)|ecdsa-sha2-nistp(256|384|521))[[:space:]]+' "${key_file}"
}

_reload_ssh_service() {
    if ! acma_has_cmd systemctl || [[ ! -d /run/systemd/system ]]; then
        return 0
    fi

    systemctl daemon-reload 2>/dev/null || true
    # Ubuntu 22.04/24.04 may use socket-activated ssh.socket
    if systemctl list-unit-files 2>/dev/null | grep -q '^ssh\.socket'; then
        if systemctl is-active --quiet ssh.socket 2>/dev/null; then
            systemctl restart ssh.socket 2>/dev/null || true
        fi
    fi

    if systemctl list-unit-files 2>/dev/null | grep -q '^ssh\.service'; then
        systemctl reload-or-restart ssh.service 2>/dev/null || true
    elif systemctl list-unit-files 2>/dev/null | grep -q '^sshd\.service'; then
        systemctl reload-or-restart sshd.service 2>/dev/null || true
    fi
}

# Harden SSH daemon safely without locking out the administrator.
# Usage: sec_harden_sshd [target_port] [disable_password_auth: true|false]
sec_harden_sshd() {
    local target_port="${1:-}"
    local disable_pass="${2:-false}"

    if [[ ! -f /etc/ssh/sshd_config ]]; then
        log_warn "Không tìm thấy /etc/ssh/sshd_config, bỏ qua bước gia cố SSH."
        return 0
    fi

    local current_port
    current_port="$(acma_get_ssh_port)"
    if [[ -z "${target_port}" ]]; then
        target_port="${current_port}"
    fi

    if ! is_valid_port_spec "${target_port}" || [[ "${target_port}" == *:* ]]; then
        log_err "Cổng SSH không hợp lệ: ${target_port}"
        return 1
    fi

    if [[ "${disable_pass}" == "true" ]]; then
        if ! _has_valid_ssh_authorized_key; then
            log_err "Từ chối tắt PasswordAuthentication vì /root/.ssh/authorized_keys chưa có khóa công khai hợp lệ (chống khóa SSH)."
            return 1
        fi
    fi

    # Pre-open new SSH port in UFW before changing sshd configuration
    if [[ "${target_port}" != "${current_port}" ]] && acma_has_cmd ufw; then
        ufw allow "${target_port}/tcp" comment 'Acma SSH Port' >/dev/null 2>&1 || true
        log_info "Đã mở trước cổng SSH mới (${target_port}/tcp) trên UFW."
    fi

    mkdir -p /run/sshd /etc/ssh/sshd_config.d
    local dropin_file="/etc/ssh/sshd_config.d/99-acma-hardening.conf"
    local staged
    staged="$(mktemp)"

    {
        printf '# Managed by Acma VPS Manager\n'
        printf 'Port %s\n' "${target_port}"
        printf 'PermitEmptyPasswords no\n'
        printf 'MaxAuthTries 3\n'
        printf 'LoginGraceTime 30\n'
        printf 'X11Forwarding no\n'
        printf 'ClientAliveInterval 300\n'
        printf 'ClientAliveCountMax 2\n'
        if [[ "${disable_pass}" == "true" ]]; then
            printf 'PasswordAuthentication no\n'
            printf 'KbdInteractiveAuthentication no\n'
        fi
    } > "${staged}"

    # Ensure main sshd_config includes sshd_config.d/*.conf
    if ! grep -Eq '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config\.d/\*\.conf' /etc/ssh/sshd_config; then
        local sshd_staged
        sshd_staged="$(mktemp)"
        {
            printf 'Include /etc/ssh/sshd_config.d/*.conf\n'
            cat /etc/ssh/sshd_config
        } > "${sshd_staged}"
        cp -p /etc/ssh/sshd_config "/etc/ssh/sshd_config.bak.$(date +%Y%m%d_%H%M%S)"
        cp -f "${sshd_staged}" /etc/ssh/sshd_config
        rm -f "${sshd_staged}"
    fi

    # Comment out hardcoded Port lines in /etc/ssh/sshd_config if changing port so drop-in takes sole effect
    if [[ "${target_port}" != "${current_port}" ]]; then
        sed -i.bak_port -E 's/^[[:space:]]*(Port[[:space:]]+[0-9]+)/# \1 (managed in 99-acma-hardening.conf)/I' /etc/ssh/sshd_config
    fi

    if acma_has_cmd sshd; then
        if ! tx_apply_verified "${dropin_file}" "${staged}" 0600 sshd -t; then
            rm -f "${staged}"
            return 1
        fi
    else
        tx_apply_verified "${dropin_file}" "${staged}" 0600
    fi
    rm -f "${staged}"

    _reload_ssh_service
    log_ok "Đã gia cố cấu hình SSHD (Port: ${target_port}, DisablePasswordAuth: ${disable_pass})."
    log_security_event "SSH_HARDEN" "-" "-" "port=${target_port},disable_pass=${disable_pass}"
}

# Configure Fail2ban jail dynamically bound to the active SSH port
sec_setup_fail2ban_ssh() {
    if ! acma_has_cmd fail2ban-client && [[ ! -d /etc/fail2ban ]]; then
        log_warn "Fail2ban chưa được cài đặt trên máy chủ, bỏ qua cấu hình jail SSH."
        return 0
    fi

    local tpl="${ACMA_ROOT_DIR}/templates/fail2ban/acma-sshd.local.tpl"
    if [[ ! -f "${tpl}" ]]; then
        log_err "Không tìm thấy template Fail2ban: ${tpl}"
        return 1
    fi

    local ssh_port ignore_ips=""
    ssh_port="$(acma_get_ssh_port)"

    local cur_ssh_ip
    cur_ssh_ip="$(acma_get_current_ssh_ip)"
    [[ -n "${cur_ssh_ip}" ]] && ignore_ips="${cur_ssh_ip}"

    if [[ -f "${ACMA_WHITELIST_FILE}" ]]; then
        local wl_ip
        while IFS= read -r wl_ip || [[ -n "${wl_ip}" ]]; do
            wl_ip="${wl_ip%%#*}"
            wl_ip="${wl_ip#"${wl_ip%%[![:space:]]*}"}"
            wl_ip="${wl_ip%"${wl_ip##*[![:space:]]}"}"
            [[ -n "${wl_ip}" ]] && ignore_ips="${ignore_ips} ${wl_ip}"
        done < "${ACMA_WHITELIST_FILE}"
    fi

    mkdir -p /etc/fail2ban/jail.d
    local jail_target="/etc/fail2ban/jail.d/acma-sshd.local"
    sed -e "s|__SSH_PORT__|${ssh_port}|g" \
        -e "s|__IGNORE_IPS__|${ignore_ips}|g" \
        "${tpl}" > "${jail_target}"
    chmod 0644 "${jail_target}"

    if acma_has_cmd systemctl && [[ -d /run/systemd/system ]]; then
        systemctl enable fail2ban >/dev/null 2>&1 || true
        systemctl restart fail2ban >/dev/null 2>&1 || true
    fi

    log_ok "Đã kích hoạt Fail2ban bảo vệ cổng SSH (${ssh_port})."
    log_security_event "FAIL2BAN_SSH" "-" "-" "port=${ssh_port}"
}

# Apply Kernel & Network sysctl hardening parameters
sec_apply_sysctl_hardening() {
    local tpl="${ACMA_ROOT_DIR}/templates/sysctl/99-acma-hardening.conf"
    if [[ ! -f "${tpl}" ]]; then
        log_err "Không tìm thấy template sysctl: ${tpl}"
        return 1
    fi

    mkdir -p /etc/sysctl.d
    local target="/etc/sysctl.d/99-acma-hardening.conf"
    tx_backup_file "${target}" >/dev/null || true
    cp -f "${tpl}" "${target}"
    chmod 0644 "${target}"

    if acma_has_cmd sysctl; then
        # Ignore read-only /proc/sys keys inside unprivileged containers
        sysctl -e -p "${target}" >/dev/null 2>&1 || true
    fi

    log_ok "Đã áp dụng cấu hình bảo mật Kernel & Network (${target})."
    log_security_event "SYSCTL_HARDEN" "-" "-" "${target}"
}

# Idempotently sinkhole malicious / C&C domains in /etc/hosts
sec_sync_hosts_sinkhole() {
    local hosts_file="${ACMA_HOSTS_FILE}"
    if [[ ! -w "${hosts_file}" ]]; then
        log_warn "Không có quyền ghi ${hosts_file}, bỏ qua bước C&C Sinkhole."
        return 0
    fi

    local src_file="${ACMA_SINKHOLE_FILE}"
    if [[ ! -f "${src_file}" ]]; then
        src_file="${ACMA_ROOT_DIR}/config/sinkhole_domains.conf"
    fi

    local -a domains=()
    if [[ -f "${src_file}" ]]; then
        local d
        while IFS= read -r d || [[ -n "${d}" ]]; do
            d="${d%%#*}"
            d="${d#"${d%%[![:space:]]*}"}"
            d="${d%"${d##*[![:space:]]}"}"
            d="${d,,}"
            if is_valid_domain "${d}"; then
                domains+=("${d}")
            fi
        done < "${src_file}"
    else
        domains=("lo61.xyz" "51la.lo61.xyz")
    fi

    if (( ${#domains[@]} == 0 )); then
        log_info "Danh sách sinkhole trống, không cần cập nhật ${hosts_file}."
        return 0
    fi

    local tmp_hosts
    tmp_hosts="$(mktemp)"

    # Strip existing managed block, then append fresh block (safe for bind-mounted /etc/hosts via cat redirect)
    awk '
        /^# BEGIN ACMA SINKHOLE$/ { skip=1; next }
        /^# END ACMA SINKHOLE$/   { skip=0; next }
        !skip { print }
    ' "${hosts_file}" > "${tmp_hosts}"

    {
        printf '# BEGIN ACMA SINKHOLE\n'
        local dom
        for dom in "${domains[@]}"; do
            printf '127.0.0.1 %s\n' "${dom}"
        done
        printf '# END ACMA SINKHOLE\n'
    } >> "${tmp_hosts}"

    cp -p "${hosts_file}" "${ACMA_STATE_DIR}/hosts.bak.$(date +%Y%m%d_%H%M%S)" 2>/dev/null || true
    cat "${tmp_hosts}" > "${hosts_file}"
    rm -f "${tmp_hosts}"

    log_ok "Đã cập nhật C&C Sinkhole trong ${hosts_file} (${#domains[@]} tên miền bị cô lập)."
    log_security_event "HOSTS_SINKHOLE" "-" "-" "count=${#domains[@]}"
}
