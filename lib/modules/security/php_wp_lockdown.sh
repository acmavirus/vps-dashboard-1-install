#!/usr/bin/env bash
# lib/modules/security/php_wp_lockdown.sh — Multi-PHP-FPM hardening & WordPress core write lockdown

[[ -n "${_ACMA_PHP_WP_LOCKDOWN_LOADED:-}" ]] && return 0
readonly _ACMA_PHP_WP_LOCKDOWN_LOADED=1

readonly ACMA_PHP_DISABLE_FUNCS="exec,passthru,shell_exec,system,proc_open,popen,show_source,symlink,link,dl,pcntl_exec"

# Update or append an INI directive idempotently inside a php.ini file
_set_php_ini_directive() {
    local file="$1"
    local key="$2"
    local val="$3"

    if grep -Eq "^[[:space:]]*;?[[:space:]]*${key}[[:space:]]*=" "${file}"; then
        local tmp
        tmp="$(mktemp)"
        awk -v k="${key}" -v v="${val}" '
            !replaced && $0 ~ "^[[:space:]]*;?[[:space:]]*" k "[[:space:]]*=" {
                printf "%s = %s\n", k, v
                replaced = 1
                next
            }
            { print }
        ' "${file}" > "${tmp}"
        mv -f "${tmp}" "${file}"
    else
        printf '\n%s = %s\n' "${key}" "${val}" >> "${file}"
    fi
}

# Harden all installed PHP-FPM versions (/etc/php/*/fpm/php.ini)
sec_harden_php_fpm() {
    if [[ ! -d "${ACMA_PHP_ETC_DIR}" ]]; then
        log_warn "Không tìm thấy thư mục ${ACMA_PHP_ETC_DIR}, bỏ qua gia cố PHP-FPM."
        return 0
    fi

    local hardened_versions=()
    local ver_dir ver ini_path fpm_bin staged

    for ver_dir in "${ACMA_PHP_ETC_DIR}"/*; do
        [[ -d "${ver_dir}" ]] || continue
        ver="$(basename "${ver_dir}")"
        ini_path="${ver_dir}/fpm/php.ini"
        [[ -f "${ini_path}" ]] || continue

        staged="$(mktemp)"
        cp -f "${ini_path}" "${staged}"

        _set_php_ini_directive "${staged}" "disable_functions" "${ACMA_PHP_DISABLE_FUNCS}"
        _set_php_ini_directive "${staged}" "expose_php" "Off"
        _set_php_ini_directive "${staged}" "cgi.fix_pathinfo" "0"

        fpm_bin="php-fpm${ver}"
        if acma_has_cmd "${fpm_bin}"; then
            if ! tx_apply_verified "${ini_path}" "${staged}" 0644 "${fpm_bin}" -t; then
                rm -f "${staged}"
                continue
            fi
        else
            tx_apply_verified "${ini_path}" "${staged}" 0644
        fi
        rm -f "${staged}"

        hardened_versions+=("${ver}")
        if acma_has_cmd systemctl && [[ -d /run/systemd/system ]]; then
            if systemctl is-active --quiet "php${ver}-fpm" 2>/dev/null; then
                systemctl reload-or-restart "php${ver}-fpm" 2>/dev/null || true
            fi
        fi
    done

    if (( ${#hardened_versions[@]} > 0 )); then
        log_ok "Đã gia cố PHP-FPM cho các phiên bản: ${hardened_versions[*]}"
        log_security_event "PHP_FPM_HARDEN" "-" "-" "versions=${hardened_versions[*]}"
    else
        log_info "Không phát hiện phiên bản PHP-FPM nào trong ${ACMA_PHP_ETC_DIR}."
    fi
}

# Discover WordPress installation directories under /home, /var/www, /srv/www
_discover_wp_roots() {
    local filter_domain="${1:-all}"
    local base_dir site_dir candidate

    for base_dir in /home /var/www /srv/www; do
        [[ -d "${base_dir}" ]] || continue
        for site_dir in "${base_dir}"/*; do
            [[ -d "${site_dir}" ]] || continue
            local site_name
            site_name="$(basename "${site_dir}")"
            if [[ "${filter_domain}" != "all" && "${site_name}" != "${filter_domain}" ]]; then
                continue
            fi

            for candidate in "${site_dir}" "${site_dir}/public_html" "${site_dir}/public" "${site_dir}/htdocs"; do
                if [[ -f "${candidate}/wp-config.php" && -d "${candidate}/wp-admin" && -d "${candidate}/wp-includes" ]]; then
                    if is_safe_webroot_path "${candidate}"; then
                        printf '%s\n' "${candidate}"
                    fi
                    break
                fi
            done
        done
    done
}

# Lock WordPress core files to root:root while keeping wp-content/uploads writable by www-data
sec_wp_lock() {
    local target="${1:-all}"
    if [[ "${target}" != "all" ]] && ! is_valid_domain "${target}" && [[ ! "${target}" =~ ^[a-zA-Z0-9._-]+$ ]]; then
        log_err "Tên miền/site không hợp lệ: ${target}"
        return 1
    fi

    local web_group="www-data"
    id -g "${web_group}" >/dev/null 2>&1 || web_group="root"

    local locked_count=0
    local wp_root php_file
    while IFS= read -r wp_root; do
        [[ -n "${wp_root}" ]] || continue

        chown -R root:root "${wp_root}/wp-admin" "${wp_root}/wp-includes"
        find "${wp_root}/wp-admin" "${wp_root}/wp-includes" -type d -exec chmod 0755 {} +
        find "${wp_root}/wp-admin" "${wp_root}/wp-includes" -type f -exec chmod 0644 {} +

        for php_file in "${wp_root}"/*.php; do
            [[ -f "${php_file}" ]] || continue
            chown root:root "${php_file}"
            chmod 0644 "${php_file}"
        done

        if [[ -f "${wp_root}/wp-config.php" ]]; then
            chown "root:${web_group}" "${wp_root}/wp-config.php"
            chmod 0640 "${wp_root}/wp-config.php"
        fi

        if [[ -d "${wp_root}/wp-content/uploads" ]]; then
            chown -R "${web_group}:${web_group}" "${wp_root}/wp-content/uploads"
            find "${wp_root}/wp-content/uploads" -type d -exec chmod 0755 {} +
            find "${wp_root}/wp-content/uploads" -type f -exec chmod 0644 {} +
        fi

        if [[ -d "${wp_root}/wp-content/cache" ]]; then
            chown -R "${web_group}:${web_group}" "${wp_root}/wp-content/cache"
        fi

        ((locked_count += 1))
        log_ok "Đã khóa quyền ghi mã nguồn WordPress: ${wp_root}"
        log_security_event "WP_LOCK" "-" "$(basename "${wp_root}")" "${wp_root}"
    done < <(_discover_wp_roots "${target}")

    if (( locked_count == 0 )); then
        log_info "Không tìm thấy site WordPress nào khớp với '${target}'."
    else
        log_ok "Hoàn tất khóa bảo vệ Core cho ${locked_count} site WordPress."
    fi
}

# Temporarily unlock WordPress core ownership for manual admin updates
sec_wp_unlock() {
    local target="${1:-}"
    if [[ -z "${target}" || "${target}" == "all" ]]; then
        log_err "Vui lòng chỉ định rõ tên site/domain cần mở khóa (ví dụ: acma security wp-unlock example.com)."
        return 1
    fi

    local web_user="www-data"
    id -u "${web_user}" >/dev/null 2>&1 || web_user="root"

    local unlocked=0
    local wp_root
    while IFS= read -r wp_root; do
        [[ -n "${wp_root}" ]] || continue
        chown -R "${web_user}:${web_user}" "${wp_root}"
        ((unlocked += 1))
        log_warn "Đã mở khóa quyền ghi cho ${wp_root}. Hãy chạy 'acma security wp-lock ${target}' ngay sau khi cập nhật xong."
        log_security_event "WP_UNLOCK" "-" "${target}" "${wp_root}"
    done < <(_discover_wp_roots "${target}")

    if (( unlocked == 0 )); then
        log_err "Không tìm thấy site WordPress cho '${target}'."
        return 1
    fi
}
