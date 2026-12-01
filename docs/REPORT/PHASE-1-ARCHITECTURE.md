# Kiến trúc Backend WaveBox — đầu ra Phase 1

Trạng thái: thiết kế PARTIAL; chưa triển khai/chạy. Căn cứ hiện hành: 7 Phase trong `docs/phase`; Decision Log duy nhất ở [Phase 1 mục 5A](../phase/PHASE-1-AUDIT-ARCHITECTURE-API-CONTRACT.md#5a-decision-log-chuẩn-tham-chiếu-cho-toàn-bộ-bộ-7-phase). Danh sách điểm chưa chốt ở mục 5B cùng file và báo cáo audit mục 5. Không có Decision Log riêng.

## 1. Ranh giới và tầng xử lý

Flutter → HTTP JSON/multipart → Spring Security → Controller/DTO validation → Service (transaction, ownership) → Spring Data JPA → PostgreSQL. Service media → B2 S3-compatible hoặc local mock được bật rõ cho dev/test. Binary audio/cover không ở PostgreSQL; audio offline ở thiết bị. SQLite settings/cache/pending_sync không trở thành bảng backend chỉ vì xuất hiện trong BTL. Không Firebase/Firestore.

Source hiện có controller truy cập trực tiếp repository (`AuthController.java:35,79`, `SongController.java:96–100`, `AdminSongController.java:100`); tầng service/DTO nghiệp vụ là phần thiếu, không mô tả như đã triển khai. Mở rộng `model/User`, `model/Song`, repository/controller hiện có; không tạo entity trùng. Cấu trúc package mới phải tránh trộn cách tổ chức features/auth với controller/model hiện tại mà không có kế hoạch di chuyển.

## 2. ID, public mapping và ownership

D-01/D-02: PK và FK nội bộ là Java Long/PostgreSQL BIGINT IDENTITY. `users.uuid` đã có (`model/User.java:31–33`) và Flutter đọc uuid trước id (`auth_repository.dart:88–94`): đây là public/client mapping đã tồn tại, không phải đổi PK sang UUID. D-01 không yêu cầu xóa uuid hiện hữu. V1 uuid nullable/chưa unique; V2 phải kiểm null/trùng trước constraint, không sửa V1.

Playlist client tạo uuid trước khi sync (`app_database.dart:219–234,860–868`), local integer PK không phải ID server. Backend dự kiến có BIGINT PK và ánh xạ playlistUuid; uniqueness scope và legacy localId là NEED DECISION C-03. Không lấy số local fallback làm bằng chứng ownership.

Principal được xác minh từ JWT rồi resolve user backend, service luôn scope user_id theo principal; bỏ qua userId/ownerId do client gửi. ADMIN chỉ xem dữ liệu của chính mình ở user API. Tài nguyên user khác trả404 theo Phase6. JWT hiện chỉ chứa sub=email và role/uuid; filter chưa resolve uuid/DB (`JwtAuthFilter.java:31–39`), nên ownership mới là thiết kế dự kiến.

## 3. Role, identity và phiên

Giữ ROLE_ADMIN/ROLE_USER trong DB/entity/JWT/Spring Security, chỉ hai role logic ADMIN/USER. JSON user hiện bỏ ROLE_ để Flutter tương thích (`AuthController.java:40–50,88`); không suy ra cần đổi DB. Public register luôn ROLE_USER, profile không nhận role/email/uuid. Bootstrap theo D-08: env flag, không admin hiện hữu, BCrypt, không secret default/log, tắt sau tạo; chưa có code.

JWT access hiện TTL24h (`application.yml:60`), không typ/revocation. Dự kiến token access tách typ khỏi token media; refresh hashed/rotation/V3 được Phase3 đề xuất nhưng chính sách, TTL và reuse revoke cần duyệt (C-06/C-07). Thu hồi refresh không tự vô hiệu JWT access đã cấp. Không bảo đảm T6-22/E2E-13 khi phát lại token cũ cho đến khi chốt cơ chế. Flutter logout hiện chỉ xóa token cục bộ.

## 4. Catalog và media

V4 dự kiến artists/albums/genres và FK songs, play_count; giữ cột string legacy. GET thuần đọc; gỡ sync B2 khỏi GET, không tự thêm storage sync endpoint D-11. Trending đọc play_count; Phase6 insert history + increment cùng transaction, Phase7 replay không increment lại.

D-09: Bearer ưu tiên; streamToken riêng TTL5 phút, scoped songId, không dùng cho auth/admin/user-data; không log token/query/presigned URL. `/api/files/**` loại khỏi public contract nhưng source vẫn còn. Phase5 public presign2h và quyền download bằng streamToken chưa nhất quán: C-08 NEED DECISION. Không công bố cơ chế bypass auth như giải pháp cuối cùng. Player/download/cache hiện tải URL trực tiếp nên tích hợp media bảo vệ là blocker phía client, không sửa Flutter trong nhiệm vụ Backend.

## 5. Transaction và sync

Phase6 service là nguồn ghi duy nhất cho endpoint chuyên biệt và batch; Phase7 không sao chép logic. Idempotency receipt phải gắn mutation trong cùng transaction và cùng owner cho cả hai đường gọi. Cần chống concurrent replay; đề xuất khóa unique(user_id,operation_id) thay UNIQUE(operation_id) toàn cục; lưu kết quả và fingerprint để phát hiện reuse payload khác. Retention/409 mismatch/status retry chưa được duyệt (C-09), không hứa exactly-once sau khi receipt đã xóa.

Batch max50, một operation một transaction, partial failure; không chạy operation lạ hay đệ quy endpoint. CREATE trước ADD trong cùng playlist phải giữ thứ tự logic; thất bại CREATE không được ghi bài vào nhầm playlist. Store V7 đến sau endpoint Phase6 tạo khoảng trống nghiệm thu replay; roadmap giữ gate tích hợp Phase7.

## 6. Response và tương thích

D-07: lỗi có message, có thể thêm code; không stack trace/credentials. UserResponse không password. Catalog Song JSON camelCase, numeric id, epoch millis như code hiện tại. Flutter songs chấp nhận content nhưng restore chỉ List, history default20/max50 không thể restore toàn500 bằng một request. Không tự đổi paging/cap để che thiếu client loop (C-05).

D-03 database fav BOOLEAN giữ false row; wire Flutter 0/1 cần quyết định adapter C-04. D-05/D-12 downloads chỉ metadata op, bỏ qua filePath. FK cho song local không có catalog chưa chốt C-18; không tự import/upload hoặc tin số id local.

## 7. Gate vận hành

PostgreSQL-only/H2 cleanup, V2 constraints, error handling là Phase2. Runtime schema/DB/Flyway/B2 đều NOT TESTED. D-14 health totalUsers và D-15 CORS giữ OPEN. Secret phải qua env, không viết vào docs. Mọi migration additive; V1 bảo toàn bất kể chưa biết đã áp dụng chưa. Không chạy ứng dụng trong audit. Các câu hỏi tại Phase1 mục5B phải giải quyết trước task liên quan; chưa đủ điều kiện tổng thể Phase1 DONE.
