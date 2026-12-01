# Báo cáo nghiệm thu Phase 7 — CHƯA ĐẠT

**PARTIAL / BLOCKED. BACKEND UNIT/MVC BUILD PASS không đồng nghĩa FULL E2E ACCEPTED. Không production-ready, không deploy.**

## 1. Điều kiện và môi trường

Đã đọc Phase7, SyncService/ApiClient/app_database (chỉ đọc Flutter), source UserService/SecurityConfig và các trạng thái Phase1–6 trong contract/báo cáo trước. Git status/stat đầu phiên15 tracked file sửa và source/docs untracked. Giữ nguyên baseline. DB_URL/DB_USERNAME/DB_PASSWORD/TEST_DB_URL/TEST_DB_USERNAME/TEST_DB_PASSWORD/JWT_SECRET đều thiếu trong tiến trình, chỉ kiểm presence. Không DB schema/history access; không tự gán V7. Không DDL/DML/startup full backend hoặc dùng DB production làm test.

Get-Command adb/flutter/docker/psql không trả command trên PATH. ADB tìm thấy ở LOCALAPPDATA/Android/Sdk/platform-tools; `adb devices -l` trả danh sách rỗng. Không thiết bị/emulator kết nối, không mở app hoặc lấy screenshot. Không suy rằng Flutter/DB hoàn toàn không cài. Thiếu test DB/accounts/JWT/backend và thiết bị đủ để BLOCKED E2E. Không tạo tài khoản/mật khẩu cố định, không bucket production.

Phase1 contract còn mở auth/media; Phase2 chưa PostgreSQL/Flyway runtime; Phase3 chưa refresh/logout/Google; Phase4 chưa normalized catalog/play_count/seed; Phase5 upload/cover503 và B2 policy/runtime chưa đủ; Phase6 tắt mặc định, pending schema chưa apply. Không có Phase nào tự được nâng DONE.

## 2. Đối chiếu client 11 op

Nguồn `music_app/lib/features/sync/data/sync_service.dart`:

| op | Endpoint/payload | Dòng |
|---|---|---|
| CREATE_PLAYLIST | POST playlists:playlistUuid,name,description,createdAt; không localId |95–101 |
| RENAME_PLAYLIST | PUT playlists/key:playlistUuid,name |103–105 |
| DELETE_PLAYLIST | DELETE playlists/key?operationId=... |107–108 |
| ADD_TO_PLAYLIST | POST playlists/key/songs:playlistUuid,songId |110–112 |
| REMOVE_FROM_PLAYLIST | DELETE playlists/key/songs/songId?operationId=... |114–116 |
| TOGGLE_FAVORITE | POST favorites:songId,fav |118–122 |
| PUSH_HISTORY | POST history:op,songId,playedAt |124–129 |
| CLEAR_HISTORY | POST history:op |131–132 |
| DOWNLOAD_SONG | POST downloads:op,songId,filePath |134–140 |
| DELETE_DOWNLOAD | POST downloads:op,songId,filePath |135–140 |
| UPDATE_PROFILE | PUT auth/profile:displayName |142–145 |

operationId body inject88–90; playlist key UUID hoặc local integer fallback91–93; default gửi object đơn `/sync`147–148. Client `_syncPending`51–53 đánh done sau bất kỳ2xx, không đọc results.FAILED. `ApiClient._decode`106–121 trả body mọi2xx, lỗi đọc message. `app_database.dart`92/160–168 pending_sync operationId unique/migrate;891–920 enqueue;958–961 mark synced.

Restore160–216 đọc mảng playlists/favorites/history chỉ một lần, không paging. History caller bỏ playedAt từ restore khi push local; ownerId đọc173/196/214 nhưng Phase6 chưa trả ownerId. Playlist songs chưa restore qua list. Client không restore audio downloads theo đúng D-05. Vì vậy **restore đầy đủ/account-isolated chưa nghiệm thu**, không trả500 history một trang để lách D-04. Header paging đã chốt Phase6 nhưng client không tiêu thụ và CORS chưa expose header. Không thêm API/cursor, không sửa Flutter.

## 3. Quyết định được chủ dự án chọn trong phiên

- Receipt PK(user_id,operation_id), không UNIQUE operation_id toàn cục theo T7-02.
- Cùng ID khác semantic payload ->409 IDEMPOTENCY_CONFLICT; lỗi rollback mutation/receipt để retry.
- Giữ SUCCESS receipt, chưa cleanup tự động. Đề xuất7 ngày không áp dụng; không hứa replay sau xóa receipt vẫn exactly-once.
- `/api/sync` chỉ nhận operations array; object legacy trả400 để không bị client đánh done nhầm.

Chưa chốt semantic normalization từng op giữa endpoint/batch: phải bỏ ownerId/filePath/operationId khỏi fingerprint khi không ảnh hưởng nghiệp vụ, chuẩn hóa defaults theo cùng service; không hash raw transport khác hình dạng rồi coi conflict. Khung fingerprint nhận semantic payload, chưa nối normalizer/dispatcher. D-01..D-15 không đổi.

## 4. Triển khai và giới hạn

`BatchSyncService` + `SyncController`: POST sync authenticated theo chain anyRequest; envelope đúng1 field operations,1..50 items; empty/legacy/51/malformed400 message. Từng item invalid UUID FAILED/INVALID_OPERATION_ID, unknown FAILED/UNKNOWN_OP, payload không object FAILED/INVALID_PAYLOAD. Known op hợp lệ hiện **FAILED/DEPENDENCY_NOT_READY**. Không SUCCESS giả, không recursive dispatch, không ghi DB, không dùng owner spoof. Batch HTTP200 không có nghĩa mọi operation SUCCESS; client hiện chưa tương thích envelope.

`SyncReceiptExecutor`: khung chưa nối endpoint/batch, flag WAVEBOX_SYNC_RECEIPTS_ENABLED=false. REQUIRES_NEW mỗi execute; users row FOR UPDATE từ email server; check composite receipt; SHA256 canonical object-key ordering; replay result_json; payload khác409; callback mutation và SUCCESS insert trong cùng transaction. Array order giữ nguyên. Đây là thiết kế/source **chưa runtime chứng minh atomicity/concurrent replay**. Chưa dùng dispatcher, không claim endpoint/batch cùng receipt. Callback tương lai phải dùng chung transaction manager và service Phase3/6, không REQUIRES_NEW bên trong mutation; cần integration rollback/race tests.

Pending SQL `db/pending/sync_operations.sql`: composite PK, user FK/cascade, op/hash/status SUCCESS/processed_at/result_code/result_json. Ngoài Flyway locations; chưa version/apply. V1 không sửa. Không cleanup job hoặc global UNIQUE, không Docker chưa duyệt. Không OpenAPI dependency/UI: đang còn đề xuất/tool version/profile/auth decisions, không mock JSON thay OpenAPI để đạt T7-13. Không thêm request/access logging; token logging E2E chưa test.

Endpoint chuyên biệt Phase6 operationId vẫn503; Phase3 profile hiện bỏ operationId, chưa receipt. Do đó retry qua hai đường chưa đảm bảo idempotency, T4-20 không PASS. Không mở dispatch chỉ vì build được. Không đổi business logic Phase3/6 để tạo đường ghi mới.

## 5. Requirement coverage Task7.1–7.8

| Task | Trạng thái |
|---|---|
|7.1 | Đối chiếu11 op có source lines; CLEAR_HISTORY POST nhất quán; restore/client results còn conflict |
|7.2 | PARTIAL receipt scaffold/pending SQL; composite schema/transactions chưa PostgreSQL test |
|7.3 | PARTIAL batch boundary validation; mutation dispatch BLOCKED shared receipt/schema |
|7.4 | BLOCKED đầy đủ restore/account isolation; giữ array paging đã duyệt |
|7.5 | Regression/unit/MVC chạy; migration/DB/auth full lifecycle/concurrency chưa có evidence |
|7.6 | BLOCKED toàn bộ app E2E, ADB list rỗng/backend/test DB chưa sẵn |
|7.7 | Báo cáo nghiệm thu có, release acceptance chưa đạt |
|7.8 | OpenAPI dev/prod NOT IMPLEMENTED; log runtime NOT TESTED; Docker NEED DECISION không triển khai |

| Test | Kết quả |
|---|---|
|T7-01 | BLOCKED receipt migration/DB replay |
|T7-02 | PASS static pending composite PK, runtime2-user NOT TESTED |
|T7-03 | BLOCKED3 mutations SUCCESS, hiện dependency FAILED |
|T7-04 | PARTIAL mixed validation results PASS MVC; independent business commit/rollback NOT TESTED |
|T7-05 | PASS MVC batch51 ->400 |
|T7-06 | PASS MVC unknown ->FAILED/UNKNOWN_OP, không recursive dispatcher |
|T7-07 | NOT TESTED actual owner mutation; payload không được thực thi |
|T7-08 | BLOCKED batch profile chưa dispatch; profile DTO hiện chỉ bind name/photo |
|T7-09 | PASS security MVC guest sync401 |
|T7-10 | BLOCKED full batch replay success/concurrency |
|T7-11 | BLOCKED app restore, static client đọc1 trang; chưa đủ dữ liệu |
|T7-12 | NOT TESTED empty account DB/restore |
|T7-13 | NOT IMPLEMENTED OpenAPI dev200 |
|T7-14 | NOT TESTED Swagger prod404; không có Swagger không coi đạt release requirement |
|T7-15 | NOT TESTED log capture/server/reverse proxy query token |
|T7-16 | NEED DECISION Docker dev; không compose/volume thao tác |

T4-19 vẫn BLOCKED history/play_count PostgreSQL. T4-20 vẫn BLOCKED shared receipt+batch replay, không đóng bằng scaffold. T6-22 và E2E-13 CONTRACT CONFLICT: logout/access revoke chưa có Phase3; không tự đổi policy. Media/auth/catalog unit/MVC từ trước không thay full DB tests.

## 6. Toàn bộ E2E bắt buộc

Không case nào dưới đây đã được thao tác trên app trong phiên. BLOCKED do không thiết bị/backend DB test/accounts; các static mismatch không được báo là runtime FAILED khi chưa chạy.

| ID | Trạng thái/bổ sung |
|---|---|
|E2E-01 | BLOCKED đăng ký app/DB |
|E2E-02 | BLOCKED login/me app |
|E2E-03 | BLOCKED catalog DB/app |
|E2E-04 | BLOCKED detail app |
|E2E-05 | BLOCKED playback/seek; client còn dùng streamUrl không flow token |
|E2E-06 | BLOCKED playlist schema/service gate |
|E2E-07 | BLOCKED favorite true/app |
|E2E-07b | BLOCKED false giữ dòng/app |
|E2E-08 | BLOCKED history/play_count |
|E2E-08b | BLOCKED metadata DOWNLOAD_SONG |
|E2E-08c | BLOCKED DELETE_DOWNLOAD owner |
|E2E-09 | BLOCKED offline/retry; client results contract conflict |
|E2E-10 | BLOCKED restore thiếu paging/owner mapping/membership |
|E2E-11 | BLOCKED ADMIN upload hiện503 |
|E2E-12 | BLOCKED app; USER admin403 đã MVC regression |
|E2E-12b | BLOCKED app/direct runtime; guest admin401 đã MVC regression |
|E2E-13 | CONTRACT CONFLICT/BLOCKED access logout policy |
|E2E-14 | BLOCKED DB đối chiếu mỗi luồng |
|E2E-15 | BLOCKED history load-more client chưa đọc header |
|E2E-16 | BLOCKED2-account isolation real dataset/app |

Không dùng Postman thay app rồi báo PASS. Không screenshots/log chứa credentials; không gọi browser để workaround thiếu device.

## 7. Endpoint và migration thực tế

Mappings source: register/login/me/profile/health; songs list/detail/new-releases; files handler404+denyAll; stream-token/stream/download local; admin upload/cover503 khi nonempty/valid; personal playlist CRUD/membership/favorite/history/download controller gate503; POST sync validation/results. Không refresh/logout/Google handler, normalized artists/albums/genres/search/trending, PUT admin metadata, batch mutation dispatch hoặc OpenAPI. Chi tiết path/status ở API_CONTRACT mục8A–8E.

Active migration source chỉ V1__create_users_and_songs.sql (users/songs); pending user_data_tables.sql và sync_operations.sql không chạy. Không có chuỗi V1..V7 đã áp dụng để báo cáo. Schema/history DB thật NOT TESTED.

Files phiên: thêm SyncController.java,service/BatchSyncService.java,service/SyncReceiptExecutor.java,resources/db/pending/sync_operations.sql,tests/controller/SyncControllerTest.java,tests/service/SyncReceiptExecutorTest.java; sửa test/security/AuthSecurityTest.java thêm anonymous sync401,application.yml/.env.example flag receipt, API_CONTRACT/README/Phase7 và báo cáo này. Không sửa Flutter hoặc production storage/data, không commit/push/reset.

## 8. Test/build/Git và release

`mvn -f backend/pom.xml -B package` cuối: **BUILD SUCCESS55 tests,0 failures,0 errors,0 skipped**, exit0,Maven32.443s (output clock01/12/2026 05:25:57+07). 49 tests trước +3 SyncControllerTest +1 guest auth test +2 fingerprint tests. Surefire XML/text dưới backend/target/surefire-reports. `git diff --check` PASS; lint3 Java file mới không lỗi. V1 hash trước/sau `58302de2ba66cdd77f763ff9b6796eeffd2ef25d` khớp. Numstat15 tracked baseline giữ nguyên ngoài application.yml thêm2 dòng sync gate; AuthSecurityTest và các file mới nằm untracked đã ghi danh sách. Không chứng nhận clean working tree/byte-level toàn repo. Không PostgreSQL tests, không H2, không fake DB success. Chưa đo coverage phần trăm bằng JaCoCo; bảng trên là requirement coverage, không phải statement/branch coverage.

**Release chưa được chấp nhận.** Cần DB test/schema/history/migrations catalog+user-data+receipt; shared dispatcher/endpoint atomicity; auth lifecycle quyết định/implementation; upload/metadata/B2; client paging/token/results/owner mapping được xử lý trong phạm vi được duyệt; OpenAPI/profile/log tests và thiết bị E2E trước xét DONE. Không tự deploy production. DỪNG sau báo cáo Phase7.
