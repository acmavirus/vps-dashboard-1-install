#!/usr/bin/env bash
# tests/run_tests.sh — Automated CRLF check, ShellCheck static analysis, and Phase 1 integration tests

set -Eeuo pipefail
IFS=$'\n\t'

PASS_COUNT=0
FAIL_COUNT=0

assert_eq() {
    local expected="$1"
    local actual="$2"
    local msg="$3"
    if [[ "${expected}" == "${actual}" ]]; then
        printf '  [PASS] %s\n' "${msg}"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        printf '  [FAIL] %s (expected="%s", actual="%s")\n' "${msg}" "${expected}" "${actual}" >&2
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
}

assert_true() {
    local msg="$1"
    shift
    if "$@"; then
        printf '  [PASS] %s\n' "${msg}"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        printf '  [FAIL] %s\n' "${msg}" >&2
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
}

assert_false() {
    local msg="$1"
    shift
    if ! "$@"; then
        printf '  [PASS] %s\n' "${msg}"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        printf '  [FAIL] %s (expected false, got true)\n' "${msg}" >&2
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
}

echo "=== [1/4] Checking LF line endings (no CRLF allowed) ==="
CRLF_FILES="$(grep -rnU $'\r' bin/ install.sh lib/ config/ templates/ tests/ 2>/dev/null || true)"
assert_eq "" "${CRLF_FILES}" "All scripts, configs, and templates use pure LF line endings"

echo "=== [2/4] Running ShellCheck static analysis ==="
assert_true "ShellCheck passes with zero warnings/errors" \
    shellcheck -x bin/acma install.sh lib/core/*.sh lib/modules/*/*.sh tests/run_tests.sh

echo "=== [3/4] Testing Core Validators & Protected IP Guards ==="
SANDBOX="$(mktemp -d)"
cp -R /workspace/. "${SANDBOX}/repo"

export ACMA_ROOT_DIR="${SANDBOX}/repo"
export ACMA_ETC_DIR="${SANDBOX}/etc/acma-vps"
export ACMA_LOG_DIR="${SANDBOX}/var/log/acma-vps"
export ACMA_STATE_DIR="${SANDBOX}/var/lib/acma-vps"
export ACMA_HOSTS_FILE="${SANDBOX}/etc/hosts"
export ACMA_PHP_ETC_DIR="${SANDBOX}/etc/php"
export SSH_CONNECTION="198.51.100.77 54321 203.0.113.10 2404"
export VPS_PUBLIC_IP="203.0.113.10"

mkdir -p "${ACMA_ETC_DIR}" "${ACMA_LOG_DIR}" "${ACMA_STATE_DIR}"
printf '127.0.0.1 localhost\n' > "${ACMA_HOSTS_FILE}"

# shellcheck source=lib/core/constants.sh
source "${ACMA_ROOT_DIR}/lib/core/constants.sh"
# shellcheck source=lib/core/os_detect.sh
source "${ACMA_ROOT_DIR}/lib/core/os_detect.sh"
# shellcheck source=lib/core/logger.sh
source "${ACMA_ROOT_DIR}/lib/core/logger.sh"
# shellcheck source=lib/core/validator.sh
source "${ACMA_ROOT_DIR}/lib/core/validator.sh"

assert_true  "Valid domain shop.example.com" is_valid_domain "shop.example.com"
assert_false "Reject shell injection domain" is_valid_domain "bad;rm -rf /"
assert_true  "Valid IPv4 8.8.8.8" is_valid_ipv4 "8.8.8.8"
assert_false "Reject invalid octet 999.1.1.1" is_valid_ipv4 "999.1.1.1"
assert_true  "Detect RFC1918 192.168.1.50 as protected" is_protected_ip "192.168.1.50"
assert_true  "Detect loopback 127.0.0.1 as protected" is_protected_ip "127.0.0.1"
assert_true  "Detect active SSH client IP 198.51.100.77 as protected" is_protected_ip "198.51.100.77"
assert_true  "Detect VPS own public IP 203.0.113.10 as protected" is_protected_ip "203.0.113.10"
assert_false "External attacker IP 45.33.32.156 is NOT protected" is_protected_ip "45.33.32.156"
assert_true  "Safe webroot /home/shop.com/public" is_safe_webroot_path "/home/shop.com/public"
assert_false "Reject root system path /etc/nginx" is_safe_webroot_path "/etc/nginx"
assert_false "Reject traversal /var/www/../etc" is_safe_webroot_path "/var/www/../etc"

echo "=== [4/4] Testing Phase 1 Security Modules (Nginx, PHP-FPM, WP Lock, Sinkhole, IPS, Audit) ==="
# Prepare realistic Nginx, PHP-FPM, and WordPress structures inside container
export ACMA_NGINX_DIR="/etc/nginx"
export ACMA_NGINX_LOG_DIR="/var/log/nginx"

mkdir -p "${ACMA_PHP_ETC_DIR}/8.3/fpm"
cat <<'EOF' > "${ACMA_PHP_ETC_DIR}/8.3/fpm/php.ini"
[PHP]
expose_php = On
;disable_functions =
;cgi.fix_pathinfo=1
EOF

# Create a sample PHP Nginx vhost missing logs, security snippet, and open_basedir
cat <<'EOF' > /etc/nginx/sites-available/demo-site.com.conf
server {
    listen 80;
    server_name demo-site.com;
    root /var/www/demo-site.com;
    index index.php index.html;

    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }

    location ~ \.php$ {
        fastcgi_pass 127.0.0.1:9000;
    }
}
EOF
ln -sfn /etc/nginx/sites-available/demo-site.com.conf /etc/nginx/sites-enabled/demo-site.com.conf

# Create a sample WordPress installation owned by www-data
mkdir -p /var/www/demo-site.com/{wp-admin,wp-includes,wp-content/uploads}
touch /var/www/demo-site.com/wp-config.php /var/www/demo-site.com/index.php /var/www/demo-site.com/wp-content/uploads/pic.jpg
chown -R www-data:www-data /var/www/demo-site.com

# Run CLI commands through bin/acma
"${ACMA_ROOT_DIR}/bin/acma" --version >/dev/null
"${ACMA_ROOT_DIR}/bin/acma" security sinkhole
"${ACMA_ROOT_DIR}/bin/acma" security sinkhole  # Run twice to verify idempotency

SINKHOLE_BLOCKS="$(grep -c '^# BEGIN ACMA SINKHOLE$' "${ACMA_HOSTS_FILE}")"
assert_eq "1" "${SINKHOLE_BLOCKS}" "Sinkhole block in /etc/hosts is strictly idempotent"

"${ACMA_ROOT_DIR}/bin/acma" security nginx-harden
assert_true "Nginx configuration passes real 'nginx -t' syntax check after Catch-All & Vhost hardening" nginx -t
assert_true "00-default.conf Catch-All enabled" test -L /etc/nginx/sites-enabled/00-default.conf
assert_true "Auto-healed access_log injected into demo-site.com.conf" grep -Fq "demo-site.com_access.log" /etc/nginx/sites-available/demo-site.com.conf
assert_true "Security snippet injected into demo-site.com.conf" grep -Fq "snippets/acma-security.conf" /etc/nginx/sites-available/demo-site.com.conf
assert_true "PHP open_basedir isolation injected into demo-site.com.conf" grep -Fq 'open_basedir=/var/www/demo-site.com/:/tmp/:/proc/' /etc/nginx/sites-available/demo-site.com.conf

"${ACMA_ROOT_DIR}/bin/acma" security php-harden
assert_true "PHP-FPM disable_functions applied" grep -Fq "disable_functions = exec,passthru,shell_exec" "${ACMA_PHP_ETC_DIR}/8.3/fpm/php.ini"
assert_true "PHP-FPM expose_php = Off applied" grep -Fq "expose_php = Off" "${ACMA_PHP_ETC_DIR}/8.3/fpm/php.ini"

"${ACMA_ROOT_DIR}/bin/acma" security wp-lock demo-site.com
assert_eq "root"     "$(stat -c '%U' /var/www/demo-site.com/wp-admin)" "wp-admin locked to root"
assert_eq "640"      "$(stat -c '%a' /var/www/demo-site.com/wp-config.php)" "wp-config.php restricted to 0640"
assert_eq "www-data" "$(stat -c '%U' /var/www/demo-site.com/wp-content/uploads)" "wp-content/uploads remains writable by www-data"

# Test incremental IPS log scan (probe detection + protected IP exclusion)
cat <<'EOF' > /var/log/nginx/demo-site.com_access.log
198.51.100.77 - - [06/Dec/2026:20:00:01 +0700] "GET /.env HTTP/1.1" 403 150 "-" "AdminCheck/1.0"
198.51.100.200 - - [06/Dec/2026:20:00:02 +0700] "GET /.env HTTP/1.1" 404 150 "-" "BadScanner/1.0"
198.51.100.201 - - [06/Dec/2026:20:00:03 +0700] "GET /index.html HTTP/1.1" 200 512 "-" "Mozilla/5.0"
EOF

IPS_SCAN_FROM_START=1 "${ACMA_ROOT_DIR}/bin/acma" security ips-scan
assert_true  "Attacker 198.51.100.200 logged in security.log for /.env probe" grep -Fq "ip=198.51.100.200" "${ACMA_LOG_DIR}/security.log"
assert_false "Admin SSH IP 198.51.100.77 was NOT banned despite hitting /.env" grep -Fq "ip=198.51.100.77" "${ACMA_LOG_DIR}/security.log"

# Run second scan without new log lines -> should NOT re-ban 198.51.100.200 (incremental offset check)
"${ACMA_ROOT_DIR}/bin/acma" security ips-scan
BAN_OCCURRENCES="$(grep -c "ip=198.51.100.200" "${ACMA_LOG_DIR}/security.log")"
assert_eq "1" "${BAN_OCCURRENCES}" "Incremental byte-offset prevents duplicate ban on already scanned lines"

# Run full security audit
"${ACMA_ROOT_DIR}/bin/acma" security audit >/dev/null
assert_true "Security audit command executed cleanly" true

echo "=== [5/5] Testing Phases 2-7 CLI Modules (Domain, Stack, DB, App, Backup, Monitor) ==="
export ACMA_WEBROOT_BASE="${SANDBOX}/home"
export ACMA_BACKUP_DIR="${SANDBOX}/backups"
mkdir -p "${ACMA_WEBROOT_BASE}" "${ACMA_BACKUP_DIR}"

"${ACMA_ROOT_DIR}/bin/acma" domain create phase2-test.com php 8.3
assert_true "Domain create generates Nginx vhost with security snippet & open_basedir" \
    grep -Fq "snippets/acma-security.conf" /etc/nginx/sites-available/phase2-test.com.conf
assert_true "Nginx syntax passes after domain create" nginx -t

"${ACMA_ROOT_DIR}/bin/acma" domain disable phase2-test.com
assert_false "Domain disable removes sites-enabled symlink" test -L /etc/nginx/sites-enabled/phase2-test.com.conf

"${ACMA_ROOT_DIR}/bin/acma" domain enable phase2-test.com
assert_true "Domain enable restores sites-enabled symlink" test -L /etc/nginx/sites-enabled/phase2-test.com.conf

"${ACMA_ROOT_DIR}/bin/acma" stack php-set 8.3 memory_limit 512M
assert_true "Stack php-set updates memory_limit = 512M" grep -Fq "memory_limit = 512M" "${ACMA_PHP_ETC_DIR}/8.3/fpm/php.ini"

"${ACMA_ROOT_DIR}/bin/acma" domain delete phase2-test.com --with-files
assert_false "Domain delete removes vhost config" test -f /etc/nginx/sites-available/phase2-test.com.conf

"${ACMA_ROOT_DIR}/bin/acma" backup site demo-site.com
assert_true "Backup site creates .tar.gz archive" bash -c "ls '${ACMA_BACKUP_DIR}'/site_demo-site.com_*.tar.gz >/dev/null 2>&1"

"${ACMA_ROOT_DIR}/bin/acma" monitor overview >/dev/null
assert_true "Monitor overview executes cleanly" true

echo "============================================================"
printf 'Test Summary: %d passed, %d failed\n' "${PASS_COUNT}" "${FAIL_COUNT}"
echo "============================================================"
(( FAIL_COUNT == 0 ))
