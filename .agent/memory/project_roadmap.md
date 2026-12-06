# 🗺️ Project Roadmap (Acma VPS Manager — Bash Edition)

> **Cập nhật**: 2026-12-06 — Phiên bản mục tiêu: **v1.0.0 (Phase 1)**

---

## Phase 1: Bảo mật Domain & VPS Toàn Diện ⏳ (Đang triển khai)
- [ ] **Core Framework (`lib/core/`)**: Config loader, structured logger, input validator, atomic backup/rollback transaction, OS detection, Telegram notifier, TUI helper.
- [ ] **VPS & OS Hardening**: SSH hardening chống lockout, Fail2ban SSH jail, Kernel `sysctl` network hardening, C&C outbound sinkhole (`/etc/hosts`).
- [ ] **UFW Firewall Manager**: Quản trị rules an toàn, hiển thị listening ports (`ss -tlnup`), bảo vệ cổng SSH động.
- [ ] **Domain & Nginx Security**: Default Catch-All (`00-default.conf` HTTP 80 & HTTPS 443 self-signed), Cloudflare Real-IP, Vhost isolation (`open_basedir`, chặn `uploads/*.php`, `/xmlrpc.php`, dotfiles, security headers), Auto-heal Nginx logs.
- [ ] **PHP-FPM & WordPress Lockdown**: Khóa `disable_functions`/`expose_php` đa phiên bản PHP và khóa quyền ghi WordPress core (`wp-lock` / `wp-unlock`).
- [ ] **Cloudflare Edge Integration**: Hỗ trợ đa tài khoản (`CF_EMAIL`/`CF_KEY` & `CF_TOKEN` `1..5`), Origin IP Lock trên UFW, tự động đồng bộ WAF Custom Rule chặn probe & Rate Limit, Dual-layer IP Ban/Unban.
- [ ] **IPS Engine & Flood Detector**: Quét log tăng dần mỗi 30s qua `systemd` timer (`acma-ips.timer`), auto-ban UFW + Cloudflare, cảnh báo Spam/Flood qua Telegram.
- [ ] **Security Audit**: Công cụ chấm điểm bảo mật 0–100 kiểm tra toàn diện VPS & Domain (`acma security audit`).

## Phase 2: Quản lý Tên miền, Vhost & SSL 📋 (Kế hoạch)
- [ ] Thêm/xóa/bật/tắt website (Static HTML, PHP Application, Reverse Proxy) tích hợp sẵn chuẩn bảo mật Phase 1.
- [ ] Cấp phát & gia hạn SSL Let's Encrypt (`certbot`) và Wildcard SSL qua Cloudflare DNS Challenge.
- [ ] Chuẩn hóa redirect `www` ↔ `non-www` và kiểm tra sức khỏe HTTP/SSL hàng loạt.

## Phase 3: LEMP Stack & Multi-PHP Manager 📋 (Kế hoạch)
- [ ] Cài đặt tự động Nginx mainline/stable, MariaDB, Redis và nhiều phiên bản PHP-FPM (7.4 – 8.4).
- [ ] Tinh chỉnh `php.ini` và FPM pool theo dung lượng RAM thực tế của VPS; bật/tắt PHP extensions.

## Phase 4: Quản lý Cơ sở dữ liệu (MariaDB/MySQL) 📋 (Kế hoạch)
- [ ] Tạo/xóa Database + User biệt lập với mật khẩu ngẫu nhiên mạnh.
- [ ] Sao lưu nhanh (`mysqldump` nén `.sql.gz`), phục hồi và tối ưu cấu hình InnoDB.

## Phase 5: Cài đặt Nhanh Ứng dụng & Docker 📋 (Kế hoạch)
- [ ] One-click cài đặt WordPress / Laravel chuẩn quyền hạn & tự động khóa bảo mật core.
- [ ] Quản lý vòng đời Docker containers, volumes và Nginx reverse proxy đi kèm.

## Phase 6: Sao lưu Tự động Local & Cloud 📋 (Kế hoạch)
- [ ] Đóng gói mã nguồn + database theo lịch cron/systemd timer.
- [ ] Đồng bộ lên S3 / Google Drive qua `rclone` kèm chính sách tự xóa bản cũ (retention).

## Phase 7: Giám sát Tài nguyên & Bảo trì Hệ thống 📋 (Kế hoạch)
- [ ] Tổng quan tải hệ thống (CPU, RAM, Disk, I/O, Top IPs kết nối TCP, trạng thái dịch vụ).
- [ ] Cảnh báo ngưỡng tài nguyên (CPU > 90%, Disk > 85%, TCP spike) qua Telegram và quản lý Cronjobs.
