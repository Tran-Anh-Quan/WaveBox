Tổng quan lộ trình Backend WaveBox
7 Phase để hoàn thiện Backend
Đề xuất

1. Phase 1 — Backend Audit, Architecture & API Contract
   
   Kiểm tra code hiện tại, chốt kiến trúc, database, API Contract và kế hoạch triển khai.
2. Phase 2 — Backend Core & PostgreSQL
   
   Hoàn thiện Spring Boot, cấu hình PostgreSQL, Flyway, Entity nền tảng, cấu hình môi trường và xử lý lỗi chung.
3. Phase 3 — Authentication & Security
   
   Hoàn thiện đăng ký, đăng nhập, Google Sign-In, JWT, refresh token, đăng xuất, hồ sơ, kiểm tra phiên và bảo mật API.
4. Phase 4 — Music Database & Catalog API
   
   Hoàn thiện dữ liệu bài hát, album, nghệ sĩ, thể loại; API danh sách, chi tiết, tìm kiếm, lọc, trending và mới phát hành.
5. Phase 5 — Media Storage, Streaming & Download API
   
   Hoàn thiện Backblaze B2, quản lý file audio, cấp URL truy cập hợp lệ, streaming, HTTP Range và API tải nhạc.
6. Phase 6 — User Data Management API
   
   Hoàn thiện Playlist, Favorites, History và quản lý dữ liệu cá nhân theo từng tài khoản.
7. Phase 7 — Batch Sync, Testing & Backend Release
   
   Hoàn thiện đồng bộ dữ liệu, chống trùng thao tác, xử lý xung đột, kiểm thử toàn bộ Backend, Postman và hướng dẫn triển khai.

Chi tiết từng Phase
Phase 1 — Backend Audit, Architecture & API Contract
Mục tiêu: Hiểu chính xác trạng thái hiện tại và thống nhất thiết kế trước khi sửa code.

Các công việc:
- Audit toàn bộ Backend hiện tại.
- Kiểm tra các API đã có và còn thiếu.
- Kiểm tra Entity, Repository, Service, Controller.
- Kiểm tra PostgreSQL, Flyway và các migration.
- Kiểm tra Flutter API Contract để xác định dữ liệu Backend cần trả về.
- Chốt UUID, JWT, ownership và cấu trúc response.
- Viết Architecture Document, API Contract và Implementation Roadmap.
DONE khi: Có bản thiết kế hoàn chỉnh, không còn mâu thuẫn quan trọng về kiến trúc và hợp đồng API.
Phase 2 — Backend Core & PostgreSQL
Mục tiêu: Xây dựng nền tảng Backend ổn định.

Các công việc:
- Hoàn thiện Spring Boot 3 và Java 17.
- Chỉ sử dụng PostgreSQL làm database chính.
- Kiểm tra và xử lý dependency H2 còn sót lại.
- Hoàn thiện cấu hình kết nối database bằng biến môi trường.
- Hoàn thiện Flyway Migration.
- Hoàn thiện cấu trúc Entity, Repository, Service.
- Chuẩn hóa Global Exception Handler, Validation và Response.
- Xử lý cấu hình CORS, Health Check và Logging.
- Không để lộ credentials hoặc secret trong source code.
DONE khi: Backend khởi động ổn định, kết nối PostgreSQL và chạy migration thành công.
Phase 3 — Authentication & Security
Mục tiêu: Hoàn thiện toàn bộ hệ thống tài khoản.

Các công việc:
- Register API.
- Login API.
- Google Sign-In API.
- Xác minh Google ID Token ở Backend.
- JWT Access Token.
- Refresh Token và quản lý phiên đăng nhập.
- Logout API.
- Get Current User API (/me).
- Update Profile API.
- Password Change API nếu nằm trong yêu cầu.
- BCrypt Password Hashing.
- Kiểm tra quyền truy cập bằng Spring Security.
- Kiểm tra dữ liệu giữa các User không bị truy cập chéo.
DONE khi: Đăng ký, đăng nhập thường, Google Login, refresh token, logout và profile hoạt động thực tế với PostgreSQL.
Phase 4 — Music Database & Catalog API
Mục tiêu: Xây dựng kho dữ liệu âm nhạc trực tuyến.

Các công việc:
- Tạo bảng Songs.
- Tạo bảng Albums.
- Tạo bảng Artists.
- Tạo bảng Genres.
- Hoàn thiện các quan hệ giữa dữ liệu.
- Tạo Entity, DTO, Repository và Service.
- API danh sách bài hát.
- API chi tiết bài hát.
- API album.
- API nghệ sĩ.
- API thể loại.
- API tìm kiếm bài hát, album và nghệ sĩ.
- API Trending.
- API New Releases.
- Pagination, Sorting và Filtering.
- Seed dữ liệu mẫu cho Development/Test.
DONE khi: Flutter có thể lấy đầy đủ dữ liệu nhạc từ Backend thông qua API đã thống nhất.
Phase 5 — Media Storage, Streaming & Download API
Mục tiêu: Hoàn thiện hệ thống quản lý file nhạc.

Các công việc:
- Kiểm tra và hoàn thiện tích hợp Backblaze B2.
- Cấu hình bucket và quyền truy cập.
- Quản lý audio storage key.
- Upload audio nếu nghiệp vụ yêu cầu.
- API cấp URL truy cập/tải nhạc.
- API Streaming.
- Hỗ trợ HTTP Range và 206 Partial Content.
- Xử lý 416 Range Not Satisfiable.
- Kiểm tra quyền truy cập file.
- Xử lý lỗi file không tồn tại.
- Không lưu binary audio vào PostgreSQL.
DONE khi: Có thể truy cập và phát file audio hợp lệ qua Backend, hỗ trợ tua nhạc và kiểm soát quyền truy cập.
Phase 6 — User Data Management API
Mục tiêu: Hoàn thiện dữ liệu cá nhân của người dùng.

Các công việc:
- Playlist CRUD.
- Tạo playlist.
- Đổi tên playlist.
- Xóa playlist.
- Thêm bài hát vào playlist.
- Xóa bài hát khỏi playlist.
- Sắp xếp bài hát trong playlist nếu yêu cầu.
- Add Favorite.
- Remove Favorite.
- Get Favorites.
- Record History.
- Get History.
- Clear History nếu nghiệp vụ yêu cầu.
- Pagination và Sorting.
- Kiểm tra ownership bằng User ID lấy từ JWT.
DONE khi: User A và User B hoàn toàn tách biệt dữ liệu Playlist, Favorites và History.
Phase 7 — Batch Sync, Testing & Backend Release
Mục tiêu: Hoàn thiện khả năng đồng bộ và xác nhận Backend đủ điều kiện bàn giao.

Các công việc:
- Batch Synchronization API.
- Nhận nhiều thao tác trong một request.
- Operation ID và Idempotency.
- Chống đồng bộ trùng.
- Xử lý Conflict.
- Xử lý Partial Failure.
- Retry an toàn.
- Pull/Restore dữ liệu nếu API Contract yêu cầu.
- Tombstone và Versioning nếu cần.
- Unit Tests.
- Integration Tests với PostgreSQL.
- Kiểm thử Authentication và Security.
- Kiểm thử Catalog, Streaming và User Data.
- Tạo Postman Collection.
- Hoàn thiện API Documentation.
- Chuẩn bị cấu hình triển khai Backend.
- Viết báo cáo tổng kết Backend.
DONE khi: Tất cả API quan trọng được kiểm thử, dữ liệu thực tế được lưu đúng trong PostgreSQL và cơ chế đồng bộ không tạo dữ liệu trùng hoặc rò rỉ giữa các tài khoản.

Thứ tự phụ thuộc giữa các Phase
PHASE 1 — AUDIT & ARCHITECTURE
              |
              v
PHASE 2 — BACKEND CORE & POSTGRESQL
              |
              v
PHASE 3 — AUTHENTICATION & SECURITY
              |
              v
       +------+------+
       |             |
       v             v
PHASE 4           PHASE 5
MUSIC CATALOG     MEDIA STORAGE
       |             |
       +------+------+
              |
              v
PHASE 6 — USER DATA API
              |
              v
PHASE 7 — BATCH SYNC & TESTING
              |
              v
       BACKEND COMPLETE


Lưu ý: Phase 5 có thể triển khai một phần song song với Phase 4 sau khi nền tảng Phase 2 đã ổn định; sơ đồ trên thể hiện thứ tự tích hợp tổng thể.
Phạm vi hoàn thành cuối cùng
Nhóm chức năng	Phase
Kiến trúc và API Contract	1
Spring Boot và PostgreSQL	2
Register / Login / Google	3
JWT và bảo mật	3
Songs / Albums / Artists / Genres	4
Search / Trending / New Releases	4
Backblaze B2 / Streaming / Download	5
Playlist / Favorites / History	6
Batch Sync	7
Kiểm thử và triển khai Backend	7

Một số điểm cần giữ đúng:
- PostgreSQL là database chính; SQLite chỉ là database cục bộ phía Flutter.
- Không chuyển sang Firebase/Firestore chỉ vì tài liệu cũ có nhắc đến chúng.
- Không tạo lại các chức năng đã tồn tại và hoạt động tốt.
- Mọi Phase đều phải audit code hiện tại trước khi sửa.
- Không được xóa migration đã chạy hoặc reset database để né lỗi.
- Không tự ý sửa Flutter trong lộ trình Backend này.
- Không đánh dấu DONE nếu chưa có bằng chứng kiểm thử.