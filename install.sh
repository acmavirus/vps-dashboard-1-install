#!/usr/bin/env bash
# install.sh — Unified installer & updater for Acma VPS Manager (Debian / Ubuntu)

set -Eeuo pipefail
IFS=$'\n\t'

readonly TARGET_DIR="/opt/acma-vps"
readonly CONF_DIR="/etc/acma-vps"
readonly LOG_DIR="/var/log/acma-vps"
readonly STATE_DIR="/var/lib/acma-vps"
readonly BIN_LINK="/usr/local/bin/acma"

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    echo "[ERROR] Vui lòng chạy trình cài đặt với quyền root (sudo bash install.sh)." >&2
    exit 1
fi

if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    if [[ "${ID:-}" != "ubuntu" && "${ID:-}" != "debian" ]]; then
        echo "[WARN] Hệ điều hành '${ID:-unknown}' chưa được kiểm thử chính thức (khuyến nghị Ubuntu 22.04/24.04 hoặc Debian 11/12)." >&2
    fi
fi

echo "[INFO] Đang kiểm tra các gói phụ thuộc cơ bản..."
export DEBIAN_FRONTEND=noninteractive
REQUIRED_PKGS=(curl jq gawk sed grep coreutils iproute2 openssl ufw fail2ban ca-certificates logrotate)
MISSING_PKGS=()
for pkg in "${REQUIRED_PKGS[@]}"; do
    if ! dpkg -s "${pkg}" >/dev/null 2>&1; then
        MISSING_PKGS+=("${pkg}")
    fi
done

if (( ${#MISSING_PKGS[@]} > 0 )); then
    echo "[INFO] Đang cài đặt các gói còn thiếu: ${MISSING_PKGS[*]}..."
    apt-get update --allow-releaseinfo-change -qq || apt-get update -qq || true
    apt-get install -y -qq "${MISSING_PKGS[@]}" >/dev/null
fi

SRC_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

mkdir -p "${TARGET_DIR}" "${CONF_DIR}" "${LOG_DIR}" "${STATE_DIR}"
chmod 0700 "${CONF_DIR}" "${STATE_DIR}"
chmod 0750 "${LOG_DIR}"

if [[ "${SRC_DIR}" != "${TARGET_DIR}" ]]; then
    echo "[INFO] Đang đồng bộ mã nguồn vào ${TARGET_DIR}..."
    rm -rf "${TARGET_DIR:?}/bin" "${TARGET_DIR:?}/lib" "${TARGET_DIR:?}/templates" "${TARGET_DIR:?}/config"
    cp -R "${SRC_DIR}/bin" "${SRC_DIR}/lib" "${SRC_DIR}/templates" "${SRC_DIR}/config" "${TARGET_DIR}/"
fi

chmod 0755 "${TARGET_DIR}/bin/acma"
ln -sfn "${TARGET_DIR}/bin/acma" "${BIN_LINK}"

if [[ ! -f "${CONF_DIR}/acma.conf" ]]; then
    cp "${TARGET_DIR}/config/acma.conf.example" "${CONF_DIR}/acma.conf"
    chmod 0600 "${CONF_DIR}/acma.conf"
    echo "[OK]   Đã khởi tạo tệp cấu hình mặc định tại ${CONF_DIR}/acma.conf (chmod 600)."
fi

for cfg in probe_patterns.conf sinkhole_domains.conf; do
    if [[ ! -f "${CONF_DIR}/${cfg}" ]]; then
        cp "${TARGET_DIR}/config/${cfg}" "${CONF_DIR}/${cfg}"
        chmod 0644 "${CONF_DIR}/${cfg}"
    fi
done

if [[ ! -f "${CONF_DIR}/whitelist_ips.conf" ]]; then
    printf '# Danh sách IP/CIDR miễn trừ Auto-Ban (mỗi dòng 1 địa chỉ)\n' > "${CONF_DIR}/whitelist_ips.conf"
    chmod 0644 "${CONF_DIR}/whitelist_ips.conf"
fi

# Seed empty module directories for upcoming phases
mkdir -p "${TARGET_DIR}/lib/modules"/{domain,stack,database,app,backup,monitor}

echo "[OK]   Cài đặt hoàn tất! Chạy lệnh 'acma' để mở Menu hoặc 'acma security audit' để kiểm tra bảo mật."
