#!/usr/bin/env bash
# lib/modules/app/wp_installer.sh — One-click secure WordPress installer

[[ -n "${_ACMA_WP_INSTALLER_LOADED:-}" ]] && return 0
readonly _ACMA_WP_INSTALLER_LOADED=1

app_install_wordpress() {
    local domain="${1,,}"
    local php_ver="${2:-8.3}"

    is_valid_domain "${domain}" || { log_err "Tên miền không hợp lệ: '${domain}'"; return 1; }
    acma_has_cmd curl || { log_err "Thiếu công cụ curl."; return 1; }
    acma_has_cmd tar || { log_err "Thiếu công cụ tar."; return 1; }

    local webroot="${ACMA_WEBROOT_BASE:-/home}/${domain}"
    if [[ -f "${webroot}/wp-config.php" ]]; then
        log_err "WordPress đã tồn tại tại ${webroot}."
        return 1
    fi

    # 1. Create Nginx PHP vhost (with Phase 1 security snippet & open_basedir)
    if [[ ! -f "${ACMA_NGINX_DIR}/sites-available/${domain}.conf" ]]; then
        domain_create "${domain}" "php" "${php_ver}"
    fi

    # 2. Download latest WordPress core
    log_info "Đang tải mã nguồn WordPress mới nhất cho ${domain}..."
    local tmp_tar tmp_extract
    tmp_tar="$(mktemp)"
    tmp_extract="$(mktemp -d)"

    curl -fsSL --max-time 60 "https://wordpress.org/latest.tar.gz" -o "${tmp_tar}"
    tar -xzf "${tmp_tar}" -C "${tmp_extract}"
    mkdir -p "${webroot}"
    cp -a "${tmp_extract}/wordpress/." "${webroot}/"
    rm -rf "${tmp_tar}" "${tmp_extract}"

    # 3. Provision isolated MariaDB database & user
    local slug db_name db_user db_pass
    slug="$(printf '%s' "${domain}" | tr '.-' '_' | cut -c1-16)"
    local rand_suf
    rand_suf="$(openssl rand -hex 3)"
    db_name="wp_${slug}_${rand_suf}"
    db_user="wpu_${rand_suf}"
    db_pass="$(openssl rand -base64 18 | tr -dc 'a-zA-Z0-9' | head -c 16)"

    if db_create "${db_name}" "${db_user}" "${db_pass}"; then
        if [[ -f "${webroot}/wp-config-sample.php" ]]; then
            cp "${webroot}/wp-config-sample.php" "${webroot}/wp-config.php"
            sed -i \
                -e "s/database_name_here/${db_name}/" \
                -e "s/username_here/${db_user}/" \
                -e "s/password_here/${db_pass}/" \
                "${webroot}/wp-config.php"
        fi
    else
        log_warn "Không thể tự tạo Database (hãy cấu hình wp-config.php thủ công)."
    fi

    # 4. Apply Phase 1 WordPress Core Write Lockdown immediately
    sec_wp_lock "${domain}" || true

    log_ok "Đã cài đặt WordPress an toàn cho ${domain} tại ${webroot}."
}
