#!/usr/bin/env bash
# lib/modules/stack/php_mgr.sh — Multi-PHP versions, php.ini tuning & extension toggle

[[ -n "${_ACMA_PHP_MGR_LOADED:-}" ]] && return 0
readonly _ACMA_PHP_MGR_LOADED=1

php_list_versions() {
    ui_section_title "Các phiên bản PHP-FPM trên hệ thống"
    if [[ ! -d "${ACMA_PHP_ETC_DIR}" ]]; then
        log_info "Chưa cài đặt PHP trong ${ACMA_PHP_ETC_DIR}."
        return 0
    fi

    local ver_dir ver ini st
    printf '%-10s %-14s %-34s\n' "VERSION" "FPM STATUS" "INI PATH"
    ui_line
    for ver_dir in "${ACMA_PHP_ETC_DIR}"/*; do
        [[ -d "${ver_dir}/fpm" ]] || continue
        ver="$(basename "${ver_dir}")"
        ini="${ver_dir}/fpm/php.ini"
        st="$(acma_service_status "php${ver}-fpm" || true)"
        printf '%-10s %-23s %-34s\n' "${ver}" "$(ui_badge_status "${st}")" "${ini}"
    done
}

php_set_ini_option() {
    local ver="$1"
    local key="$2"
    local val="$3"

    case "${key}" in
        upload_max_filesize|post_max_size|memory_limit|max_execution_time|max_input_vars) ;;
        *)
            log_err "Tham số php.ini không được phép chỉnh sửa qua CLI: '${key}'"
            return 1
            ;;
    esac

    local ini="${ACMA_PHP_ETC_DIR}/${ver}/fpm/php.ini"
    [[ -f "${ini}" ]] || { log_err "Không tìm thấy ${ini}"; return 1; }

    local staged
    staged="$(mktemp)"
    cp -f "${ini}" "${staged}"
    _set_php_ini_directive "${staged}" "${key}" "${val}"

    local fpm_bin="php-fpm${ver}"
    if acma_has_cmd "${fpm_bin}"; then
        tx_apply_verified "${ini}" "${staged}" 0644 "${fpm_bin}" -t || { rm -f "${staged}"; return 1; }
    else
        tx_apply_verified "${ini}" "${staged}" 0644
    fi
    rm -f "${staged}"

    if acma_has_cmd systemctl && [[ -d /run/systemd/system ]]; then
        systemctl reload-or-restart "php${ver}-fpm" 2>/dev/null || true
    fi
    log_ok "Đã cập nhật PHP ${ver}: ${key} = ${val}"
}

php_toggle_extension() {
    local ver="$1"
    local ext="$2"
    local mode="${3:-enable}"

    if [[ ! "${ext}" =~ ^[a-zA-Z0-9_-]+$ ]]; then
        log_err "Tên extension không hợp lệ: '${ext}'"
        return 1
    fi

    if [[ "${mode}" == "enable" ]] && acma_has_cmd phpenmod; then
        phpenmod -v "${ver}" -s fpm "${ext}"
        log_ok "Đã bật extension '${ext}' cho PHP ${ver}."
    elif [[ "${mode}" == "disable" ]] && acma_has_cmd phpdismod; then
        phpdismod -v "${ver}" -s fpm "${ext}"
        log_warn "Đã tắt extension '${ext}' cho PHP ${ver}."
    else
        log_err "Không tìm thấy phpenmod/phpdismod hoặc mode không hợp lệ (${mode})."
        return 1
    fi

    if acma_has_cmd systemctl && [[ -d /run/systemd/system ]]; then
        systemctl reload-or-restart "php${ver}-fpm" 2>/dev/null || true
    fi
}
