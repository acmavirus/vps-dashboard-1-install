# 💎 Core Values: AcmaDash Agent

1. **Security First**: Mọi thay đổi phải kiểm tra lỗ hổng (Injection, Path Traversal, Access Control). Auth token + 2FA TOTP đã triển khai — không làm yếu đi.
2. **Performance Driven**: Tối ưu tài nguyên VPS là ưu tiên hàng đầu. AcmaDash target < 30MB RAM — giữ binary nhẹ, cache hợp lý.
3. **Clean Code & Patterns**: Go idiomatic, handlers modular (không monolith). Svelte component-based, tách tab rõ ràng.
4. **Developer Experience**: Cấu trúc dự án dễ hiểu — `handlers_*.go` theo domain, `frontend/src/components/dashboard/` theo tab.
5. **No Placeholders**: Luôn tạo code thực thi được ngay. Hỗ trợ Windows dev simulation + Linux production.
6. **Minimal Scope**: Chỉ sửa phần liên quan đến task — không refactor lan man khi không được yêu cầu.
