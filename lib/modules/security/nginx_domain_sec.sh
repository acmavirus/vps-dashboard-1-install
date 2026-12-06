#!/usr/bin/env bash
# lib/modules/security/nginx_domain_sec.sh — Nginx Catch-All, Cloudflare Real-IP, Auto-heal logs & Vhost isolation

[[ -n "${_ACMA_NGINX_DOMAIN_SEC_LOADED:-}" ]] && return 0
readonly _ACMA_NGINX_DOMAIN_SEC_LOADED=1

sec_nginx_reload_safe() {
    if ! acma_has_cmd nginx; then
        return 0
    fi
    if ! nginx -t >/dev/null 2>&1; then
        log_err "Cấu hình Nginx không hợp lệ (nginx -t thất bại), bỏ qua reload."
        return 1
    fi
    if acma_has_cmd systemctl && [[ -d /run/systemd/system ]] && systemctl is-active --quiet nginx 2>/dev/null; then
        systemctl reload nginx
    elif pgrep -x nginx >/dev/null 2>&1; then
        nginx -s reload
    fi
}

# Install shared security snippet & ensure server_tokens off in nginx.conf
sec_nginx_install_security_snippet() {
    if [[ ! -d "${ACMA_NGINX_DIR}" ]]; then
        log_warn "Không tìm thấy thư mục ${ACMA_NGINX_DIR}, bỏ qua cấu hình Nginx snippet."
        return 0
    fi

    local src_snippet="${ACMA_ROOT_DIR}/templates/nginx/snippets/acma-security.conf"
    local dst_snippet="${ACMA_NGINX_DIR}/snippets/acma-security.conf"
    mkdir -p "${ACMA_NGINX_DIR}/snippets"

    if [[ -f "${src_snippet}" ]]; then
        cp -f "${src_snippet}" "${dst_snippet}"
        chmod 0644 "${dst_snippet}"
    fi

    # Uncomment server_tokens off; in /etc/nginx/nginx.conf if commented out
    local main_conf="${ACMA_NGINX_DIR}/nginx.conf"
    if [[ -f "${main_conf}" ]] && grep -Eq '^[[:space:]]*#[[:space:]]*server_tokens[[:space:]]+off;' "${main_conf}"; then
        local staged
        staged="$(mktemp)"
        sed -E 's/^[[:space:]]*#[[:space:]]*(server_tokens[[:space:]]+off;)/    \1/' "${main_conf}" > "${staged}"
        if acma_has_cmd nginx; then
            tx_apply_verified "${main_conf}" "${staged}" 0644 nginx -t || true
        else
            tx_apply_verified "${main_conf}" "${staged}" 0644 || true
        fi
        rm -f "${staged}"
    fi
}

# Configure 00-default.conf catch-all for HTTP (80) & HTTPS (443 self-signed)
sec_nginx_setup_default_catchall() {
    if [[ ! -d "${ACMA_NGINX_DIR}" ]]; then
        log_warn "Nginx chưa được cài đặt (${ACMA_NGINX_DIR} không tồn tại)."
        return 0
    fi

    local default_webroot="${ACMA_DEFAULT_WEBROOT:-/var/www/default}"
    local ssl_dir="${ACMA_NGINX_DIR}/ssl"
    local cert_file="${ssl_dir}/default.crt"
    local key_file="${ssl_dir}/default.key"

    mkdir -p "${default_webroot}" "${ssl_dir}" \
             "${ACMA_NGINX_DIR}/sites-available" \
             "${ACMA_NGINX_DIR}/sites-enabled" \
             "${ACMA_NGINX_LOG_DIR}"

    # Generate 10-year self-signed certificate for unknown HTTPS SNI requests
    if [[ ! -s "${cert_file}" || ! -s "${key_file}" ]]; then
        if acma_has_cmd openssl; then
            openssl req -x509 -nodes -days 3650 -newkey rsa:2048 \
                -keyout "${key_file}" \
                -out "${cert_file}" \
                -subj "/CN=default" >/dev/null 2>&1
            chmod 0600 "${key_file}"
            chmod 0644 "${cert_file}"
        fi
    fi

    # Install clean maintenance index page if absent
    local html_tpl="${ACMA_ROOT_DIR}/templates/nginx/default_index.html"
    if [[ ! -f "${default_webroot}/index.html" && -f "${html_tpl}" ]]; then
        cp -f "${html_tpl}" "${default_webroot}/index.html"
        chmod 0644 "${default_webroot}/index.html"
    fi

    touch "${ACMA_NGINX_LOG_DIR}/default_access.log" "${ACMA_NGINX_LOG_DIR}/default_error.log"

    local vhost_tpl="${ACMA_ROOT_DIR}/templates/nginx/00-default.conf.tpl"
    local avail_conf="${ACMA_NGINX_DIR}/sites-available/00-default.conf"
    local enabled_link="${ACMA_NGINX_DIR}/sites-enabled/00-default.conf"

    local staged
    staged="$(mktemp)"
    sed -e "s|__DEFAULT_WEBROOT__|${default_webroot}|g" \
        -e "s|__DEFAULT_SSL_CERT__|${cert_file}|g" \
        -e "s|__DEFAULT_SSL_KEY__|${key_file}|g" \
        -e "s|__NGINX_LOG_DIR__|${ACMA_NGINX_LOG_DIR}|g" \
        "${vhost_tpl}" > "${staged}"

    # Remove stock default symlink to avoid duplicate default_server collision
    local removed_legacy_default=0
    if [[ -e "${ACMA_NGINX_DIR}/sites-enabled/default" || -L "${ACMA_NGINX_DIR}/sites-enabled/default" ]]; then
        mv -f "${ACMA_NGINX_DIR}/sites-enabled/default" "${ACMA_STATE_DIR}/nginx_default_link.bak" 2>/dev/null || rm -f "${ACMA_NGINX_DIR}/sites-enabled/default"
        removed_legacy_default=1
    fi

    ln -sfn "${avail_conf}" "${enabled_link}"

    if acma_has_cmd nginx; then
        if ! tx_apply_verified "${avail_conf}" "${staged}" 0644 nginx -t; then
            rm -f "${staged}" "${enabled_link}"
            if (( removed_legacy_default == 1 )) && [[ -e "${ACMA_STATE_DIR}/nginx_default_link.bak" ]]; then
                mv -f "${ACMA_STATE_DIR}/nginx_default_link.bak" "${ACMA_NGINX_DIR}/sites-enabled/default"
            fi
            return 1
        fi
    else
        tx_apply_verified "${avail_conf}" "${staged}" 0644
    fi
    rm -f "${staged}"

    sec_nginx_reload_safe || true
    log_ok "Đã thiết lập Nginx Default Catch-All (HTTP 80 & HTTPS 443) tại ${avail_conf}."
    log_security_event "NGINX_CATCHALL" "-" "-" "${avail_conf}"
}

# Generate /etc/nginx/conf.d/cloudflare-realip.conf so logs record real visitor IPs
sec_nginx_update_cloudflare_realip() {
    if [[ ! -d "${ACMA_NGINX_DIR}/conf.d" ]]; then
        return 0
    fi

    if [[ ! -s "${ACMA_CF_IPV4_CACHE}" || ! -s "${ACMA_CF_IPV6_CACHE}" ]]; then
        if declare -F sec_cf_fetch_ip_ranges >/dev/null 2>&1; then
            sec_cf_fetch_ip_ranges || return 1
        else
            return 1
        fi
    fi

    local target="${ACMA_NGINX_DIR}/conf.d/cloudflare-realip.conf"
    # Reuse existing Cloudflare real_ip config file in conf.d if present to avoid duplicate real_ip_header
    local existing_cf
    existing_cf="$(grep -l '^[[:space:]]*real_ip_header' "${ACMA_NGINX_DIR}/conf.d"/*.conf 2>/dev/null | head -n 1 || true)"
    if [[ -n "${existing_cf}" ]]; then
        target="${existing_cf}"
    fi
    local staged
    staged="$(mktemp)"

    {
        printf '# Managed by Acma VPS Manager — Restore visitor IP behind Cloudflare\n'
        local cidr
        while IFS= read -r cidr || [[ -n "${cidr}" ]]; do
            cidr="${cidr#"${cidr%%[![:space:]]*}"}"
            cidr="${cidr%"${cidr##*[![:space:]]}"}"
            [[ -n "${cidr}" ]] && printf 'set_real_ip_from %s;\n' "${cidr}"
        done < "${ACMA_CF_IPV4_CACHE}"

        while IFS= read -r cidr || [[ -n "${cidr}" ]]; do
            cidr="${cidr#"${cidr%%[![:space:]]*}"}"
            cidr="${cidr%"${cidr##*[![:space:]]}"}"
            [[ -n "${cidr}" ]] && printf 'set_real_ip_from %s;\n' "${cidr}"
        done < "${ACMA_CF_IPV6_CACHE}"

        printf 'real_ip_header CF-Connecting-IP;\n'
        printf 'real_ip_recursive on;\n'
    } > "${staged}"

    if acma_has_cmd nginx; then
        if ! tx_apply_verified "${target}" "${staged}" 0644 nginx -t; then
            rm -f "${staged}"
            return 1
        fi
    else
        tx_apply_verified "${target}" "${staged}" 0644
    fi
    rm -f "${staged}"

    sec_nginx_reload_safe || true
    log_ok "Đã cập nhật Nginx Cloudflare Real-IP (${target})."
}

# Inject missing access_log / error_log directives into active Nginx vhosts so IPS has full visibility
sec_nginx_auto_heal_logs() {
    local avail_dir="${ACMA_NGINX_DIR}/sites-available"
    [[ -d "${avail_dir}" ]] || return 0
    mkdir -p "${ACMA_NGINX_LOG_DIR}"

    local healed_count=0
    local conf_path fname domain has_access has_error staged
    for conf_path in "${avail_dir}"/*; do
        [[ -f "${conf_path}" ]] || continue
        fname="$(basename "${conf_path}")"
        case "${fname}" in
            default|00-default.conf|phpmyadmin|*.bak*) continue ;;
        esac

        grep -Eq 'server[[:space:]]*\{' "${conf_path}" || continue

        domain="${fname%.conf}"
        local acc_log="${ACMA_NGINX_LOG_DIR}/${domain}_access.log"
        local err_log="${ACMA_NGINX_LOG_DIR}/${domain}_error.log"
        touch "${acc_log}" "${err_log}" 2>/dev/null || true

        has_access=0
        has_error=0
        grep -Eq '^[[:space:]]*access_log[[:space:]]+' "${conf_path}" && has_access=1
        grep -Eq '^[[:space:]]*error_log[[:space:]]+' "${conf_path}" && has_error=1

        if (( has_access == 0 || has_error == 0 )); then
            staged="$(mktemp)"
            awk -v add_acc="$((1 - has_access))" \
                -v add_err="$((1 - has_error))" \
                -v acc_path="${acc_log}" \
                -v err_path="${err_log}" '
                !inserted && /server[[:space:]]*\{/ {
                    print
                    if (add_acc == 1) printf "    access_log %s;\n", acc_path
                    if (add_err == 1) printf "    error_log %s;\n", err_path
                    inserted = 1
                    next
                }
                { print }
            ' "${conf_path}" > "${staged}"

            if acma_has_cmd nginx; then
                if tx_apply_verified "${conf_path}" "${staged}" 0644 nginx -t; then
                    ((healed_count += 1))
                fi
            else
                tx_apply_verified "${conf_path}" "${staged}" 0644
                ((healed_count += 1))
            fi
            rm -f "${staged}"
        fi
    done

    if (( healed_count > 0 )); then
        sec_nginx_reload_safe || true
        log_ok "Đã tự động bổ sung cấu hình log cho ${healed_count} Nginx vhost."
    fi
}

# Extract base site directory (/home/<site>, /var/www/<site>, /srv/www/<site>) from document root
_extract_site_base_dir() {
    local doc_root="${1%/}"
    if [[ "${doc_root}" =~ ^(/home/[^/]+)(/.*)?$ ]]; then
        printf '%s' "${BASH_REMATCH[1]}"
    elif [[ "${doc_root}" =~ ^(/var/www/[^/]+)(/.*)?$ ]]; then
        printf '%s' "${BASH_REMATCH[1]}"
    elif [[ "${doc_root}" =~ ^(/srv/www/[^/]+)(/.*)?$ ]]; then
        printf '%s' "${BASH_REMATCH[1]}"
    else
        return 1
    fi
}

# Harden all enabled Nginx vhosts: inject acma-security.conf snippet & PHP open_basedir isolation
sec_nginx_harden_vhosts() {
    local enabled_dir="${ACMA_NGINX_DIR}/sites-enabled"
    [[ -d "${enabled_dir}" ]] || return 0

    sec_nginx_install_security_snippet
    sec_nginx_auto_heal_logs

    local updated_count=0
    local entry real_conf fname doc_root site_base staged changed

    for entry in "${enabled_dir}"/*; do
        [[ -e "${entry}" ]] || continue
        fname="$(basename "${entry}")"
        case "${fname}" in
            default|00-default.conf|*.bak*) continue ;;
        esac

        real_conf="$(readlink -f "${entry}" 2>/dev/null || printf '%s' "${entry}")"
        [[ -f "${real_conf}" ]] || continue

        staged="$(mktemp)"
        cp -f "${real_conf}" "${staged}"
        changed=0

        # 1. Inject common security snippet only if vhost has no conflicting inline security locations
        if ! grep -Fq "snippets/acma-security.conf" "${staged}" && \
           ! grep -Fq "/(?:uploads|files)/" "${staged}" && \
           ! grep -Fq "/xmlrpc.php" "${staged}" && \
           ! grep -Eq 'location[[:space:]]+~[[:space:]]+/\\\.' "${staged}"; then
            local tmp1
            tmp1="$(mktemp)"
            awk '
                !done_sec && /^[[:space:]]*location[[:space:]]+\/[[:space:]]*\{/ {
                    print "    include snippets/acma-security.conf;\n"
                    done_sec = 1
                }
                { print }
            ' "${staged}" > "${tmp1}"
            if grep -Fq "snippets/acma-security.conf" "${tmp1}"; then
                mv -f "${tmp1}" "${staged}"
                changed=1
            else
                rm -f "${tmp1}"
            fi
        fi

        # 2. Inject PHP open_basedir per-site isolation for PHP-FPM vhosts
        if grep -Eq '^[[:space:]]*fastcgi_pass[[:space:]]+' "${staged}" && \
           ! grep -Fq "open_basedir" "${staged}"; then
            doc_root="$(awk '/^[[:space:]]*root[[:space:]]+[^;]+;/ {
                sub(/^[[:space:]]*root[[:space:]]+/, "");
                sub(/;[[:space:]]*$/, "");
                print; exit
            }' "${staged}")"

            if site_base="$(_extract_site_base_dir "${doc_root}")"; then
                local tmp2
                tmp2="$(mktemp)"
                awk -v sbase="${site_base}" '
                    /^[[:space:]]*fastcgi_pass[[:space:]]+[^;]+;/ {
                        print
                        printf "        fastcgi_param PHP_ADMIN_VALUE \"open_basedir=%s/:/tmp/:/proc/\";\n", sbase
                        next
                    }
                    { print }
                ' "${staged}" > "${tmp2}"
                mv -f "${tmp2}" "${staged}"
                changed=1
            fi
        fi

        if (( changed == 1 )); then
            if acma_has_cmd nginx; then
                if tx_apply_verified "${real_conf}" "${staged}" 0644 nginx -t; then
                    ((updated_count += 1))
                    log_info "Đã gia cố Nginx vhost: ${fname}"
                fi
            else
                tx_apply_verified "${real_conf}" "${staged}" 0644
                ((updated_count += 1))
            fi
        fi
        rm -f "${staged}"
    done

    if (( updated_count > 0 )); then
        sec_nginx_reload_safe || true
    fi
    log_ok "Hoàn tất rà soát và gia cố Nginx vhosts (${updated_count} vhost được cập nhật)."
    log_security_event "NGINX_VHOST_HARDEN" "-" "-" "updated=${updated_count}"
}
