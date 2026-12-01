# Báo cáo Phase 4 — Music Catalog

30/11/2026. **PARTIAL / BLOCKED, chưa DONE**. Chỉ thực hiện phần độc lập dùng schema V1; không đánh Phase2–3 DONE hoặc bỏ qua điều kiện schema/history. Dừng trước Phase5.

## 1. Dependency và kiểm tra đầu phiên

Đã đọc Phase4, API Contract, báo cáo Phase2–3, Song/Repository/Controller và dữ liệu SONGS của mock_backend.py:38–72. Git status/diff trước sửa có9 tracked file sửa từ phiên trước; không reset hoặc ghi đè thay đổi đó. D-01 Long/BIGINT và D-06 ROLE_ADMIN/ROLE_USER giữ nguyên.

DB_URL/DB_USERNAME/DB_PASSWORD/TEST_DB_URL/TEST_DB_USERNAME/TEST_DB_PASSWORD đều không có trong môi trường tiến trình (chỉ in presence). Không có kết nối được xác nhận để đọc schema/Flyway history. Vì vậy chưa biết migration version thực tế hoặc metadata/FK dữ liệu đang có; **không tạo/apply migration catalog, backfill hoặc seed**. Source chỉ V1 không chứng minh DB chỉ có V1. Không dùng DB thật làm test, không startup ứng dụng/Flyway, không DDL/DML/DB reset.

Contract còn NEED DECISION về artists/albums/search paging/response và C-08 media URL. Chỉ chọn quy ước songs trong phạm vi Task4.3 đã cho phép chọn và ghi rõ: PageResponse content, size vượt max400. Không tự chốt các contract còn lại.

## 2. Thay đổi

| File | Nội dung |
|---|---|
| backend/src/main/java/com/wavebox/controller/SongController.java | GET songs/detail/new-releases đi qua service/DTO; bỏ sync B2/presign khỏi catalog; giữ nguyên method /files streaming |
| backend/src/main/java/com/wavebox/repository/SongRepository.java | Kế thừa thêm JpaSpecificationExecutor, giữ method cũ |
| backend/src/main/java/com/wavebox/service/CatalogService.java | Transaction readOnly, Criteria search/filter, paging/sort allow-list, detail404 |
| backend/src/main/java/com/wavebox/dto/SongResponse.java | Scalar DTO giữ field legacy và URL đã lưu, không entity/proxy |
| backend/src/main/java/com/wavebox/dto/PageResponse.java | content/page/size/totalElements/totalPages |
| backend/src/test/java/com/wavebox/service/CatalogServiceTest.java |6 tests mapping/paging/allow-list/ordering/query/escape, không write |
| backend/src/test/java/com/wavebox/controller/SongControllerTest.java |3 MockMvc standalone tests paging/400/503/detail404 |
| docs/API_CONTRACT.md | Mục8B ghi behavior triển khai và giới hạn |
| docs/phase/PHASE-4-MUSIC-CATALOG-API.md | Kết quả thực hiện, blocker và deferred |
| backend/README.md | Hướng dẫn catalog hiện có, thay đổi URL và phần chưa làm |
| docs/REPORT/PHASE-4-MUSIC-CATALOG-API.md | Báo cáo này |

Không sửa Song/User/entity mapping/schema/Role/auth/security/pom/application.yml/media service. Không tạo SongController/SongRepository trùng. CatalogService map scalar không có quan hệ lazy nên không phát sinh N+1 do mapping hiện tại; chưa chứng minh chiến lược fetch cho quan hệ catalog tương lai.

## 3. Hành vi hiện tại

GET /api/songs dùng page0,size20,max100; sort whitelist id/title/artist/album/genre/createdAt/durationMs, order asc/desc, mặc định createdAt desc; thêm id cùng chiều cho thứ tự ổn định. page âm/size ngoài giới hạn/sort không hợp lệ400. createdAt null theo PostgreSQL mặc định, không tự sửa timestamp cũ.

search tìm title case-insensitive, genre so sánh bằng case-insensitive; tối đa255 ký tự. Criteria API không nối SQL, escape wildcard `%`,`_`,`\` và giữ apostrophe như dữ liệu. Tests xác nhận predicate/parameter; SQL PostgreSQL thực tế NOT TESTED.

GET /api/songs/{id} trả SongResponse hoặc404 có message, ID không dương/malformed400. New-releases sort createdAt desc/id desc, page0,size20,max50. Không thêm trending giả: thiếu play_count là BLOCKED. artistId/albumId malformed/không dương400; hợp lệ503 rõ ràng vì chưa quan hệ schema, không âm thầm bỏ filter hoặc query cột không tồn tại.

Catalog GET không gọi B2/sync/save, không phát sinh presign hoặc sửa URL theo host request. Trả đúng streamUrl/coverUrl đã lưu theo Phase4. B2 private có thể không phát trực tiếp được; C-08/media Phase5 chưa giải quyết, không tuyên bố playback đã test. Không sửa method streamMockFile, không endpoint admin/storage/sync D-11. GET DB read-only chưa có SQL/count runtime để xác nhận, chỉ source/mock interaction.

## 4. Migration/backfill/seed còn BLOCKED

Chưa migration mới, chưa artist/album/genre mapping/repository/service, FK/play_count/updated_at. Viết entity truy cập cột chưa kiểm chứng sẽ khiến Hibernate validate fail; không tự đưa vào runtime. Điều kiện tiếp tục: env/test DB riêng, read-only schema/history/constraints/counts, backup và thử phục hồi, kiểm version không trùng, rồi migration additive trên bản sao và DB test trống. Giữ legacy string; quan hệ nullable cho legacy; không suy đoán artist/album/genre khi metadata thiếu hoặc ambiguous. Backfill chỉ theo mapping được kiểm tra và duyệt, không xóa bài.

Mock SONGS đã đối chiếu:3 bài SoundHelix Cloud Track1–3, T. Schürger, WaveBox Cloud, genre Pop/EDM/Acoustic, duration372000/425000/349000, MP3, cover null. Không đọc/in credentials USERS, không import hoặc chạy Python. Không seed vì thiếu schema/strategy chống trùng đã xác nhận. Không tạo legacy_mock_id, không query cột đó. Sau này chọn constraint/key idempotent đã duyệt rồi cập nhật query xác minh tương ứng, chạy transaction dev/test với flag rõ ràng, không production; kiểm count/PK/FK trước-sau hai lần chạy. Không tự áp UNIQUE stream_url trên dữ liệu chưa kiểm trùng.

## 5. Task và ma trận test

| Task | Trạng thái |
|---|---|
|4.1 | BLOCKED schema/history/version/backfill |
|4.2 | PARTIAL: Song DTO/PageResponse/CatalogService; normalized catalog BLOCKED |
|4.3 | PARTIAL: list/detail/paging/search/genre PASS unit/MVC; relation filter503 |
|4.4 | BLOCKED schema và contract artists/albums/detail nested limit |
|4.5 | BLOCKED genres schema; không giả danh sách mặc định |
|4.6 | PARTIAL title search qua /songs; /search đa type chưa triển khai |
|4.7 | PARTIAL new-releases; trending thiếu play_count BLOCKED |
|4.8 | BLOCKED seed schema/constraint |
|4.9 | Unit/MVC PASS phần đã triển khai, PostgreSQL NOT TESTED |

| Test | Trạng thái và bằng chứng |
|---|---|
|T4-01 | PASS MockMvc:200 content/page0/size20; PostgreSQL NOT TESTED |
|T4-02 | PASS unit/MVC:101 ->400 |
|T4-03 | PASS predicate unit:genre equal lowercase; dataset SQL NOT TESTED |
|T4-04 | PASS MVC:detail DTO200 |
|T4-05 | PASS MVC:404 message |
|T4-06 | PASS source/mock interaction chỉ read; DB count trước/sau NOT TESTED |
|T4-07 | BLOCKED artist detail/schema |
|T4-08 | BLOCKED album artist FK/filter |
|T4-09 | BLOCKED album detail |
|T4-10 | BLOCKED genre uniqueness runtime |
|T4-11 | PARTIAL: /songs search predicate unit PASS, /search chưa làm |
|T4-12 | NOT TESTED: /search type chưa mapping; không gọi404 là PASS400 |
|T4-13 | PASS escape/predicate unit cho %,_,apostrophe; SQL PostgreSQL NOT TESTED |
|T4-14 | BLOCKED thiếu play_count; không dùng thứ tự khác giả trending |
|T4-15 | PASS sort/pageable unit và route MVC; dataset ordering PostgreSQL NOT TESTED |
|T4-16 | BLOCKED chưa seed |
|T4-17 | BLOCKED chưa seed rerun |
|T4-18 | BLOCKED schema/FK/mapping |
|T4-19 | DEFERRED Phase6: POST history -> insert+increment cùng transaction, assert +1; hiện chưa có history |
|T4-20 | DEFERRED Phase7: replay/concurrent operationId qua endpoint/batch -> chỉ1 history/+1, kiểm receipt cùng transaction; chưa có sync store |

Không thực hiện Phase6/7 để đạt checklist. Không kiểm Flutter; integration Flutter dự kiến Phase7.

## 6. Lệnh và bằng chứng

`mvn -f backend/pom.xml -B test`: BUILD SUCCESS **36 tests,0 failures,0 errors,0 skipped**, Maven25.521s. Gồm27 test Phase2–3 regression và9 test catalog. MockMvc standalone catalog dùng service thật/repository mock; security/auth MVC slice riêng vẫn PASS. Không H2/PostgreSQL/network B2. XML/text tại backend/target/surefire-reports. `mvn -f backend/pom.xml -B package` cuối: BUILD SUCCESS36 tests0 failures/errors/skipped, Maven18.035s, exit0, JAR repackaged.

Hash V1 trước/sau `58302de2ba66cdd77f763ff9b6796eeffd2ef25d` khớp. `git diff --check` PASS;4 file catalog Java được lint không lỗi. Diff SongController xác nhận body streaming /files không đổi; numstat9 file tracked baseline khác giữ nguyên, chỉ thêm delta SongController26/108 và SongRepository1/1. Git có thay đổi sẵn có, không chứng nhận clean. Không sửa Flutter/commit/push/reset/drop/Phase5. **Chưa đủ điều kiện Phase4 DONE.**
