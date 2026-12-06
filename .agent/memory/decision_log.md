# 💾 Decision Log

## 2026-04-19: Discovery of Production Inconsistency
- **Sự kiện**: Kiểm tra VPS `15.235.199.163`.
- **Phát hiện**: 
    - Dự án đang chạy bản `v2.0.0` thông qua tiến trình thủ công (`nohup /root/vps-dash`).
    - Dịch vụ systemd `vps-dashboard` đang ở trạng thái FAILED do xung đột port 8900.
    - Cổng SSH thực tế là `2404`.
- **Quyết định**: 
    - Cập nhật thông tin này vào `.agent/instructions/vps_management.md`.
    - Duy trì tiến trình hiện tại để không gây downtime.

## 2026-04-19: Authentication & Feature Expansion (v2.2.3)
- **Quyết định**: 
    - Triển khai hệ thống Login với Token-based Auth để bảo vệ các API nhạy cảm.
    - Tích hợp tab **Nodes (PM2)** để quản lý quy trình Node.js trên VPS.
    - Tích hợp tab **Domains** để theo dõi trạng thái sống/chết của website.
- **Sự cố & Tối ưu**:
    - **Vấn đề**: Việc check HTTP status cho 40+ domain mỗi 3 giây gây quá tải CPU (100%) và MySQL.
    - **Giải quyết**: Áp dụng cache 5 phút cho kết quả check domain và sử dụng HTTP HEAD request thay vì GET.
- **Bảo mật Nginx**:
    - Chặn truy cập `xmlrpc.php` trên các site WordPress để tránh brute-force attack.
    - Chuẩn hóa redirect **www sang non-www** cho toàn bộ 40+ site để tối ưu SEO và nhất quán.

## 2026-05-19: Frontend Rewrite to Svelte & Multiple Themes Support
- **Quyết định**: 
    - Chuyển đổi toàn bộ giao diện Frontend từ React sang Svelte (Phương án B) giúp giảm dung lượng bundle tải về, tối ưu hóa bộ nhớ cho thiết bị yếu.
    - Tích hợp 5 bộ theme HSL chất lượng cao (Slate Onyx, Aurora Violet, Nordic Forest, Oceanic Abyss, Sunset Amber) kèm công cụ chuyển đổi Light/Dark mode trực tiếp trên thanh công cụ Header.
- **Kết quả tối ưu**:
    - Build bundle JS tối đa chỉ **108 KB** (so với React cũ là hơn 350 KB).
    - Code build sạch sẽ, không có bất kỳ cảnh báo biên dịch nào (0 warnings, 0 errors).
    - Đóng gói (embed) hoàn chỉnh và chạy mượt mà trên môi trường Go Gin backend.

## 2026-05-19: Redesign Interface like aaPanel (Light/Dark support)
- **Quyết định**:
    - Thiết kế lại toàn bộ cấu trúc và giao diện VPS Dashboard mô phỏng theo cấu trúc tinh gọn, trực quan của aaPanel.
    - Thiết lập Sidebar bên trái gồm logo `AcmaPanel`, danh sách menu đồng bộ màu sắc.
    - Thiết lập Header bên phải gồm profile user, OS info pill, nút Action (Update, Fix, Restart) và Theme switcher.
    - Thiết kế lại Overview Tab thành 3 vòng tròn chỉ số động (Load status, CPU usage, RAM usage) cùng biểu đồ network traffic xanh lá dạng sóng chuyên nghiệp, tính toán tốc độ Upstream/Downstream thực tế theo thời gian thực.
- **Kết quả tối ưu**:
    - Build bundle JS cuối cùng chỉ **124 KB** (bao gồm toàn bộ các tab nâng cao, icon mở rộng và cấu trúc đa theme).
    - Toàn bộ tính năng (PM2, Docker, Logs, Domains) hoạt động đồng bộ và mượt mà.

## 2026-05-19: Deploy Redesigned Dashboard to VPS
- **Quyết định**:
    - Biên dịch mã nguồn Go backend nhắm mục tiêu Linux (`GOOS=linux GOARCH=amd64`) để chạy trên VPS Debian 12.
    - Đóng gói toàn bộ tài nguyên frontend Svelte tĩnh đã được tối ưu hóa vào binary `vps-dash`.
    - Tải tệp tin thực thi lên VPS qua giao thức SCP tại đường dẫn `/usr/local/bin/vps-dash`.
    - Sao lưu bản chạy cũ thành `/usr/local/bin/vps-dash.bak`.
    - Khởi động lại service systemd `vps-dashboard` để áp dụng phiên bản giao diện aaPanel mới nhất.
- **Kết quả triển khai**:
    - Quá trình deploy hoàn tất thành công 100%. Service systemd `vps-dashboard` khởi chạy thành công và hoạt động ổn định trên cổng 8900.

## 2026-05-19: Remove Update and Fix Header Actions
- **Quyết định**:
    - Loại bỏ hai nút "Update" và "Fix" trên thanh công cụ Header của giao diện để giữ cho giao diện gọn gàng và tránh tương tác nhầm.
    - Chỉ giữ lại nút hành động "Restart" cho dịch vụ backend của bảng điều khiển.
    - Biên dịch lại frontend (bundle giảm xuống còn **122 KB**), build lại binary Linux và cập nhật lên VPS thông qua tiến trình systemd.
- **Kết quả triển khai**:
    - Đã deploy thành công phiên bản tinh gọn lên VPS. Dịch vụ hoạt động bình thường mà không có bất kỳ thời gian gián đoạn đáng kể nào.

## 2026-05-19: Implement and Deploy Phase 1 (Firewall & Security Tab)
- **Quyết định**:
    - Thực thi Giai đoạn 1 của Lộ trình phát triển: Tích hợp hệ thống quản trị tường lửa (UFW) cho VPS.
    - **Go Backend**: Viết thêm các API endpoint quản lý tường lửa:
        - `GET /api/firewall`: Lấy trạng thái hoạt động và danh sách các luật tường lửa (rules) được đánh số thứ tự từ lệnh `ufw status numbered`.
        - `POST /api/firewall/toggle`: Bật/Tắt tường lửa hệ thống qua `ufw enable` / `ufw disable`.
        - `POST /api/firewall/rules`: Thêm luật mở/đóng cổng dịch vụ hỗ trợ TCP, UDP, ALL và cơ chế lọc tham số đầu vào (Regex Port Sanitization) chống lỗi bảo mật (Shell Injection).
        - `DELETE /api/firewall/rules/:index`: Xóa luật tường lửa theo số chỉ mục thông qua lệnh `ufw delete`.
    - **Svelte Frontend**: Tạo component `SecurityTab.svelte` với giao diện chuyên nghiệp, trực quan, hỗ trợ xem danh sách cổng đang mở, bật/tắt nhanh tường lửa có cảnh báo nguy cơ, và biểu mẫu modal thêm luật mở cổng.
    - Kích hoạt tab **Security** trong thanh điều hướng sidebar và mobile menu.
- **Kết quả triển khai**:
    - Biên dịch thành công Frontend (bundle **142 KB**) và đóng gói vào binary Go Linux.
    - Đã triển khai và restart thành công dịch vụ `vps-dashboard` trên VPS. Kiểm tra thực tế dịch vụ hoạt động ổn định và phản hồi API cực nhanh.

## 2026-05-19: Implement and Deploy Phase 2 (Web File Manager & Text Editor)
- **Quyết định**:
    - Thực thi Giai đoạn 2 của Lộ trình phát triển: Quản lý tập tin trực tuyến.
    - **Go Backend**: Viết thêm 6 API endpoint hỗ trợ duyệt, thao tác và chỉnh sửa tệp tin:
        - `GET /api/files`: Duyệt danh sách file/thư mục trong đường dẫn chỉ định, trả về tên, dung lượng, quyền, thời gian sửa đổi, sắp xếp danh mục ưu tiên thư mục trước file.
        - `GET /api/files/read`: Đọc nội dung tệp tin văn bản (giới hạn kích thước tối đa 5MB để tránh quá tải bộ nhớ).
        - `POST /api/files/write`: Lưu/ghi đè nội dung tệp tin văn bản sau khi chỉnh sửa.
        - `POST /api/files/create`: Tạo file mới hoặc folder mới.
        - `POST /api/files/delete`: Xóa file/folder (chặn xóa các thư mục hệ thống tối quan trọng như `/`, `/etc`, `/root` để bảo vệ an toàn).
        - `POST /api/files/rename`: Đổi tên file hoặc folder.
    - **Svelte Frontend**: Tạo mới cấu phần `FilesTab.svelte`:
        - Hộp nhập đường dẫn (Path jump) và các lối tắt điều hướng nhanh (`/var/www`, `/etc/nginx`, `/root`).
        - Nút điều hướng quay lại cấp cha (Up/Parent Folder), thêm file, thêm folder mới, reload tải lại dữ liệu.
        - Bảng quản lý tập tin hiển thị icon chuyên biệt (Folder, File, FileText), phân chia kích thước, ngày sửa đổi, phân quyền.
        - Trình soạn thảo văn bản tích hợp (File Editor Modal) hỗ trợ đọc, ghi đè nội dung cấu hình trực tiếp từ giao diện với font chữ monospace chuyên nghiệp.
    - Kích hoạt tab **Files** trong điều hướng menu.
- **Kết quả triển khai**:
    - Biên dịch thành công Frontend (bundle đạt **174.60 KB**) và đóng gói vào Go Linux binary.
    - Deploy thành công và restart dịch vụ `vps-dashboard` trên VPS. Hoạt động duyệt file và chỉnh sửa file cấu hình thử nghiệm phản hồi nhanh, mượt mà.

## 2026-05-19: Implement and Deploy Phase 3 (SQL Database Manager & Backups)
- **Quyết định**:
    - Thực thi Giai đoạn 3 của Lộ trình phát triển: Quản lý Cơ sở Dữ liệu & Backup.
    - **Go Backend**: Viết thêm 5 API endpoint quản lý cấu hình và thao tác trên cơ sở dữ liệu:
        - `GET /api/databases`: Lấy danh sách các database hiện có trên server (loại bỏ các db hệ thống mặc định như `mysql`, `sys`, `information_schema`...). Trả về thông tin cấu hình Host, Port, User để đảm bảo kiểm soát tập trung.
        - `POST /api/databases/config`: Lưu thông tin đăng nhập SQL Server (`db_config.json`) và kiểm tra kết nối tự động trước khi ghi file.
        - `POST /api/databases`: Tạo cơ sở dữ liệu mới với bảng mã `utf8mb4_unicode_ci` chuẩn SEO.
        - `DELETE /api/databases/:name`: Xóa cơ sở dữ liệu (Drop Database) khỏi máy chủ.
        - `POST /api/databases/backup`: Thực hiện sao lưu dữ liệu bằng CLI `mysqldump`, lưu trực tiếp sang file `.sql` văn bản thuần túy trong `/var/www/backups/` để có thể tải xuống dễ dàng qua File Manager ở Giai đoạn 2.
    - **Svelte Frontend**: Tạo mới cấu phần `DatabasesTab.svelte`:
        - Biểu mẫu quản trị tài khoản kết nối (Host, Port, User, Password) tích hợp cơ chế kiểm thử lưu trữ.
        - Bảng quản lý DB: Tên DB, Charset, Địa chỉ IP, Trạng thái hoạt động, và nút Operations.
        - Tính năng sao lưu một chạm (Backup DB) hiển thị hiệu ứng trực quan lúc đang xử lý và hiển thị thông báo đường dẫn file lưu trữ rõ ràng.
    - Kích hoạt tab **Databases** trên sidebar và mobile menu.
- **Kết quả triển khai**:
    - Biên dịch thành công Frontend (bundle đạt **199.06 KB** - tối ưu hoá cao độ) và đóng gói vào Go Linux binary.
    - Triển khai và restart dịch vụ trên VPS, tự động gán cấu hình tài khoản cục bộ hoạt động thực tế để trả về chính xác 100% dữ liệu 25 database đang chạy ổn định của máy chủ.

## 2026-05-19: Support Database User & Password Creation
- **Quyết định**:
    - Nâng cấp API tạo cơ sở dữ liệu để hỗ trợ tạo tài khoản MySQL User đồng thời cấp toàn bộ quyền truy cập (Grant All Privileges) cho CSDL mới đó (giống hệt cPanel/aaPanel/1Panel).
    - **Go Backend**:
        - Sửa đổi endpoint `POST /api/databases`: chấp nhận `create_user` (bool), `username` (string), và `password` (string).
        - Thực thi tạo database trước, sau đó tạo user bằng câu lệnh SQL `CREATE USER 'username'@'%' IDENTIFIED BY 'password'`.
        - Cấp toàn quyền truy cập CSDL bằng lệnh `GRANT ALL PRIVILEGES ON db_name.* TO 'username'@'%'` để tiện kết nối từ localhost và docker container (bridge network).
        - Đảm bảo cơ chế Rollback (xóa database vừa tạo) nếu quá trình tạo user hoặc gán quyền xảy ra lỗi.
    - **Svelte Frontend**:
        - Thêm checkbox toggle: "Tự động tạo User cho Database (DB User)".
        - Thêm các ô nhập dữ liệu: Username (mặc định tự động điền trùng tên Database khi người dùng gõ phím) và Mật khẩu (tự động tạo chuỗi 14 ký tự ngẫu nhiên bảo mật cao và nút làm mới nhanh).
- **Kết quả**:
    - Build thành công bundle frontend mới (**201.92 KB**), đóng gói và triển khai ổn định lên VPS. Các thao tác tạo DB đơn lẻ hoặc kèm User đều chạy mượt mà, phân quyền SQL đầy đủ.

## 2026-05-19: Implement and Deploy Phase 4 (Docker App Store)
- **Quyết định**:
    - Thực thi Giai đoạn 4 của Lộ trình phát triển: Docker App Store (Cửa hàng Ứng dụng Một chạm) kết hợp liên thông (synergy) với hệ thống Website (Nginx Domain Proxy) và Databases.
    - **Go Backend**: Nâng cấp các API endpoint quản lý ứng dụng:
        - Lưu trữ và đồng bộ hóa trạng thái qua tệp `apps_metadata.json` cục bộ.
        - **Tự động hóa WordPress**: Khi người dùng cài đặt WordPress, backend sẽ kiểm tra cấu hình CSDL hiện tại. Nếu có cấu hình, hệ thống sẽ tự sinh cơ sở dữ liệu (`wp_xxxxxx`), tài khoản MySQL User riêng (`wp_u_xxxxxx`) với mật khẩu ngẫu nhiên bảo mật cao trên máy chủ SQL, chạy lệnh phân quyền, và khởi chạy WordPress container truyền các biến môi trường trực tiếp (`WORDPRESS_DB_HOST`, `WORDPRESS_DB_USER`...) thông qua cổng mạng nội bộ Docker (`host.docker.internal`).
        - **Ánh xạ Tên miền (Nginx Proxy)**: Nếu người dùng nhập tên miền (domain) trong biểu mẫu, backend sẽ tự động tạo file cấu hình reverse proxy tại `/etc/nginx/sites-available/<domain>.conf`, tạo liên kết mềm (symlink) sang `sites-enabled`, tự động reload Nginx, và gọi Certbot chạy nền để cấp chứng chỉ SSL Let's Encrypt tự động.
        - **Dọn dẹp sạch sẽ khi gỡ cài đặt**: Khi uninstall ứng dụng, hệ thống sẽ đọc metadata để gỡ bỏ container, xóa hoàn toàn file cấu hình Nginx proxy tương ứng và drop CSDL & User SQL của app đó để giữ máy chủ luôn sạch sẽ.
    - **Svelte Frontend**:
        - Thêm ô cấu hình tên miền "Domain Proxy (Optional)" trong hộp thoại cài đặt.
        - Thêm bảng cảnh báo tự động tạo DB MySQL & phân quyền khi chọn WordPress.
        - Trên card ứng dụng: hiển thị nút ghé thăm web "Visit <domain>" mở tab mới nếu ứng dụng đang chạy và đã được cấu hình tên miền.
- **Kết quả triển khai**:
    - Biên dịch thành công Frontend (bundle đạt **227.07 KB**) và đóng gói vào Go Linux binary.
    - Deploy thành công và restart dịch vụ trên VPS. Hoạt động kiểm tra CSDL tự động và proxy tên miền chạy cực kỳ hoàn hảo.
    - Đã bổ sung cơ chế tự động hóa 100%: Hàm `fixHostDatabaseForDocker()` được gọi ngay khi cài WordPress để tự động mở luồng mạng cho `docker0` qua UFW và sửa lỗi `bind-address` thành `0.0.0.0` trong cấu hình MariaDB. Từ nay mọi VPS mới đều có thể chạy Docker App Store mà không bị chặn kết nối CSDL nội bộ.
    - **Nâng cấp hỗ trợ Đa phiên bản (Multi-instances) & Lưu trữ bền vững (Persistent Storage)**:
        - Tái cấu trúc API `GET /api/apps`: Tự động trộn danh sách các ứng dụng đã cài từ `apps_metadata.json` (hiển thị kèm domain hoặc ID tùy chỉnh) lên đầu, và giữ nguyên catalog gốc ở dưới. Người dùng hiện có thể cài vô số trang web WordPress độc lập từ một catalog App duy nhất.
        - Tự động sinh `container_name` duy nhất (ví dụ `wordpress-app-shop-thuc-me`) để tránh trùng lặp.
        - Triển khai **Named Volumes** cho toàn bộ hệ sinh thái (WordPress, Redis, Postgres, MongoDB) giúp dữ liệu (files upload, database) không bị mất khi restart container. Khi nhấn "Uninstall", hệ thống sẽ dọn dẹp sạch sẽ cả container lẫn volume tương ứng `docker volume rm`.
    - **Tinh giản UI App Store & Hợp nhất quản lý Domain (Domain-centric Management)**:
        - Cập nhật API `/api/apps`: Không hiển thị các Docker app đã được cài đặt dưới dạng Domain Proxy (như WordPress site) trên tab Docker App Store để tránh làm rối giao diện. Các ứng dụng này sẽ được quản lý tập trung ở tab **Danh sách Domain**.
        - Cập nhật hàm `deleteDomain` trong backend: Nếu domain bị xóa thuộc về một Docker App (ví dụ: WordPress site), hệ thống sẽ tự động gỡ container, xóa Named Volume, Drop Database & User tương ứng, thu hồi cấu hình Nginx proxy và bản ghi trong metadata một cách an toàn.
    - **Mở rộng Hệ sinh thái CMS (WordPress, Joomla, Drupal, Ghost, PrestaShop)**:
        - Bổ sung 4 CMS phổ biến hàng đầu thế giới vào danh mục App Store: Joomla (PHP), Drupal (PHP), Ghost (Node.js/Headless), PrestaShop (PHP/E-commerce).
        - Trích xuất hàm chung `provisionCMSDatabase` để tự động hóa cấp phát DB biệt lập cho từng CMS.
        - Cơ chế tự động ghi credentials: Khi cài đặt CMS thành công kèm domain, thông tin cơ sở dữ liệu (Database Name, User, Password) sẽ tự động được lưu vào cột **Ghi chú (Note)** của domain đó trong tab **Danh sách Domain**, giúp người dùng copy-paste để điền vào wizard cài đặt vô cùng tiện lợi.
    - **Gỡ bỏ Tab Framework**:
        - Gỡ bỏ hoàn toàn tab "Framework" khỏi giao diện người dùng và định tuyến menu chính (`App.svelte`).
        - Loại bỏ các router API liên quan (`/api/framework/*`) khỏi file backend `main.go`.
        - Xóa file giao diện liên quan (`FrameworkTab.svelte`) để giữ cho codebase gọn gàng và tinh giản.
    - **Tích hợp Quản lý & Tạo Website kiểu 1Panel**:
        - Thiết kế & Xây dựng giao diện tạo nhanh Website mới (Modal "+ Thêm Website" trong `DomainsTab.svelte`).
        - Cho phép người dùng tùy chọn 3 loại Website: **Static (HTML)**, **PHP Application** (chọn phiên bản PHP 8.3/7.4) và **Reverse Proxy** (chuyển tiếp Port).
        - Backend (`main.go` - `/api/domains/create`) tự động cấu hình VirtualHost cho Nginx (tạo file config tương ứng và symlink), tạo thư mục Root `/var/www/<domain>`, ghi file index mẫu, tự động hóa cấp phát MySQL Database & User (nếu chọn PHP + Database), tự động lưu trữ thông tin DB vào note của domain, và gọi Certbot cấp phát SSL Let's Encrypt trong background nếu người dùng tích chọn SSL.
        - Khai báo lại hàm `provisionCMSDatabase` ở cấp độ package (global) để tái sử dụng tối ưu trong cả App Store CMS và Website Creator.

## 2026-05-20: Fix Docker App Install Conflict & Metadata Desync
- **Sự cố**:
    - Khi cài đặt ứng dụng Docker (WordPress) với tên miền `wp-plugin.io.vn`, quá trình cài đặt bị thất bại (exit status 125) do container có tên `/wordpress-app-wp-plugin-io-vn` đã tồn tại từ trước (ở trạng thái `Created` nhưng bị lỗi hoặc không có trong metadata).
    - **Lỗi Code**: Trong `/apps/install` của `main.go`, nếu việc cấu hình Nginx Proxy thất bại, hệ thống trả về cảnh báo (200) nhưng lại `return` ngay lập tức mà không ghi nhận ứng dụng vào file `apps_metadata.json`. Điều này dẫn đến tình trạng container hoạt động ngầm (mất đồng bộ) và gây lỗi xung đột tên khi cài lại.
- **Giải quyết**:
    - Xóa thủ công container và volume bị kẹt trên VPS: `wordpress-app-wp-plugin-io-vn` và `wordpress-app-wp-plugin-io-vn_data`.
    - **Go Backend**:
        - Thêm bước dọn dẹp tự động trước khi chạy container mới: Tự động chạy `docker rm -f <containerID>` để xóa các container trùng tên bị kẹt/ngoài danh sách quản lý trước khi chạy lệnh `docker run`.
        - Thay đổi trình tự lưu Metadata: Ghi nhận thông tin vào `apps_metadata.json` ngay sau khi container khởi chạy thành công (trước khi cấu hình Nginx Proxy), đảm bảo ứng dụng luôn được lưu vết dù cho bước tạo Nginx Proxy hoặc Certbot sau đó có gặp trục trặc.
    - **Triển khai**: Biên dịch chéo thành công và cập nhật binary lên VPS, khởi động lại service `vps-dashboard` hoạt động ổn định.
- **Cập nhật phát sinh (Xung đột Cổng)**:
    - **Sự cố**: Container `wordpress-app-wp-plugin-io-vn` khi chạy lần tiếp theo bị lỗi `Bind for :::8082 failed: port is already allocated` vì cổng `8082` đã bị chiếm dụng bởi ứng dụng `joomla-app-shop-thuc-me`.
    - **Giải quyết**:
        - Tiến hành xóa lại container/volume mồ côi bị tạo lỗi do port conflict trên VPS.
        - **Go Backend**: Thêm bước xác thực cổng: tự động phân giải cổng mặc định của ứng dụng và kiểm tra xem cổng đó có bị trùng trong `apps_metadata.json` hoặc đang được Listen thực tế trên máy chủ host qua `net.Listen("tcp", ":port")` hay không. Nếu có xung đột, trả về lỗi 400 rõ ràng yêu cầu người dùng đổi cổng.
        - Biên dịch chéo và cập nhật lại lên VPS thành công.



## 2026-06-12: Deploy Security IPS Auto-Ban to VPS
- Decision:
    - Promoted the Security IPS implementation from plan state to production deployment.
    - Added backend tests for Nginx access log parsing and private/local IP protection.
    - Added automatic IPS log refresh in the Security tab while the IPS view is open.
    - Added `scripts/deploy-vps.ps1` to build the Linux amd64 binary, upload it to the VPS, back up the previous binary, seed production IPS config files when missing, and restart `vps-dashboard` through systemd.
- Deployment:
    - Target VPS: `15.235.199.163`, SSH port `2404`, service `vps-dashboard`.
    - Binary path: `/usr/local/bin/vps-dash`.
    - Data path: `/usr/local/bin/data/security-settings.json` and `/usr/local/bin/data/security-logs.json`.
    - Version marker: `v2.2.5`.
- Validation:
    - `go test ./...` passes.
    - Frontend production build passes.
    - Service is active on the VPS and the dashboard UI responds locally on port `8900`.

## 2026-06-18: v3.1.0 Platform Upgrade — SQLite, Terminal, PHP, Backup, 2FA
- **Quyết định**: Nâng cấp từ v3.0.0 lên v3.1.0 với các tính năng platform cốt lõi của v4 roadmap.
- **Cập nhật `.agent/`**: Toàn bộ documentation sync với v3.1.0 state.

## 2026-12-06: Pivot Architecture — Pure Bash VPS Manager (Zero Web-Panel Port)
- **Bối cảnh**: Web Dashboard mở cổng quản trị riêng (`:8900`) kèm WebSocket PTY tiềm ẩn rủi ro bề mặt tấn công nếu lộ token hoặc brute-force, đồng thời tiêu tốn tài nguyên chạy nền.
- **Quyết định**:
  - Xóa bỏ hoàn toàn codebase Go + Svelte Web Panel, chuyển đổi sang kiến trúc **Bash VPS Manager (`acma`)** chạy trực tiếp qua SSH (hỗ trợ cả TUI Menu tương tác lẫn CLI subcommands).
  - Kế thừa toàn bộ tri thức bảo mật thực chiến vào `.agent/rules/security_policy.md` và ưu tiên triển khai **Phase 1: Bảo mật Domain & VPS toàn diện** (SSH/Sysctl hardening, UFW anti-lockout, Fail2ban, Nginx Catch-All & Real-IP & Vhost isolation, PHP-FPM & WordPress Core Lockdown, Cloudflare Multi-Account WAF/Origin Lock/IP Ban, `systemd` 30s IPS Log Scanner & Security Audit).
  - Thiết lập môi trường kiểm thử `Docker-First` (Ubuntu container + `shellcheck`) để đảm bảo chất lượng script trên môi trường phát triển Windows.
