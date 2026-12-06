# 🗺️ Project Roadmap (Acma VPS Manager — Bash Edition)

> **Cập nhật**: 2026-12-06 — Phiên bản mục tiêu: **v1.0.0 (Phase 1)**

---

## Phase 1: Bảo mật Domain & VPS Toàn Diện ✅ (Hoàn thành)
- [x] **Core Framework (`lib/core/`)**: Config loader, structured logger, input validator, atomic backup/rollback transaction, OS detection, Telegram notifier, TUI helper.
- [x] **VPS & OS Hardening**: SSH hardening chống lockout, Fail2ban SSH jail, Kernel `sysctl` network hardening, C&C outbound sinkhole (`/etc/hosts`).
- [x] **UFW Firewall Manager**: Quản trị rules an toàn, hiển thị listening ports (`ss -tlnup`), bảo vệ cổng SSH động.
- [x] **Domain & Nginx Security**: Default Catch-All (`00-default.conf` HTTP 80 & HTTPS 443 self-signed), Cloudflare Real-IP, Vhost isolation (`open_basedir`, chặn `uploads/*.php`, `/xmlrpc.php`, dotfiles, security headers), Auto-heal Nginx logs.
- [x] **PHP-FPM & WordPress Lockdown**: Khóa `disable_functions`/`expose_php` đa phiên bản PHP và khóa quyền ghi WordPress core (`wp-lock` / `wp-unlock`).
- [x] **Cloudflare Edge Integration**: Hỗ trợ đa tài khoản (`CF_EMAIL`/`CF_KEY` & `CF_TOKEN` `1..5`), Origin IP Lock trên UFW, tự động đồng bộ WAF Custom Rule chặn probe & Rate Limit, Dual-layer IP Ban/Unban.
- [x] **IPS Engine & Flood Detector**: Quét log tăng dần mỗi 30s qua `systemd` timer (`acma-ips.timer`), auto-ban UFW + Cloudflare, cảnh báo Spam/Flood qua Telegram.
- [x] **Security Audit**: Công cụ chấm điểm bảo mật 0–100 kiểm tra toàn diện VPS & Domain (`acma security audit`).

## Phase 2: Quản lý Tên miền, Vhost & SSL ✅ (Hoàn thành)
- [x] Thêm/xóa/bật/tắt website (Static HTML, PHP Application, Reverse Proxy) tích hợp sẵn chuẩn bảo mật Phase 1.
- [x] Cấp phát & gia hạn SSL Let's Encrypt (`certbot`) và Wildcard SSL qua Cloudflare DNS Challenge.

## Phase 3: LEMP Stack & Multi-PHP Manager ✅ (Hoàn thành)
- [x] Cài đặt tự động Nginx, MariaDB, Redis và nhiều phiên bản PHP-FPM (7.4 – 8.4).
- [x] Tinh chỉnh `php.ini` (`memory_limit`, `upload_max_filesize`, `post_max_size`, `max_execution_time`) và bật/tắt PHP extensions.

## Phase 4: Quản lý Cơ sở dữ liệu (MariaDB/MySQL) ✅ (Hoàn thành)
- [x] Tạo/xóa Database + User biệt lập với mật khẩu ngẫu nhiên mạnh.
- [x] Sao lưu nhanh (`mysqldump` nén `.sql.gz`) và phục hồi (import `.sql`/`.sql.gz`).

## Phase 5: Cài đặt Nhanh Ứng dụng & Docker ✅ (Hoàn thành)
- [x] One-click cài đặt WordPress chuẩn quyền hạn, tự động tạo DB & khóa bảo mật core (`wp-lock`).
- [x] Quản lý vòng đời Docker containers (`start`, `stop`, `restart`, `logs`, `rm`).

## Phase 6: Sao lưu Tự động Local & Cloud ✅ (Hoàn thành)
- [x] Đóng gói mã nguồn website `.tar.gz` và dọn dẹp theo chính sách lưu giữ (`prune`).
- [x] Đồng bộ lên S3 / Google Drive qua `rclone`.

## Phase 7: Giám sát Tài nguyên & Bảo trì Hệ thống ✅ (Hoàn thành)
- [x] Tổng quan tải hệ thống (Uptime, Load, RAM, Disk, Top 10 IPs kết nối TCP).
- [x] Cảnh báo ngưỡng tài nguyên (Disk >= 85%, TCP >= 2000) qua Telegram và xem Cronjobs.
