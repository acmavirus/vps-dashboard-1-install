# 📏 Coding Conventions (Bash VPS Manager v1.0.0)

## 1. Tiêu chuẩn Bash Script
- **Shebang & Strict Mode**:
  - Executable entrypoints (`bin/acma`, `install.sh`): `#!/usr/bin/env bash` kèm `set -Eeuo pipefail` và `IFS=$'\n\t'`.
  - Thư viện được `source` (`lib/**/*.sh`): Khai báo `#!/usr/bin/env bash` để hỗ trợ `shellcheck`, dùng header guard (`[[ -n "${_ACMA_VALIDATOR_LOADED:-}" ]] && return 0`) tránh nạp trùng.
- **Line Endings**: **Bắt buộc LF (`\n`)** cho mọi file trong repository (được cưỡng chế qua `.gitattributes`). Tuyệt đối không để CRLF (`\r\n`).
- **ShellCheck Clean**: Code phải vượt qua `shellcheck -x` không có lỗi mức `error`/`warning`.

## 2. Quy ước Đặt tên
- **Hằng số toàn cục / Biến cấu hình**: `UPPER_SNAKE_CASE` (`ACMA_CONF_DIR`, `IPS_BAN_THRESHOLD`). Dùng `readonly` cho hằng số đường dẫn cố định.
- **Hàm (Functions)**: `lower_snake_case` có tiền tố theo module (`sec_ban_ip`, `cf_find_zone`, `ufw_safe_enable`, `tx_backup_file`).
- **Biến cục bộ trong hàm**: **Bắt buộc** khai báo `local var_name` để tránh rò rỉ scope toàn cục.

## 3. An toàn Thực thi & Bảo mật Code
- **Quoting**: Luôn bọc biến trong dấu ngoặc kép `"${var}"` để ngăn word splitting và glob expansion.
- **Cấm `eval` dữ liệu ngoài**: Tuyệt đối không dùng `eval` trên tham số CLI, tên domain, địa chỉ IP hay dòng log Nginx.
- **Input Validation trước khi gọi lệnh hệ thống**: Mọi IP, Domain, Port, Path phải đi qua các hàm kiểm tra trong `lib/core/validator.sh` trước khi truyền vào `ufw`, `sed`, `chown`, `curl`.
- **Idempotency & Atomic Rollback**:
  - Mọi thao tác sửa cấu hình phải kiểm tra sự tồn tại trước để chạy lại nhiều lần không sinh dòng trùng lặp.
  - Sửa cấu hình dịch vụ (`sshd`, `nginx`, `php-fpm`) bắt buộc dùng helper trong `lib/core/backup_tx.sh` để backup `.bak`, kiểm tra syntax (`nginx -t`, `sshd -t`) trước khi reload, và tự rollback nếu lỗi.

## 4. Giao diện CLI / TUI & Secrets
- **Plain & Clean Text**: Ngôn ngữ hiển thị ngắn gọn, rõ ràng, tự nhiên; không dùng thuật ngữ phô trương hạ tầng.
- **Secrets Management**: Không hard-code IP thật, API Keys, Tokens trong mã nguồn hoặc template. File `/etc/acma-vps/acma.conf` phải được đặt quyền `chmod 600` và `chown root:root`.

## 5. Kiểm thử (Docker-First)
- Mọi kiểm thử cú pháp (`shellcheck`), unit test validator và test sinh cấu hình phải chạy bên trong container Linux qua `docker compose -f docker-compose.test.yml run --rm test`.
