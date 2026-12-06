# ⚡ Slash Commands & Workflows (AcmaDash v3.1.0)

Sử dụng các lệnh này để kích hoạt quy trình làm việc tự động.

## 🚀 Commands

### `/check-status`
- **Mục tiêu**: Kiểm tra trạng thái hệ thống và project.
- **Hành động**:
  ```powershell
  go run . -v
  go test ./...
  cd frontend && npm run build
  ```

### `/fix-bug`
- **Mục tiêu**: Quy trình sửa lỗi chuẩn.
- **Hành động**: Đọc logs → xác định handler file liên quan → fix → test → build.

### `/new-feature`
- **Mục tiêu**: Thêm API endpoint hoặc UI tab mới.
- **Hành động**:
  1. Tạo/sửa `handlers_*.go` + register route trong `main.go`
  2. Tạo Svelte component trong `frontend/src/components/dashboard/`
  3. Thêm tab vào `appTabsExtended` trong `App.svelte`
  4. Cập nhật `types.ts` nếu cần interface mới
  5. Build & test

### `/optimize`
- **Mục tiêu**: Tối ưu hiệu năng.
- **Hành động**: Rà soát gopsutil calls, cache TTL, SSE payload size, Svelte re-render.

### `/deploy-local`
- **Mục tiêu**: Build và chạy project local.
- **Hành động**:
  ```powershell
  make build
  .\vps-dash.exe
  ```

### `/deploy-vps`
- **Mục tiêu**: Deploy lên VPS production.
- **Hành động**:
  ```powershell
  .\scripts\deploy-vps.ps1
  ```

## 🌊 Standard Workflow

1. **Phân tích**: Đọc `knowledge_base/acmadash_logic.md` + handler file liên quan.
2. **Thực hiện**: Tuân thủ `golang_backend.md` + `frontend_svelte.md`.
3. **Kiểm tra**: `go test ./...` + `npm run build` + security review qua `security_policy.md`.
4. **Ghi chép**: Cập nhật `memory/decision_log.md` nếu có quyết định kỹ thuật quan trọng.

## 📁 File Reference Map

| Task domain | Backend file | Frontend component |
|---|---|---|
| Auth/2FA | `handlers_auth.go` | `SettingsTab.svelte` |
| System/Stats | `handlers_system.go` | `OverviewTab.svelte` |
| Domains/SSL | `handlers_domains.go` | `DomainsTab.svelte`, `SSLTab.svelte` |
| Docker | `handlers_docker.go` | `DockerTab.svelte` |
| Database | `handlers_database.go` | `DatabasesTab.svelte`, `DatabaseExplorer.svelte` |
| Security | `handlers_security.go` | `SecurityTab.svelte` |
| Files | `handlers_files.go` | `FilesTab.svelte` |
| Apps | `handlers_apps.go` | `AppStoreTab.svelte` |
| Cron | `handlers_cron.go` | `CronTab.svelte` |
| Terminal | `handlers_terminal.go` | `TerminalTab.svelte` |
| PHP | `handlers_php.go` | `PHPManagerTab.svelte` |
| Backup | `handlers_backup.go` | `BackupTab.svelte` |
| PM2 | `handlers_system.go` | `NodesTab.svelte` |
| Processes | `handlers_system.go` | `ProcessesTab.svelte` |
