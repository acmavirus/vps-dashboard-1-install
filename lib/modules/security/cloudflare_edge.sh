#!/usr/bin/env bash
# lib/modules/security/cloudflare_edge.sh — Multi-account Cloudflare API v4 (IP Ban/Unban, Origin Lock, WAF Sync)

[[ -n "${_ACMA_CF_EDGE_LOADED:-}" ]] && return 0
readonly _ACMA_CF_EDGE_LOADED=1

readonly CF_API_BASE="https://api.cloudflare.com/client/v4"

# Populate global arrays _CF_TYPES, _CF_AUTH1, _CF_AUTH2, _CF_LABELS from config
_cf_load_accounts() {
    _CF_TYPES=()
    _CF_AUTH1=()
    _CF_AUTH2=()
    _CF_LABELS=()

    local seen="|"
    _cf_add_acc() {
        local t="$1" a1="$2" a2="$3" lbl="$4"
        local sig="${t}:${a1}:${a2}"
        [[ "${seen}" == *"|${sig}|"* ]] && return 0
        seen="${seen}${sig}|"
        _CF_TYPES+=("${t}")
        _CF_AUTH1+=("${a1}")
        _CF_AUTH2+=("${a2}")
        _CF_LABELS+=("${lbl}")
    }

    if [[ -n "${CF_TOKEN:-}" ]]; then
        _cf_add_acc "token" "${CF_TOKEN}" "" "default-token"
    elif [[ -n "${CF_EMAIL:-}" && -n "${CF_KEY:-}" ]]; then
        _cf_add_acc "key" "${CF_EMAIL}" "${CF_KEY}" "${CF_EMAIL}"
    fi

    local i tok em key
    for i in 1 2 3 4 5; do
        tok="CF_TOKEN_${i}"
        em="CF_EMAIL_${i}"
        key="CF_KEY_${i}"
        if [[ -n "${!tok:-}" ]]; then
            _cf_add_acc "token" "${!tok}" "" "account-${i}-token"
        elif [[ -n "${!em:-}" && -n "${!key:-}" ]]; then
            _cf_add_acc "key" "${!em}" "${!key}" "${!em}"
        fi
    done
}

sec_cf_has_accounts() {
    _cf_load_accounts
    (( ${#_CF_TYPES[@]} > 0 ))
}

# Perform Cloudflare API call without exposing API keys in process arguments (`ps aux`)
# Usage: _cf_api_call <acc_idx> <METHOD> <endpoint_path> [json_payload]
_cf_api_call() {
    local idx="$1"
    local method="$2"
    local path="$3"
    local payload="${4:-}"

    local cfg_file
    cfg_file="$(mktemp)"
    chmod 0600 "${cfg_file}"

    {
        printf 'header = "Content-Type: application/json"\n'
        if [[ "${_CF_TYPES[$idx]}" == "token" ]]; then
            printf 'header = "Authorization: Bearer %s"\n' "${_CF_AUTH1[$idx]}"
        else
            printf 'header = "X-Auth-Email: %s"\n' "${_CF_AUTH1[$idx]}"
            printf 'header = "X-Auth-Key: %s"\n' "${_CF_AUTH2[$idx]}"
        fi
    } > "${cfg_file}"

    local resp=""
    if [[ -n "${payload}" ]]; then
        resp="$(curl -sS --max-time 12 -X "${method}" "${CF_API_BASE}${path}" -K "${cfg_file}" --data "${payload}" 2>/dev/null || true)"
    else
        resp="$(curl -sS --max-time 12 -X "${method}" "${CF_API_BASE}${path}" -K "${cfg_file}" 2>/dev/null || true)"
    fi

    rm -f "${cfg_file}"
    printf '%s' "${resp}"
}

# Print active zones across all configured accounts as tab-separated: zone_id \t zone_name \t acc_idx \t label
_cf_enum_active_zones() {
    _cf_load_accounts
    (( ${#_CF_TYPES[@]} > 0 )) || return 1
    acma_has_cmd jq || { log_err "Thiếu công cụ 'jq' để xử lý phản hồi Cloudflare API."; return 1; }

    local seen_zones="|"
    local i resp line zid zname
    for (( i = 0; i < ${#_CF_TYPES[@]}; i++ )); do
        resp="$(_cf_api_call "${i}" "GET" "/zones?per_page=50&status=active")"
        [[ -n "${resp}" ]] || continue
        if [[ "$(jq -r '.success // false' <<< "${resp}" 2>/dev/null)" == "true" ]]; then
            while IFS=$'\t' read -r zid zname; do
                [[ -n "${zid}" ]] || continue
                [[ "${seen_zones}" == *"|${zid}|"* ]] && continue
                seen_zones="${seen_zones}${zid}|"
                printf '%s\t%s\t%s\t%s\n' "${zid}" "${zname}" "${i}" "${_CF_LABELS[$i]}"
            done < <(jq -r '.result[]? | "\(.id)\t\(.name)"' <<< "${resp}")
        fi
    done
}

sec_cf_list_zones() {
    ui_section_title "Danh sách Cloudflare Active Zones"
    if ! sec_cf_has_accounts; then
        log_warn "Chưa cấu hình tài khoản Cloudflare trong ${ACMA_CONF_FILE}."
        return 1
    fi

    printf '%-34s %-28s %-24s\n' "ZONE ID" "DOMAIN" "ACCOUNT"
    ui_line
    local count=0 zid zname idx lbl
    while IFS=$'\t' read -r zid zname idx lbl; do
        printf '%-34s %-28s %-24s\n' "${zid}" "${zname}" "${lbl}"
        ((count += 1))
    done < <(_cf_enum_active_zones)
    log_info "Tổng số active zones: ${count}"
}

# Strip subdomains iteratively from left to right to find matching Cloudflare Zone ID & account index
# Prints: zone_id \t zone_name \t acc_idx
_cf_find_zone_for_domain() {
    local domain="${1,,}"
    domain="${domain#"${domain%%[![:space:]]*}"}"
    domain="${domain%"${domain##*[![:space:]]}"}"
    is_valid_domain "${domain}" || return 1

    _cf_load_accounts
    (( ${#_CF_TYPES[@]} > 0 )) || return 1

    local candidate="${domain}"
    local i resp zid zname
    while [[ "${candidate}" == *.* ]]; do
        for (( i = 0; i < ${#_CF_TYPES[@]}; i++ )); do
            resp="$(_cf_api_call "${i}" "GET" "/zones?name=${candidate}&status=active")"
            if [[ "$(jq -r '.success // false' <<< "${resp}" 2>/dev/null)" == "true" ]]; then
                zid="$(jq -r '.result[0].id // empty' <<< "${resp}")"
                zname="$(jq -r '.result[0].name // empty' <<< "${resp}")"
                if [[ -n "${zid}" ]]; then
                    printf '%s\t%s\t%s\n' "${zid}" "${zname}" "${i}"
                    return 0
                fi
            fi
        done
        candidate="${candidate#*.}"
    done

    return 1
}

_cf_ban_ip_on_zone() {
    local ip="$1"
    local zone_id="$2"
    local zone_name="$3"
    local acc_idx="$4"
    local note_domain="${5:-${zone_name}}"

    local payload resp ok err_code err_msg
    payload="$(jq -nc --arg ip "${ip}" --arg note "Auto-ban by Acma VPS IPS on ${note_domain}" \
        '{mode: "block", configuration: {target: "ip", value: $ip}, notes: $note}')"

    resp="$(_cf_api_call "${acc_idx}" "POST" "/zones/${zone_id}/firewall/access_rules/rules" "${payload}")"
    ok="$(jq -r '.success // false' <<< "${resp}" 2>/dev/null)"
    if [[ "${ok}" == "true" ]]; then
        return 0
    fi

    err_code="$(jq -r '.errors[0].code // 0' <<< "${resp}" 2>/dev/null)"
    err_msg="$(jq -r '.errors[0].message // ""' <<< "${resp}" 2>/dev/null)"
    if [[ "${err_code}" == "10001" ]] || [[ "${err_msg,,}" == *"already exists"* ]] || [[ "${err_msg,,}" == *"duplicate"* ]]; then
        return 0
    fi

    return 1
}

# Ban IP on Cloudflare (for a specific domain's zone, or across "all" active zones)
sec_cf_ban_ip() {
    local ip="$1"
    local domain="${2:-all}"

    sec_cf_has_accounts || return 1
    acma_has_cmd jq || return 1

    if [[ -n "${domain}" && "${domain}" != "all" && "${domain}" != "-" && "${domain}" != "Default Server" ]]; then
        local match zid zname idx
        if match="$(_cf_find_zone_for_domain "${domain}")"; then
            IFS=$'\t' read -r zid zname idx <<< "${match}"
            if _cf_ban_ip_on_zone "${ip}" "${zid}" "${zname}" "${idx}" "${domain}"; then
                return 0
            fi
        fi
        return 1
    fi

    # Ban across all active zones
    local banned=0 zid zname idx lbl
    while IFS=$'\t' read -r zid zname idx lbl; do
        if _cf_ban_ip_on_zone "${ip}" "${zid}" "${zname}" "${idx}" "${zname}"; then
            ((banned += 1))
        fi
    done < <(_cf_enum_active_zones)

    (( banned > 0 ))
}

# Remove IP block rules across all active zones of all configured accounts
sec_cf_unban_ip() {
    local ip="$1"
    sec_cf_has_accounts || { printf '0'; return 0; }
    acma_has_cmd jq || { printf '0'; return 0; }

    local removed=0 zid zname idx lbl resp rule_id del_resp
    while IFS=$'\t' read -r zid zname idx lbl; do
        resp="$(_cf_api_call "${idx}" "GET" "/zones/${zid}/firewall/access_rules/rules?configuration.target=ip&configuration.value=${ip}")"
        if [[ "$(jq -r '.success // false' <<< "${resp}" 2>/dev/null)" == "true" ]]; then
            while IFS= read -r rule_id; do
                [[ -n "${rule_id}" ]] || continue
                del_resp="$(_cf_api_call "${idx}" "DELETE" "/zones/${zid}/firewall/access_rules/rules/${rule_id}")"
                if [[ "$(jq -r '.success // false' <<< "${del_resp}" 2>/dev/null)" == "true" ]]; then
                    ((removed += 1))
                fi
            done < <(jq -r '.result[]?.id' <<< "${resp}")
        fi
    done < <(_cf_enum_active_zones)

    printf '%d' "${removed}"
}

# Fetch and CIDR-validate official Cloudflare IPv4 & IPv6 lists
sec_cf_fetch_ip_ranges() {
    acma_ensure_dirs
    local tmp_v4 tmp_v6 line v4_count=0 v6_count=0
    tmp_v4="$(mktemp)"
    tmp_v6="$(mktemp)"

    if ! curl -fsSL --max-time 10 "https://www.cloudflare.com/ips-v4" -o "${tmp_v4}" 2>/dev/null || \
       ! curl -fsSL --max-time 10 "https://www.cloudflare.com/ips-v6" -o "${tmp_v6}" 2>/dev/null; then
        rm -f "${tmp_v4}" "${tmp_v6}"
        log_err "Không thể tải danh sách IP chính thức từ cloudflare.com."
        return 1
    fi

    local clean_v4 clean_v6
    clean_v4="$(mktemp)"
    clean_v6="$(mktemp)"

    while IFS= read -r line || [[ -n "${line}" ]]; do
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -z "${line}" ]] && continue
        if is_valid_cidr "${line}"; then
            printf '%s\n' "${line}" >> "${clean_v4}"
            ((v4_count += 1))
        fi
    done < "${tmp_v4}"

    while IFS= read -r line || [[ -n "${line}" ]]; do
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -z "${line}" ]] && continue
        if is_valid_cidr "${line}"; then
            printf '%s\n' "${line}" >> "${clean_v6}"
            ((v6_count += 1))
        fi
    done < "${tmp_v6}"

    rm -f "${tmp_v4}" "${tmp_v6}"

    if (( v4_count < 5 || v6_count < 3 )); then
        rm -f "${clean_v4}" "${clean_v6}"
        log_err "Danh sách IP Cloudflare tải về không hợp lệ (IPv4: ${v4_count}, IPv6: ${v6_count})."
        return 1
    fi

    mv -f "${clean_v4}" "${ACMA_CF_IPV4_CACHE}"
    mv -f "${clean_v6}" "${ACMA_CF_IPV6_CACHE}"
    chmod 0644 "${ACMA_CF_IPV4_CACHE}" "${ACMA_CF_IPV6_CACHE}"
    log_ok "Đã cập nhật danh sách IP Cloudflare (${v4_count} dải IPv4, ${v6_count} dải IPv6)."
}

_ufw_delete_web_port_rules() {
    local idx
    while true; do
        idx="$(ufw status numbered 2>/dev/null | awk '
            /\[[[:space:]]*[0-9]+\]/ && /(^|[[:space:]])(80|443|80,443)(\/tcp)?([[:space:]]|$)/ {
                match($0, /\[[[:space:]]*[0-9]+\]/)
                s = substr($0, RSTART + 1, RLENGTH - 2)
                gsub(/[[:space:]]/, "", s)
                print s
                exit
            }' || true)"
        [[ -n "${idx}" ]] || break
        ufw --force delete "${idx}" >/dev/null 2>&1 || break
    done
}

# Lock ports 80 & 443 in UFW exclusively to Cloudflare IPs + enable Nginx real_ip
sec_cf_origin_lock() {
    if ! acma_has_cmd ufw; then
        log_err "UFW chưa được cài đặt trên máy chủ."
        return 1
    fi

    sec_cf_fetch_ip_ranges || return 1

    # Guarantee SSH port remains allowed before modifying UFW
    local ssh_port
    ssh_port="$(acma_get_ssh_port)"
    ufw allow "${ssh_port}/tcp" comment 'Acma SSH Guard' >/dev/null 2>&1 || true

    log_info "Đang làm mới các rule cổng 80/443 trên UFW (chỉ cho phép Cloudflare Edge)..."
    _ufw_delete_web_port_rules

    local cidr
    while IFS= read -r cidr; do
        [[ -n "${cidr}" ]] || continue
        ufw allow proto tcp from "${cidr}" to any port 80,443 comment 'Cloudflare Origin Lock' >/dev/null 2>&1 || true
    done < "${ACMA_CF_IPV4_CACHE}"

    while IFS= read -r cidr; do
        [[ -n "${cidr}" ]] || continue
        ufw allow proto tcp from "${cidr}" to any port 80,443 comment 'Cloudflare Origin Lock' >/dev/null 2>&1 || true
    done < "${ACMA_CF_IPV6_CACHE}"

    ufw deny 80/tcp comment 'Block Direct HTTP' >/dev/null 2>&1 || true
    ufw deny 443/tcp comment 'Block Direct HTTPS' >/dev/null 2>&1 || true
    ufw reload >/dev/null 2>&1 || true

    printf 'enabled\n' > "${ACMA_STATE_DIR}/cf_origin_lock.state"
    sec_nginx_update_cloudflare_realip || true

    log_ok "Đã khóa cổng 80/443 chỉ nhận lưu lượng từ Cloudflare và cập nhật Nginx Real-IP."
    log_security_event "CF_ORIGIN_LOCK" "-" "-" "enabled"
}

sec_cf_origin_unlock() {
    if ! acma_has_cmd ufw; then
        log_err "UFW chưa được cài đặt."
        return 1
    fi

    _ufw_delete_web_port_rules
    ufw allow 80/tcp comment 'HTTP Web' >/dev/null 2>&1 || true
    ufw allow 443/tcp comment 'HTTPS Web' >/dev/null 2>&1 || true
    ufw reload >/dev/null 2>&1 || true

    rm -f "${ACMA_STATE_DIR}/cf_origin_lock.state"
    log_ok "Đã gỡ Cloudflare Origin Lock, mở lại cổng 80/443 trực tiếp."
    log_security_event "CF_ORIGIN_UNLOCK" "-" "-" "disabled"
}

sec_cf_refresh_ips() {
    if [[ -f "${ACMA_STATE_DIR}/cf_origin_lock.state" ]]; then
        sec_cf_origin_lock
    else
        if sec_cf_fetch_ip_ranges; then
            sec_nginx_update_cloudflare_realip || true
        fi
    fi
}

_cf_get_or_create_ruleset() {
    local acc_idx="$1"
    local zone_id="$2"
    local phase="$3"

    local resp rsid create_payload
    resp="$(_cf_api_call "${acc_idx}" "GET" "/zones/${zone_id}/rulesets")"
    rsid="$(jq -r --arg ph "${phase}" '.result[]? | select(.phase == $ph) | .id' <<< "${resp}" | head -n 1)"
    if [[ -n "${rsid}" ]]; then
        printf '%s' "${rsid}"
        return 0
    fi

    create_payload="$(jq -nc --arg ph "${phase}" \
        '{name: ("Ruleset for " + $ph), description: ("Auto-created by Acma VPS Manager for " + $ph), kind: "zone", phase: $ph}')"
    resp="$(_cf_api_call "${acc_idx}" "POST" "/zones/${zone_id}/rulesets" "${create_payload}")"
    rsid="$(jq -r '.result.id // empty' <<< "${resp}")"
    [[ -n "${rsid}" ]] || return 1
    printf '%s' "${rsid}"
}

_cf_build_probe_waf_expression() {
    local src="${ACMA_PROBE_FILE}"
    [[ -f "${src}" ]] || src="${ACMA_ROOT_DIR}/config/probe_patterns.conf"

    local -a exprs=()
    local line
    while IFS= read -r line || [[ -n "${line}" ]]; do
        line="${line%%#*}"
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -z "${line}" ]] && continue
        # Escape double quotes if any
        line="${line//\"/\\\"}"
        exprs+=("(lower(http.request.uri.path) contains \"${line,,}\")")
        # Keep expression compact within Cloudflare Free plan limits (max 12 key patterns)
        (( ${#exprs[@]} >= 12 )) && break
    done < "${src}"

    local IFS=' or '
    # Join with " or " accurately
    local out="" i
    for (( i = 0; i < ${#exprs[@]}; i++ )); do
        if (( i == 0 )); then
            out="${exprs[$i]}"
        else
            out="${out} or ${exprs[$i]}"
        fi
    done
    printf '%s' "${out}"
}

_cf_upsert_ruleset_rule() {
    local acc_idx="$1"
    local zone_id="$2"
    local ruleset_id="$3"
    local desc="$4"
    local rule_payload="$5"

    local rs_resp existing_id api_resp
    rs_resp="$(_cf_api_call "${acc_idx}" "GET" "/zones/${zone_id}/rulesets/${ruleset_id}")"
    existing_id="$(jq -r --arg d "${desc}" '.result.rules[]? | select(.description == $d) | .id' <<< "${rs_resp}" | head -n 1)"

    if [[ -n "${existing_id}" ]]; then
        api_resp="$(_cf_api_call "${acc_idx}" "PATCH" "/zones/${zone_id}/rulesets/${ruleset_id}/rules/${existing_id}" "${rule_payload}")"
    else
        api_resp="$(_cf_api_call "${acc_idx}" "POST" "/zones/${zone_id}/rulesets/${ruleset_id}/rules" "${rule_payload}")"
    fi

    [[ "$(jq -r '.success // false' <<< "${api_resp}" 2>/dev/null)" == "true" ]]
}

# Sync Cloudflare WAF Custom Probe Block (+ optional API Rate Limit & Bot Fight Mode) for zones pointing to VPS IP
sec_cf_waf_sync() {
    if ! sec_cf_has_accounts; then
        log_err "Chưa cấu hình tài khoản Cloudflare trong ${ACMA_CONF_FILE}."
        return 1
    fi
    acma_has_cmd jq || { log_err "Cần cài đặt 'jq' để đồng bộ Cloudflare WAF."; return 1; }

    local vps_ip
    if ! vps_ip="$(acma_get_public_ipv4)"; then
        log_err "Không xác định được IPv4 công khai của VPS (hãy đặt VPS_PUBLIC_IP trong ${ACMA_CONF_FILE})."
        return 1
    fi

    local probe_desc="WAF Rule: Block Malicious Path Probing (.env, .git, config.php...)"
    local probe_expr
    probe_expr="$(_cf_build_probe_waf_expression)"

    log_info "Đang quét các Cloudflare Zones trỏ bản ghi A về VPS (${vps_ip})..."
    local synced=0 cleaned=0 zid zname idx lbl dns_resp points_to_vps rsid payload

    while IFS=$'\t' read -r zid zname idx lbl; do
        dns_resp="$(_cf_api_call "${idx}" "GET" "/zones/${zid}/dns_records?type=A&per_page=100")"
        points_to_vps="$(jq -r --arg ip "${vps_ip}" '[.result[]? | select(.content == $ip)] | length' <<< "${dns_resp}" 2>/dev/null || echo 0)"

        if (( points_to_vps > 0 )); then
            if rsid="$(_cf_get_or_create_ruleset "${idx}" "${zid}" "http_request_firewall_custom")"; then
                payload="$(jq -nc --arg exp "${probe_expr}" --arg d "${probe_desc}" \
                    '{action: "block", expression: $exp, description: $d, enabled: true}')"
                if _cf_upsert_ruleset_rule "${idx}" "${zid}" "${rsid}" "${probe_desc}" "${payload}"; then
                    log_ok "[${zname}] Đã đồng bộ WAF Probe Block Rule."
                    ((synced += 1))
                else
                    log_warn "[${zname}] Không thể cập nhật WAF Probe Block Rule."
                fi

                if [[ "${CF_ENABLE_API_WAF:-false}" == "true" ]]; then
                    local api_desc="WAF Rule 1: Block /api/v1 without x-api-key"
                    local api_expr='(starts_with(http.request.uri.path, "/api/v1") and not any(http.request.headers.names[*] == "x-api-key"))'
                    local api_payload
                    api_payload="$(jq -nc --arg exp "${api_expr}" --arg d "${api_desc}" \
                        '{action: "block", expression: $exp, description: $d, enabled: true}')"
                    _cf_upsert_ruleset_rule "${idx}" "${zid}" "${rsid}" "${api_desc}" "${api_payload}" || true

                    local rl_rsid
                    if rl_rsid="$(_cf_get_or_create_ruleset "${idx}" "${zid}" "http_ratelimit")"; then
                        local rl_desc="Rate Limit: ${CF_RATE_LIMIT_REQ} req/${CF_RATE_LIMIT_PERIOD}s per IP on /api/v1"
                        local rl_payload
                        rl_payload="$(jq -nc \
                            --arg d "${rl_desc}" \
                            --argjson req "${CF_RATE_LIMIT_REQ}" \
                            --argjson per "${CF_RATE_LIMIT_PERIOD}" \
                            '{action: "block", expression: "starts_with(http.request.uri.path, \"/api/v1\")", description: $d, enabled: true, ratelimit: {characteristics: ["cf.colo.id", "ip.src"], period: $per, requests_per_period: $req, mitigation_timeout: $per}}')"
                        _cf_upsert_ruleset_rule "${idx}" "${zid}" "${rl_rsid}" "${rl_desc}" "${rl_payload}" || true
                    fi
                fi
            fi

            # Attempt to enable Bot Fight Mode where API permits
            _cf_api_call "${idx}" "PATCH" "/zones/${zid}/settings/bot_fight_mode" '{"value":"on"}' >/dev/null || true
        else
            # Remove managed probe block rule if zone no longer points to this VPS
            local rs_list rsid_existing rs_detail rule_id
            rs_list="$(_cf_api_call "${idx}" "GET" "/zones/${zid}/rulesets")"
            rsid_existing="$(jq -r '.result[]? | select(.phase == "http_request_firewall_custom") | .id' <<< "${rs_list}" | head -n 1)"
            if [[ -n "${rsid_existing}" ]]; then
                rs_detail="$(_cf_api_call "${idx}" "GET" "/zones/${zid}/rulesets/${rsid_existing}")"
                rule_id="$(jq -r --arg d "${probe_desc}" '.result.rules[]? | select(.description == $d) | .id' <<< "${rs_detail}" | head -n 1)"
                if [[ -n "${rule_id}" ]]; then
                    _cf_api_call "${idx}" "DELETE" "/zones/${zid}/rulesets/${rsid_existing}/rules/${rule_id}" >/dev/null || true
                    log_info "[${zname}] Đã gỡ WAF Probe Rule (không còn trỏ bản ghi A về VPS)."
                    ((cleaned += 1))
                fi
            fi
        fi
    done < <(_cf_enum_active_zones)

    log_ok "Hoàn tất đồng bộ Cloudflare WAF (Cập nhật: ${synced} zones, Dọn dẹp: ${cleaned} zones)."
    log_security_event "CF_WAF_SYNC" "-" "-" "synced=${synced},cleaned=${cleaned}"
}
