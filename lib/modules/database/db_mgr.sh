#!/usr/bin/env bash
# lib/modules/database/db_mgr.sh — MariaDB / MySQL database & isolated user management

[[ -n "${_ACMA_DB_MGR_LOADED:-}" ]] && return 0
readonly _ACMA_DB_MGR_LOADED=1

: "${ACMA_DB_BACKUP_DIR:=/var/backups/acma-db}"

_db_cli() {
    if acma_has_cmd mariadb; then
        mariadb -N -B "$@"
    elif acma_has_cmd mysql; then
        mysql -N -B "$@"
    else
        log_err "Không tìm thấy mariadb hoặc mysql client."
        return 1
    fi
}

_is_valid_db_ident() {
    local name="${1:-}"
    [[ -n "${name}" && "${#name}" -le 64 && "${name}" =~ ^[a-zA-Z0-9_]+$ ]]
}

db_list() {
    ui_section_title "Danh sách Cơ sở dữ liệu (MariaDB/MySQL)"
    _db_cli -e "SHOW DATABASES;" | grep -Ev '^(information_schema|performance_schema|mysql|sys)$' || true
}

# Create database + isolated user with strong random password
db_create() {
    local dbname="${1:-}"
    local dbuser="${2:-${dbname}}"
    local dbpass="${3:-}"

    _is_valid_db_ident "${dbname}" || { log_err "Tên database không hợp lệ (chỉ dùng chữ, số, _): '${dbname}'"; return 1; }
    _is_valid_db_ident "${dbuser}" || { log_err "Tên user không hợp lệ: '${dbuser}'"; return 1; }

    if [[ -z "${dbpass}" ]]; then
        dbpass="$(openssl rand -base64 18 | tr -dc 'a-zA-Z0-9' | head -c 16)"
    fi

    _db_cli -e "CREATE DATABASE IF NOT EXISTS \`${dbname}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
    _db_cli -e "CREATE USER IF NOT EXISTS '${dbuser}'@'localhost' IDENTIFIED BY '${dbpass}';"
    _db_cli -e "GRANT ALL PRIVILEGES ON \`${dbname}\`.* TO '${dbuser}'@'localhost'; FLUSH PRIVILEGES;"

    log_ok "Đã tạo Database '${dbname}' và User '${dbuser}'@'localhost'."
    printf '  Password: %s\n' "${dbpass}"
}

db_drop() {
    local dbname="${1:-}"
    local dbuser="${2:-}"

    _is_valid_db_ident "${dbname}" || { log_err "Tên database không hợp lệ: '${dbname}'"; return 1; }
    case "${dbname}" in
        information_schema|performance_schema|mysql|sys)
            log_err "Từ chối xóa database hệ thống: '${dbname}'"
            return 1
            ;;
    esac

    _db_cli -e "DROP DATABASE IF EXISTS \`${dbname}\`;"
    if [[ -n "${dbuser}" ]] && _is_valid_db_ident "${dbuser}"; then
        _db_cli -e "DROP USER IF EXISTS '${dbuser}'@'localhost'; FLUSH PRIVILEGES;"
    fi
    log_warn "Đã xóa Database '${dbname}'."
}

db_dump() {
    local dbname="${1:-}"
    _is_valid_db_ident "${dbname}" || { log_err "Tên database không hợp lệ: '${dbname}'"; return 1; }

    local dump_bin="mysqldump"
    acma_has_cmd mariadb-dump && dump_bin="mariadb-dump"
    acma_has_cmd "${dump_bin}" || { log_err "Không tìm thấy mysqldump/mariadb-dump."; return 1; }

    mkdir -p "${ACMA_DB_BACKUP_DIR}"
    local ts out_file
    ts="$(date '+%Y%m%d_%H%M%S')"
    out_file="${ACMA_DB_BACKUP_DIR}/${dbname}_${ts}.sql.gz"

    "${dump_bin}" --single-transaction --quick "${dbname}" | gzip -c > "${out_file}"
    chmod 0600 "${out_file}"
    log_ok "Đã sao lưu database '${dbname}' -> ${out_file}"
}

db_import() {
    local dbname="${1:-}"
    local sql_file="${2:-}"
    _is_valid_db_ident "${dbname}" || { log_err "Tên database không hợp lệ: '${dbname}'"; return 1; }
    [[ -f "${sql_file}" ]] || { log_err "Không tìm thấy tệp SQL: '${sql_file}'"; return 1; }

    if [[ "${sql_file}" == *.gz ]]; then
        gzip -dc "${sql_file}" | _db_cli "${dbname}"
    else
        _db_cli "${dbname}" < "${sql_file}"
    fi
    log_ok "Đã import '${sql_file}' vào database '${dbname}'."
}
