#!/usr/bin/env bash
# lib/modules/security/firewall_ufw.sh — UFW firewall management with SSH anti-lockout & socket listing

[[ -n "${_ACMA_FIREWALL_UFW_LOADED:-}" ]] && return 0
readonly _ACMA_FIREWALL_UFW_LOADED=1

# Display listening TCP/UDP sockets mapped to process names & PIDs
sec_list_listening_ports() {
    ui_section_title "Danh sách cổng đang lắng nghe (ss -tlnup)"
    if ! acma_has_cmd ss; then
        log_warn "Không tìm thấy công cụ 'ss' (iproute2)."
        return 0
    fi

    printf '%-6s %-26s %-8s %-24s\n' "PROTO" "LOCAL ADDRESS" "PORT" "PROCESS (PID)"
    ui_line

    ss -tlnupH 2>/dev/null | awk '
    {
        proto = $1
        local_addr = $5
        n = split(local_addr, parts, ":")
        port = parts[n]
        addr = substr(local_addr, 1, length(local_addr) - length(port) - 1)
        sub(/%.*/, "", addr)

        proc = "-"
        if (match($0, /users:\(\("[^"]+",pid=[0-9]+/)) {
            s = substr($0, RSTART, RLENGTH)
            sub(/users:\(\("/, "", s)
            sub(/",pid=/, " (", s)
            proc = s ")"
        }
        key = proto "|" addr "|" port
        if (!(key in seen)) {
            seen[key] = 1
            printf "%-6s %-26s %-8s %-24s\n", proto, addr, port, proc
        }
    }'
}

sec_ufw_status() {
    ui_section_title "Trạng thái Tường lửa UFW"
    if ! acma_has_cmd ufw; then
        log_warn "UFW chưa được cài đặt trên máy chủ."
        sec_list_listening_ports
        return 0
    fi

    ufw status verbose 2>/dev/null || true
    printf '\n'
    ufw status numbered 2>/dev/null || true
    sec_list_listening_ports
}

# Enable UFW safely after guaranteeing active SSH port is allowed
sec_ufw_enable_safe() {
    if ! acma_has_cmd ufw; then
        log_warn "UFW chưa được cài đặt trên máy chủ."
        return 1
    fi

    local ssh_port
    ssh_port="$(acma_get_ssh_port)"

    ufw default deny incoming >/dev/null 2>&1 || true
    ufw default allow outgoing >/dev/null 2>&1 || true
    ufw allow "${ssh_port}/tcp" comment 'Acma SSH Guard' >/dev/null 2>&1 || true

    # Allow HTTP/HTTPS if no explicit 80/443 rules exist yet so live sites do not drop unexpectedly
    if ! ufw status 2>/dev/null | grep -Eq '(^|[[:space:]])(80|443)(/tcp)?([[:space:]]|$)'; then
        ufw allow 80/tcp comment 'HTTP Web' >/dev/null 2>&1 || true
        ufw allow 443/tcp comment 'HTTPS Web' >/dev/null 2>&1 || true
    fi

    if ufw --force enable >/dev/null 2>&1; then
        log_ok "Đã bật tường lửa UFW an toàn (đã bảo vệ cổng SSH ${ssh_port}/tcp)."
        log_security_event "UFW_ENABLE" "-" "-" "ssh_port=${ssh_port}"
    else
        log_err "Không thể kích hoạt UFW (kiểm tra quyền kernel netfilter/iptables)."
        return 1
    fi
}

sec_ufw_disable() {
    if ! acma_has_cmd ufw; then
        log_err "UFW chưa được cài đặt."
        return 1
    fi
    ufw disable >/dev/null 2>&1
    log_warn "Đã tắt tường lửa UFW."
    log_security_event "UFW_DISABLE" "-" "-" "disabled"
}

# Add validated port rule: sec_ufw_add_rule <allow|deny> <port_spec> [tcp|udp|all] [comment]
sec_ufw_add_rule() {
    local action="${1,,}"
    local port_spec="${2:-}"
    local proto="${3:-tcp}"
    local comment="${4:-Acma Rule}"
    proto="${proto,,}"

    if [[ "${action}" != "allow" && "${action}" != "deny" ]]; then
        log_err "Action không hợp lệ '${action}' (chỉ chấp nhận allow hoặc deny)."
        return 1
    fi

    if ! is_valid_port_spec "${port_spec}"; then
        log_err "Định dạng cổng không hợp lệ '${port_spec}' (ví dụ hợp lệ: 443 hoặc 8000:8010)."
        return 1
    fi

    local ssh_port
    ssh_port="$(acma_get_ssh_port)"
    if [[ "${action}" == "deny" && "${port_spec}" == "${ssh_port}" ]]; then
        log_err "Từ chối chặn cổng SSH đang hoạt động (${ssh_port}) để tránh mất kết nối."
        return 1
    fi

    local rule_target="${port_spec}"
    case "${proto}" in
        tcp|udp) rule_target="${port_spec}/${proto}" ;;
        all|"")  rule_target="${port_spec}" ;;
        *)
            log_err "Protocol không hợp lệ '${proto}' (chỉ chấp nhận tcp, udp, hoặc all)."
            return 1
            ;;
    esac

    if ! acma_has_cmd ufw; then
        log_err "UFW chưa được cài đặt."
        return 1
    fi

    ufw "${action}" "${rule_target}" comment "${comment}"
    log_ok "Đã thêm rule UFW: ${action} ${rule_target}."
    log_security_event "UFW_RULE_ADD" "-" "-" "${action} ${rule_target}"
}

# Delete numbered UFW rule while preventing deletion of active SSH allow rule
sec_ufw_delete_rule() {
    local idx="${1:-}"
    if [[ ! "${idx}" =~ ^[1-9][0-9]*$ ]]; then
        log_err "Chỉ mục rule không hợp lệ: '${idx}' (phải là số nguyên dương)."
        return 1
    fi

    if ! acma_has_cmd ufw; then
        log_err "UFW chưa được cài đặt."
        return 1
    fi

    local ssh_port rule_line
    ssh_port="$(acma_get_ssh_port)"
    rule_line="$(ufw status numbered 2>/dev/null | grep -E "^\[[[:space:]]*${idx}\]" || true)"
    if [[ -z "${rule_line}" ]]; then
        log_err "Không tìm thấy rule UFW ở vị trí [${idx}]."
        return 1
    fi

    if echo "${rule_line}" | grep -Eq "(^|[[:space:]])${ssh_port}(/tcp)?[[:space:]]+ALLOW"; then
        log_err "Từ chối xóa rule [${idx}] vì đây là rule bảo vệ cổng SSH hiện tại (${ssh_port})."
        return 1
    fi

    ufw --force delete "${idx}"
    log_ok "Đã xóa rule UFW [${idx}]: ${rule_line}"
    log_security_event "UFW_RULE_DEL" "-" "-" "index=${idx}"
}
