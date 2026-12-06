# 🧠 Acma VPS Manager — Business & Security Logic (v1.0.0)

## 1. Dual-Mode CLI & TUI
- **Interactive Menu**: Chạy `acma` không tham số sẽ hiển thị thanh trạng thái hệ thống (OS, Kernel, SSH Port, Load, RAM, Disk, trạng thái Nginx/UFW/IPS Timer) và menu 7 nhóm chức năng.
- **Headless CLI**: Chạy `acma <module> <action> [args]` phục vụ tự động hóa, `systemd` timer và quản trị nhanh qua SSH.

## 2. Atomic Configuration & Rollback (`lib/core/backup_tx.sh`)
- Trước khi thay đổi file cấu hình (`sshd_config`, vhost Nginx, `php.ini`, `sysctl`), hệ thống tạo bản sao lưu `<file>.bak.<timestamp>`.
- Thực thi lệnh kiểm tra cú pháp tương ứng (`sshd -t`, `nginx -t`, `php-fpm<ver> -t`).
- Nếu kiểm tra thất bại, tự động hoàn tác từ bản `.bak` gần nhất và trả mã lỗi rõ ràng, đảm bảo dịch vụ đang chạy không bị gián đoạn.

## 3. Bảo mật Hạ tầng VPS (`ssh_os_harden.sh`, `firewall_ufw.sh`)
- **SSH Hardening**: Tự động nhận diện cổng SSH hiện tại; hỗ trợ đổi cổng SSH an toàn (mở UFW cổng mới trước khi reload `sshd`), tắt mật khẩu rỗng, giới hạn `MaxAuthTries 3`, cấu hình Fail2ban jail cho cổng SSH thực tế.
- **Kernel Sysctl**: Chống SYN Flood (`tcp_syncookies=1`), chống IP Spoofing (`rp_filter=1`), vô hiệu hóa ICMP redirects.
- **UFW Manager**: Liệt kê rules kèm các cổng đang lắng nghe thực tế (`ss -tlnup`), kiểm tra regex port/action và khóa xóa nhầm rule bảo vệ cổng SSH hiện tại.
- **C&C Sinkhole**: Đồng bộ danh sách domain độc hại từ `sinkhole_domains.conf` vào `/etc/hosts` một cách idempotent.

## 4. Bảo mật Domain, Nginx, PHP-FPM & WordPress (`nginx_domain_sec.sh`, `php_wp_lockdown.sh`)
- **Default Catch-All (`00-default.conf`)**: Lắng nghe `80` và `443` (chứng chỉ tự ký `/etc/nginx/ssl/default.{crt,key}`), trả về trang bảo trì tĩnh trung tính cho mọi truy vấn IP trực tiếp hoặc domain lạ.
- **Cloudflare Real-IP**: Cập nhật `/etc/nginx/conf.d/cloudflare-realip.conf` để Nginx ghi nhận đúng IP thật của khách truy cập từ header `CF-Connecting-IP`.
- **Vhost Isolation**: Tiêm `open_basedir` riêng cho từng site PHP, chặn dotfiles nhạy cảm (`/.env`, `/.git`, `/.svn`, `/.ht*`), chặn thực thi PHP trong `uploads|files`, chặn `/xmlrpc.php`, gắn Security Headers và tự động vá `access_log`/`error_log` bị thiếu.
- **PHP-FPM Hardening**: Áp dụng `disable_functions`, `expose_php = Off`, `cgi.fix_pathinfo = 0` trên mọi phiên bản `/etc/php/*/fpm/php.ini`.
- **WordPress Lockdown**: Chuyển quyền sở hữu `wp-admin`, `wp-includes`, `*.php` gốc về `root:root` (`755`/`644`), giữ `www-data:www-data` cho `wp-content/uploads`, hỗ trợ mở khóa tạm thời (`wp-unlock`) khi cần cập nhật.

## 5. Cloudflare Edge & IPS 30s (`cloudflare_edge.sh`, `ips_engine.sh`)
- **Multi-Account Cloudflare**: Đọc `CF_EMAIL`/`CF_KEY` và `CF_TOKEN` (`1..5`), tự cắt tỉa subdomain tìm đúng Apex Zone ID.
- **Origin IP Lock**: Cấu hình UFW chỉ cho phép IPv4/IPv6 Cloudflare vào cổng `80`/`443` và chặn truy cập trực tiếp vào IP gốc.
- **WAF Sync**: Tự động gắn WAF Custom Rule chặn probe path nhạy cảm, Rate Limit & Bot Fight Mode cho các zone có bản ghi `A` trỏ về IP VPS; tự gỡ rule khỏi zone không còn trỏ về VPS.
- **IPS Incremental Scan (30s)**: Theo dõi `inode` + `byte offset` của Nginx access logs, tự động chặn IP dò quét trên cả UFW lẫn Cloudflare (bỏ qua RFC1918, Cloudflare IPs, IP SSH hiện tại và whitelist), đồng thời phát hiện HTTP Flood/Spam theo ngưỡng `50 / 150 / 300` requests/30s và cảnh báo qua Telegram.
