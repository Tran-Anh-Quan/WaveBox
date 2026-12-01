# Hướng dẫn chạy WaveBox trên máy thành viên

Quy trình: **Lấy source → tạo PostgreSQL trống → restore backup → cấu hình môi trường → chạy Backend → chạy app Flutter.**

## 1. Chuẩn bị

- Java 17 và Maven.
- PostgreSQL 17 và pgAdmin.
- Flutter và Android SDK nếu chạy ứng dụng Android.
- Source code WaveBox và file database được gửi kèm: `backend/src/main/resources/db/PostgreSQL/wavebox_dev.backup`.
- Cấu hình B2 hoặc các file audio local phù hợp nếu cần kiểm thử phát nhạc.

## 2. Lấy source code

Clone repository hoặc pull code mới nhất của nhóm. Dùng bản backup được gửi cùng đợt source để tránh lệch phiên bản database.

Giữ nguyên các file trong `backend/src/main/resources/db/migration/`. Không cần mở và chạy thủ công từng file `V1`, `V2`, `V3`.

Flyway quản lý lịch sử migration. Bản backup đầy đủ cần có bảng `flyway_schema_history` để Backend nhận biết các migration đã áp dụng.

## 3. Tạo database trống

Mở pgAdmin và kết nối PostgreSQL trên máy mình:

1. Chuột phải **Databases → Create → Database**.
2. Đặt tên database là `wavebox_dev`.
3. Chọn owner là tài khoản PostgreSQL sẽ dùng để chạy Backend.
4. Nhấn **Save**.

Nếu đã có database tên này chứa dữ liệu cần giữ, tạo database tên khác và sửa `DB_URL` ở bước cấu hình. Không xóa database cũ.

## 4. Khôi phục database mẫu

**Chưa chạy Backend trước khi restore.** Nếu chạy Backend trước, Flyway có thể tạo bảng và gây xung đột khi khôi phục dữ liệu.

### 4.1. File được xuất với Format = Custom

1. Chuột phải database vừa tạo → **Restore…**
2. Chọn file `wavebox_dev.backup` được nhóm gửi. Vị trí hiện tại trong repository là `backend/src/main/resources/db/PostgreSQL/wavebox_dev.backup`; nếu được gửi riêng, chọn vị trí đã tải về.
3. Bật tùy chọn **No owner** và **No privileges** nếu phiên bản pgAdmin có các mục này, để không áp dụng owner/quyền từ máy người xuất.
4. Nhấn **Restore** và kiểm tra tiến trình thành công.
5. Refresh **Schemas → public → Tables** để xem các bảng.

Kiểm tra có các bảng như `users`, `songs`, `playlists`, `favorites`, `history` và `flyway_schema_history`.

### 4.2. File được xuất với Format = Plain

Đuôi `.backup` không quyết định định dạng file. Nếu người xuất chọn **Plain**, chạy bằng `psql` thay vì Restore cho định dạng Custom.

Ví dụ trong PowerShell:

```powershell
psql -h localhost -p 5432 -U wavebox_app -d wavebox_dev -v ON_ERROR_STOP=1 -f "D:\Backup\wavebox_dev.sql"
```

Thay tài khoản và đường dẫn bằng giá trị thực tế. Nếu `psql` chưa có trong PATH, dùng đường dẫn đầy đủ tới `psql.exe` trong thư mục cài PostgreSQL.

### 4.3. Lưu ý dữ liệu

- Restore vào database mới, trống; không ghi đè database có dữ liệu cần giữ.
- Source phải chứa các migration tương ứng với bản backup. Không chỉnh migration đã áp dụng hoặc chạy `repair` chỉ để bỏ qua lỗi checksum.
- Backup có thể chứa email, password hash và dữ liệu cá nhân. Chỉ dùng bản dữ liệu dev được phép chia sẻ; không đưa bản chứa dữ liệu nhạy cảm lên Git công khai.
- File backup không cần nằm trong `src/main/resources` để Backend hoạt động. Nên phân phối riêng ngoài thư mục resources để tránh đóng gói dữ liệu database vào JAR.

## 5. Cấu hình Backend

Tạo file `backend/.env` dựa trên `backend/.env.example`.

Thông tin PostgreSQL phải dùng tài khoản và mật khẩu **trên máy mình**. Ví dụ:

```dotenv
DB_URL=jdbc:postgresql://127.0.0.1:5432/wavebox_dev
DB_USERNAME=postgres
DB_PASSWORD=<mat_khau_postgresql_tren_may_minh>
JWT_SECRET=<secret_dev_du_do_dai>
```

Thay các giá trị trong dấu `<...>` bằng giá trị thật, không giữ nguyên dấu ngoặc.

- Nếu dùng tài khoản `wavebox_app`, điền tài khoản đó thay cho `postgres`.
- Nếu tạo database tên khác, sửa tên database ở cuối `DB_URL`.
- Tài khoản Backend phải có quyền trên schema, các bảng và sequence đã restore, đồng thời đủ quyền chạy migration mới. Nên dùng tài khoản sở hữu database và các đối tượng được restore cho môi trường dev; không bắt buộc dùng tài khoản superuser `postgres`.
- JWT secret phải đáp ứng thuật toán ký hiện tại; với HS256 cần ít nhất 32 byte, không dùng mật khẩu ngắn làm secret.
- Cấu hình các biến còn lại theo `backend/.env.example` và `backend/README.md`, bao gồm B2 nếu cần phát hoặc upload nhạc trên B2.
- Không commit `.env` lên Git. Mỗi thành viên dùng cấu hình môi trường riêng.

**Quan trọng:** Spring Boot không mặc định tự đọc mọi file `.env`. Cần nạp các biến vào môi trường chạy hoặc cấu hình Run của IDE theo cách khởi chạy của dự án. Chỉ tạo file `.env` chưa bảo đảm Backend nhận được các biến.

## 6. Chạy Backend

Đọc `backend/README.md` để dùng đúng cách nạp biến môi trường của dự án.

Sau khi nạp biến, mở terminal trong thư mục `backend` và chạy:

```powershell
mvn spring-boot:run
```

Nếu đang ở thư mục gốc repository, có thể chạy:

```powershell
mvn -f backend/pom.xml spring-boot:run
```

Kiểm tra:

- Backend khởi động ở cổng `8080`.
- Không có lỗi kết nối PostgreSQL, Flyway hoặc Hibernate validate.
- Mở [http://localhost:8080/api/health](http://localhost:8080/api/health) và kiểm tra trạng thái ứng dụng/database.

Với database đã restore đầy đủ, Flyway kiểm tra lịch sử và chỉ chạy migration mới nếu có. Không cần chạy lại các file SQL thủ công.

## 7. Chạy ứng dụng Flutter

Mở terminal trong thư mục `music_app`:

```powershell
flutter pub get
flutter devices
flutter run -d <device-id>
```

Thay `<device-id>` bằng ID thiết bị lấy từ `flutter devices`. Máy ảo cần được khởi động hoặc điện thoại cần được kết nối và cho phép debug.

Cấu hình địa chỉ Backend trong app theo thiết bị:

| Nơi chạy app | Địa chỉ Backend |
|---|---|
| Android Emulator mặc định của Android Studio | `http://10.0.2.2:8080` |
| Điện thoại thật cùng mạng Wi-Fi | `http://<IP-LAN-may-chay-backend>:8080` |

Điện thoại thật cần truy cập được máy chạy Backend và cổng `8080` không bị firewall chặn. `localhost` trên điện thoại hoặc emulator trỏ tới chính thiết bị đó, không phải máy tính chạy Backend.

Dùng cơ chế cấu hình `baseUrl` hiện có của app; kiểm tra hướng dẫn dự án trước khi sửa source.

## 8. Kiểm tra tài khoản và dữ liệu nhạc

1. Đăng ký tài khoản test riêng và đăng nhập.
2. Kiểm tra danh sách bài hát.
3. Thử phát một bài.
4. Nếu chức năng tương ứng đã bật, thử tạo playlist, thích bài và xem lịch sử để kiểm tra dữ liệu được lưu.

Database có dữ liệu bài hát **chưa bảo đảm có file nhạc**:

- Nhạc lưu local cần được gửi kèm file và cấu hình đúng thư mục lưu trữ.
- Nhạc trên B2 private cần cấu hình quyền truy cập B2 phù hợp.
- Presigned URL có thể hết hạn; Backend cần tạo lại URL từ storage key theo triển khai hiện tại.
- URL demo bên ngoài phụ thuộc nguồn đó còn truy cập được.

Đăng ký công khai tạo tài khoản USER. Tài khoản ADMIN được chuẩn bị bằng quy trình bootstrap của dự án; không tự đổi role hoặc dùng tài khoản/mật khẩu hardcode.

## 9. Xử lý lỗi thường gặp

| Lỗi | Cần kiểm tra |
|---|---|
| `Connection refused` tới PostgreSQL | PostgreSQL đã chạy chưa; host và port có đúng không |
| `password authentication failed` | `DB_USERNAME` và `DB_PASSWORD` trên máy mình |
| `permission denied` | Quyền của tài khoản Backend trên schema, bảng và sequence |
| Báo thiếu `JWT_SECRET` hoặc `DB_PASSWORD` | Biến môi trường đã được nạp vào tiến trình Backend chưa |
| Restore báo bảng đã tồn tại | Có thể đã chạy Backend trước khi restore; dùng database mới, trống, giữ nguyên database cũ |
| Flyway checksum mismatch | Source/migration có khớp bản backup không; không tự sửa migration hoặc chạy repair để né lỗi |
| Cổng `8080` đã được sử dụng | Kiểm tra tiến trình đang dùng cổng; tránh chạy hai Backend cùng lúc |
| App không gọi được Backend | Kiểm tra `baseUrl`, Backend đang chạy, kết nối mạng và firewall |
| Có danh sách bài nhưng không phát được | Kiểm tra file local, B2 credentials, storage key hoặc đường dẫn audio |
| Một chức năng trả lỗi chưa bật/cấu hình | Kiểm tra các cờ tính năng và biến môi trường được mô tả trong README/env example |

Khi báo lỗi cho nhóm, gửi bước tái hiện, thông báo lỗi và log liên quan đã che thông tin nhạy cảm. Không gửi password, token hoặc toàn bộ `.env`.

## 10. Checklist trước khi gửi bản chạy cho nhóm

Người chuẩn bị bản chia sẻ cần thử quy trình trên một database mới có tên riêng trước khi xác nhận hướng dẫn đã được kiểm chứng.

- [ ] Source và backup cùng phiên bản.
- [ ] Đã xác định backup là Custom hay Plain.
- [ ] Bản backup chỉ có dữ liệu dev được phép chia sẻ.
- [ ] Có `.env.example` và hướng dẫn nạp biến môi trường.
- [ ] Restore thành công vào database trống.
- [ ] Backend khởi động và Flyway validate thành công.
- [ ] App kết nối đúng Backend.
- [ ] Có cấu hình B2 hoặc bộ file audio local để thử phát nhạc.
- [ ] Đã thử đăng ký, đăng nhập, tải catalog và phát nhạc.

Tài liệu này mô tả quy trình chạy; các mục checklist chỉ được đánh dấu sau khi thực hiện và có kết quả thực tế.
