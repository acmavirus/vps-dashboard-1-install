# 🌐 VPS Management Guidelines (Acma VPS Manager — Bash Edition)

## 1. Cài đặt & Cập nhật trên Linux VPS
```bash
# Cài đặt trực tiếp từ thư mục mã nguồn
sudo bash install.sh
```
Sau khi cài đặt:
- Mã nguồn được đặt tại `/opt/acma-vps`
- Lệnh CLI toàn cục: `/usr/local/bin/acma`
- File cấu hình bảo mật (`0600`): `/etc/acma-vps/acma.conf`
- Nhật ký: `/var/log/acma-vps/acma.log` và `/var/log/acma-vps/security.log`

## 2. Cấu hình `/etc/acma-vps/acma.conf`
```ini
# Telegram Alerts (Optional)
TELEGRAM_BOT_TOKEN=""
TELEGRAM_CHAT_ID=""

# Cloudflare Credentials (Single hoặc Multi-Account 1..5)
CF_EMAIL=""
CF_KEY=""
CF_TOKEN=""

CF_EMAIL_1=""
CF_KEY_1=""
CF_TOKEN_1=""

# IPS Configuration
IPS_AUTO_BAN="true"
IPS_BAN_THRESHOLD="1"
IPS_SPAM_MED_REQ="50"
IPS_SPAM_HIGH_REQ="150"
IPS_SPAM_CRIT_REQ="300"
```

## 3. Các Lệnh Quản Trị Nhanh (Phase 1 — Security)
```bash
# Mở Menu tương tác TUI
acma

# Kiểm tra & chấm điểm bảo mật toàn diện (0-100)
acma security audit

# Gia cố bảo mật toàn bộ VPS, SSH, Sysctl, Nginx, PHP-FPM, WordPress, Sinkhole
acma security harden-all

# Chặn / Gỡ chặn IP đồng thời trên UFW & Cloudflare
acma security ban <IP> [domain]
acma security unban <IP>

# Chỉ cho phép dải IP Cloudflare vào port 80/443 + cấu hình Nginx Real-IP
acma security cf-origin-lock

# Đồng bộ WAF Probe Block & Rate Limit trên Cloudflare cho các domain trỏ về VPS
acma security cf-waf-sync

# Khóa / Mở khóa quyền ghi mã nguồn WordPress
acma security wp-lock all
acma security wp-unlock <domain>

# Kiểm tra trạng thái IPS Timer (quét mỗi 30s)
systemctl status acma-ips.timer
journalctl -u acma-ips.service -n 50 --no-pager
```

## 4. Troubleshooting
- **Nginx reload lỗi**: Script tự động rollback từ file `.bak.<timestamp>`, có thể kiểm tra chi tiết bằng `nginx -t` và xem `/var/log/acma-vps/acma.log`.
- **Khôi phục truy cập HTTP/HTTPS trực tiếp (tắt Cloudflare Origin Lock)**: Chạy `acma security cf-origin-unlock` để mở lại cổng `80/tcp` và `443/tcp` công khai trên UFW.
- **Kiểm tra danh sách IP đang bị chặn**: `acma security list-bans` hoặc `ufw status numbered`.
