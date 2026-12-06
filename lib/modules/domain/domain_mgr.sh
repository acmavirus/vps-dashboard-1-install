#!/usr/bin/env bash
# lib/modules/domain/domain_mgr.sh — Nginx Vhost CRUD (Static / PHP / Reverse Proxy) with Phase 1 security

[[ -n "${_ACMA_DOMAIN_MGR_LOADED:-}" ]] && return 0
readonly _ACMA_DOMAIN_MGR_LOADED=1

: "${ACMA_WEBROOT_BASE:=/home}"

domain_list() {
    ui_section_title "Danh sách Tên miền (Nginx Vhosts)"
    local avail_dir="${ACMA_NGINX_DIR}/sites-available"
    local enabled_dir="${ACMA_NGINX_DIR}/sites-enabled"

    if [[ ! -d "${avail_dir}" ]]; then
        log_warn "Không tìm thấy thư mục ${avail_dir}."
        return 0
    fi

    printf '%-30s %-10s %-10s %-30s\n' "DOMAIN" "STATUS" "TYPE" "ROOT / PROXY"
    ui_line

    local conf fname dom status dtype target
    for conf in "${avail_dir}"/*; do
        [[ -f "${conf}" ]] || continue
        fname="$(basename "${conf}")"
        case "${fname}" in
            default|00-default.conf|phpmyadmin|*.bak*) continue ;;
        esac

        dom="${fname%.conf}"
        if [[ -e "${enabled_dir}/${fname}" || -L "${enabled_dir}/${fname}" ]]; then
            status="enabled"
        else
            status="disabled"
        fi

        if grep -Eq '^[[:space:]]*proxy_pass[[:space:]]+' "${conf}"; then
            dtype="proxy"
            target="$(awk '/^[[:space:]]*proxy_pass[[:space:]]+/ { sub(/^[[:space:]]*proxy_pass[[:space:]]+/, ""); sub(/;[[:space:]]*$/, ""); print; exit }' "${conf}")"
        elif grep -Eq '^[[:space:]]*fastcgi_pass[[:space:]]+' "${conf}"; then
            dtype="php"
            target="$(awk '/^[[:space:]]*root[[:space:]]+/ { sub(/^[[:space:]]*root[[:space:]]+/, ""); sub(/;[[:space:]]*$/, ""); print; exit }' "${conf}")"
        else
            dtype="static"
            target="$(awk '/^[[:space:]]*root[[:space:]]+/ { sub(/^[[:space:]]*root[[:space:]]+/, ""); sub(/;[[:space:]]*$/, ""); print; exit }' "${conf}")"
        fi

        printf '%-30s %-10s %-10s %-30s\n' "${dom}" "${status}" "${dtype}" "${target:-"-"}"
    done
}

# Create Nginx vhost: domain_create <domain> <static|php|proxy> [php_ver|proxy_url]
domain_create() {
    local domain="${1,,}"
    local dtype="${2:-php}"
    local extra="${3:-8.3}"

    if ! is_valid_domain "${domain}"; then
        log_err "Tên miền không hợp lệ: '${domain}'"
        return 1
    fi

    local avail_conf="${ACMA_NGINX_DIR}/sites-available/${domain}.conf"
    local enabled_link="${ACMA_NGINX_DIR}/sites-enabled/${domain}.conf"
    if [[ -f "${avail_conf}" ]]; then
        log_err "Vhost cho '${domain}' đã tồn tại tại ${avail_conf}."
        return 1
    fi

    mkdir -p "${ACMA_NGINX_DIR}/sites-available" "${ACMA_NGINX_DIR}/sites-enabled" "${ACMA_NGINX_LOG_DIR}"
    local acc_log="${ACMA_NGINX_LOG_DIR}/${domain}_access.log"
    local err_log="${ACMA_NGINX_LOG_DIR}/${domain}_error.log"
    touch "${acc_log}" "${err_log}" 2>/dev/null || true

    local webroot="${ACMA_WEBROOT_BASE}/${domain}"
    local staged
    staged="$(mktemp)"

    case "${dtype}" in
        static)
            mkdir -p "${webroot}"
            if [[ ! -f "${webroot}/index.html" ]]; then
                printf '<!DOCTYPE html><html><head><meta charset="utf-8"><title>%s</title></head><body><h1>%s</h1></body></html>\n' \
                    "${domain}" "${domain}" > "${webroot}/index.html"
            fi
            cat > "${staged}" <<EOF
server {
    listen 80;
    server_name ${domain} www.${domain};
    root ${webroot};
    index index.html index.htm;
    client_max_body_size 100M;

    access_log ${acc_log};
    error_log ${err_log};

    include snippets/acma-security.conf;

    location / {
        try_files \$uri \$uri/ =404;
    }
}
EOF
            ;;
        php)
            local php_ver="${extra}"
            local sock="/run/php/php${php_ver}-fpm.sock"
            mkdir -p "${webroot}"
            if [[ ! -f "${webroot}/index.php" && ! -f "${webroot}/index.html" ]]; then
                printf '<?php\necho "Site %s is ready";\n' "${domain}" > "${webroot}/index.php"
            fi
            cat > "${staged}" <<EOF
server {
    listen 80;
    server_name ${domain} www.${domain};
    root ${webroot};
    index index.php index.html index.htm;
    client_max_body_size 100M;

    access_log ${acc_log};
    error_log ${err_log};

    include snippets/acma-security.conf;

    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location ~ \.php\$ {
        include snippets/fastcgi-php.conf;
        fastcgi_param PHP_ADMIN_VALUE "open_basedir=${webroot}/:/tmp/:/proc/";
        fastcgi_pass unix:${sock};
    }
}
EOF
            ;;
        proxy)
            local proxy_target="${extra}"
            if [[ ! "${proxy_target}" =~ ^https?://[a-zA-Z0-9.:-]+(/.*)?$ ]]; then
                rm -f "${staged}"
                log_err "URL proxy không hợp lệ: '${proxy_target}' (ví dụ: http://127.0.0.1:3000)."
                return 1
            fi
            cat > "${staged}" <<EOF
server {
    listen 80;
    server_name ${domain} www.${domain};
    client_max_body_size 100M;

    access_log ${acc_log};
    error_log ${err_log};

    include snippets/acma-security.conf;

    location / {
        proxy_pass ${proxy_target};
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host \$host;
        proxy_cache_bypass \$http_upgrade;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
EOF
            ;;
        *)
            rm -f "${staged}"
            log_err "Loại website không hợp lệ '${dtype}' (chỉ hỗ trợ static, php, proxy)."
            return 1
            ;;
    esac

    # Ensure security snippet exists before nginx -t
    if declare -F sec_nginx_install_security_snippet >/dev/null 2>&1; then
        sec_nginx_install_security_snippet
    fi

    ln -sfn "${avail_conf}" "${enabled_link}"
    if acma_has_cmd nginx; then
        if ! tx_apply_verified "${avail_conf}" "${staged}" 0644 nginx -t; then
            rm -f "${staged}" "${enabled_link}"
            return 1
        fi
        sec_nginx_reload_safe || true
    else
        tx_apply_verified "${avail_conf}" "${staged}" 0644
    fi
    rm -f "${staged}"

    log_ok "Đã tạo website ${domain} (${dtype})."
}

domain_toggle() {
    local domain="${1,,}"
    local state="${2:-enable}"
    is_valid_domain "${domain}" || { log_err "Tên miền không hợp lệ: ${domain}"; return 1; }

    local avail_conf="${ACMA_NGINX_DIR}/sites-available/${domain}.conf"
    local enabled_link="${ACMA_NGINX_DIR}/sites-enabled/${domain}.conf"
    [[ -f "${avail_conf}" ]] || { log_err "Không tìm thấy vhost: ${avail_conf}"; return 1; }

    if [[ "${state}" == "enable" ]]; then
        ln -sfn "${avail_conf}" "${enabled_link}"
        log_ok "Đã bật website ${domain}."
    else
        rm -f "${enabled_link}"
        log_warn "Đã tắt website ${domain}."
    fi

    if acma_has_cmd nginx && nginx -t >/dev/null 2>&1; then
        sec_nginx_reload_safe || true
    fi
}

# Safely delete domain vhost, logs, and optionally webroot (strictly validated)
domain_delete() {
    local domain="${1,,}"
    local delete_files="${2:-false}"

    is_valid_domain "${domain}" || { log_err "Tên miền không hợp lệ: ${domain}"; return 1; }

    local avail_conf="${ACMA_NGINX_DIR}/sites-available/${domain}.conf"
    local enabled_link="${ACMA_NGINX_DIR}/sites-enabled/${domain}.conf"
    local doc_root=""
    if [[ -f "${avail_conf}" ]]; then
        doc_root="$(awk '/^[[:space:]]*root[[:space:]]+[^;]+;/ { sub(/^[[:space:]]*root[[:space:]]+/, ""); sub(/;[[:space:]]*$/, ""); print; exit }' "${avail_conf}")"
    fi

    rm -f "${enabled_link}" "${avail_conf}"
    rm -f "${ACMA_NGINX_LOG_DIR}/${domain}_access.log" "${ACMA_NGINX_LOG_DIR}/${domain}_error.log"

    if [[ "${delete_files}" == "true" && -n "${doc_root}" ]]; then
        if is_safe_webroot_path "${doc_root}" && [[ -d "${doc_root}" ]]; then
            rm -rf "${doc_root}"
            log_warn "Đã xóa thư mục mã nguồn: ${doc_root}"
        else
            log_warn "Bỏ qua xóa thư mục không thuộc whitelist an toàn: ${doc_root}"
        fi
    fi

    if acma_has_cmd nginx && nginx -t >/dev/null 2>&1; then
        sec_nginx_reload_safe || true
    fi
    log_ok "Đã xóa vhost ${domain}."
}
