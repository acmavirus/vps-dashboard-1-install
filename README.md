# Acma VPS Manager (Bash Edition)

Hệ thống Script quản trị và bảo mật máy chủ Linux (Ubuntu 22.04/24.04 & Debian 11/12) chạy thuần trên **GNU Bash**, không mở cổng Web Panel phụ, hỗ trợ đồng thời **Menu tương tác (TUI)** qua SSH và **CLI Subcommands** cho tự động hóa.

## Cài đặt nhanh trên VPS (Debian / Ubuntu)

```bash
git clone https://github.com/acmavirus/vps-dashboard-1-install.git /opt/acma-vps
cd /opt/acma-vps
sudo bash install.sh
```

Sau khi cài đặt:
- Mở giao diện Menu tương tác: `acma`
- Cấu hình API Cloudflare & Telegram: `/etc/acma-vps/acma.conf` (`chmod 600`)
- Nhật ký vận hành & bảo mật: `/var/log/acma-vps/`

## Tính năng Phase 1: Bảo mật VPS & Domain Toàn Diện

| Lệnh CLI | Mô tả chức năng |
|---|---|
| `acma security audit` | Kiểm toán 12 tiêu chí bảo mật VPS & Domain (thang điểm 100) |
| `acma security harden-all` | Gia cố toàn diện một chạm (SSH, Sysctl, UFW, Fail2ban, Sinkhole, Nginx, PHP-FPM, WP, IPS) |
| `acma security ssh-harden [port] [--no-pass]` | Gia cố SSHD, đổi cổng an toàn (mở trước UFW), khóa mật khẩu khi đã có SSH Key |
| `acma security ufw-status` | Xem trạng thái UFW kèm danh sách cổng đang mở thực tế (`ss -tlnup`) |
| `acma security nginx-harden` | Thiết lập Default Catch-All (80/443 self-signed), Auto-heal logs & cách ly Vhosts (`open_basedir`) |
| `acma security php-harden` | Khóa `disable_functions`, `expose_php` cho mọi phiên bản PHP-FPM |
| `acma security wp-lock [domain\|all]` | Khóa quyền ghi mã nguồn WordPress Core sang `root:root` |
| `acma security wp-unlock <domain>` | Mở khóa quyền ghi tạm thời khi cần cập nhật WordPress Core |
| `acma security ban <IP> [domain\|all]` | Chặn IP đồng thời trên UFW và Cloudflare Zone Access Rules |
| `acma security unban <IP>` | Gỡ chặn IP trên UFW và toàn bộ Cloudflare Active Zones |
| `acma security cf-origin-lock` | Khóa cổng `80/443` trên UFW chỉ nhận IP Cloudflare + cấu hình Nginx Real-IP |
| `acma security cf-waf-sync` | Tự động gắn Cloudflare WAF Probe Block & Rate Limit cho các domain trỏ bản ghi A về VPS |
| `acma security ips-scan` | Quét tăng dần Nginx access logs (được `acma-ips.timer` gọi mỗi 30 giây) |

## Cấu trúc Thư mục

```text
├── bin/acma                        # CLI & TUI Entrypoint
├── install.sh                      # Trình cài đặt & cập nhật trên Debian/Ubuntu
├── config/                         # Cấu hình mẫu, probe patterns, sinkhole domains
├── lib/
│   ├── core/                       # Thư viện lõi (constants, validator, backup_tx, logger, notify, ui)
│   └── modules/
│       ├── security/               # Phase 1: Bảo mật VPS, Nginx, PHP, WP, Cloudflare & IPS
│       └── {domain,stack,database,app,backup,monitor}/  # Khung mở rộng Phase 2–7
├── templates/                      # Bản mẫu Nginx, Kernel sysctl, Fail2ban, systemd, logrotate
└── tests/                          # Kiểm thử tự động với ShellCheck & Ubuntu Docker container
```

## Kiểm thử (Docker)

```bash
docker compose -f docker-compose.test.yml run --rm test
```
