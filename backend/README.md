# Chạy Backend WaveBox

Nền tảng: Java 17, Maven 3.9+, PostgreSQL. Pom đã gỡ H2; JPA dùng PostgreSQL, `ddl-auto=validate`, Flyway là nguồn quản lý schema. Phase 2 hiện PARTIAL/BLOCKED, chưa xác nhận runtime; xem `docs/REPORT/PHASE-2-BACKEND-CORE.md`.

## 1. Build và unit tests an toàn

Từ thư mục gốc repository:

```powershell
mvn -f backend/pom.xml clean package
mvn -f backend/pom.xml test
```

Các test hiện tại dùng Mockito/MockMvc standalone, không load ứng dụng hay ghi PostgreSQL. Build tạo JAR không đồng nghĩa ứng dụng đã chạy hoặc migration PASS. Báo cáo tại `backend/target/surefire-reports/`. Không dùng `-DskipTests` để kết luận test PASS.

## 2. Cấu hình môi trường

Sao chép danh sách tên biến trong `.env.example` vào Run Configuration hoặc môi trường tiến trình. Spring Boot không tự nạp `.env`. Không commit file thật, không ghi credentials vào command history hoặc tài liệu.

| Biến | Yêu cầu |
|---|---|
| DB_URL | JDBC PostgreSQL; xác nhận đúng database trước startup (có default dev trong application.yml) |
| DB_USERNAME | Role ứng dụng (có default trong application.yml); cấp quyền tối thiểu phù hợp |
| DB_PASSWORD | Bắt buộc, không default |
| JWT_SECRET | Bắt buộc, giữ yêu cầu khóa JJWT hiện hữu; không tạo giá trị giả để chạy test runtime |
| B2_ENDPOINT/B2_REGION/B2_KEY_ID/B2_APPLICATION_KEY/B2_BUCKET_NAME | Placeholder hiện bắt buộc; không mặc định thiếu env sẽ chạy mock |
| B2_DOWNLOAD_URL/B2_MOCK_STORAGE_DIR | URL/thư mục theo storage đang dùng; không đổi policy storage trong Phase 2 |
| TEST_DB_URL/TEST_DB_USERNAME/TEST_DB_PASSWORD | Chỉ PostgreSQL test riêng, không trỏ DB dev/production |

`.gitignore` trong backend chặn `.env`, `.env.*`, `.local-data/` và cho phép `.env.example`. CORS wildcard+credentials D-15 và health totalUsers D-14 vẫn OPEN; chưa tự thay đổi.

## 3. Preflight bắt buộc trước startup hoặc migration

**Không chạy lệnh startup bên dưới trước khi hoàn tất bước này.** Ứng dụng bật Flyway khi khởi động, có thể thay đổi schema. Không dùng startup để thăm dò DB.

Dùng công cụ PostgreSQL với credentials được cung cấp ngoài log; chạy truy vấn chỉ đọc trên kết nối đã xác nhận:

```sql
SELECT current_database(), current_user;
SELECT table_schema, table_name
FROM information_schema.tables
WHERE table_name IN ('users', 'songs', 'flyway_schema_history');
SELECT column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public' AND table_name IN ('users', 'songs');
```

Chỉ nếu bảng history có tồn tại đúng schema, kiểm tra:

```sql
SELECT installed_rank, version, description, script, checksum, success
FROM public.flyway_schema_history ORDER BY installed_rank;
```

Chỉ nếu users tồn tại, kiểm tra tổng hợp không xuất email/UUID/password:

```sql
SELECT count(*) AS missing_uuid FROM public.users
WHERE uuid IS NULL OR btrim(uuid) = '';
SELECT count(*) AS duplicate_uuid_groups
FROM (SELECT uuid FROM public.users WHERE uuid IS NOT NULL
      GROUP BY uuid HAVING count(*) > 1) duplicates;
```

Kiểm tra constraint/index hiện hữu và migration versions trong `src/main/resources/db/migration`. V1 phải giữ nguyên. Hiện chỉ có V1 trong source, nhưng version2 thực tế chưa được xác minh, nên chưa tạo V2. Nếu uuid trùng/null: dừng, lập danh sách xử lý được duyệt trên bản sao có backup; không tự xóa, gộp hoặc cấp uuid lại cho user vì public mapping có thể đang được client dùng. Giữ ROLE_USER/ROLE_ADMIN; không có migration đổi sang USER/ADMIN.

Trước mọi migration: backup có kiểm tra phục hồi, thử trên bản sao tách biệt, so sánh count/constraint trước-sau. Không DROP/TRUNCATE/clean/baseline tự động để né lỗi.

## 4. Startup sau khi preflight và dependency đã đủ

```powershell
mvn -f backend/pom.xml spring-boot:run
```

Lệnh này **chưa được chạy trong Phase 2 hiện tại**. Health hiện giữ `status`, `framework`, `cloudStorage`, `totalUsers`, chưa có `database`. Không dùng GET `/api/songs` để kiểm tra liveness vì source hiện có sync B2 ghi DB trong GET (Phase 4/5 xử lý). Health chưa có mapping DB DOWN chuyên biệt; không tuyên bố DB health hoàn thiện.

## 5. Auth Phase 3 hiện có

Register/login trả token+user qua DTO; GET /api/auth/me và PUT /api/auth/profile lấy user từ principal. JWT chỉ chấp nhận typ=access, đối chiếu email/uuid/role DB; token cũ thiếu typ cần đăng nhập lại. TTL vẫn24h; không tự đổi chính sách phiên. CORS và health giữ nguyên.

Bootstrap: ADMIN_BOOTSTRAP_ENABLED mặc địnhfalse. Nếu bật, cần ADMIN_BOOTSTRAP_EMAIL và ADMIN_BOOTSTRAP_PASSWORD hợp lệ (ít nhất6 ký tự, tối đa72 byte UTF-8). Chỉ tạo khi chưa Admin, không nâng quyền email trùng. Sau tạo đặt flag=false ở lần triển khai tiếp. Có PostgreSQL transaction advisory lock, cần kiểm thử trên DB test trước dùng runtime; không bật bootstrap khi chưa hoàn tất preflight schema/backup.

Refresh/logout chưa triển khai vì C-06/C-07 chưa chốt; không coi xóa token client là thu hồi access. GOOGLE_CLIENT_ID chưa có, provider identity/email linking chưa chốt, nên Google integration BLOCKED, không endpoint giả lập. Password change ngoài scope D-10.

Unit/MVC tests mới dùng repository mock và JWT key sinh trong bộ nhớ cho kiểm thử mật mã, không đặt env giả để báo runtime PASS. MVC slice không có datasource/Flyway/B2 thật. Báo cáo tại docs/REPORT/PHASE-3-AUTHENTICATION-SECURITY.md. Spring Boot default user auto-config được tắt vì ứng dụng dùng JWT riêng, tránh tạo/log mật khẩu development.

## 6. Catalog Phase 4 hiện có

GET /api/songs trả content/page/size/totalElements/totalPages; page0,size20,max100, search title/genre và sort allow-list. GET /api/songs/{id} trả DTO/404, new-releases page0,size20,max50 sort createdAt desc/id desc. Size vượt max400. artistId/albumId hợp lệ503 khi schema quan hệ chưa sẵn sàng, ID sai400.

Catalog GET không còn đồng bộ B2 hoặc presign; streamUrl/coverUrl trả đúng giá trị DB, nên URL storage private có thể chưa phát trực tiếp được. Không sửa streaming /api/files. Không gọi GET để import dữ liệu. Artists/albums/genres/search đa type/trending/seed còn BLOCKED vì chưa schema/history/contract đủ. Không chạy mock_backend.py hoặc import USERS, không query legacy_mock_id khi chưa có schema. Báo cáo chi tiết: docs/REPORT/PHASE-4-MUSIC-CATALOG-API.md; T4-19/20 deferred Phase6/7, chưa test Flutter.

## 7. Media Phase 5 hiện có

Local dev/test phải đặt B2_LOCAL_ENABLED=true rõ ràng và B2_MOCK_STORAGE_DIR trỏ thư mục server kiểm soát; mặc địnhfalse. Khi false, B2 endpoint HTTPS/region/key/bucket phải đủ; tạo client không chứng minh private/connectivity. Không fallback local khi B2 lỗi. B2 env có thể trống chỉ khi local được bật; DB_PASSWORD/JWT_SECRET vẫn bắt buộc. Không bật local trên production.

`/api/files/**` đóng; dùng songId `/stream`, `/stream-token`, `/download`. Access JWT dùng stream/download; query streamToken chỉ stream đúng bài,TTL5 phút, không download/API khác. Local đọc URL legacy localhost/api/files/songs trong DB sau kiểm safe key/realPath; không nhận path từ client. Stream single-range200/206/416, download attachment toàn file. Range response hiện nạp đoạn vào RAM; cần load test và tối ưu trước production.

**Upload/cover đang503** vì metadata/catalog schema và compensation chưa đủ. Không dùng endpoint này để nhập dữ liệu. PUT metadata, B2 proxy/presign distribution và image/default genre policy BLOCKED/NEED DECISION; không tự áp5MiB. Không ghi downloads metadata. Bằng chứng T5-01..44: docs/REPORT/PHASE-5-MEDIA-STORAGE-STREAMING.md. Local tests dùng @TempDir, không bucket production. Full startup/PostgreSQL/B2 thật chưa test; các mô tả streaming /files giữ nguyên ở mục Phase4 phía trên là snapshot trước Phase5, đã được thay thế ở mục này.

## 8. Dữ liệu cá nhân Phase 6 — chưa bật runtime

WAVEBOX_PERSONAL_DATA_ENABLED=false mặc định. Controller authenticated trả503 cho đến khi kiểm schema/history, đặt version Flyway thực tế, apply/test script db/pending/user_data_tables.sql và hoàn tất catalog songs.play_count. Script pending không nằm Flyway locations, không tự chạy. Không bật flag trên DB thật để thử source chưa nghiệm thu.

Có source playlist UUID/localId optional, ownership principal, favorite boolean/0/1, history+play_count+retention500 cùng transaction, CLEAR_HISTORY/DELETE chung service, downloads chỉ metadata hai POST ops. Mutations lock user row, không bypass ADMIN; chưa PostgreSQL concurrency/IDOR tests. History/downloads trả array mỗi trang20/max50 + X-Page/X-Page-Size/X-Has-Next; header chưa expose CORS web, restore một lần Flutter chưa đầy đủ. Request operationId hiện503 khi chưa receipt Phase7, nên không tích hợp caller sync hiện tại.

T6-22 logout policy CONTRACT CONFLICT; access JWT chưa revoke khi logout. T4-19 chưa kiểm DB, T4-20 chờ Phase7. Chi tiết và33 cases: docs/REPORT/PHASE-6-USER-DATA-MANAGEMENT-API.md. Không HTTP DELETE favorites/downloads, không binary/filePath trong bảng downloads.

## 9. Phase 7 — chưa release

POST /api/sync yêu cầu access JWT; chỉ operations array1..50, không object legacy/empty. Boundary validation có nhưng mọi known op hợp lệ hiện FAILED/DEPENDENCY_NOT_READY; không có business dispatch. Không dùng API này như sync đã hoàn thiện; client hiện chưa đọc results.FAILED.

WAVEBOX_SYNC_RECEIPTS_ENABLED=false giữ mặc định; executor chưa nối endpoint/batch, đừng bật để thay integration test. db/pending/sync_operations.sql chỉ pending, chưa version/apply. Policy chủ dự án: composite user/operationId, payload conflict409, failure rollback/retry, SUCCESS giữ chưa cleanup. Cần semantic normalization chung, endpoint+batch cùng receipt/mutation transaction và PostgreSQL tests trước mở dispatcher. Không Docker/OpenAPI runtime đã hoàn thiện, không deploy.

`adb devices -l` hiện không có thiết bị kết nối. Chưa backend/test DB/accounts đủ để mở app E2E. Coverage/release matrix: docs/REPORT/PHASE-7-BATCH-SYNC-TESTING-RELEASE.md. BACKEND UNIT/MVC BUILD PASS khác FULL E2E ACCEPTED; toàn bộ release vẫn BLOCKED.

## 10. Kiểm thử PostgreSQL còn chờ

`src/test/resources/application-test.yml` chỉ đọc TEST_DB_* khi bật profile test; không fallback sang DB dev. Chưa có integration test ghi DB vì chưa có target và history/schema được kiểm tra. Cần bổ sung WaveBoxApplicationTests, FlywayMigrationTest, UserRepositoryTest, HealthCheckTest sau khi chốt target an toàn; profile này không phải bằng chứng test đã chạy.

Phải chứng minh: startup, V1 + constraint migration trên DB trống và bản sao V1, Hibernate validate, save/query User, email/uuid unique, BCrypt bean, health theo contract đã thống nhất. Không chạy `clean`, không dùng DB thật làm fixture. Không tự sang Phase 3.
