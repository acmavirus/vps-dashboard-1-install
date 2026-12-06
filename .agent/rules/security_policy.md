# 🛡️ Security Policy (Acma VPS Manager — Bash Edition v1.0.0)

## 1. Zero-Port Access Control & SSH Security
1. **Không mở cổng Web Panel**: Quản trị hệ thống chỉ thực hiện qua SSH (`root`) bằng lệnh `acma`.
2. **Anti-Lockout SSH Guard**:
   - Trước khi bật UFW hoặc đổi cổng SSH, script bắt buộc dò cổng `sshd` thực tế đang lắng nghe và mở rule `ufw allow <ssh_port>/tcp`.
   - Chỉ cho phép tắt `PasswordAuthentication` trong `sshd_config` khi xác nhận `/root/.ssh/authorized_keys` tồn tại và chứa ít nhất một public key hợp lệ.
   - Luôn chạy `sshd -t` kiểm tra cấu hình trước khi reload dịch vụ SSH; tự động rollback nếu lỗi.
3. **Secrets File Permission**: `/etc/acma-vps/acma.conf` bắt buộc có quyền `0600` (`root:root`). Không in giá trị `CF_KEY*`, `CF_TOKEN*`, `TELEGRAM_BOT_TOKEN` ra stdout hoặc file log.

## 2. Input Validation & Execution Safety
1. **Whitelist Regex** (`lib/core/validator.sh`):
   - Domain: `^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,63}$`
   - Port / Port Range: `^[0-9]{1,5}(:[0-9]{1,5})?$` (kiểm tra khoảng `1..65535`).
   - IPv4 / IPv6: Kiểm tra định dạng chặt chẽ.
2. **Protected IP Guards**: Tuyệt đối không ban các địa chỉ:
   - Loopback (`127.0.0.0/8`, `::1`), Link-local, Private RFC1918 (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`).
   - IP công khai của chính VPS và IP phiên SSH hiện tại của quản trị viên (`$SSH_CONNECTION` / `$SSH_CLIENT`).
   - Dải IP Edge của Cloudflare và các IP trong `/etc/acma-vps/whitelist_ips.conf`.
3. **Path Bounds**:
   - Thao tác webroot giới hạn trong `/home/*`, `/var/www/*`, `/srv/www/*`.
   - Tuyệt đối chặn xóa các đường dẫn hệ thống gốc (`/`, `/etc`, `/root`, `/usr`, `/var`, `/bin`, `/sbin`, `/opt`, `/boot`, `/lib`).

## 3. Domain, Nginx, PHP-FPM & WordPress Security
1. **Nginx Default Catch-All (`00-default.conf`)**:
   - Lắng nghe `default_server` trên cả cổng `80` và `443` (chứng chỉ tự ký `/etc/nginx/ssl/default.{crt,key}`), trả về trang bảo trì tĩnh trung tính để ngăn lộ vhost đầu tiên khi bị quét theo IP.
2. **Cloudflare Real-IP (`cloudflare-realip.conf`)**:
   - Cấu hình `set_real_ip_from` cho toàn bộ dải IPv4/IPv6 Cloudflare và `real_ip_header CF-Connecting-IP;` để Nginx ghi đúng IP thật của client vào access log.
3. **Vhost Isolation & Hardening**:
   - Chặn dotfiles nhạy cảm: `location ~ /\.(?!well-known)(env|git|svn|ht|DS_Store)` → `deny all;`.
   - Chặn thực thi PHP trong thư mục upload: `location ~* /(?:uploads|files|wp-content/uploads)/.*\.php$` → `deny all;`.
   - Chặn `location = /xmlrpc.php` → `deny all;`.
   - Cô lập PHP theo từng site bằng `fastcgi_param PHP_ADMIN_VALUE "open_basedir=<site_base>/:/tmp/:/proc/";`.
   - Bật `server_tokens off;` và các HTTP Security Headers cơ bản (`X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`).
   - Tự động kiểm tra và chèn `access_log` / `error_log` riêng cho từng vhost nếu bị thiếu (`auto_heal_nginx_logs`).
4. **PHP-FPM Hardening**:
   - Áp dụng `disable_functions = exec,passthru,shell_exec,system,proc_open,popen,show_source,symlink,link,dl,pcntl_exec`, `expose_php = Off`, `cgi.fix_pathinfo = 0` cho mọi `/etc/php/*/fpm/php.ini`.
5. **WordPress Core Write Lockdown**:
   - Đặt `root:root` (`755` thư mục, `644` tệp) cho `wp-admin`, `wp-includes` và các tệp `*.php` cấp gốc; `640` cho `wp-config.php`; giữ `www-data:www-data` cho `wp-content/uploads`.

## 4. Cloudflare Edge Security & Origin Lock
1. **Multi-Account Credentials**: Hỗ trợ `CF_EMAIL`/`CF_KEY`, `CF_EMAIL_1..5`/`CF_KEY_1..5` và `CF_TOKEN` / `CF_TOKEN_1..5` (Bearer Token).
2. **Origin IP Lock**: Chỉ mở cổng `80` và `443` trên UFW cho dải IPv4/IPv6 chính thức của Cloudflare, chặn mọi truy cập trực tiếp khác (`ufw deny 80/tcp`, `ufw deny 443/tcp`).
3. **Cloudflare WAF Sync**: Tự động quét các zone có bản ghi `A` trỏ về IP VPS để gắn WAF Custom Rule chặn dò quét đường dẫn nhạy cảm, cấu hình Rate Limiting và `bot_fight_mode`; tự gỡ rule khi domain không còn trỏ về VPS.
4. **Dual-Layer Ban/Unban**: Đồng bộ chặn/gỡ chặn IP trên cả UFW lẫn Cloudflare Zone IP Access Rules.

## 5. IPS Engine & OS Hardening
1. **IPS Incremental Log Scanner (`acma-ips.timer` — 30s)**:
   - Theo dõi `inode` và `byte offset` của `/var/log/nginx/access.log`, `default_access.log` và `*_access.log`.
   - Tự động ban IP chạm ngưỡng `IPS_BAN_THRESHOLD` khi truy cập URI khớp `probe_patterns.conf`, ghi `/var/log/acma-vps/security.log` và gửi cảnh báo Telegram.
   - Phát hiện HTTP Flood / Spam theo chu kỳ 30s (`MEDIUM` >= 50 req, `HIGH` >= 150 req, `CRITICAL` >= 300 req) với cơ chế chống lặp cảnh báo (cooldown).
2. **Kernel & Host Hardening**:
   - Áp dụng `/etc/sysctl.d/99-acma-hardening.conf` (`tcp_syncookies`, `rp_filter`, chặn ICMP redirect).
   - Sinkhole các domain C&C đã biết trong `/etc/hosts` từ `sinkhole_domains.conf`.
