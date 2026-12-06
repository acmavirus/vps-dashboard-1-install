# 📐 System Architecture (Acma VPS Manager — Bash Edition v1.0.0)

## 1. Sơ đồ Luồng Hoạt Động

```mermaid
flowchart TD
    Admin["System Admin (SSH)"] --> CLI["/usr/local/bin/acma (TUI Menu & Subcommands)"]
    TimerIPS["systemd: acma-ips.timer (30s)"] --> CLI
    TimerCF["systemd: acma-cf-sync.timer (Weekly)"] --> CLI

    CLI --> Core["lib/core/* (Config, Logger, Validator, Atomic Tx, Notify, UI)"]

    Core --> Sec["Phase 1: lib/modules/security/*"]
    Core --> NextPhases["Phases 2-7: domain, stack, database, app, backup, monitor"]

    Sec --> OS["SSH Hardening + Kernel sysctl + /etc/hosts Sinkhole"]
    Sec --> FW["UFW Firewall + Fail2ban"]
    Sec --> CF["Cloudflare API v4 (WAF, Origin Lock, IP Access Rules)"]
    Sec --> Web["Nginx Catch-All & Vhosts + PHP-FPM + WP Core Lockdown"]
```

## 2. Triết lý Kiến trúc
- **Zero Web-Panel Port**: Không chạy HTTP server hay WebSocket terminal trên cổng phụ. Quản trị 100% qua SSH + CLI/TUI để loại bỏ hoàn toàn bề mặt tấn công Web Panel.
- **Dual-Mode Execution**:
  - Interactive TUI Menu khi gọi `acma` không tham số.
  - Non-interactive Subcommands (`acma security harden-all`, `acma security ban <ip> [domain]`, ...) phục vụ cron, `systemd` timer và chạy từ xa qua SSH.
- **Atomic Config & Auto-Rollback**: Mọi thay đổi file cấu hình hệ thống (`sshd_config`, `nginx`, `php.ini`, `sysctl`) đều tạo bản sao lưu `.bak.<timestamp>` và kiểm tra cú pháp trước khi reload dịch vụ; tự động khôi phục nếu thất bại.
- **Pure Linux Toolchain**: Chỉ dùng `bash` (>= 4.4), `curl`, `jq`, `awk`, `sed`, `openssl`, `iproute2` (`ss`), `ufw`, `fail2ban`, `systemctl`. Không cần Go hay Python runtime trên VPS.

## 3. Phân bố Đường dẫn trên Linux VPS

| Thành phần | Đường dẫn trên VPS | Mục đích |
|---|---|---|
| **Mã nguồn & Thư viện** | `/opt/acma-vps/` | Chứa `bin/`, `lib/`, `templates/`, `config/` |
| **Executable Symlink** | `/usr/local/bin/acma` | Lệnh toàn cục cho root admin |
| **Cấu hình Hệ thống** | `/etc/acma-vps/` | `acma.conf` (`chmod 600`), `probe_patterns.conf`, `sinkhole_domains.conf`, `whitelist_ips.conf` |
| **Trạng thái Runtime** | `/var/lib/acma-vps/` | `ips_offsets.state`, cooldown timestamps của cảnh báo Telegram |
| **Nhật ký (Logs)** | `/var/log/acma-vps/` | `acma.log` (vận hành), `security.log` (IPS, ban/unban, audit) |
| **Systemd Units** | `/etc/systemd/system/` | `acma-ips.service`, `acma-ips.timer` (30s), `acma-cf-sync.service`, `acma-cf-sync.timer` |

## 4. Lộ trình Module Hóa (7 Phases)
1. **Phase 1 — Security (`lib/modules/security/`)**: Bảo mật OS/SSH/Sysctl, UFW, Fail2ban, Nginx Catch-All & Vhost Isolation, PHP-FPM & WordPress Lockdown, Cloudflare Multi-Account WAF/Origin Lock/IP Ban, IPS Log Scanner 30s & Security Audit.
2. **Phase 2 — Domain & SSL (`lib/modules/domain/`)**: Quản lý Nginx Vhost (Static, PHP, Reverse Proxy), Let's Encrypt Certbot & Cloudflare DNS Wildcard SSL.
3. **Phase 3 — LEMP Stack (`lib/modules/stack/`)**: Cài đặt và tinh chỉnh Nginx, Multi-PHP-FPM (7.4–8.4), MariaDB, Redis.
4. **Phase 4 — Database (`lib/modules/database/`)**: Quản trị MariaDB/MySQL (tạo DB + User biệt lập, phân quyền, dump/restore).
5. **Phase 5 — App & Docker (`lib/modules/app/`)**: Cài nhanh WordPress/Laravel chuẩn bảo mật và quản lý Docker containers.
6. **Phase 6 — Backup (`lib/modules/backup/`)**: Sao lưu tự động Local + Rclone Cloud (S3, Google Drive) kèm chính sách lưu giữ.
7. **Phase 7 — Monitor & Ops (`lib/modules/monitor/`)**: Theo dõi CPU/RAM/Disk/TCP, cảnh báo Telegram và quản lý Cron/Systemd.
