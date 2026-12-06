#!/usr/bin/env bash
# lib/modules/backup/backup_mgr.sh — Site & DB backup, retention cleanup & Rclone cloud sync

[[ -n "${_ACMA_BACKUP_MGR_LOADED:-}" ]] && return 0
readonly _ACMA_BACKUP_MGR_LOADED=1

: "${ACMA_BACKUP_DIR:=/var/backups/acma-vps}"
: "${BACKUP_RETENTION_DAYS:=7}"

backup_list() {
    ui_section_title "Danh sách Bản sao lưu (${ACMA_BACKUP_DIR})"
    if [[ ! -d "${ACMA_BACKUP_DIR}" ]]; then
        log_info "Chưa có bản sao lưu nào."
        return 0
    fi
    find "${ACMA_BACKUP_DIR}" -maxdepth 1 -type f -printf '%s\t%TY-%Tm-%Td %TH:%TM\t%f\n' 2>/dev/null | \
        awk -F'\t' '{printf "%-12s %-18s %s\n", $1"B", $2, $3}'
}

backup_site() {
    local domain="${1,,}"
    is_valid_domain "${domain}" || { log_err "Tên miền không hợp lệ: '${domain}'"; return 1; }

    local site_dir="" candidate
    for candidate in "/home/${domain}" "/var/www/${domain}" "/srv/www/${domain}"; do
        if [[ -d "${candidate}" ]]; then
            site_dir="${candidate}"
            break
        fi
    done

    [[ -n "${site_dir}" ]] || { log_err "Không tìm thấy thư mục mã nguồn cho '${domain}'."; return 1; }

    mkdir -p "${ACMA_BACKUP_DIR}"
    local ts archive
    ts="$(date '+%Y%m%d_%H%M%S')"
    archive="${ACMA_BACKUP_DIR}/site_${domain}_${ts}.tar.gz"

    tar -czf "${archive}" -C "$(dirname "${site_dir}")" "$(basename "${site_dir}")"
    chmod 0600 "${archive}"
    log_ok "Đã sao lưu mã nguồn '${domain}' -> ${archive}"
}

backup_prune() {
    local days="${1:-${BACKUP_RETENTION_DAYS}}"
    [[ "${days}" =~ ^[1-9][0-9]*$ ]] || { log_err "Số ngày retention không hợp lệ: '${days}'"; return 1; }
    [[ -d "${ACMA_BACKUP_DIR}" ]] || return 0

    local removed
    removed="$(find "${ACMA_BACKUP_DIR}" -maxdepth 1 -type f \( -name '*.tar.gz' -o -name '*.sql.gz' \) -mtime +"${days}" -print -delete | wc -l)"
    log_ok "Đã dọn dẹp ${removed} bản sao lưu cũ hơn ${days} ngày."
}

backup_cloud_sync() {
    local remote="${1:-${RCLONE_REMOTE:-}}"
    if [[ -z "${remote}" ]]; then
        log_err "Chưa cấu hình RCLONE_REMOTE trong ${ACMA_CONF_FILE} hoặc truyền tham số remote (vd: gdrive:vps-backups)."
        return 1
    fi
    acma_has_cmd rclone || { log_err "Chưa cài đặt 'rclone' trên máy chủ."; return 1; }
    mkdir -p "${ACMA_BACKUP_DIR}"

    rclone copy "${ACMA_BACKUP_DIR}" "${remote}" --transfers=2
    log_ok "Đã đồng bộ bản sao lưu lên Cloud (${remote})."
}
