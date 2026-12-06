# 📑 Analysis Documentation (Acma VPS Manager — Agent Infrastructure)

Tài liệu mô tả cấu trúc thư mục `.agent/` và kiến trúc dự án **Acma VPS Manager (Bash Edition v1.0.0)**.

> **Cập nhật lần cuối**: 2026-12-06 — **v1.0.0 (Phase 1: Security)**

---

## 📂 Sơ đồ Thư mục `.agent/`
- **`identity/`**: Định nghĩa persona Senior Linux Systems & DevSecOps Specialist (`persona.md`, `values.md`, `voice_style.md`).
- **`instructions/`**: Hướng dẫn cài đặt, cấu hình và vận hành lệnh `acma` trên VPS (`vps_management.md`).
- **`knowledge_base/`**: Đặc tả chi tiết logic nghiệp vụ của hệ thống Bash VPS Manager (`acmadash_logic.md`).
- **`memory/`**: Nhật ký quyết định kỹ thuật (`decision_log.md`) và lộ trình 7 Phase (`project_roadmap.md`).
- **`rules/`**: Tiêu chuẩn code Bash (`coding_conventions.md`) và chính sách bảo mật toàn diện (`security_policy.md`).
- **`specs/`**: Kiến trúc hệ thống & phân bố tệp trên Linux (`system_architecture.md`).
- **`workflows/`**: Quy trình làm việc chuẩn (`slash_commands.md`).

---

## 🏗️ Tóm tắt Dự án (Bash Edition v1.0.0)

| Hạng mục | Giá trị |
|---|---|
| **Tên dự án** | Acma VPS Manager |
| **Lệnh CLI** | `acma` (`/usr/local/bin/acma` → `/opt/acma-vps/bin/acma`) |
| **Ngôn ngữ & Runtime** | GNU Bash >= 4.4 (`curl`, `jq`, `awk`, `sed`, `ss`, `ufw`, `fail2ban`, `systemctl`) |
| **Cổng Web Panel** | Không mở cổng Web (Quản trị 100% qua SSH TUI + CLI Subcommands) |
| **Cấu hình trung tâm** | `/etc/acma-vps/acma.conf` (`chmod 600`) |
| **Tác vụ nền** | `acma-ips.timer` (30s log scan) & `acma-cf-sync.timer` (weekly Cloudflare IP sync) |
| **Target OS** | Ubuntu 22.04 / 24.04 LTS, Debian 11 / 12 (`amd64`, `arm64`) |
