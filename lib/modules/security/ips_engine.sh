#!/usr/bin/env bash
# lib/modules/security/ips_engine.sh — Incremental Nginx log IPS, dual-layer IP ban/unban, and flood detection

[[ -n "${_ACMA_IPS_ENGINE_LOADED:-}" ]] && return 0
readonly _ACMA_IPS_ENGINE_LOADED=1

_ufw_is_ip_banned() {
    local ip="$1"
    acma_has_cmd ufw || return 1
    ufw status 2>/dev/null | grep -Fq "${ip}" && \
    ufw status 2>/dev/null | grep -E "DENY.*${ip//./\\.}" >/dev/null 2>&1
}

# Dual-layer IP Ban (UFW + Cloudflare Zone Access Rule)
# Usage: sec_ban_ip <ip> [domain] [reason]
sec_ban_ip() {
    local ip="${1:-}"
    local domain="${2:--}"
    local reason="${3:-Manual Ban}"

    ip="${ip#"${ip%%[![:space:]]*}"}"
    ip="${ip%"${ip##*[![:space:]]}"}"

    if ! is_valid_ip "${ip}"; then
        log_err "Địa chỉ IP không hợp lệ: '${ip}'"
        return 1
    fi

    if is_protected_ip "${ip}"; then
        log_warn "Bỏ qua chặn IP được bảo vệ (RFC1918 / SSH hiện tại / Whitelist / Cloudflare): ${ip}"
        return 1
    fi

    local ufw_state="skipped"
    if acma_has_cmd ufw; then
        if _ufw_is_ip_banned "${ip}"; then
            ufw_state="already-banned"
        else
            if is_valid_ipv6 "${ip}"; then
                if ufw deny from "${ip}" to any comment 'Acma IPS Ban' >/dev/null 2>&1; then
                    ufw_state="banned"
                else
                    ufw_state="failed"
                fi
            else
                if ufw insert 1 deny from "${ip}" to any comment 'Acma IPS Ban' >/dev/null 2>&1; then
                    ufw_state="banned"
                else
                    ufw_state="failed"
                fi
            fi
        fi
    fi

    local cf_state="skipped"
    if sec_cf_has_accounts; then
        if sec_cf_ban_ip "${ip}" "${domain}"; then
            cf_state="blocked"
        else
            cf_state="not-matched"
        fi
    fi

    log_ok "Chặn IP ${ip} (Domain: ${domain}) -> UFW: ${ufw_state}, Cloudflare: ${cf_state}"
    log_security_event "IP_BAN" "${ip}" "${domain}" "ufw=${ufw_state},cf=${cf_state},reason=${reason}"

    local host_name
    host_name="$(hostname 2>/dev/null || echo VPS)"
    notify_telegram "ban_${ip}" 60 "$(printf '[Security Ban] Host: %s\nIP: %s\nDomain: %s\nUFW: %s | Cloudflare: %s\nReason: %s' \
        "${host_name}" "${ip}" "${domain}" "${ufw_state}" "${cf_state}" "${reason}")"
}

# Dual-layer IP Unban (UFW + all Cloudflare active zones)
sec_unban_ip() {
    local ip="${1:-}"
    ip="${ip#"${ip%%[![:space:]]*}"}"
    ip="${ip%"${ip##*[![:space:]]}"}"

    if ! is_valid_ip "${ip}"; then
        log_err "Địa chỉ IP không hợp lệ: '${ip}'"
        return 1
    fi

    local ufw_msg="skipped"
    if acma_has_cmd ufw; then
        if ufw delete deny from "${ip}" to any >/dev/null 2>&1 || ufw delete deny from "${ip}" >/dev/null 2>&1; then
            ufw_msg="removed"
        else
            ufw_msg="not-found"
        fi
    fi

    local cf_removed="0"
    if sec_cf_has_accounts; then
        cf_removed="$(sec_cf_unban_ip "${ip}")"
    fi

    log_ok "Gỡ chặn IP ${ip} -> UFW: ${ufw_msg}, Cloudflare rules đã xóa: ${cf_removed}"
    log_security_event "IP_UNBAN" "${ip}" "-" "ufw=${ufw_msg},cf_removed=${cf_removed}"
}

sec_list_banned_ips() {
    ui_section_title "Danh sách IP đang bị chặn trên UFW"
    if acma_has_cmd ufw; then
        ufw status numbered 2>/dev/null | grep -E 'DENY' || printf '  (Chưa có IP nào bị chặn trên UFW)\n'
    else
        log_warn "UFW chưa được cài đặt."
    fi

    ui_section_title "Nhật ký sự kiện bảo mật gần đây (${ACMA_SEC_LOG})"
    if [[ -f "${ACMA_SEC_LOG}" ]]; then
        tail -n 20 "${ACMA_SEC_LOG}"
    else
        printf '  (Chưa có bản ghi sự kiện bảo mật)\n'
    fi
}

_ips_get_saved_offset() {
    local file_path="$1"
    [[ -f "${ACMA_IPS_OFFSET_FILE}" ]] || return 1
    awk -F'\t' -v p="${file_path}" '$1 == p { print $2 "\t" $3; exit }' "${ACMA_IPS_OFFSET_FILE}"
}

_ips_save_offset() {
    local file_path="$1"
    local inode="$2"
    local offset="$3"

    mkdir -p "${ACMA_STATE_DIR}"
    local tmp
    tmp="$(mktemp)"
    if [[ -f "${ACMA_IPS_OFFSET_FILE}" ]]; then
        awk -F'\t' -v p="${file_path}" '$1 != p { print }' "${ACMA_IPS_OFFSET_FILE}" > "${tmp}"
    fi
    printf '%s\t%s\t%s\n' "${file_path}" "${inode}" "${offset}" >> "${tmp}"
    mv -f "${tmp}" "${ACMA_IPS_OFFSET_FILE}"
}

# Incremental scan across Nginx access logs (invoked every 30s by acma-ips.timer)
sec_ips_scan_once() {
    acma_ensure_dirs

    # Acquire non-blocking lock so overlapping scans never collide
    local lock_file="${ACMA_STATE_DIR}/ips_scan.lock"
    if acma_has_cmd flock; then
        exec 9>"${lock_file}"
        flock -n 9 || return 0
    fi

    [[ -d "${ACMA_NGINX_LOG_DIR}" ]] || return 0

    local pattern_src="${ACMA_PROBE_FILE}"
    [[ -f "${pattern_src}" ]] || pattern_src="${ACMA_ROOT_DIR}/config/probe_patterns.conf"
    [[ -f "${pattern_src}" ]] || return 0

    # Clean pattern file for awk
    local clean_patterns
    clean_patterns="$(mktemp)"
    awk '
        {
            sub(/#.*/, "")
            gsub(/^[[:space:]]+|[[:space:]]+$/, "")
            if (length($0) > 0) print tolower($0)
        }
    ' "${pattern_src}" > "${clean_patterns}"

    local -a log_files=()
    [[ -f "${ACMA_NGINX_LOG_DIR}/access.log" ]] && log_files+=("${ACMA_NGINX_LOG_DIR}/access.log")
    [[ -f "${ACMA_NGINX_LOG_DIR}/default_access.log" ]] && log_files+=("${ACMA_NGINX_LOG_DIR}/default_access.log")

    local lf
    for lf in "${ACMA_NGINX_LOG_DIR}"/*_access.log; do
        [[ -f "${lf}" ]] || continue
        [[ "$(basename "${lf}")" == "default_access.log" ]] && continue
        log_files+=("${lf}")
    done

    local threshold="${IPS_BAN_THRESHOLD:-1}"
    [[ "${threshold}" =~ ^[1-9][0-9]*$ ]] || threshold=1

    local log_path inode size saved saved_inode saved_offset domain base_name scan_out
    for log_path in "${log_files[@]}"; do
        inode="$(stat -c '%i' "${log_path}" 2>/dev/null || echo 0)"
        size="$(stat -c '%s' "${log_path}" 2>/dev/null || echo 0)"

        if saved="$(_ips_get_saved_offset "${log_path}")" && [[ -n "${saved}" ]]; then
            IFS=$'\t' read -r saved_inode saved_offset <<< "${saved}"
            if [[ "${inode}" != "${saved_inode}" ]] || (( size < saved_offset )); then
                # Log was rotated
                saved_offset=0
            fi
        else
            # First time seeing this log file: start at EOF unless IPS_SCAN_FROM_START=1 (used in tests/manual audit)
            if [[ "${IPS_SCAN_FROM_START:-0}" == "1" ]]; then
                saved_offset=0
            else
                _ips_save_offset "${log_path}" "${inode}" "${size}"
                continue
            fi
        fi

        if (( size == saved_offset )); then
            continue
        fi

        base_name="$(basename "${log_path}")"
        if [[ "${base_name}" == "access.log" || "${base_name}" == "default_access.log" ]]; then
            domain="Default Server"
        else
            domain="${base_name%_access.log}"
        fi

        scan_out="$(mktemp)"
        tail -c +"$((saved_offset + 1))" "${log_path}" 2>/dev/null | \
        awk -v pat_file="${clean_patterns}" -v thresh="${threshold}" '
            BEGIN {
                np = 0
                while ((getline p < pat_file) > 0) {
                    if (length(p) > 0) pats[++np] = p
                }
                close(pat_file)
                total_req = 0
                uniq_ips = 0
            }
            {
                ip = $1
                if (ip == "" || ip == "-") next

                q1 = index($0, "\"")
                if (q1 == 0) next
                rest = substr($0, q1 + 1)
                q2 = index(rest, "\"")
                if (q2 == 0) next
                req = substr(rest, 1, q2 - 1)

                n = split(req, rparts, " ")
                if (n < 2) next
                uri = rparts[2]
                uri_low = tolower(uri)

                total_req++
                if (!(ip in seen_ip)) {
                    seen_ip[ip] = 1
                    uniq_ips++
                }

                for (i = 1; i <= np; i++) {
                    if (index(uri_low, pats[i]) > 0) {
                        hits[ip]++
                        if (!(ip in sample_uri)) sample_uri[ip] = uri
                        break
                    }
                }
            }
            END {
                printf "STATS\t%d\t%d\n", total_req, uniq_ips
                for (ip in hits) {
                    if (hits[ip] >= thresh) {
                        printf "OFFENDER\t%s\t%d\t%s\n", ip, hits[ip], sample_uri[ip]
                    }
                }
            }
        ' > "${scan_out}"

        _ips_save_offset "${log_path}" "${inode}" "${size}"

        local rec_type f1 f2 f3
        while IFS=$'\t' read -r rec_type f1 f2 f3; do
            if [[ "${rec_type}" == "STATS" ]]; then
                local total_r="${f1:-0}"
                local uniq_r="${f2:-0}"
                if (( total_r >= IPS_SPAM_MED_REQ )); then
                    if (( uniq_r * 2 > total_r || total_r >= IPS_SPAM_HIGH_REQ )); then
                        local sev="MEDIUM"
                        (( total_r >= IPS_SPAM_HIGH_REQ )) && sev="HIGH"
                        (( total_r >= IPS_SPAM_CRIT_REQ )) && sev="CRITICAL"
                        log_security_event "HTTP_FLOOD_ALERT" "-" "${domain}" "severity=${sev},requests_30s=${total_r},unique_ips=${uniq_r}"
                        notify_telegram "flood_${domain}" "${IPS_ALERT_COOLDOWN_SEC}" \
                            "$(printf '[HTTP Flood %s] Domain: %s\nRequests (30s): %s | Unique IPs: %s' "${sev}" "${domain}" "${total_r}" "${uniq_r}")"
                    fi
                fi
            elif [[ "${rec_type}" == "OFFENDER" && "${IPS_AUTO_BAN}" == "true" ]]; then
                local bad_ip="${f1}"
                local hit_cnt="${f2}"
                local bad_uri="${f3}"
                if is_valid_ip "${bad_ip}" && ! is_protected_ip "${bad_ip}"; then
                    sec_ban_ip "${bad_ip}" "${domain}" "IPS Probe (${hit_cnt} hits): ${bad_uri}" || true
                fi
            fi
        done < "${scan_out}"

        rm -f "${scan_out}"
    done

    rm -f "${clean_patterns}"
}

sec_ips_install_timers() {
    if ! acma_has_cmd systemctl || [[ ! -d /etc/systemd/system ]]; then
        log_warn "Systemd không khả dụng trên môi trường này, bỏ qua cài đặt systemd timers."
        return 0
    fi

    local unit
    for unit in acma-ips.service acma-ips.timer acma-cf-sync.service acma-cf-sync.timer; do
        if [[ -f "${ACMA_ROOT_DIR}/templates/systemd/${unit}" ]]; then
            cp -f "${ACMA_ROOT_DIR}/templates/systemd/${unit}" "/etc/systemd/system/${unit}"
            chmod 0644 "/etc/systemd/system/${unit}"
        fi
    done

    if [[ -d /run/systemd/system ]]; then
        systemctl daemon-reload
        systemctl enable --now acma-ips.timer >/dev/null 2>&1 || true
        systemctl enable --now acma-cf-sync.timer >/dev/null 2>&1 || true
        log_ok "Đã kích hoạt bộ đếm systemd: acma-ips.timer (30s) & acma-cf-sync.timer (weekly)."
    else
        log_info "Đã sao chép unit files vào /etc/systemd/system (systemd daemon không chạy trong container)."
    fi
}

sec_ips_disable_timers() {
    if acma_has_cmd systemctl && [[ -d /run/systemd/system ]]; then
        systemctl disable --now acma-ips.timer >/dev/null 2>&1 || true
        log_warn "Đã tạm dừng bộ đếm quét tự động acma-ips.timer."
    fi
}
