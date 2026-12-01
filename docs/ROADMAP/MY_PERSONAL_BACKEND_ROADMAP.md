# MY PERSONAL BACKEND ROADMAP — WAVBOX

> Roadmap cá nhân cho toàn bộ phần Backend còn lại của WaveBox. Tài liệu được lập sau khi đọc source hiện có, Flutter, báo cáo đồ án, thiết kế database, Excel kế hoạch và 8 Phase cũ. Đây là kết quả audit tĩnh và một phép biên dịch không chạy ứng dụng; không đồng nghĩa chức năng hay database đã được nghiệm thu. Không có source code, cấu hình, dependency hay dữ liệu nào được sửa trong quá trình audit; file Roadmap này là deliverable mới duy nhất.
>
> **Ảnh chụp Git ban đầu:** nhánh `feature/backend-auth`; có thay đổi chưa commit ở Backend (`pom.xml`, `WaveBoxApplication`, `SecurityConfig`, `AuthController`, `JwtUtils`, `application.yml`), chỉnh sửa `music_app/docs/PHASE 3 — AUTHENTICATION & SECURITY.md`, cùng các file untracked đầu vào. Các thay đổi đó đã tồn tại trước audit; không được quy cho Roadmap này và phải giữ nguyên.

## 1. Project Overview

WaveBox là ứng dụng Flutter nghe nhạc local/offline và online, có player, catalog trực tuyến, đăng nhập, playlist, favorites, lịch sử, tải tệp về thiết bị và yêu cầu đồng bộ dữ liệu cá nhân. Backend trong `backend/` dùng Java 17, Spring Boot 3.2.5, REST/JSON, Spring Security/JWT, Spring Data JPA, PostgreSQL và Flyway; đang có tích hợp lưu trữ Backblaze B2 qua AWS S3 SDK. Flutter đặt trong `music_app/`, dùng SQLite/offline-first, HTTP Bearer JWT và có hàng đợi đồng bộ.

Cá nhân thực hiện Roadmap này chịu trách nhiệm cho mọi công việc Backend còn cần thiết: kiến trúc/backend runtime, PostgreSQL/migrations, auth/security, API âm nhạc, metadata và media integration, API dữ liệu cá nhân và sync server nếu được chốt, kiểm thử Backend, Postman/API docs, môi trường chạy và báo cáo nghiệm thu. **Không đưa task sửa Flutter vào các Phase.** Contract tích hợp chỉ mô tả để Backend tương thích với Flutter hiện hữu.

### Quy ước trạng thái và bằng chứng

| Trạng thái | Cách dùng trong tài liệu này |
|---|---|
| `DONE` | Có triển khai và bằng chứng test phù hợp. Không có module Backend nào được gán DONE chỉ vì tồn tại file. |
| `PARTIALLY DONE` | Có một phần triển khai nhưng thiếu hành vi, endpoint, dữ liệu hoặc bảo đảm nghiệp vụ. |
| `NOT DONE` | Chưa có triển khai Backend được tìm thấy. |
| `NEED TESTING` | Có code hoặc output biên dịch nhưng chưa kiểm chứng hành vi bằng test phù hợp. |
| `FAILED` | Chỉ dùng khi đã chạy kiểm tra tái lập và có lỗi xác nhận; không dùng thay cho môi trường chưa sẵn sàng. |
| `BLOCKED` | Cần thông tin/cấu hình/môi trường/quyết định chưa có. |
| `NEED DECISION` | Tài liệu, contract hoặc code xung đột; chưa tự chọn một kiến trúc. |

## 2. Complete Backend Responsibility

Bao gồm:

- Kế thừa và hoàn thiện ứng dụng Spring Boot hiện hữu; cấu hình local/test/prod bằng biến môi trường, runtime, health/readiness, log và lỗi API.
- PostgreSQL/JPA/Flyway: đối chiếu schema thực và lịch sử migration, xây migration mới có tính cộng thêm/tương thích dữ liệu, ràng buộc, index, transaction, test database và kế hoạch rollback/forward-fix. Không sửa migration đã chạy.
- Tài khoản: register/login email, JWT và filter, Google ID token verification, hồ sơ, logout semantics, đổi mật khẩu nếu requirement được xác nhận, xác thực đầu vào và lỗi nhất quán.
- Catalog music: song, artist, album, genre, tìm kiếm/lọc/sắp xếp, trang chủ trending/new releases; streaming và media storage phù hợp requirement, ownership/admin nếu được quyết định.
- Server data cá nhân và ownership: playlist CRUD/playlist songs, favorites, history, restore/pull; chỉ thêm sync API, batch, idempotency, conflict/cursor khi kiến trúc và contract thực sự yêu cầu.
- Unit/repository/service/controller/integration/security/database tests; Postman; tài liệu API, cấu hình mẫu không chứa secret, hướng dẫn build/run và báo cáo.
- Quản lý an toàn các diff Backend và database; tuyệt đối không tự commit/push.

Ngoài phạm vi: Flutter/UI/player/client SQLite, migration SQLite, chuyển hoặc xóa file trên thiết bị. `downloads` trên server chỉ quản lý metadata nếu có yêu cầu được duyệt; binary download thuộc thiết bị. Không thêm Firebase, Redis, Kafka, microservices, Docker hay framework mới nếu không có yêu cầu/luận cứ kỹ thuật.

## 3. Actual Project Architecture

### Quan sát từ source hiện hữu

```text
Flutter (Provider / MVVM-ish)
  ├── SQLite v4: catalog cache, playlists, favorites, history, downloads metadata, pending_sync
  ├── file local / downloaded audio / audio cache
  └── ApiClient: REST/JSON + Authorization: Bearer
          ↓
Spring Boot 3.2.5 / Java 17 (:8080)
  ├── Controllers: /api/auth/*, /api/songs*, /api/admin/songs/upload, /api/files/**
  ├── Spring Security + custom JWT filter; stateless; RBAC role hiện có
  ├── Spring Data JPA entities/repositories: User, Song
  ├── Flyway; Hibernate ddl-auto=validate
  └── Backblaze B2 (S3-compatible) qua SDK, fallback file local
          ↓
PostgreSQL (application.yml mặc định nhắm wavebox_dev)
```

Đây là kiến trúc quan sát được, chưa phải kiến trúc đã thống nhất cho mọi nghiệp vụ. `SongController` đọc/ghi repository trực tiếp và truy vấn kho B2; chưa có service nghiệp vụ riêng. B2 được cấu hình là media store hiện tại, nhưng chưa được chứng minh đã kết nối hoặc có bucket/objects dùng được. Không tìm thấy cấu hình Firebase SDK trong source Flutter hiện diện hoặc dependency Backend.

### Requirement và quyết định kiến trúc chưa thống nhất

1. Báo cáo đồ án `music_app/docs/BTL_ĐACNCNPM_N05 (3).docx` nêu Backend Spring Boot/PostgreSQL/REST/JWT; đồng thời mô tả Firestore/Cloud Storage/Firebase Auth ở một số phần, và còn có phần giới hạn online/cloud khác với mục tiêu mở rộng. Báo cáo cũng nêu account, catalog online, trending/new releases, tìm kiếm, playlist/favorites/history sync, Google sign-in.
2. `README.md` và `DATABASE_DESIGN.md` trộn các mô hình: PostgreSQL cho catalog/user data, Firestore cho user sync, Firebase Auth/Cloud Storage, rồi phần sau lại mô tả REST/PostgreSQL làm cloud source. Schema PostgreSQL đề xuất trong `DATABASE_DESIGN.md` chưa chứng minh đã chạy.
3. Excel `Ke_Hoach_Phan_Cong_Do_An_Ung_Dung_Nghe_Nhac.xlsx` là kế hoạch/phân công, các trạng thái ghi trong sheet là “Chưa làm”; không phải bằng chứng source hay phân công cá nhân hiện tại. Roadmap này gom toàn bộ hạng mục Backend cho một người, không mang sang kế hoạch nhóm.
4. Các Phase 1–8 có nhiều contract, status DONE và giả định khác nhau; một số tài liệu nói UUID primary key/không có roles, trong khi source dùng `Long` ID + UUID riêng + `ROLE_USER/ROLE_ADMIN`. Phase 3 hiện trên working tree đã chỉnh so với nội dung trước đó; trạng thái checklist tài liệu không được coi là kết quả kiểm thử.
5. Đề xuất để chốt ở Phase 1: **Spring Boot + PostgreSQL là API/source of truth cho tài khoản và catalog; B2 hiện hữu là ứng viên lưu binary âm thanh/cover; SQLite/file trên thiết bị tiếp tục là offline cache/download; cá nhân hoá sync qua REST/PostgreSQL nếu yêu cầu đồ án xác nhận**. Không duy trì Firebase và REST hai nguồn ghi cho cùng dữ liệu. Đây là đề xuất dựa trên source/Excel, chưa phải quyết định đã được người dùng/nhóm phê chuẩn. Chỉ tiếp tục schema/API phụ thuộc sau khi ghi rõ quyết định, dữ liệu hiện có và contract.

## 4. Existing Backend Structure

| Vị trí | Vai trò quan sát được | Tình trạng audit |
|---|---|---|
| `backend/pom.xml` | Spring Boot 3.2.5, Java 17, Web, Validation, Security, JPA, PostgreSQL, H2 runtime, Flyway, JJWT, AWS S3 SDK, mp3agic, Lombok, test/security-test. | Có; pom đang modified trong working tree; build dependency resolution/clean build chưa được xác nhận. |
| `backend/src/main/java/com/wavebox/WaveBoxApplication.java` | Entry point Spring Boot. | Có; modified trước audit; runtime chưa được chạy. |
| `model/User.java`, `model/Role.java`, `repository/UserRepository.java` | User `Long id`, email, password, display name, photo, UUID string, enum role; repository tìm email/exists. | Có; schema runtime chưa kiểm chứng. Entity `password` non-null ngăn biểu diễn account Google thuần nếu không có phương án model đã chốt. |
| `model/Song.java`, `repository/SongRepository.java` | Song metadata và `Long id`; list order by createdAt; artist/album/genre hiện là string. | Có, phần catalog/domain còn tối giản. |
| `controller/AuthController.java` | POST `/api/auth/register`, POST `/api/auth/login`, GET `/api/health`. Register chuẩn hoá email, kiểm tra email thô, min password 6, BCrypt, role USER, UUID, lưu User, trả JWT. Login so BCrypt và trả token/user. | PARTIALLY DONE / NEED TESTING. Không có google, me, profile, logout, change-password, refresh, lockout. Controller map-based, chưa thấy service/DTO/Bean Validation/global exception handler. |
| `security/JwtUtils.java`, `security/JwtAuthFilter.java`, `config/SecurityConfig.java` | HS JWT subject=email, claims role/uuid, TTL cấu hình; filter parse Bearer, gán principal email/authority; Security stateless, CSRF off, method security, public auth/songs/files/health, admin route role-protected. | Có cơ chế cơ bản; NEED TESTING. Chưa xác minh mọi route, lỗi 401/403, claim/ownership; logout không thu hồi JWT. |
| `config/BackblazeB2Config.java`, `service/BackblazeB2Service.java` | AWS S3-compatible client/presigner, upload byte/file, generate presigned URL, list audio, fallback local mock. | Có code, chưa xác minh credentials/kết nối/chính sách truy cập. Config có khả năng trả `null` bean khi thiếu key; cần kiểm chứng Spring startup thực tế trước khi đánh giá. |
| `controller/SongController.java` | GET `/api/songs`, GET `/api/songs/{id}`, mock stream GET `/api/files/**`; đồng bộ list B2 vào DB và ký URL. | PARTIALLY DONE / NEED TESTING; response là JPA Song thẳng, không có filter/paging/search/catalog detail artist/album/genre; mutation DB có thể xảy ra khi GET (B2 sync/save), do đó không gọi trong audit. Mock file path/range cần hardening. |
| `controller/AdminSongController.java` | POST `/api/admin/songs/upload` multipart; ID3 parse, B2 upload, lưu Song; `@PreAuthorize ROLE_ADMIN`. | Có luồng code; NEED TESTING. Upload binary và lưu DB không cùng transaction; lỗi giữa hai bên có thể để object mồ côi; thiếu test giới hạn/định dạng/quyền và cleanup. |
| `service/Id3MetadataService.java`, `Id3MetadataResult.java` | Tên file/MP3 ID3 parsing, cover art, duration; file tạm. | Có; validation/security/size/IO failure và định dạng khai báo so với parser cần kiểm tra. |
| `resources/application.yml`, `db/migration/V1__create_users_and_songs.sql` | Env placeholders, PostgreSQL, JPA validate, Flyway enabled; V1 users/songs; secret values không được báo cáo. | Có; application.yml và migration directory chưa tracked/đang modified/untracked. Migration V1 trạng thái áp dụng lên DB chưa kiểm chứng; không sửa V1. |
| `backend/src/test/**` | Không có test source tìm thấy. | NOT DONE (Backend test suite). |

### Git/build/environment evidence

- Đầu phiên `git status --short` cho thấy các thay đổi chưa commit nêu ở đầu tài liệu, gồm application.yml, Pom, class auth/security/app và Phase 3. Tài liệu/working tree có thể được cập nhật liên tục; phải kiểm tra lại status/diff trước mỗi task.
- `git log --oneline -20` thực tế trả 7 commit có thể truyа trong branch hiện tại (không có 20 commit). Commit backend mới nhất có thể nhìn thấy: `b977ca7 redesign and update backblaze b2`; log không chứng minh chức năng.
- `mvn -o -DskipTests compile` trong `backend/` trả `BUILD SUCCESS`, compiler báo `Nothing to compile - all classes are up to date`; đây không phải clean build, không chạy tests, không khởi động Spring, không xác minh DB/B2. Phải chạy build/test đầy đủ theo Phase trên môi trường an toàn.
- Java 17 và Maven 3.9.16 hiện diện. Dịch vụ PostgreSQL 17 đang chạy; không thể dùng `psql` cho `wavebox_dev` với role `wavebox_app` khi chưa cung cấp credential. Chỉ thử kết nối read-only một lần, nhận `fe_sendauth: no password supplied`; không thử password khác. Không đọc được `flyway_schema_history`/schema thực.
- Tên env trong config: `DB_URL`, `DB_USERNAME`, `DB_PASSWORD`, `JWT_SECRET`, `B2_ENDPOINT`, `B2_REGION`, `B2_KEY_ID`, `B2_APPLICATION_KEY`, `B2_BUCKET_NAME`, optional `B2_DOWNLOAD_URL`, `B2_MOCK_STORAGE_DIR`. Audit chỉ ghi **tên**, không giá trị. Snapshot tên biến môi trường ban đầu ghi nhận DB_URL/DB_USERNAME và một số tên B2; không có bằng chứng giá trị/credentials. Không có `JWT_SECRET` hiển thị trong snapshot tên.
- Không tìm thấy `PasswordConfig.java`, `UserService.java`, DTO, GlobalExceptionHandler, service auth/music, OpenAPI/Postman collection, Spring profile hay Backend test classes.

## 5. Documentation vs Actual Source Code

| Nghiệp vụ | Requirement/tài liệu | Flutter hiện hữu | Backend thực tế | Kết luận |
|---|---|---|---|---|
| Email registration/login, JWT | BTL UC 8.1/8.2; mục tiêu JWT; Flutter API design. | `AuthRepository`, `AuthViewModel`, login UI/test đã có; email API được gọi. | register/login và JWT filter/utils có code. | PARTIALLY DONE; phải test server thật. Register implementation chưa áp dụng Bean Validation/field limits và error conventions đầy đủ; JWT no refresh. |
| Google Sign-In | BTL UC đăng ký/login ghi rõ Google ID token được backend xác minh rồi phát hành JWT; Excel H08; README ghi email/Google. | `google_sign_in` lấy idToken và POST `/api/auth/google`. | Endpoint/backend verifier không có; mock trả token cho token giả. | NOT DONE (thực). Ưu tiên có điều kiện OAuth client/audience config được cấp. Mock hiện tại không phải xác minh danh tính. |
| Profile/logout/password | BTL mô tả profile, logout, đổi mật khẩu ở luồng hồ sơ (đổi mật khẩu xuất hiện như use case); API design có profile/me/logout. | Profile chỉ PUT; logout xoá token cục bộ; không thấy change-password. | profile/me/logout/change password không có trong AuthController hiện tại. | Profile/update/password server NOT DONE; logout server revoke là NEED DECISION; logout local không có nghĩa revoke. |
| RBAC/admin | Tài liệu BTL có phần ghi chưa xác định admin riêng, không thêm actor; Excel/README/admin screen/Backend có admin/upload. | AdminScreen và kiểm tra `ROLE_ADMIN`. | Role enum/security/admin upload có thật. | NEED DECISION về admin là nghiệp vụ demo hay yêu cầu; không bỏ roles hoặc tin vào UI. Server hiện dùng RBAC nhưng personal ownership phải xác định user từ principal/JWT, không từ payload. |
| Music catalog | BTL đòi online catalog, search, trending/new release, song/artist/album/genre details; design mô tả schema normalized. | Home online chỉ gọi `/api/songs`, SearchScreen filter danh sách/cache local, catalog detail chủ yếu lọc từ list; có sample SoundHelix. | Song entity có artist/album/genre string; list/detail song, ID3 upload, B2 bucket discovery. | Catalog chỉ ở mức list/detail Song; artist/album/genre/search/trending/new-release endpoints không có. NOT/PARTIAL. Sample/placeholder không được coi là catalog hợp lệ. |
| Storage/audio | BTL nói cloud storage (các phần đề cập Firebase); cấu hình/project mới chỉ dẫn B2. | Player phát URL, tải file xuống app-scoped, cache; không có backend download API gọi ra trong source hiện tại. | B2 SDK, ID3, upload/admin, presigned URL; mock file streaming. | B2 là lựa chọn hiện diện; chưa có proof run. Quyết định giữ B2 hay chuyển Firebase/khác cần chốt; không triển khai song song ngầm. Cấp signed URL, expiry, Range, quyền và license cần kiểm thử. |
| Playlist/favorite/history | Requirement BTL/DB design và Excel yêu cầu đồng bộ đa thiết bị; BTL có local-first và tài khoản. | SQLite v4, queue CRUD, favorite/history; `SyncService` gọi `/api/playlists`, `/api/favorites`, `/api/history` và restore. | Không có entity/repository/controller/table/migration server cho các dữ liệu này ở source tracked/untracked inventory. | NOT DONE (REST API server). Local SQLite được giữ trên thiết bị; không sao chép toàn bộ catalog/downloads/settings/cache vào PostgreSQL. |
| Sync | BTL có Firestore/LWW ở vài phần, phần mô tả implementation/Excel/README và client code đề cập REST/PostgreSQL. Phase cũ đề xuất REST batch/idempotency/cursor, không phải quyết định. | Outbox SQLite có operationId/retry và timer; client POST operation riêng lẻ; fallback `/api/sync`; restore đọc 3 endpoints. | Không có server sync API/operation persistence/conflict/pull. | NEED DECISION về một source of truth, batch contract, idempotency, conflict/deletes/history policy. Chỉ triển khai sync server sau contract; không giả định client timer tự tạo backend sync. |
| Download metadata | DB design: binary/filePath nằm trên thiết bị, downloads local. BTL: download server về máy nhưng file local. | `DownloadService` ghi file/SQLite; sau đó enqueue `DOWNLOAD_SONG`/`DELETE_DOWNLOAD` với path thiết bị. | Không có endpoint `/api/downloads` hay download metadata. | Binary không thuộc PostgreSQL; yêu cầu lưu server path của thiết bị không rõ lợi ích/quyền riêng tư. Cần loại bỏ khỏi backend scope hoặc chốt metadata tối thiểu trước khi thêm endpoint. |
| API contracts | Các Phase cũ tham chiếu `docs/API_CONTRACT.md`, decision log, phase reports. | Client hiện gọi các endpoint / payload khác nhau, phản hồi trực tiếp/map/list; API client chưa có PATCH. | Không tìm thấy các tài liệu contract/report được tham chiếu; endpoint Backend còn thiếu. | NOT DONE: tạo contract mới sau khi chốt kiến trúc; không coi ví dụ Phase cũ là nguồn hiện thực. |

**Ranh giới dữ liệu đề xuất:** PostgreSQL chỉ giữ account, catalog/media references và dữ liệu cá nhân/cloud sync được requirement duyệt; SQLite giữ cache, dữ liệu thiết bị/local music, download file/path, settings, pending outbox và metadata phục vụ offline. Audio/cover là binary trong B2 (nếu tiếp tục lựa chọn), không phải PostgreSQL. Tệp local của user, playback settings/sleep timer và file download binary không đồng bộ lên Backend mặc định.

## 6. Current Backend Progress Audit

| Hạng mục | Trạng thái | Bằng chứng và thiếu hụt |
|---|---|---|
| Spring Boot project/Java 17/REST | NEED TESTING | `pom.xml`, `WaveBoxApplication.java`, controllers; offline compile success, không clean package/runtime. |
| PostgreSQL env/JPA | BLOCKED | `application.yml`, PostgreSQL driver, entities; chưa xác thực DB credentials/connection. |
| Flyway | BLOCKED | `flyway.enabled`, `V1__create_users_and_songs.sql`; không thể đọc schema/history thật; chưa chạy startup/migrate. |
| User entity/repository/schema ban đầu | PARTIALLY DONE | `User.java`, `UserRepository.java`, V1; chưa xác minh DB mapping, constraint, email normalization/concurrency. |
| BCrypt | NEED TESTING | `AuthController.register` gọi `PasswordEncoder`; bean được khai trong `SecurityConfig`; chưa test roundtrip/secret/error. |
| Email registration | PARTIALLY DONE | `POST /api/auth/register`; validation thủ công tối thiểu, no DTO/test/transaction policy/external proof. |
| Email login/access JWT | PARTIALLY DONE | `POST /api/auth/login`, `JwtUtils`, `JwtAuthFilter`; chưa có test invalid/expired/forged/claims, current identity route. |
| Security route protection / role | NEED TESTING | `SecurityConfig`, `@PreAuthorize` upload; broad public match `/api/songs/**` và CORS wildcard cần review; no security tests. |
| Google Sign-In | NOT DONE | Flutter endpoint `/api/auth/google`; no Backend route/verifier/provider linking. |
| Get current user/profile/update | NOT DONE | Flutter PUT `/api/auth/profile`; Backend chỉ có login/register/health. |
| Server logout/revocation/refresh | NOT DONE / NEED DECISION | No endpoint, no session/token persistence/refresh. JWT expires after configured 86400000ms default; local logout only. |
| Change password, login lockout | NOT DONE / NEED REQUIREMENT DECISION | BTL documents mention password change/current password; no Backend API/test or lockout. |
| Error DTO/global handler/consistent validation | NOT DONE | Search inventory no DTO/handler; controllers return Maps, errors vary. |
| Song persistence/basic listing/detail | PARTIALLY DONE | `Song`, `SongRepository`, `SongController` GET list/detail, V1 songs table. No API tests/data proof. |
| Admin song upload/ID3/B2 | PARTIALLY DONE | `AdminSongController`, `Id3MetadataService`, `BackblazeB2Service`; no integration tests, auth proof, orphan compensation, real B2 proof. |
| Mock local file range/stream endpoint | PARTIALLY DONE | `/api/files/**` builds `File(mockStorageDir,path)` and single Range region capped 1MB; no traversal/range/large stream tests. |
| Artist/album/genre normalized schema/API | NOT DONE | No Backend models/repositories/controllers/migrations; current Song fields are strings. |
| Search/filter/trending/new releases | NOT DONE | No matching Backend endpoint/query; Flutter local filter/sample tracks not equivalent. |
| Playlist/playlist songs server API | NOT DONE | No Backend domain classes/schema/controller. |
| Favorites/history server API | NOT DONE | No Backend domain classes/schema/controller. |
| Batch sync, idempotency, pull/restore, conflict | NOT DONE / NEED DECISION | Client queue exists; server APIs and persisted operation processing absent. |
| Download metadata API | NOT DONE / NEED DECISION | Binary handling is local Flutter; no server feature. |
| Unit/repository/service/controller/integration/security/DB tests | NOT DONE | `backend/src/test/**` absent. |
| Postman/OpenAPI/API docs/Backend run environment template | NOT DONE | No contract/collection found. |
| Health/readiness | PARTIALLY DONE | `GET /api/health` returns counts/framework/storage; DB count means dependency and data query; not a standard non-sensitive readiness check; no test. |

## 7. Existing Features To Reuse

- Reuse single `User`, `UserRepository`, `Role`, current `JwtUtils`, `JwtAuthFilter`, `SecurityConfig`, `PasswordEncoder` bean; **do not introduce duplicate User/Auth/JWT/security/database**. Extend/repair narrowly after baseline/security characterization.
- Reuse `Song`/`SongRepository`, `SongController` list/detail mapping, `Id3MetadataService`, B2 configuration/service, and existing V1 as an immutable historical migration. Add new entities/services/controllers/migrations only after contract/schema proof.
- Reuse PostgreSQL/JPA/Flyway path and H2 test dependency only if confirmed compatible with production PostgreSQL semantics. Do not use H2 as proof of PostgreSQL migration behavior.
- Reuse Flutter-facing paths when accepted by contract: `/api/auth/register`, `/api/auth/login`, `/api/auth/google`, `/api/auth/profile`, `/api/songs`, `/api/playlists`, `/api/favorites`, `/api/history`, `/api/sync`. Existing Flutter profile is PUT and batch behavior currently sends individual operation requests, so document/bridge semantics rather than assuming old Phase’s different contract.
- Reuse B2 implementation as the present storage adapter candidate; do not configure a second binary cloud or migrate existing objects without explicit plan.

## 8. Missing Features

1. A reviewed, single-source architecture decision and API/schema contract, specifically Firebase vs PostgreSQL REST and B2 vs Firebase Storage; old Phase deliverables referenced but absent.
2. Repeatable safe build/test configuration and real PostgreSQL/Flyway verification without destroying current data.
3. Complete/validated auth and identity API, server-backed Google Sign-In, account profile and approved logout/session/password behaviors.
4. Common DTO/validation/error handling and tested security/ownership conventions.
5. Normalized catalog (artists/albums/genres/song-genre) and endpoints/search/home discovery based on actual catalog rather than generated/default metadata.
6. Secure and reliable media upload/access/stream policy; B2 real integration, partial content, signed URL expiry, file access authorization, upload compensation.
7. If approved for server storage, per-user playlist/playlist tracks/favorites/history APIs and database invariants.
8. If approved, synchronization protocol and persistence (push/pull, idempotency, batch result, conflicts/tombstones, account isolation); not a generic catch-all endpoint without semantics.
9. Backend automated tests, Postman collection, API/runtime/environment instructions, final acceptance matrix and phase reports.

## 9. Bugs & Technical Issues

These are **code-review findings / risks**, not claims that production behavior has been reproduced. Resolve/verify through isolated tests in ordered phases:

- `AuthController` calls `user.getRole().name()`; confirm DB-loaded legacy/null role behavior and ensure migration/data compatibility. Email unique constraint is case-sensitive at DB level unless normalized consistently; normalize input currently, but concurrent registration needs unique-violation handling. Register only checks `contains("@")`; display-name/password/email length/blank handling do not match documented validation detail.
- `JwtAuthFilter` accepts any validated JWT, extracts role string; confirm malformed/expired token produces anonymous 401 (not server error), role claim is constrained, subject/email/uuid identity is consistent, and an invalid Bearer does not leave security context. JWT uses email subject while DB primary key is Long and stable UUID is separate; token already carries uuid, use a single approved user identity contract before ownership APIs.
- `SecurityConfig` permits `/api/songs/**` and `/api/files/**`; review whether signed media access is intended public. CORS permits all origin patterns with credentials and controllers use `@CrossOrigin("*")`; tighten per environment/requirement and test browser Range/CORS. `csrf` disabled is consistent with stateless bearer only if no cookie auth is introduced.
- `AuthController` lacks service/DTO/validation/error advice and returns ad hoc maps; avoid leaking exception/stack details as more APIs appear. `GET /api/health` returns total user count (unnecessary information disclosure) and database dependency is not distinguished from liveness/readiness.
- `SongController.syncFromBackblazeIfNeeded()` mutates PostgreSQL on a public GET, does `findAll`, lists B2, then per-object `save`; current 30-second cache is per process and unsynchronized across instances. Separate controlled catalog import/refresh from read endpoint after checking object ownership and existing data. Do not trigger in audit.
- Catalog metadata is denormalized strings; B2 auto-import assigns placeholder genre `Pop`, album `Cloud Storage`, and artist `Backblaze Cloud`; does not establish real artist/album/genre records, reliable new-release date or meaningful trend. Do not expose placeholders as trusted catalog metadata.
- `withSignedUrls` serializes JPA entity rather than API DTO; presigned link expiry and bucket/host behavior need real B2 verification. Path of mock `/api/files/**` is constructed from request URI and `File` without visible canonical-path containment check; assess path traversal and proper HTTP Range 416/206 semantics before exposure. Current range stream caps first response to 1MB; verify whether client can continue via Range and whether full resource should stream.
- Admin upload sends external object before DB save; DB failure can orphan B2 files. Exception handler returns raw message and uses `printStackTrace`; no size/MIME/content/signature-specific validation in controller visible. ID3 parser writes whole upload bytes to temp file and reads all bytes; 50MB request cap exists, but concurrency/disk/cover limits and cleanup on failed B2 upload need tests. Admin screen contains hard-coded fallback login credentials, an out-of-scope Flutter risk noted only for integration risk; do not edit it under this Backend roadmap.
- `BackblazeB2Config` returns `null` from `@Bean` methods when credentials absent; Spring bean startup behavior should be proven with config-only context tests. Fallback upload local path creation uses `mkdirs()` without checking result and does not show safe delete/retention. `isConnectedToB2()` only tests client object existence, not actual credential/connectivity.
- `application.yml` has `${DB_PASSWORD}` and `${JWT_SECRET}` required; B2 placeholders required in the working file, with optional defaults in some Java `@Value`s; no checked-in template/profile/runbook. Test startup in a safe isolated environment and never print real env values.
- `V1` is a single users/songs migration consistent with current entities but lacks explicit defaults for UUID/createdAt/duration/fileSize/format at SQL level, role check is present, and does not normalize email. Actual Flyway application and physical schema are unknown; do not amend V1 or blindly replay. Verify migration history read-only with authorized test credentials first.
- Flutter/data design IDs: PostgreSQL currently Long identity plus `uuid`; Flutter `Song`/local SQLite assumes integer Song ID and online Home remaps IDs `<900000` into artificial IDs, risking mismatch when favorite/playlist/song IDs are later synchronized. Resolve cross-platform ID mapping in API/DB contract, do not change keys without migration/compatibility plan.
- Flutter `SyncService` client requests endpoints that do not exist; each queued operation is currently sent to specific POST/PUT/DELETE paths, not a batch. Payload uses local song IDs, `ownerId` and sometimes mobile file paths. Server contract must define stable catalog Song IDs, authenticated ownership, batch shape and accepted operations; ignore client-supplied owner for authorization.
- SQLite local data version shows `openDatabase(version: 4)` while helper names/comments `_createV3` / design says v3; local version is Flutter-side, not a reason to mirror every local table into PostgreSQL.

## 10. New Backend Development Phases

Roadmap gồm **8 Phase**, các Phase tập trung Backend. Không sửa Flutter. Các API request/response cần ghi tương thích hiện hữu, nhưng nếu hợp đồng Backend phải đổi thì giao việc ở đây là chốt và triển khai Backend contract; client changes remain outside scope.

### PHASE 1 — SOURCE BASELINE, REQUIREMENT TRACEABILITY & ARCHITECTURE DECISIONS

1. **Mục tiêu:** Chốt nguồn yêu cầu, data ownership, identity, cloud source, API version/contract trước mọi migration domain; xác lập baseline an toàn cho working tree hiện tại.
2. **Tình trạng hiện tại:** Source, tài liệu, Excel có thật nhưng mâu thuẫn; old Phase 1 reports/contract/decision log không có trong repo; Git có diff đang mở.
3. **Lý do:** Catalog/personal schema và sync không thể xây an toàn khi Firebase vs REST, Long vs UUID, role/admin, B2 vs Cloud Storage còn lẫn lộn.
4. **Phạm vi:** Read-only audit được cập nhật lại trước implementation; requirement → endpoint/data → source/test traceability; chốt ADR/contract (tài liệu mới trong `docs/`), ranh giới SQLite/PostgreSQL/media, vai trò admin, sync in-scope, Google, auth-session semantics, IDs, timestamps/errors.
5. **Task chi tiết:**
   - 1.1 Ghi snapshot `git status --short`, diff stats và baseline compile/test hiện có; phân biệt file đang sửa trước đó, không stash/reset/checkout/commit.
   - 1.2 Kiểm tra đầy đủ BTL và worksheet requirement; liên kết UC 7.x/8.x/9.x với Backend need, phân biệt kế hoạch nhóm và trạng thái source.
   - 1.3 Chọn một nguồn cloud dữ liệu cá nhân; đề xuất REST/PostgreSQL để khớp source và các dòng Excel; quyết định có migration/import dữ liệu Firestore hay Firebase ngoài source (nếu có) hay không.
   - 1.4 Chốt catalog tables/ownership, local-only data, admin upload role, client ID mapping, Google identity linking, profile/password scope, logout/revoke/refresh semantics.
   - 1.5 Chốt API contracts cho JSON casing, errors/status, pagination, nullable fields, versioning, auth/ownership, stable IDs; map Flutter hiện gọi endpoints vs endpoint thiếu. Ghi contract compatibility/deprecation strategy.
   - 1.6 Chốt sync scope: REST per-operation hay batch, operation id, retry, deletion/tombstone, conflict/history retention, cursor và idempotency. Nếu đồ án chỉ cần đồng bộ cơ bản, loại bỏ cơ chế không cần thiết bằng rationale.
   - 1.7 Kiểm tra PostgreSQL/Flyway bằng tài khoản được cấp quyền read-only ở Phase triển khai; chỉ đọc tables/history, không khởi động ứng dụng với cấu hình có thể tự migrate.
6. **File/module dự kiến:** Requirement `.docx/.xlsx`; `README.md`; `DATABASE_DESIGN.md`; `backend/pom.xml`, auth/security/domain/config/migrations; Flutter `api_client.dart`, `auth_repository.dart`, `song_repository.dart`, `sync_service.dart`, `app_database.dart` chỉ để đọc; tài liệu contract/ADR mới.
7. **Dependency:** Bắt đầu ngay; Phase 2 phải chờ mọi quyết định liên quan hạch định.
8. **Điều kiện bắt đầu:** Có access repo và tài liệu; PostgreSQL credentials read-only nếu muốn claim runtime schema verified; OAuth audience values/ownership decision cung cấp trước Phase 3 Google task.
9. **Quy trình thực hiện:** Inventory → evidence matrix → contradictions → propose one architecture → record decisions/contracts → review against all callers → baseline.
10. **Kiểm thử:** Không test hành vi ghi; SQL chỉ SELECT trong transaction read-only; contract examples review; xác nhận không thay đổi application/db.
11. **Điều kiện DONE:** Có traceability Backend requirement, diagram/data ownership, API contract, identity/sync/cloud decisions; các blocker được gán rõ; không có claim DONE thiếu evidence.
12. **Deliverables:** Backend architecture/decision log; API contract v1; requirement coverage matrix; database current-state report read-only; baseline result.
13. **Không làm:** Không tạo schema/migration, không chạy Flyway, không chọn Firebase hoặc refresh/session một cách ngầm định, không sửa client/Backend code.

### PHASE 2 — BACKEND BOOTSTRAP, CONFIGURATION, POSTGRESQL & MIGRATION SAFETY

1. **Mục tiêu:** Chứng minh app khởi động/build/test được với profile an toàn; xác minh mapping/schema hiện hữu; có migration discipline và error/runtime/health baseline.
2. **Tình trạng hiện tại:** Java/Maven/Pom/config/V1 đã có; app chưa được khởi động; Postgres password không được cung cấp; migration history chưa đọc; pom/application entry/config đang có diff.
3. **Lý do:** Không sửa entity/schema domain trước khi biết V1 đã áp dụng chưa và app validate schema được không.
4. **Phạm vi:** Build reproducibility, profiles/config, JPA entities hiện tại, database test isolation, health/readiness, logs, error convention, safe migration procedure và env example không secret.
5. **Task chi tiết:**
   - 2.1 Rà diff hiện thời và Maven dependency tree/offline availability; xác minh `mvn clean test` làm gì, không khởi động `spring-boot:run` khi trỏ DB dev.
   - 2.2 Tạo profile test tách biệt với DB disposable/testcontainers chỉ khi cần/được cho phép; nếu không có môi trường an toàn đánh dấu BLOCKED, không dùng DB phát triển để test destructive.
   - 2.3 Kiểm tra connection/schema/history bằng credential được cấp, quyền read-only trước tiên; ghi version/checksum V1 và row counts nhạy cảm không cần thiết thì không xuất.
   - 2.4 Kiểm chứng Hibernate validate với PostgreSQL; sửa lỗi nền tảng theo migration forward-only additive; V1 immutable; schema rollout/backup/restore/rollback vs forward-fix được tài liệu hoá.
   - 2.5 Chuẩn hoá env/profile/example, fail-fast thông báo không lộ secret; kiểm tra B2 bean absent config; CORS per profile; port/base URL docs.
   - 2.6 Tách health liveness/readiness tối thiểu và loại bỏ thông tin nội bộ/count users khỏi public health; logging không token/password/ID token.
   - 2.7 Xây DTO/error advice nền tảng khi contract Phase 1 đã chốt; không kéo thêm domain logic.
6. **File/module dự kiến:** `backend/pom.xml`, `application.yml` và profile config, `WaveBoxApplication`, JPA user/song, V1 read-only, migration tiếp theo chỉ nếu cần, health/config/error package, `src/test`, `.gitignore`, docs env/run.
7. **Dependency:** Phase 1; DB isolated credentials; không chặn việc test thuần compile/unit nếu DB còn blocked.
8. **Điều kiện bắt đầu:** Cloud/schema/contract decisions đã ghi; test DB disposable hoặc môi trường staging riêng; không có migration chạy tự động trên dữ liệu thật.
9. **Quy trình thực hiện:** baseline → test profile → schema compare → smallest fix → migration dry review → integration test isolated → compile/package.
10. **Kiểm thử:** clean Maven test/package; context startup config-only; PostgreSQL `@DataJpaTest`/migration test isolated; validate missing env; API health liveness/readiness; migration upgrade path và existing data preservation.
11. **Điều kiện DONE:** Build clean, tests chạy ổn định, application profile an toàn, current DB/history known, V1 checksum không đổi, schema forward migration verified trên DB throwaway, không rò secrets.
12. **Deliverables:** runbook, environment template placeholder-only, DB/Flyway baseline report, config/health tests, migration checklist.
13. **Không làm:** Không tạo DB mới thay production, không `flyway clean`, không sửa V1, không reset/drop/truncate, không thêm Docker/Redis.

### PHASE 3 — ACCOUNT, JWT SECURITY, EMAIL AUTH & GOOGLE SIGN-IN

1. **Mục tiêu:** Hoàn tất server-side auth theo BTL/Flutter contract; secure user identity, Google verification, validation/error and approved session operations.
2. **Tình trạng hiện tại:** User/JWT/password filter/register/login có code; Google/profile/me/logout/password endpoints và tests thiếu; role/Long+UUID decision pending.
3. **Lý do:** Đây là cơ sở mọi API cá nhân; UI/google mock hiện không xác minh identity thật.
4. **Phạm vi:** Tái sử dụng `User`, `UserRepository`, `JwtUtils`, `JwtAuthFilter`, `SecurityConfig`, PasswordEncoder; registration/login, profile read/update, Google verification/linking, auth failure behavior, lockout if requirement confirmed, password change if required, logout/token policy decided.
5. **Task chi tiết:**
   - 3.1 Test characterization cho register/login/BCrypt/security filter/public/private/role trước đổi; concurrency duplicate email; expired/tampered/malformed/empty Bearer JWT.
   - 3.2 Chốt và viết identity resolver: subject email hiện hữu/UUID claim/User Long; map principal tới canonical DB user; ownership API chỉ lấy user từ SecurityContext, không payload/query.
   - 3.3 Register DTO + Bean Validation, canonical email unique, limits, transaction and database constraint conflict mapping; no password exposure.
   - 3.4 Login generic error, password compare; account enumeration policy; rate-limit/temporary lockout chỉ khi xác định requirement/threat and implementation choice (không tự thêm framework).
   - 3.5 `GET /api/auth/me` + `PUT /api/auth/profile` tương thích contract hiện hữu; profile response stable DTO; profile photo URL only unless upload scope approved.
   - 3.6 Google endpoint: verify signature/audience/issuer/expiry using an approved verifier/client configuration; never trust arbitrary `idToken`; define provider subject, existing email collision/link policy, user account persistence, password-less representation without weak placeholder credential. Missing OAuth config → BLOCKED, not fake success.
   - 3.7 Logout: state decision: client-only JWT expiry vs revocable server-side session. Refresh token/rotation/denylist table only if requirement explicitly needs revocation/refresh; hashed refresh token, rotation/reuse handling, migration and tests. Do not build by default merely due to old Phase 8 test list.
   - 3.8 Change password only if UC/accepted requirement confirms; require current password, BCrypt new password, invalidate other sessions according to chosen policy.
   - 3.9 Protect admin upload based on confirmed role requirement; keep server authorization even if Flutter hides UI; no client role trust.
6. **File/module dự kiến:** Existing `AuthController`, `User`, `Role`, `UserRepository`, `JwtUtils`, `JwtAuthFilter`, `SecurityConfig`, application config; new narrowly scoped DTO/service/provider verifier/exception tests; additive Flyway only for approved session/account schema.
7. **Dependency:** Phase 1 identity/role/session decisions, Phase 2 database verified, OAuth client config/audience available for Google.
8. **Điều kiện bắt đầu:** DB test isolated and contract stable; OAuth task can be independently BLOCKED while email profile work proceeds.
9. **Quy trình thực hiện:** Contract/identity tests → small auth service/DTO changes → migration only where needed → filter integration → negative tests → Postman.
10. **Kiểm thử:** register valid/invalid/canonical duplicate; BCrypt persisted non-plaintext; login valid/invalid; duplicate race; JWT valid/expired/forged/wrong signature; security 401/403; user identity; profile ownership; Google valid/invalid audience/expiry/signature/collision; logout/revocation only per decision; change password if in scope.
11. **Điều kiện DONE:** Server contract matches Flutter, all security negatives pass, Google cannot accept fake token, profile and auth response exclude password/secrets, logout/session behavior documented and tested, no owner supplied by client trusted.
12. **Deliverables:** Auth API tests, Google configuration instructions with names/placeholders only, decision-backed token lifecycle, Postman Auth requests, updated OpenAPI/auth docs.
13. **Không làm:** Không tạo User entity thứ hai, không thay primary key without compatibility plan, không tin Flutter role/mock tokens, không tự thêm social OAuth beyond Google, không thêm refresh token if policy says stateless.

### PHASE 4 — MUSIC DOMAIN SCHEMA & PUBLIC CATALOG API

1. **Mục tiêu:** Tạo catalog chuẩn hoá phù hợp Flutter discovery/search requirements và giữ tương thích Song IDs/old rows.
2. **Tình trạng hiện tại:** Song table/entity + basic list/detail; normalized artist/album/genre/song_genres absent; no search/trending/new-release endpoints.
3. **Lý do:** API catalog là dependency cho online Home/Search/playlist song references.
4. **Phạm vi:** Database design/migrations, entity/repositories/service/DTO, seed strategy dev-only, list/detail song, artists, albums, genres; search/filter/sort/page; trending/new releases semantics. Catalog read endpoints public vs authenticated determined by contract.
5. **Task chi tiết:**
   - 4.1 Define catalogue ID compatibility and mapping to current `songs.id` Long and client local IDs; distinguish local file IDs from server catalog IDs, avoid artificial offset as server identity.
   - 4.2 Design artists, albums, genres and song relation(s), nullability, uniqueness/case policy, deletion behavior; preserve existing denormalized song metadata and create a migration/import/backfill plan reviewed against actual data.
   - 4.3 Add versioned additive migration(s), FK/index/check constraints; test V1→new schema and populated existing songs/users.
   - 4.4 Add JPA entities/repositories and mapping service/DTO; transaction and query boundaries; prevent N+1/serialization cycles.
   - 4.5 Implement catalog list/detail/song; catalog artist/album/genre list/detail with pagination/empty results; avoid returning JPA entities.
   - 4.6 Implement search by title/artist/album and genre/artist/album filter, sort allow-list/page bound; use PostgreSQL query semantics; add index only measured/required and migration safe.
   - 4.7 Implement trending from a defined server-side metric/window or mark deferred if no listen aggregation/data; new releases from a defined release timestamp, not upload-createdAt placeholder. Do not fabricate ranking.
   - 4.8 Specify admin/catalog write/curation path; existing upload is not normalized management. Keep sample seeds limited to dev/test and licensed/approved metadata/media.
6. **File/module dự kiến:** `model/Song.java`, `SongRepository`, `SongController`, V1 immutable + V2+ migrations; new Artist/Album/Genre, DTO, service, controllers, query specs; test fixtures.
7. **Dependency:** Phase 1 ID/storage/API decisions; Phase 2 migration baseline; Phase 3 identity only for admin write endpoints.
8. **Điều kiện bắt đầu:** Existing DB snapshot and ID migration/import strategy known; media URL contract stable.
9. **Quy trình thực hiện:** Schema/data migration dry-run → entity/repository tests → service tests → endpoint slice tests → explain/query review → API docs.
10. **Kiểm thử:** PostgreSQL migration with existing V1 rows; unique/FK/delete; paging/sort validation; search case/Unicode/no-result; detail 404; no N+1 for list; fixed trending/new-release fixtures; JSON contract with Flutter model.
11. **Điều kiện DONE:** Real catalog can be queried end-to-end and maps to Song model; normalized domain and legacy rows coexist; stable IDs; discovery semantics are truthful and tested.
12. **Deliverables:** Catalog schema migrations, endpoints, query tests, seeded dev fixtures if licensed/approved, endpoint/API examples.
13. **Không làm:** No SQLite schema replication, no tracking local files in global catalog, no speculative recommendation/ranking algorithm, no placeholder metadata as real content.

### PHASE 5 — MEDIA STORAGE, UPLOAD, SIGNED ACCESS & AUDIO STREAMING

1. **Mục tiêu:** Làm chắc media contract và storage B2 đang hiện diện; bảo đảm an toàn file, stream/Range and catalog consistency.
2. **Tình trạng hiện tại:** B2 SDK service/config, ID3 extraction, admin upload, presigned URL and mock file endpoint exist, untested; Firebase storage mentioned elsewhere.
3. **Lý do:** Audio URL/path is required for catalog playback/download; upload/storage reliability and authorization affect data integrity.
4. **Phạm vi:** After Phase 1 confirms B2; otherwise hold implementation and produce migration/adapter proposal. Metadata/binary separation, access control, upload validation/size, streaming (direct signed URL or backend proxy as decision), cover art, failure compensation.
5. **Task chi tiết:**
   - 5.1 Threat/behavior test B2 config with/without credentials; prove bean/context behavior; remove assumptions `isConnectedToB2` means reachable.
   - 5.2 Define storage keys, content types, allowed audio formats (parser currently only reads MP3 ID3), cover limits, public/private policy, signed TTL/refresh expectation, CORS/Range and deleted/rotated object behavior.
   - 5.3 Harden multipart validation, file size/count/MIME/signature/extension, empty/corrupt files, metadata overrides, rate/access admin; avoid raw exception or stack trace response/log.
   - 5.4 Make upload workflow robust across B2 and DB: validate before external side effect; transaction metadata; compensate/delete orphan if failure where safe; idempotent request if needed; test partial failures.
   - 5.5 Replace public GET-triggered B2 bucket scan/DB insert with an explicit controlled import/sync/admin workflow or confirmed startup ingestion mechanism; batch/page list; detect existing keys with indexed key metadata, no table-wide scans per request.
   - 5.6 Test signed URL host, bucket/key extraction, expiry, private/public behavior and playback direct to B2; ensure no secret in response.
   - 5.7 Secure mock file path containment/canonicalization, single/multiple Range handling, invalid/unsatisfiable 416, correct Content-Range/Accept-Ranges/length, bounded streaming for >1MB; decide mock endpoint exposure.
   - 5.8 Decide media lifecycle/delete behavior and database reference retention; never delete existing objects without authorized retention/back-up plan.
6. **File/module dự kiến:** `BackblazeB2Config`, `BackblazeB2Service`, `SongController`, `AdminSongController`, `Id3MetadataService/Result`, Song/media metadata schema, security/config; new storage adapter tests.
7. **Dependency:** Phase 1 storage decision; Phase 2 test/profile; Phase 3 auth/admin security; Phase 4 catalog metadata.
8. **Điều kiện bắt đầu:** B2 bucket credentials supplied securely via local environment or mock-isolated test; no secrets in Git/logs. If no credentials, mock-only tests and real provider acceptance BLOCKED.
9. **Quy trình thực hiện:** validation tests → storage adapter tests → upload persistence/compensation → read/stream behavior → private link/security integration → Postman.
10. **Kiểm thử:** B2 mock/local adapter; real B2 staging (authorized, reversible test key only); empty/oversized/wrong/corrupt; mocked upload succeeds/DB failure/B2 failure; role denial; key/sign URL expiry; Range/resume; traversal; no side effects on public GET.
11. **Điều kiện DONE:** Approved storage source, safe uploads, metadata persisted consistently, playback/seek/download client-compatible, no path traversal/unauthorized upload, failure compensation and provider availability documented.
12. **Deliverables:** Media/storage decisions, upload/stream tests, B2 env guide, Postman multipart/stream examples, operational failure/retention guide.
13. **Không làm:** Không chuyển object/data cloud, không xóa object/bucket, không lưu audio binary PostgreSQL, không bật Firebase đồng thời, không claim real B2 verified without credentialed test.

### PHASE 6 — USER PERSONAL LIBRARY API (PLAYLISTS, FAVORITES, HISTORY)

1. **Mục tiêu:** Nếu được xác nhận trong architecture decision, cung cấp server-persisted user data và enforce ownership; SQLite remains offline cache/outbox.
2. **Tình trạng hiện tại:** Flutter local CRUD exists; sync callers reference REST endpoints; Backend has no tables/API; Report local-only requirements also coexist with cloud sync goals.
3. **Lý do:** Multi-device restore and account-linked personalization cannot work against current server.
4. **Phạm vi:** PostgreSQL tables for playlists, playlist-song relation, favorites, listening history only as approved; controller/service/repository/DTO, principal-derived owner, stable catalog IDs, constraints and privacy retention. If requirement decision says personal data is local-only, mark excluded rather than create schema.
5. **Task chi tiết:**
   - 6.1 Confirm cloud backup applies to playlist/favorites/history; define local-only guest behavior and merge/migration policy guest→account; decide cross-device versus device-local playlist contents.
   - 6.2 Model User FK using canonical identity mapping; Playlist UUID/client UUID and server Long ID mapping; catalog Song FK references only online catalog. Define how local song paths/snapshots behave in mixed playlists (do not upload paths or private file metadata).
   - 6.3 Add additive migrations, FK cascade/soft deletion, normalized playlist names if uniqueness required, uniqueness `(user,song)` favorites, `(playlist,song)` membership and indexes.
   - 6.4 Implement playlist CRUD/list/detail/rename/delete and add/remove song with transaction, duplicate handling and per-user ownership query in SQL/service; no request-supplied owner.
   - 6.5 Implement favorites idempotent add/remove/list and history append/list/clear, agreed cap/retention and event identity; do not accept arbitrary song snapshots as authoritative catalog.
   - 6.6 Define error and status semantics (404 vs 403 avoid enumeration as decided), pagination, timestamps, deterministic list order and duplicate idempotency.
   - 6.7 Exclude local downloads/settings/cache/pending_sync tables; add download metadata API only if Phase 1 explicitly justifies minimal account-level metadata, never client filesystem path.
6. **File/module dự kiến:** New user-library model/entities/repositories/services/controllers/DTO; additive Flyway migrations after verified V1; `UserRepository` identity lookup; security principal; service/controller/repository tests.
7. **Dependency:** Phase 1 sync/data decision, Phase 2 schema baseline, Phase 3 canonical authentication, Phase 4 catalog IDs.
8. **Điều kiện bắt đầu:** Contract confirms server data types/ownership/ID mapping and treatment of offline/local songs; schema/data retention agreed.
9. **Quy trình thực hiện:** migration review/populated DB test → one aggregate at a time (playlist then favorites then history) → ownership negative test → contract integration.
10. **Kiểm thử:** User A/B isolation across list/get/update/delete/add/remove; no token/anonymous access; foreign/missing song; duplicate playlist song/favorite; concurrent writes; rollback; timestamps/order/limits; PostgreSQL migration existing data; malicious ownerId ignored.
11. **Điều kiện DONE:** Approved user data is durable, isolated, idempotent where required, uses stable server IDs and does not expose device paths or cross-user data.
12. **Deliverables:** User library schema, REST OpenAPI endpoints, ownership integration tests, retention/personal data policy.
13. **Không làm:** Không mirror every SQLite table, không upload local media/path/settings/download binaries, không trust `ownerId` or `userId` in request.

### PHASE 7 — OFFLINE CHANGE SYNC, BATCH, IDEMPOTENCY & RESTORE API

1. **Mục tiêu:** Chỉ khi Phase 1 xác nhận Backend là cloud endpoint cho cross-device sync, triển khai contract hoàn chỉnh khớp outbox thực tế; không tạo sync service song song với Firebase.
2. **Tình trạng hiện tại:** Flutter `pending_sync`, UUID `operationId`, retry timer and restore exist; client sends individual operations + generic fallback; Backend has no Sync controller/schema/operation ledger.
3. **Lý do:** Client retries after network loss; without persisted idempotency, duplicate operations or lost acknowledgements are possible. Current data payload is inconsistent and includes local file paths.
4. **Phạm vi:** Per-op or batch push (choose by requirement), operation receipts, idempotency uniqueness by user, partial results/atomic semantics, conflict rules, pull/restore pagination/cursor/tombstones/status only if required. Keep sync of binary and device-owned state out.
5. **Task chi tiết:**
   - 7.1 Compare all `SyncService._push` routes with API contract; make per-op contract table incl method/path/body/status/response, define operation envelope and server identity. Resolve DELETE query operationId, `operationId` omission/encoding and account key mapping.
   - 7.2 Decide batch usefulness/required by project scope. If individual idempotent REST operations suffice, implement those and omit `/api/sync` batch; otherwise define max batch/payload, per-op results and partial vs atomic behavior.
   - 7.3 Add sync receipt/operation ledger migration with unique `(user_id, operation_id)`, request hash/payload validation, result/status; record transactionally with business mutation. Reuse operation ID on retries; same ID/different payload conflict.
   - 7.4 Add handler for approved playlist/favorite/history operations; authenticated owner from principal; validate refs/actions; idempotent add/remove semantics; reject `ownerId` mismatch and prevent editing catalog.
   - 7.5 Define conflicts per aggregate: playlist metadata version/baseVersion or explicit last-write; ordered membership ops; favorite set semantics; history append event ID/retention. No global client timestamp LWW by default.
   - 7.6 Implement push acknowledgment only after server durable commit; distinguish APPLIED/DUPLICATE/CONFLICT/REJECTED/RETRYABLE and client retry mapping.
   - 7.7 Implement pull/restore with cursor/version, stable ordering, page size, deleted tombstones, idempotent upserts, initial empty account and partial restore semantics if required. `lastSyncAt` alone may lose same-timestamp changes; choose server cursor/version.
   - 7.8 Define downloads scope: normally reject/omit `DOWNLOAD_SONG`/`DELETE_DOWNLOAD` sync and keep file path local; if metadata need approved, retain only non-sensitive device-neutral license/status data.
   - 7.9 Status endpoint only if UI/UC requires; rate/size bounds and audit-safe logs.
6. **File/module dự kiến:** New sync DTO/controller/service/repository/operation entity and migration; reuse user-library services from Phase 6, security identity, test contract/examples.
7. **Dependency:** Phase 1 single-cloud/sync decisions, Phase 3 auth identity, Phase 6 personal data APIs, stable Phase 4 catalog IDs.
8. **Điều kiện bắt đầu:** Contract and conflict rules accepted; client operation IDs semantics known; account-bound database available in isolated environment.
9. **Quy trình thực hiện:** API contract tests → ledger migration → one operation type per slice → retry/failure simulation → restore cursor → two-user integration.
10. **Kiểm thử:** Duplicate same op and same payload; same ID/different payload; server commit/response loss/retry; partial batch if applicable; invalid refs/owner; ordered operations; conflict/tombstone; cursor page boundary/ties; restore resume; per-account isolation; no device path/binary sync.
11. **Điều kiện DONE:** Replaying outbox cannot duplicate side effects; response maps unambiguously to each accepted operation; restore has stable cursor and preserves pending local intent according to contract; users isolated.
12. **Deliverables:** Sync protocol/API docs, operation schema/migration, replay/failure tests, sample payloads, retry/conflict operational guide.
13. **Không làm:** Không triển khai Firestore song song; không mặc định LWW; không upload file local/audio qua batch; không xác nhận Flutter integration (client sửa ngoài phạm vi).

### PHASE 8 — BACKEND HARDENING, FULL TESTING & FINAL ACCEPTANCE

1. **Mục tiêu:** Chứng minh Backend đã build, chạy, migrate safely và đáp ứng các requirement Backend đã duyệt; phát hành tài liệu kiểm thử và known issues.
2. **Tình trạng hiện tại:** Chỉ một offline compile pass with tests skipped; no Backend test source, no Postman/OpenAPI docs; DB/B2 runtime not verified.
3. **Lý do:** Source hiện hữu và Phase report không phải bằng chứng end-to-end; cần audit cuối không làm mất dữ liệu/secret.
4. **Phạm vi:** Regression tất cả Backend domain/auth/media/sync đã accepted; performance/security/config docs; Postman; final review/diff; runbook and acceptance matrix. Không thêm feature mới ngoài fix được test phát hiện và duyệt.
5. **Task chi tiết:**
   - 8.1 Unit test JWT/validation/mapping/service/domain rules; repository tests trên PostgreSQL compatibility; controller/security tests; integration tests application+Flyway DB disposable.
   - 8.2 Test migration upgrade from actual V1 snapshot and populated fixture; backup/restore rehearsal on disposable DB; assert no destructive DDL and checksums.
   - 8.3 Auth E2E: register/login, invalid, Google real/staging or BLOCKED, profile, identity/role, session/logout decision and password if approved.
   - 8.4 Catalog/search/pagination and upload/storage/stream Range/expiry E2E with licensed test assets; B2 provider test where credentials exist.
   - 8.5 Per-user data CRUD and isolation, outbox duplicate/retry/pull restore only if those phases accepted.
   - 8.6 Add Postman collection + environment with blank placeholders only; tests/assertions and no real tokens/passwords in exported artifacts.
   - 8.7 OpenAPI/API documentation and README Backend run/config/profile/database migration/test steps; non-secret env template; known limitations.
   - 8.8 Run clean `mvn test`, package, dependency/config scan available in current stack; capture exact commands, versions and results; no claims from `-DskipTests`.
   - 8.9 Final security review: endpoint default-deny, ownership, CORS, secret/log/error leak, upload/range/path, SQL/index/query, transactions, migration, orphan cleanup and license.
   - 8.10 Inspect `git status --short` and diffs; ensure only intended Backend files plus approved docs have changed relative to baseline; do not stage/commit/push.
6. **File/module dự kiến:** `backend/src/test/**`, Backend docs/OpenAPI/Postman collection/environment template, all accepted controller/service/repository/config/migrations, root/Backend run instructions.
7. **Dependency:** All implementation Phases accepted; test PostgreSQL and staging B2/OAuth credentials available if integration claims are required.
8. **Điều kiện bắt đầu:** Feature freeze; disposable/staging data; no production or user data mutation.
9. **Quy trình thực hiện:** Test matrix → local isolated build/tests → PostgreSQL integration → provider integration → security/regression → docs/Postman → diff audit.
10. **Kiểm thử:** All requirement mapped pass/blocked; clean test/package; auth/security/ownership; PostgreSQL migrations; catalog/search/media; personal/sync (if in scope); startup/env; secret scan manual; Postman reproducible.
11. **Điều kiện DONE:** No unresolved P0/P1 defects; each accepted requirement has evidence; environmental blockers listed as BLOCKED rather than PASS; current DB safety proven; build/test reproducible; docs and collection match actual endpoint; no unauthorized git operations.
12. **Deliverables:** Test reports, API/Postman collection, env template, backend runbook, final requirement acceptance matrix, known issues and migration/backup plan, final diff summary.
13. **Không làm:** Không scope creep, không deploy production/modify real DB, không commit/push, không ghi credential/token vào docs/logs.

## 11. Phase Dependency Diagram

```text
PHASE 1 — Requirement + one architecture/API/identity/sync decision
   ↓
PHASE 2 — Build/runtime + PostgreSQL/Flyway safe baseline
   ↓
PHASE 3 — Account/JWT/Google/security + canonical identity
   ├─────────────┐
   ↓             ↓
PHASE 4 — Catalog & IDs → PHASE 5 — Media/streaming (B2 decision)
   └─────────────┬─────────────┘
                 ↓
PHASE 6 — Personal data APIs/ownership (if cloud sync approved)
                 ↓
PHASE 7 — Sync protocol/batch/pull (only if approved)
                 ↓
PHASE 8 — Backend regression, security, Postman, acceptance
```

- Phase 4 schema planning may proceed after Phase 1 and Phase 2 baseline; admin mutations depend on Phase 3.
- Phase 5 read/stream integration depends on storage decision and catalog media contract; B2 staging credential testing is an external dependency.
- Phase 6 depends on stable user identity from Phase 3 and server Song IDs from Phase 4.
- Phase 7 depends on user data operations in Phase 6, plus sync/conflict decisions from Phase 1.
- Phase 3’s email tests and Phase 2’s environment/config work can progress independently within their decisions; Google provider work waits for audience/client configuration.
- If server-side playlist/favorite/history sync is explicitly excluded after requirement adjudication, Phase 6/7 reduce to documented `NOT APPLICABLE` for those APIs; do not create unused tables.

## 12. Database Migration Plan

1. **Không chạy migration trong audit.** Existing V1 file is untracked in initial status and DB history unavailable. First obtain authorized read-only access to inspect `flyway_schema_history`, schema, current row compatibility and V1 checksum.
2. Treat `V1__create_users_and_songs.sql` as immutable whether or not DB has applied it. Do not infer application from file presence or `target/classes`.
3. Back up/snapshot authorized DB and test restore before schema change; use disposable PostgreSQL matching major version for migration rehearsal. Never point tests at user/dev DB unless explicitly isolated/approved.
4. Plan additive next migration(s): user/session changes only if auth decision requires; normalized catalog and existing song backfill; approved playlist/favorite/history; sync operation ledger only if approved. Name versions based on actual applied Flyway history, not old Phase’s proposed V2 numbers.
5. For every migration: list preconditions, DDL, data transformation, constraints/index lock/size, compatibility window with previous code, verification queries, rollback strategy (prefer forward-fix; DDL rollback is not assumed), backup/restore plan.
6. Preserve `users.id BIGINT` and `uuid` plus `songs.id BIGINT` unless a demonstrated incompatibility forces an explicit dual-key transition. Do not silently convert to UUID PK because an old Phase says so.
7. Use `ddl-auto: validate`; Flyway only schema owner. Integration-test existing V1 data upgrade; ensure migration checksum validation. No Hibernate `update`, Flyway clean, DROP/TRUNCATE, data reset or edit to applied V1.
8. Do not map SQLite `songs_cache`, local media paths, downloaded binary, local settings, sleep timer, per-device audio cache or `pending_sync` to PostgreSQL by default. Store only approved cloud-owned records and storage object keys/metadata, not audio bytes.

## 13. API Development Plan

Current Flutter callers observed (contract gap to resolve):

| Call | Existing caller expectation | Backend now |
|---|---|---|
| `POST /api/auth/register` | `{email,password,displayName}` → `{token,user}` | Implemented, needs validation/test. |
| `POST /api/auth/login` | `{email,password}` → `{token,user}` | Implemented, needs validation/test. |
| `POST /api/auth/google` | `{idToken}` → WaveBox JWT/user | Not implemented; reject fake ID tokens. |
| `PUT /api/auth/profile` | partial `{displayName?,photoUrl?}` with Bearer token | Not implemented. Contract must resolve PUT partial semantics or retain for compatibility. |
| `GET /api/songs` | JSON list or `{content:[]}`, fields include `id,title,artist,album,streamUrl,coverUrl,durationMs,fileSize,genreId/genre,format` | Implemented list; mapping/detail/query quality unverified. |
| `GET /api/songs/{id}` | Song JSON | Implemented detail. |
| `GET /api/health` | `{status:UP}` | Implemented; currently also counts users. |
| `GET /api/artists`, `/api/albums`, `/api/genres`, `/api/search`, `/api/songs/trending`, `/api/songs/new-releases` | Catalog design/report/Phase endpoint expectations | Not implemented. Confirm scope in contract. |
| `/api/playlists*`, `/api/favorites`, `/api/history` | `SyncService.restoreFromCloud` and operation sync | Not implemented on Spring Backend. Implement only if cloud requirement decision approves. |
| `/api/sync`, `/api/sync/changes`, `/api/sync/status` | Phase 4 examples; actual Flutter sends mostly per-operation requests | Not implemented. Contract must pick per-op vs batch and response acknowledgment semantics. |
| `POST /api/admin/songs/upload` | Multipart upload, admin role | Implemented with B2/DB side effects; needs negative/security/failure tests. |
| `GET /api/files/**` | Mock local Range stream | Implemented; path/range hardening required. |

API implementation order: Auth identity/contract → stable catalog ID/schema → catalog discovery/search → media URL/stream contract → approved per-user CRUD → approved sync/restore → OpenAPI/Postman. JSON DTOs rather than serializing JPA entities; default deny; ownership from authenticated server identity; never accept owner identity or local file path as authorization.

## 14. Backend Testing Strategy

| Layer | Planned evidence |
|---|---|
| Unit | JWT claims/expiry, validators, mapping, Google token verification wrapper, playlist/favorite/history rules, sync idempotency/conflict, storage key and range logic. |
| Repository | PostgreSQL-specific constraints, case/email uniqueness, catalog filters/search/order/index-sensitive queries, owner scoping, FK cascade, migration compatibility. H2 may help fast unit tests but cannot alone prove PostgreSQL behavior/extensions/SQL. |
| Service | Transactions, duplicate/concurrent registration, object storage vs DB failure compensation, ownership, operation receipt/business transaction, restore cursor. |
| Controller/API | JSON schema, HTTP status, validation, content types, pagination, errors, 401/403/404 policy, no sensitive field serialization. |
| Security | Missing/malformed/expired/tampered JWT; endpoint access matrix; role/admin decisions; cross-account isolation; CORS; no spoofed userId/ownerId. |
| Database/migrations | Isolated PostgreSQL database; apply migrations from blank and populated V1 fixture; Flyway checksum/history; data preservation; rollback/forward-fix rehearsal. |
| Media | Mock B2 for failures; isolated real B2 asset if authorized; upload cap/corrupt file, signed URL expiry, Range/seek, invalid range, path traversal, orphan cleanup. |
| E2E | Flutter contract is input only; Postman/API test client traverses Spring → service → isolated PostgreSQL; test account A/B; never use local project DB unless explicitly disposable. |
| Regression | `mvn clean test`, package, profile/config startup test, health/readiness; capture command/tool versions/output. No `-DskipTests` result claimed as test pass. |

Không có Backend test hiện tại để dùng làm regression baseline. Flutter tests (login fake API, auth mock integration) không thay thế Backend tests; `auth_flow_test.dart` còn mô tả mock backend và fake Google token success, không xác minh Google phía server.

## 15. Risks & Unresolved Decisions

1. **Firebase vs REST/PostgreSQL vs B2:** chốt một source cho mỗi nhóm dữ liệu và media; xác định có Firebase project/data đang dùng thực tế hay chỉ ghi trong báo cáo. Cost: sai quyết định gây duplicate data/provider migration.
2. **Google OAuth:** OAuth Web/server audience, Android client/SHA config và provider-link policy chưa có bằng chứng. Không test thật nếu thiếu config; verifier phải kiểm audience/signature/issuer/expiry.
3. **Identity:** DB `Long`, UUID string, JWT `sub=email`, Flutter `uid=uuid`, local Song IDs integer/remapped. Cần compatibility mapping trước FKs, favorites, playlist/sync.
4. **Admin/roles:** source/UI/Excel có admin; một phần báo cáo nói chưa có actor admin. Chốt scope; nếu admin upload demo được giữ thì server-side RBAC phải kiểm.
5. **Logout/session:** Current JWT stateless 24h by default; Flutter removes token only. Chốt whether server revoke/refresh needed vs expiry-only. Refresh rotation introduces migration, secure storage/client changes and replay risk.
6. **Music data quality/licensing:** Chưa có evidence catalog thực/licensed asset. Trending/new release cần metric/date thật; B2 objects auto-imported cannot establish business metadata/license.
7. **DB migration state:** PostgreSQL service runs but credential unavailable and Flyway history unread; current V1 is untracked in initial snapshot. Potential real data/schema risk; no migration until state known/backed up.
8. **B2 credentials/production:** Secret values not audited/logged, provider not tested. Private bucket vs public bucket behavior differs; signed URL/CORS expiry needs staging verification.
9. **Offline sync semantics:** User data local-only in business rules vs multi-device sync elsewhere; retries, operation IDs, conflict resolution, tombstones and history caps inconsistent; cannot claim accurate two-way sync until contract defined.
10. **Existing Git changes:** Backend auth/config/pom/migration and Phase 3 are modified before task; a later Cursor task must inspect their live diff and avoid overwriting user changes. The newly created roadmap is the only intended audit deliverable.
11. **Flutter integration risks outside implementation scope:** generic API client has no PATCH and multipart token support, profile contract partial PUT, Home cache remaps server IDs, download queue includes device path, SyncService assumes absent APIs. Track as API compatibility constraints; do not fix Flutter in this personal Backend roadmap.
12. **Platform/requirements consistency:** report covers Android mobile but repo builds Web/Windows/iOS, and some doc paragraphs assert no streaming while later chapters define it. Requirement authority/scope must be set in Phase 1.

## 16. Final Backend Deliverables

- Spring Boot backend that clean-builds/runs under documented Java 17 configuration without embedded secrets.
- PostgreSQL/Flyway schema with traceable additive migrations, demonstrated existing data preservation and tested restore procedure.
- Validated, tested email authentication, approved Google sign-in, profile and token/session behavior; secure ownership and any approved admin authorization.
- Catalog APIs for approved songs/artists/albums/genres, search/filter/paging and home discovery backed by accurate metadata.
- Approved B2/media integration with safe upload, signed/authorized access, Range/seek behavior and media/database consistency; if no real provider config, clearly mark real integration blocked.
- Personal playlist/favorites/history and sync/restore APIs only if requirements confirm them, with account isolation, idempotency/conflict semantics and no device binary/path leakage.
- Automated unit/repository/service/controller/integration/security/database tests, exact test evidence, Postman collection, OpenAPI/API contract and env/run/migration docs.
- Requirement-to-evidence acceptance matrix, known-issues/security findings, migration/data safety report, final Git diff audit; no commit/push unless separately requested.

## 17. Recommended First Task

**Task 1.1–1.7 trong Phase 1: lập Architecture Decision + API Contract dựa trên source/docs thực tế; trước hết kiểm tra Git diff đang tồn tại và xác minh chỉ đọc Flyway/schema bằng credential được cấp.** Cần ưu tiên quyết định **một nguồn dữ liệu cá nhân (REST/PostgreSQL hay Firebase), storage B2 hay lựa chọn khác, identity Long/UUID, admin/ownership, Google OAuth và sync semantics**.

Không nên bắt đầu tạo các bảng playlist/favorites/sync hay sửa Auth ngay: DB migration hiện áp dụng chưa biết, existing API contract được các Phase tham chiếu không có trong repo, và các quyết định nền ảnh hưởng trực tiếp khóa ngoại/dữ liệu khách hàng. Sau khi Phase 1 được ghi nhận, việc triển khai đầu tiên theo dependency là Phase 2 baseline PostgreSQL/Flyway an toàn; chưa chạy migration trên database hiện hữu.
