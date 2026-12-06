#!/usr/bin/env bash
# lib/core/backup_tx.sh — Atomic file updates, timestamped backups, and syntax-verified rollback

[[ -n "${_ACMA_BACKUP_TX_LOADED:-}" ]] && return 0
readonly _ACMA_BACKUP_TX_LOADED=1

tx_backup_file() {
    local target="$1"
    [[ -f "${target}" ]] || return 0

    local ts backup_path
    ts="$(date '+%Y%m%d_%H%M%S')"
    backup_path="${target}.bak.${ts}"
    cp -p "${target}" "${backup_path}"
    printf '%s' "${backup_path}"
}

tx_restore_file() {
    local backup_path="$1"
    local target="$2"

    if [[ -n "${backup_path}" && -f "${backup_path}" ]]; then
        cp -p "${backup_path}" "${target}"
        log_warn "Đã khôi phục cấu hình gốc từ bản sao lưu: ${backup_path}"
    else
        rm -f "${target}"
        log_warn "Đã gỡ bỏ tệp cấu hình mới tạo do kiểm tra cú pháp thất bại: ${target}"
    fi
}

# Atomically replace target_file with staged_file, run check command, and auto-rollback on failure.
# Usage: tx_apply_verified <target_file> <staged_file> <mode> [check_cmd args...]
tx_apply_verified() {
    local target="$1"
    local staged="$2"
    local mode="${3:-0644}"
    shift 3 || true

    mkdir -p "$(dirname "${target}")"
    local backup_path=""
    if [[ -f "${target}" ]]; then
        backup_path="$(tx_backup_file "${target}")"
    fi

    chmod "${mode}" "${staged}"
    cp -f "${staged}" "${target}"

    if (( $# > 0 )); then
        local check_out=""
        if ! check_out="$("$@" 2>&1)"; then
            log_err "Kiểm tra cú pháp thất bại cho ${target}: ${check_out}"
            tx_restore_file "${backup_path}" "${target}"
            return 1
        fi
    fi

    return 0
}
