# PHASE 1 — BACKEND AUDIT, ARCHITECTURE & API CONTRACT

## 🎯 Mục tiêu Phase 1

Xác định chính xác hiện trạng Backend WaveBox, chốt kiến trúc, ERD áp dụng, hệ thống Role `ADMIN` / `USER`, và API Contract trước khi sửa bất kỳ code nào.

**Phase 1 chỉ tạo tài liệu. Không sửa source code, không chạy migration, không import dữ liệu.**

## 1. NGUYÊN TẮC TRIỂN KHAI

- Mọi kết luận phải có bằng chứng từ source code, file cấu hình hoặc tài liệu thiết kế. Không suy đoán.
- Trạng thái dùng thống nhất: `EXISTING / VERIFIED`, `PARTIAL`, `MISSING`, `FAILED`, `BLOCKED`.
- Không tuyên bố runtime đã kiểm chứng khi chưa chạy. Ghi rõ `[NOT TESTED]` nếu chỉ kiểm tra tĩnh.
- Tài liệu Bài tập lớn (BTL) chỉ là căn cứ tham khảo cho cấu trúc dữ liệu và quan hệ thực thể. Không dùng BTL để quyết định Role, Authentication hay Authorization.
- Hệ thống Role giữ nguyên hai giá trị `ADMIN` và `USER`.
- Không tự chuyển sang Firebase/Firestore.

## 2. ĐIỀU KIỆN BẮT ĐẦU

- Đã có bộ 7 file Phase trong `docs/phase/`.
- Người dùng xác nhận bộ tài liệu trước khi bắt đầu thực hiện.
- Git working tree được kiểm tra trước khi thực hiện (hiện đang có nhiều thay đổi chưa commit trong `backend/`).

## 3. PHẠM VI PHASE 1

### CHỈ LÀM

- Audit Backend hiện tại theo từng thành phần.
- Đối chiếu ERD (BTL mục 4.2.4) với Entity, Repository và migration.
- Chốt API Contract, UUID/ID strategy, JWT claims, cấu trúc response lỗi, quy tắc ownership.
- Viết Architecture Document, API Contract và Decision Log.

### KHÔNG ĐƯỢC LÀM

- Sửa code Backend, Flutter, cấu hình, migration.
- Chạy migration hoặc thao tác database.
- Import dữ liệu từ `mock_backend.py`.

## 4. HIỆN TRẠNG BACKEND ĐÃ XÁC MINH (TĨNH)

| Thành phần | Bằng chứng | Trạng thái |
|---|---|---|
| Spring Boot 3.2.5, Java 17 | `backend/pom.xml` | EXISTING / VERIFIED (tĩnh) |
| PostgreSQL datasource, Flyway, `ddl-auto: validate` | `backend/src/main/resources/application.yml` | PARTIAL (chưa chạy thực tế) |
| H2 còn trong pom | `backend/pom.xml` (scope runtime) | FAILED (cần gỡ, Phase 2) |
| Migration V1 `users`, `songs` | `db/migration/V1__create_users_and_songs.sql` | PARTIAL (thiếu bảng ERD) |
| User Entity + Role enum | `model/User.java`, `model/Role.java` | PARTIAL (Role lưu dạng `ROLE_USER` / `ROLE_ADMIN`) |
| Login / Register | `controller/AuthController.java` | PARTIAL (không có refresh, logout, /me) |
| Bootstrap Admin | `AuthController.java:19–102`, không có initializer bootstrap trong source | MISSING (phương án đã chốt D-08; không còn chờ chọn cách tạo Admin) |
| JWT secret có default | Đã bỏ default trong working tree | PARTIAL (phụ thuộc biến môi trường) |
| Google Sign-In | Không có endpoint `/api/auth/google` trong source | MISSING |
| Songs list/detail | `controller/SongController.java` | PARTIAL (không có phân trang, lọc, validation) |
| Artists, Albums, Genres, Search, Trending, New Releases | Không có controller tương ứng | MISSING |
| Playlists, Favorites, History, Downloads, Sync | Không có controller tương ứng | MISSING |
| Stream `/api/files/**` (mock cục bộ) | `SongController.java` (đọc file cục bộ) | PARTIAL (không Range 416, không kiểm quyền). Sẽ thay bằng `/api/songs/{id}/stream` ở Phase 5 |
| Upload admin | `controller/AdminSongController.java` | PARTIAL (chưa validate định dạng, kích thước) |
| Backblaze B2 / presigned URL | `service/BackblazeB2Service.java` | PARTIAL (có fallback mock, chưa kiểm chứng runtime) |
| Thư mục test `backend/src/test` | Không tồn tại | MISSING |
| Tài liệu đầu ra Phase 1 | `docs/REPORT/PHASE-1-AUDIT.md`, `docs/REPORT/PHASE-1-ARCHITECTURE.md`, `docs/API_CONTRACT.md`, `docs/IMPLEMENTATION_ROADMAP.md`; Decision Log tại mục 5A file này | EXISTING / VERIFIED (tài liệu); còn NEED DECISION ở mục 5B, chưa DONE |

Ghi chú: Có sai lệch cần xử lý ở Phase 2: `WaveBoxApplication` và `SecurityConfig` đã bị sửa trong working tree (bỏ H2 console), trong khi `pom.xml` vẫn giữ H2.

## 5. QUYẾT ĐỊNH KIẾN TRÚC CẦN CHỐT

| Mã | Nội dung | Đề xuất | Trạng thái |
|---|---|---|---|
| D-01 | Kiểu ID | ERD BTL ghi `users.id` là TEXT; code dùng `Long` và PostgreSQL `BIGINT` | ĐÃ CHỐT: giữ `Long` / `BIGINT` theo code hiện tại. Không chuyển sang UUID, không thêm UUID song song cho khóa nội bộ. Ghi nhận khác biệt với ERD TEXT. Trước khi giữ, kiểm tra FK và dữ liệu mẫu (xem Task 1.2) |
| D-02 | Kiểu ID playlist, song | ERD BTL ghi `playlists.id` INTEGER, `songs_cache.id` INTEGER | ĐÃ CHỐT theo D-01: `BIGINT IDENTITY` |
| D-03 | Khóa favorites | ERD BTL dùng `songId` làm PK đơn, không đủ cho nhiều User | ĐÃ CHỐT: dùng cột `fav BOOLEAN` (khớp `sync_service.dart` gửi `fav`). Trạng thái lưu riêng theo cặp (user, song), PK `(user_id, song_id)`. Không đặt trạng thái yêu thích trên bảng `songs`. `fav=true` đánh dấu, `fav=false` bỏ đánh dấu. Không tạo bảng/cột trùng |
| D-04 | Giới hạn lịch sử nghe | ERD ghi 100, luồng đồng bộ ghi 500 | ĐÃ CHỐT: 500 bản ghi/user, phân trang mặc định 20, tối đa 50 |
| D-05 | Downloads | ERD mô tả downloads là dữ liệu cục bộ; Flutter gọi `/api/downloads` | ĐÃ CHỐT: Phương án A. Backend lưu metadata theo user, file nhạc lưu offline trên thiết bị, không upload file lên Backend |
| D-09 | Xác thực stream | Flutter phát bằng URL, không gắn header được | ĐÃ CHỐT: ưu tiên `Authorization: Bearer`; khi cần dùng `?streamToken=` (JWT riêng, TTL 5 phút, đúng một `songId`, không ghi log) |
| D-06 | Role lưu trong PostgreSQL | Code và V1 dùng `ROLE_ADMIN` / `ROLE_USER` | ĐÃ CHỐT: giữ `ROLE_ADMIN` và `ROLE_USER` trong code và PostgreSQL. Không đổi sang `ADMIN`/`USER`, không sửa V1. Chỉ có hai Role logic là ADMIN và USER. Đồng nhất giữa PostgreSQL, Entity, JWT và Spring Security |
| D-07 | Định dạng response lỗi | Flutter `api_client.dart` (dòng 118–121) đọc `data['message']`; backend trả `{ "message": ... }` | ĐÃ CHỐT: giữ định dạng `{ "message": "..." }` hiện tại. API mới phải trả thêm `message` và có thể thêm `code`, không thay đổi cấu trúc gây ảnh hưởng Flutter |
| D-08 | Tạo tài khoản Admin | Không có seed cố định trong working tree; Flutter `admin_screen.dart` và `auth_viewmodel.dart` có tài khoản cố định (chỉ để test/offline) | ĐÃ CHỐT: bootstrap Admin qua biến môi trường. Chỉ tạo khi chưa có Admin và cờ bootstrap bật. Mật khẩu BCrypt. Không hardcode. Không có API đăng ký công khai với Role ADMIN. Có cơ chế tắt bootstrap sau khi tạo thành công |
| D-10 | Đổi mật khẩu | Flutter không có chức năng đổi mật khẩu (đã kiểm tra `music_app/lib`) | OUT OF SCOPE – FUTURE ENHANCEMENT. Không đưa `PUT /api/auth/password` vào contract |
| D-11 | API Admin đề xuất | `DELETE /api/admin/songs/{id}`, `POST /api/admin/storage/sync` | CHƯA đưa vào contract chính thức. Chỉ bổ sung khi có yêu cầu từ chức năng hoặc giao diện Admin. Không để GET danh sách thực hiện thay đổi dữ liệu |
| D-12 | Downloads | Flutter `sync_service.dart` gọi `POST /api/downloads` cho cả tải và xóa, với trường `op` | ĐÃ CHỐT theo Flutter hiện tại: `POST /api/downloads` với `op` (`DOWNLOAD_SONG` / `DELETE_DOWNLOAD`). Backend bỏ qua `filePath` |
| D-13 | Ghi lịch sử và play_count | Flutter gửi `POST /api/history` | Giữ theo Flutter. `play_count` tăng khi ghi lượt nghe |

## 5A. DECISION LOG (CHUẨN THAM CHIẾU CHO TOÀN BỘ BỘ 7 PHASE)

Mọi Phase khác tham chiếu mã quyết định tại đây. Trạng thái "ĐÃ CHỐT" có nghĩa là người dùng đã xác nhận ngày 30/11/2026.

| Mã | Quyết định | Căn cứ | Ảnh hưởng |
|---|---|---|---|
| D-01 | Giữ `Long` / `BIGINT`, không UUID song song | Code hiện tại | Ghi nhận khác biệt ERD (TEXT). Phase 2 kiểm tra FK, dữ liệu mẫu |
| D-02 | `BIGINT IDENTITY` cho playlist, song | Theo D-01 | Phase 4, 6 |
| D-03 | Favorites: cột `fav BOOLEAN`, PK `(user_id, song_id)`, không đặt trên `songs` | `sync_service.dart` gửi `fav` | Phase 6 Task 6.1, 6.3 |
| D-04 | History tối đa 500 bản ghi/user, phân trang 20/50 | Xác nhận người dùng | Phase 6 Task 6.4 |
| D-05 | Downloads Phương án A: backend chỉ lưu metadata theo user | Xác nhận người dùng | Phase 5 Task 5.8, Phase 6 Task 6.5 |
| D-06 | Giữ `ROLE_ADMIN` / `ROLE_USER` trong code và DB; không sửa V1 | Code hiện tại | Phase 2, 3 |
| D-07 | Giữ `{ "message": ... }`; API mới tương thích | `api_client.dart` | Phase 2 Task 2.6 |
| D-08 | Bootstrap Admin qua env, chỉ khi chưa có Admin, BCrypt, có cơ chế tắt | Xác nhận người dùng | Phase 3 |
| D-09 | Stream: Bearer ưu tiên; `streamToken` TTL 5 phút, đúng một songId | Xác nhận người dùng | Phase 5 Task 5.4 |
| D-10 | Đổi mật khẩu: OUT OF SCOPE – FUTURE ENHANCEMENT | Flutter không có chức năng | Phase 3 Task 3.7 |
| D-11 | Hai API Admin đề xuất: chưa đưa vào contract | Xác nhận người dùng | Phase 5 Task 5.9 |
| D-12 | Downloads dùng `POST /api/downloads` với `op` | `sync_service.dart` | Phase 6 Task 6.5, Phase 7 mục 5 |
| D-13 | `POST /api/history` tăng `play_count` | Flutter gửi `op`, `songId`, `playedAt` | Phase 4 Task 4.7, Phase 6 Task 6.4 |

| D-14 | Trường `totalUsers` trong `/api/health` | `AuthController.java` dòng 98–99 đang trả về; Flutter không đọc | OPEN. Không đổi trong phạm vi hiện tại. Khuyến nghị ẩn khi production, cần quyết định riêng |
| D-15 | CORS `allowedOriginPatterns("*")` + `allowCredentials(true)` | `SecurityConfig.java` | OPEN. Không có quyết định trong Decision Log; không đổi trong phạm vi hiện tại. Rà soát trước khi production |

Quy tắc: không tự thay đổi D-01..D-15 khi viết Phase khác. Thay đổi cần người dùng xác nhận.

## 5B. VẤN ĐỀ CHƯA CHỐT SAU AUDIT 30/11/2026

Mục này là sổ vấn đề, **không phải quyết định mới** và không sửa D-01..D-15 ở mục 5A. Chi tiết bằng chứng và hướng xử lý tại `docs/REPORT/PHASE-1-AUDIT.md` mục 5; contract tại `docs/API_CONTRACT.md`.

| Nhóm | Trạng thái | Điều kiện cần làm rõ |
|---|---|---|
| C-03 | NEED DECISION | Playlist BIGINT PK so với public playlistUuid, scope UNIQUE và legacy localId không được Flutter gửi |
| C-04 | NEED DECISION | DB fav BOOLEAN vẫn giữ; có chấp nhận wire fav=0/1 bằng adapter cho caller hiện tại hay không |
| C-05 | BLOCKED / NEED DECISION | Restore chỉ đọc mảng một lần trong khi history cap500/page20max50; chưa có paging client |
| C-06/C-07 | NEED DECISION | Access JWT sau logout, TTL access/refresh, rotation/reuse/transport; refresh revoke không tự revoke access |
| C-08 | NEED DECISION | streamToken chỉ stream hay được download; proxy/redirect và presign public2h đang xung đột D-09 |
| C-09/C-10 | NEED DECISION | Receipt chung endpoint/batch, UNIQUE scope user, retention/reuse payload, thứ tự nghiệm thu khi store ở V7 |
| C-11 | NEED DECISION | Gate Phase4 T4-19/20 cần Phase6/7; đề xuất ghi deferred, không PASS sớm hoặc bỏ test |
| C-12 | NEED DECISION | Legacy sync object đơn so với operations array; client không đọc per-item FAILED |
| C-15/C-18 | NEED DECISION | Default genre/validation media, local-only songId không có catalog server |
| D-14/D-15 | OPEN | Health totalUsers và CORS giữ nguyên quyết định mở; chưa tự thay đổi |

Các sai lệch có thể giải thích trực tiếp bằng quyết định đã chốt (role D-06, password D-10, admin endpoints D-11) được ghi cách áp dụng trong audit; không cần hỏi lại quyết định cũ. Chưa có xác nhận cho các đề xuất mới trong bảng này.

## 6. HỆ THỐNG ROLE `ADMIN` / `USER`

| Quy tắc | Yêu cầu |
|---|---|
| Role hợp lệ | Chỉ `ADMIN` và `USER` |
| Đăng ký công khai | Luôn gán `USER`, bỏ qua mọi trường `role` trong request |
| Cập nhật profile | Không cho phép thay đổi `role` |
| API quản trị | `/api/admin/**` yêu cầu `ADMIN` |
| API người dùng | Yêu cầu JWT hợp lệ, dữ liệu cá nhân kiểm tra ownership bằng `uuid`/`id` lấy từ JWT |
| Role trong JWT | Phải khớp với PostgreSQL tại thời điểm cấp token |

Trạng thái hiện tại: `PARTIAL`. Cần kiểm tra `AuthController.register` không nhận `role` từ body (hiện đã gán `ROLE_USER` cứng, có căn cứ). Chưa kiểm chứng runtime.

## 7. API CONTRACT (TỔNG HỢP)

Nguồn: BTL mục bảng đặc tả API (API-AUTH-01..06, API-SNG-01..10, API-PLY-..., API-FAV-..., API-HIS-..., API-SYN-...) và danh sách endpoint Flutter gọi (`music_app/lib`).

Phân nhóm:

- Auth: `/api/auth/register`, `/login`, `/google`, `/profile` (PUT), `/me`, `/logout`.
- Catalog: `/api/songs`, `/api/songs/{id}`, `/api/songs/trending`, `/api/songs/new-releases`, `/api/artists`, `/api/artists/{id}`, `/api/albums`, `/api/albums/{id}`, `/api/genres`, `/api/search`.
- Media: `GET /api/songs/{id}/stream` (hỗ trợ Range, auth bằng JWT hoặc `streamToken`), `GET /api/songs/{id}/stream-token` (cấp streamToken, TTL 5 phút), `GET /api/songs/{id}/download` (file đầy đủ, `Content-Disposition: attachment`).
- `/api/files/**` **không còn là endpoint công khai**; bị loại khỏi contract.
- User data:
  - Playlists: `GET/POST /api/playlists`, `GET/PUT/DELETE /api/playlists/{playlistKey}`, `POST /api/playlists/{playlistKey}/songs` (body `songId`), `DELETE /api/playlists/{playlistKey}/songs/{songId}`. `{playlistKey}` là `playlistUuid` (căn cứ `sync_service.dart`).
  - Favorites: `GET /api/favorites`, `POST /api/favorites` (body `songId`, `fav` boolean). Bỏ thích = `fav=false`. Không có DELETE (D-03).
  - History: `GET /api/history` (phân trang), `POST /api/history` (ghi lượt nghe, body `op`, `songId`, `playedAt`), `DELETE /api/history` (xóa toàn bộ). 500 bản ghi/user (D-04).
  - Downloads: `GET /api/downloads` (phân trang), `POST /api/downloads` (body `op` = `DOWNLOAD_SONG` hoặc `DELETE_DOWNLOAD`, `songId`). Không có DELETE (D-12).
- Sync: `POST /api/sync` (batch, tối đa 50 thao tác, mỗi thao tác có `operationId` UUID). Bảng ánh xạ `op` → endpoint chuyên biệt nằm ở Phase 7 mục 5.
- Admin: `POST /api/admin/songs/upload`, `PUT /api/admin/songs/{id}` (sửa metadata, theo Phase 5 Task 5.3B), `POST /api/admin/songs/{id}/cover`.
- Admin (CHƯA đưa vào contract chính thức, D-11): `DELETE /api/admin/songs/{id}`, `POST /api/admin/storage/sync`.
- Auth bổ sung: `POST /api/auth/refresh`, `POST /api/auth/logout`, `GET /api/auth/me`, `PUT /api/auth/profile`.
- OUT OF SCOPE (D-10): `PUT /api/auth/password`.
- Health: `GET /api/health`. Hiện tại trả `status`, `framework`, `cloudStorage`, `totalUsers` (`AuthController.java:93–100`), **không có `database`**. Flutter gọi health để kiểm tra khả năng kết nối, không đọc `totalUsers`. D-14 vẫn OPEN; không tự bỏ trường. DB health là việc dự kiến Phase 2, chưa runtime.
- Tài liệu API: `GET /v3/api-docs` và Swagger UI (Phase 7).

Chuẩn: Danh từ số nhiều, chữ thường, dấu gạch nối. Mỗi endpoint một nghiệp vụ.

## 8. TASK CHI TIẾT

### TASK 1.1 — AUDIT CODE & CẤU HÌNH

- Ghi lại bảng trạng thái mục 4 vào `docs/REPORT/PHASE-1-AUDIT.md` (hoặc tài liệu tương đương được người dùng chấp nhận).
- Đầu vào: source `backend/`, `music_app/lib/`, `mock_backend.py`.
- Đầu ra: danh sách trạng thái từng chức năng có bằng chứng file:dòng.

### TASK 1.2 — ĐỐI CHIẾU ERD

- Lập bảng ánh xạ ERD (users, playlists, playlist_songs, favorites, history, songs_cache, artists, albums, genres, downloads, settings, pending_sync) sang Entity/bảng hiện có.
- Ghi rõ những bảng chưa có: hầu hết chỉ có `users` và `songs` (V1).
- Ghi rõ `pending_sync` là hàng đợi phía Flutter, không phải bảng nghiệp vụ Backend.

### TASK 1.3 — CHỐT KIẾN TRÚC & DECISION LOG

- Giữ D-01..D-13 đã xác nhận tại mục 5A; D-14/D-15 tiếp tục OPEN. Các DESIGN/CONTRACT CONFLICT mới ghi mục 5B với NEED DECISION, không tự phê duyệt. Không tạo `DECISION_LOG.md` riêng.

### TASK 1.4 — API CONTRACT

- Viết `docs/API_CONTRACT.md` theo mục 7, cho từng endpoint: method, path, auth, request, response, mã lỗi, quyền ADMIN/USER, quy tắc ownership.

### TASK 1.5 — IMPLEMENTATION ROADMAP

- Viết `docs/IMPLEMENTATION_ROADMAP.md` ánh xạ Phase 2–7 với các mục trạng thái ở trên.

### TASK 1.6 — KIỂM TRA FLUTTER CONTRACT

- Liệt kê các endpoint Flutter gọi thực tế (đã xác định: `/api/health`, `/api/songs`, `/api/auth/login|register|profile`, `/api/admin/songs/upload`, `/api/admin/songs/{id}/cover`, `/api/playlists/**`, `/api/favorites` (POST, GET), `/api/history` (GET, POST), `/api/downloads` (GET, POST), `/api/sync`). Không có Flutter gọi `/api/auth/password` (D-10) và không có `DELETE /api/favorites` hay `DELETE /api/downloads`.
- Ghi rõ endpoint nào Backend chưa có.

## 9. TEST CASES & TIÊU CHÍ NGHIỆM THU

| ID | Kiểm tra | PASS khi | FAIL khi |
|---|---|---|---|
| T1-01 | Bảng audit có bằng chứng file | Mỗi dòng có file hoặc lệnh kiểm tra | Có dòng kết luận không có bằng chứng |
| T1-02 | ERD được ánh xạ đủ | Mọi bảng ERD có trạng thái | Thiếu bảng |
| T1-03 | Decision Log | D-01..D-08 đều có trạng thái rõ | Còn mục mơ hồ |
| T1-04 | API Contract | Mọi endpoint Flutter gọi đều có mục | Thiếu endpoint |
| T1-05 | Không sửa code | Delta của phiên chỉ trong `docs/`; diff/hash ngoài phạm vi không đổi so với đầu phiên | Có sửa mới ngoài phạm vi; không tính thay đổi có sẵn của người dùng là FAIL |

## 10. DONE CHECKLIST

```text
[x] Bảng audit tĩnh đầy đủ, có bằng chứng; compile/test/runtime NOT TESTED
[x] ERD BTL được ánh xạ đủ 12 bảng (không kiểm DB thực tế)
[ ] Các DESIGN/CONTRACT CONFLICT mới tại mục 5B đã được người dùng xác nhận
[x] Decision Log D-01..D-13 giữ nguyên; D-14/D-15 OPEN
[x] API Contract đã viết, có quyền ADMIN/USER, ownership và giới hạn compatibility
[ ] Các phần NEED DECISION của API Contract đã chốt
[x] Implementation Roadmap đã viết, ghi vòng phụ thuộc nghiệm thu
[x] Kiểm Git cuối: status/numstat tracked khớp đầu phiên, hash V1 không đổi; thao tác ghi của phiên chỉ trong docs; không chạy database
```

## 11. DEPENDENCY

- Không phụ thuộc Phase nào trước.
- Là điều kiện bắt buộc của Phase 2.

## 12. STOP RULE

Sau khi Phase 1 DONE và người dùng xác nhận, DỪNG.

Không tự chuyển sang Phase 2. Chỉ bắt đầu khi người dùng ghi rõ: `PHASE 1 DONE`.

## 13. KẾT QUẢ THỰC HIỆN PHASE 1 — 30/11/2026

Trạng thái: **PARTIAL — chưa DONE**. Đã hoàn thành audit tĩnh, ánh xạ ERD thật và kiểm kê Flutter callers; còn DESIGN/CONTRACT CONFLICT cần quyết định mới tại mục 5B. Không hỏi lại hoặc thay D-01..D-13. D-14/D-15 vẫn OPEN.

Deliverables:
- [Báo cáo audit, bằng chứng và ma trận T1-01..T1-05](../REPORT/PHASE-1-AUDIT.md).
- [Kiến trúc và các ranh giới ID/auth/media/transaction](../REPORT/PHASE-1-ARCHITECTURE.md).
- [API Contract: hiện hữu/dự kiến, validation, auth, ownership, pagination, compatibility](../API_CONTRACT.md).
- [Implementation Roadmap và gate nghiệm thu liên Phase](../IMPLEMENTATION_ROADMAP.md).
- Decision Log vẫn ở mục 5A file này; vấn đề mở ở mục 5B, không có file Decision Log riêng.

T1-01/T1-02 PASS tĩnh; T1-03 quyết định D-01..D-08 đã rõ nhưng task chốt kiến trúc còn PARTIAL; T1-04 PASS về bao phủ caller, PARTIAL về chốt contract; T1-05 PASS về phạm vi thao tác ghi, đối chiếu status/numstat và hash V1. `git diff --check` không báo lỗi. Lệnh tự so sánh biến baseline qua các lần Shell không sử dụng được vì biến không còn tồn tại; không dùng kết quả False đó để kết luận source đã đổi. Đã đối chiếu trực tiếp output numstat đầu/cuối (7 file khớp) và hash V1 `58302de2ba66cdd77f763ff9b6796eeffd2ef25d` khớp. Giới hạn: numstat không chứng minh byte-level cho tất cả file; căn cứ bổ sung là phiên chỉ gọi Write/StrReplace trong docs, không sửa file khác.

Compile/tests/runtime/Flyway/PostgreSQL/B2/UI đều NOT TESTED; không startup, API, migration hay database command trong Phase1. Không sửa Backend/Flutter/config/dependency/V1; không stage/commit/push/reset/checkout. Không dùng thông tin đăng nhập đã cung cấp trong các lượt trước.

Điều kiện mở Phase2: xử lý hoặc xác nhận hoãn có chủ đích các conflict theo roadmap, hoàn tất chốt contract bắt buộc và người dùng xác nhận Phase1. **DỪNG tại đây, không triển khai Phase2.**
