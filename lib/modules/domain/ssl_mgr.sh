#!/usr/bin/env bash
# lib/modules/domain/ssl_mgr.sh — Let's Encrypt SSL management (Certbot Nginx & Cloudflare DNS Wildcard)

[[ -n "${_ACMA_SSL_MGR_LOADED:-}" ]] && return 0
readonly _ACMA_SSL_MGR_LOADED=1

: "${ACMA_LETSENCRYPT_DIR:=/etc/letsencrypt/live}"

ssl_list() {
    ui_section_title "Danh sách Chứng chỉ SSL (${ACMA_LETSENCRYPT_DIR})"
    if [[ ! -d "${ACMA_LETSENCRYPT_DIR}" ]]; then
        log_info "Chưa có chứng chỉ SSL nào trong ${ACMA_LETSENCRYPT_DIR}."
        return 0
    fi

    printf '%-32s %-24s %-12s\n' "DOMAIN" "EXPIRY DATE" "DAYS LEFT"
    ui_line

    local dir dom cert end_str end_epoch now_epoch days_left
    now_epoch="$(date +%s)"
    for dir in "${ACMA_LETSENCRYPT_DIR}"/*; do
        [[ -d "${dir}" ]] || continue
        dom="$(basename "${dir}")"
        cert="${dir}/fullchain.pem"
        [[ -f "${cert}" ]] || continue

        if acma_has_cmd openssl; then
            end_str="$(openssl x509 -enddate -noout -in "${cert}" 2>/dev/null | cut -d= -f2 || true)"
            end_epoch="$(date -d "${end_str}" +%s 2>/dev/null || echo 0)"
            if (( end_epoch > 0 )); then
                days_left=$(( (end_epoch - now_epoch) / 86400 ))
                printf '%-32s %-24s %-12s\n' "${dom}" "${end_str}" "${days_left} ngày"
            else
                printf '%-32s %-24s %-12s\n' "${dom}" "${end_str:-unknown}" "-"
            fi
        fi
    done
}

ssl_issue() {
    local domain="${1,,}"
    local email="${2:-admin@${domain}}"

    is_valid_domain "${domain}" || { log_err "Tên miền không hợp lệ: ${domain}"; return 1; }
    acma_has_cmd certbot || { log_err "Chưa cài đặt certbot (apt install certbot python3-certbot-nginx)."; return 1; }

    certbot --nginx -d "${domain}" --non-interactive --agree-tos -m "${email}" --redirect
    log_ok "Đã cấp phát SSL thành công cho ${domain}."
}

ssl_issue_wildcard_cf() {
    local domain="${1,,}"
    local email="${2:-admin@${domain}}"

    is_valid_domain "${domain}" || { log_err "Tên miền không hợp lệ: ${domain}"; return 1; }
    acma_has_cmd certbot || { log_err "Chưa cài đặt certbot."; return 1; }

    local cf_creds="${ACMA_STATE_DIR}/certbot_cf.ini"
    mkdir -p "${ACMA_STATE_DIR}"
    if [[ -n "${CF_TOKEN:-}" ]]; then
        printf 'dns_cloudflare_api_token = %s\n' "${CF_TOKEN}" > "${cf_creds}"
    elif [[ -n "${CF_EMAIL:-}" && -n "${CF_KEY:-}" ]]; then
        printf 'dns_cloudflare_email = %s\ndns_cloudflare_api_key = %s\n' "${CF_EMAIL}" "${CF_KEY}" > "${cf_creds}"
    else
        log_err "Cần cấu hình CF_TOKEN hoặc CF_EMAIL/CF_KEY trong ${ACMA_CONF_FILE} để cấp Wildcard SSL."
        return 1
    fi
    chmod 0600 "${cf_creds}"

    certbot certonly --dns-cloudflare --dns-cloudflare-credentials "${cf_creds}" \
        -d "${domain}" -d "*.${domain}" --non-interactive --agree-tos -m "${email}"
    log_ok "Đã cấp phát Wildcard SSL (*.${domain}) qua Cloudflare DNS Challenge."
}

ssl_renew() {
    local domain="${1:-}"
    acma_has_cmd certbot || { log_err "Chưa cài đặt certbot."; return 1; }

    if [[ -n "${domain}" ]]; then
        is_valid_domain "${domain}" || { log_err "Tên miền không hợp lệ: ${domain}"; return 1; }
        certbot renew --cert-name "${domain}"
    else
        certbot renew
    fi
    log_ok "Đã hoàn tất gia hạn SSL."
}
