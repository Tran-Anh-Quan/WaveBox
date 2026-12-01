# Báo cáo Phase 6 — Dữ liệu cá nhân

Trạng thái **PARTIAL / BLOCKED — chưa DONE**. Không sửa Flutter, không batch sync, không DROP/TRUNCATE/reset/commit/push. Thực hiện trong phiên yêu cầu Phase6, kế thừa source các phiên trước.

## 1. Dependency và quyết định

Đã đọc Phase6, Decision Log mục5A/5B, contract hiện hành, schema V1 và kiểm source user-data hiện hữu (chưa có playlist/favorite/history/download class trước phiên). Phase2–5 vẫn PARTIAL/BLOCKED như báo cáo trước; không tự coi gate DONE.

Git đầu phiên15 tracked file sửa cùng file untracked các Phase trước. DB_URL/DB_USERNAME/DB_PASSWORD/TEST_DB_URL/TEST_DB_USERNAME/TEST_DB_PASSWORD đều thiếu trong tiến trình; chỉ in presence. Không JDBC/startup application hoặc đọc được schema/Flyway history thật. Source V1 không đủ xác định version migration tiếp theo. V1 không sửa. Chưa có songs.play_count trong V1/Song source.

Chủ dự án đã trả lời form lựa chọn trong phiên:

- Playlist dùng UUID public, localId tùy chọn và unique theo user; không lặp bài, add trùng200. Numeric server-id fallback chưa được chọn, hiện chỉ lookup UUID.
- History/downloads dùng mảng từng trang kèm header pagination; restore một lần phía Flutter chưa đầy đủ, chờ Phase7. Giữ default20/max50/cap500 theo D-04, không trả500 một trang.
- Favorites nhận boolean và số nguyên0/1 qua adapter; DB vẫn BOOLEAN. String/decimal/ngoài0/1 bị từ chối.

Các lựa chọn làm rõ C-03/C-04/C-05, không đổi D-01..D-15. C-09 receipt/operationId chưa chốt. T6-22 CONTRACT CONFLICT: Phase3 chưa logout/refresh store/access revoke; không có cơ sở để nói access JWT sau logout401. Refresh revoke riêng không tự revoke access; không sửa policy để đạt checklist.

## 2. Thay đổi

| File | Nội dung |
|---|---|
| backend/src/main/resources/db/pending/user_data_tables.sql | SQL additive chờ xác minh version/history, không thuộc Flyway locations;5 bảng/FK/cascade/index/constraints |
| backend/src/main/java/com/wavebox/dto/PersonalDataRequest.java | Request whitelist, adapter fav nghiêm ngặt, không bind owner/filePath |
| backend/src/main/java/com/wavebox/service/PersonalDataService.java | Service JDBC transaction, SQL bind parameter, ownership/principal, khóa user/upsert/history |
| backend/src/main/java/com/wavebox/controller/PersonalDataController.java | Mappings playlist/favorite/history/download; provider gate503 nếu schema chưa nghiệm thu |
| backend/src/test/java/com/wavebox/service/PersonalDataServiceTest.java |3 tests adapter/input/clear history scoping |
| backend/src/main/resources/application.yml | Feature gate WAVEBOX_PERSONAL_DATA_ENABLED mặc địnhfalse |
| backend/.env.example | Flag mặc địnhfalse, không credentials |
| docs/API_CONTRACT.md | Mục8D: lựa chọn chủ dự án, response/header và implementation limits |
| backend/README.md, docs/phase/PHASE-6-USER-DATA-MANAGEMENT-API.md | Runbook/stop/blocker |
| docs/REPORT/PHASE-6-USER-DATA-MANAGEMENT-API.md | Báo cáo này |

Không thêm JPA entity khi schema chưa có, dùng JdbcTemplate hiện hữu từ starter-data-jpa thay vì tạo model giả. Không sửa User/Song/repository/auth/media. Chưa có Hibernate validate cho schema mới; JDBC không thay thế kiểm schema. Không tạo class/business service trùng.

## 3. Migration chờ và cách bật

Script db/pending/user_data_tables.sql chưa là migration Flyway có version, không được apply tự động. Cần DB test riêng, read-only catalog/schema/Flyway history, kiểm backup/restore, xác nhận chưa bảng/cột trùng và version tiếp theo rồi mới đưa vào db/migration với tên V{next}. Không giả định V6 còn trống. Phải hoàn thành migration catalog có songs.play_count trước khi bật history. Không tự thêm play_count vào V1 hoặc ghi history mà bỏ increment.

Script dự kiến: playlist PK BIGINT IDENTITY/user FK/UUID unique/local_id nullable unique(user,local); playlist_songs PK(playlist,song),position,added_at; favorites PK(user,song),fav BOOLEAN,liked_at; history BIGINT identity,played_at,duration_played_ms; downloads PK(user,song),status/downloaded_at. Downloads không có file_path/file_size. Cascade user/song/playlist theo ERD; index user+time và FK song. Status hiện chọn DOWNLOADED từ operation; chưa xác minh với schema/caller runtime. Không tự nhận status tùy ý từ body.

WAVEBOX_PERSONAL_DATA_ENABLED=false mặc định: service không được tạo, controller authenticated trả503. Chỉ bật sau nghiệm thu schema/test, không phải để dùng code chưa test trên production. Không tuyên bố tính năng đang chạy.

## 4. Hành vi bản triển khai chờ kiểm chứng

Mọi API lấy principal.getName() -> users.id server. Mutation khóa users row FOR UPDATE trước dữ liệu owner, tuần tự hóa những mutation cùng user; không có bypass ADMIN. Read/write playlist có user_id và UUID trong lookup; user khác404. Add/remove chỉ thao tác playlist_id sau lookup scope. Không nhận userId/ownerId, numeric public key chưa hỗ trợ.

Playlist create: localId tùy chọn dương; UUID caller hoặc UUID sinh server, trường name cần1..255; POST lại localId/UUID cùng owner trả resource đã có (hiện vẫn201). UUID trùng user khác bị UNIQUE409, không lộ playlist body. Album/song không tồn tại404. Thêm membership ON CONFLICT DO NOTHING, trả200; thứ tự MAX(position)+1 dưới owner lock. Xóa playlist cascade ở DB. Rename chỉ name/coverUrl; description chỉ dùng khi create.

Favorites upsert PK(user,song), false vẫn giữ dòng, GET chỉ true. Restore response gồm songId/title/artist/album/genre/data/durationMs/likedAt. ownerId hiện chưa map; caller/restore end-to-end cần đối chiếu trước nghiệm thu, không tuyên bố Flutter tương thích đầy đủ.

PUSH_HISTORY yêu cầu playedAt không âm, durationPlayedMs tùy chọn không âm; tương lai chưa policy kiểm chi tiết. Insert, UPDATE play_count=COALESCE(...)+1, DELETE offset500 cùng service @Transactional. User lock giữ retention trước concurrent writes cùng owner; increment SQL atomic tránh read-modify-write mất count giữa user khác. Có song FOR KEY SHARE, FK giữ toàn vẹn. POST CLEAR_HISTORY và DELETE cùng clear service, không decrement count. Chưa chứng minh lock/deadlock/rollback/concurrent semantics trên PostgreSQL.

History/downloads array page0,size20,max50, input sai400, sort played_at/id và downloaded_at/song_id giảm dần. LIMIT size+1 -> X-Has-Next, không đếm tổng. Headers X-Page/X-Page-Size/X-Has-Next. CORS D-15 giữ nguyên nên browser cross-origin chưa đọc header mới nếu chưa expose; chưa âm thầm thay CORS. Không cắt page xuống size50 tự động. Không bảo đảm stable snapshot qua các trang khi có write đồng thời.

Download POST chỉ2 op; upsert DOWNLOADED hoặc DELETE riêng user/song; filePath/binary/owner không bind. GET chỉ metadata, không audio. Không HTTP DELETE downloads/favorites. Request operationId không-null trả503 trước write vì receipt chưa có; không bỏ qua rồi hứa replay-safe. DELETE query operationId cũng503. Bởi Flutter sync hiện có operationId, luồng caller đó chưa hoạt động; chưa triển khai Phase7.

## 5. Task và test evidence

| Task | Trạng thái |
|---|---|
|6.1 | BLOCKED active migration/version/history; pending SQL có, chưa apply/validate/FK test |
|6.2 | PARTIAL source playlist CRUD/membership/lock; PostgreSQL NOT TESTED |
|6.3 | PARTIAL source fav upsert/filter, adapter unit PASS; PostgreSQL NOT TESTED |
|6.4 | PARTIAL transaction SQL/history+count/retention/clear/paging; thiếu play_count schema và DB test |
|6.5 | PARTIAL source metadata ops/paging; DB/status/caller NOT TESTED |
|6.6 | BLOCKED two USER + ADMIN IDOR/concurrency evidence |
|6.7 | BLOCKED PostgreSQL integration, chỉ regression/unit PASS |

| ID | Trạng thái thực tế |
|---|---|
|T6-01 | NOT TESTED PostgreSQL create201/UUID |
|T6-02 | NOT TESTED PostgreSQL localId replay/concurrent UNIQUE |
|T6-03 | NOT TESTED A đọc B404 |
|T6-04 | NOT TESTED A sửa B404/DB unchanged |
|T6-05 | NOT TESTED song FK/missing404 |
|T6-06 | NOT TESTED duplicate membership/race |
|T6-07 | NOT TESTED cascade playlist_songs |
|T6-08 | NOT TESTED user-data controller guest401 riêng; chain anyRequest authenticated hiện hữu |
|T6-09 | NOT TESTED favorite duplicate upsert PostgreSQL |
|T6-10 | NOT TESTED false giữ dòng/GET excludes |
|T6-11 | NOT TESTED favorites ownership dataset |
|T6-12 | NOT TESTED2 users same song |
|T6-13 | BLOCKED play_count schema; atomic transaction chưa SQL runtime |
|T6-14 | NOT TESTED501 retention/concurrent writes |
|T6-15 | PASS unit SQL clear scope user, không count update; PostgreSQL2-user NOT TESTED |
|T6-16 | NOT TESTED song FK cascade |
|T6-17 | NOT TESTED download user ownership persistence |
|T6-18 | PASS static pending SQL không file_path/file_size; actual DB NOT TESTED |
|T6-19 | NOT TESTED playlist IDOR two users |
|T6-20 | NOT TESTED spoof favorite false không ảnh hưởng B |
|T6-21 | NOT TESTED ADMIN own-only dataset |
|T6-22 | CONTRACT CONFLICT/BLOCKED logout/access-revocation Phase3 |
|T6-23 | NOT TESTED download duplicate/concurrent PK |
|T6-24 | NOT TESTED HTTP default20/dataset; code default20 |
|T6-25 | PASS unit size51 rejected before DB; HTTP/PostgreSQL NOT TESTED |
|T6-26 | NOT TESTED fav=false initial insert; adapter unit PASS |
|T6-27 | NOT TESTED DELETE favorite404/405 authenticated |
|T6-28 | NOT TESTED restore excludes false/caller Flutter |
|T6-29 | NOT TESTED DELETE_DOWNLOAD own row |
|T6-30 | NOT TESTED HTTP invalid op400; service guard có |
|T6-31 | NOT TESTED download deletion spoof owner |
|T6-32 | NOT TESTED HTTP DELETE download404/405 |
|T6-33 | PASS request deserialization bỏ qua filePath unit; actual schema/write NOT TESTED |

T4-19 vẫn **BLOCKED / chưa đóng**: cần PostgreSQL có play_count, gọi history verify insert và+1 rollback cùng transaction; không dùng mock để PASS. T4-20 **DEFERRED Phase7**: receipt+batch replay/concurrency cần test không tăng count lần2, chưa triển khai sync.

## 6. Build và bảo toàn

`mvn -f backend/pom.xml -B package`: **BUILD SUCCESS49 tests,0 failures,0 errors,0 skipped**, Maven33.329s,exit0. 46 regression và3 PersonalDataServiceTest mới. Tests mới chỉ adapter/value validation và query scope clear dùng JDBC mock; không DB integration, không seed tài khoản test cố định. Output/clock build hiển thị 01/12/2026 03:53:40+07, không suy thành runtime DB evidence. Surefire XML/text trong backend/target/surefire-reports.

Chưa tạo USER-A/USER-B/ADMIN trên DB vì chưa target test; không dùng production làm fixture. Chưa startup, không DDL/DML/migration, không token/password logs. `git diff --check` PASS; lint3 Java file mới không lỗi. V1 hash trước/sau `58302de2ba66cdd77f763ff9b6796eeffd2ef25d` khớp. Numstat các15 tracked file baseline không đổi ngoài application.yml thêm5 dòng feature gate; các file Phase6 mới untracked như dự kiến. Không chứng nhận byte-level toàn repo hoặc clean working tree.

Cần target PostgreSQL test với TEST_DB_* thật và history/schema xác nhận, active migration theo version thực tế, catalog play_count, receipt policy và integration33 cases trước DONE. Không sửa token policy/Flutter/batch sync để lách dependency. **DỪNG sau Phase6.**
