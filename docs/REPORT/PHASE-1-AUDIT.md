# Báo cáo audit Phase 1 — WaveBox

Ngày kiểm tra: 30/11/2026. Người thực hiện toàn bộ Backend: chủ dự án. Phạm vi phiên này: chỉ đọc và viết tài liệu. Trạng thái tổng thể: PARTIAL — đã hoàn thành kiểm tra tĩnh và lập tài liệu; còn NEED DECISION nên chưa đủ điều kiện tuyên bố Phase 1 DONE.

## 1. Phương pháp và giới hạn bằng chứng

Đã đọc đầy đủ 7 file `docs/phase/PHASE-1-...md` đến `PHASE-7-...md`, toàn bộ 16 file Java trong `backend/src/main/java`, pom, application.yml, V1, Flutter callers và các model/schema liên quan. Đã đọc `DATABASE_DESIGN.md` và BTL thực tế tại `docs/BTL_ĐACNCNPM_N05 (3).docx`, mục 4.2.4, bảng 4.4 và 4.31–4.42 bằng OpenXML. DOCX không có số dòng ổn định nên dẫn theo mục/bảng, không bịa file:line. Roadmap cũ và tài liệu Firebase chỉ tham khảo; không thay thế bộ 7 Phase hiện tại.

`EXISTING / VERIFIED (tĩnh)` chỉ xác nhận nội dung source. Compile, tests, PostgreSQL thực tế, Flyway đã áp dụng, kết nối B2 và HTTP runtime đều **NOT TESTED**. Không build, không chạy context, không khởi động backend, không gọi API, không truy cập database. `application.yml:38–44` bật Flyway khi startup; `SongController.java:94–96` gọi luồng có thể ghi DB khi GET, nên không dùng startup/GET để audit.

Các đường dẫn Java bên dưới tương đối với `backend/src/main/java/com/wavebox/`; đường dẫn Flutter tương đối với `music_app/lib/`.

## 2. Hiện trạng xác minh lại

| Thành phần | Bằng chứng hiện tại | Kết luận tĩnh | Compile/test/runtime |
|---|---|---|---|
| Nền tảng | `backend/pom.xml:9–26` | EXISTING / VERIFIED: Boot 3.2.5, Java target 17, AWS SDK 2.25.16, JJWT 0.12.5 | NOT TESTED |
| PostgreSQL/Flyway | `backend/src/main/resources/application.yml:16–44`; `backend/pom.xml:81–92` | PARTIAL: env, validate, clean-disabled; không chứng minh kết nối/compatibility PostgreSQL 17 | NOT TESTED |
| H2 | `backend/pom.xml:74–79` | FAILED so với mục tiêu PostgreSQL-only: vẫn runtime dependency | NOT TESTED |
| Migration | `backend/src/main/resources/db/migration/V1__create_users_and_songs.sql:2–30`; Glob `backend/src` | PARTIAL: chỉ users/songs; V1 chưa được Git theo dõi; chưa biết đã apply hay chưa | NOT TESTED |
| User/Role/Repository | `model/User.java:17–38`, `model/Role.java:3–6`, `repository/UserRepository.java:10–13` | PARTIAL: Long, BCrypt ở register; uuid chưa UNIQUE/NOT NULL trong V1; thiếu UserService/DTO | NOT TESTED |
| Register/Login | `controller/AuthController.java:30–91` | PARTIAL: 200 token+user, 400 validation thủ công, 409 email trùng, 401 login sai; role DB/JWT có prefix, JSON user bỏ prefix | NOT TESTED |
| JWT/filter | `security/JwtUtils.java:16–60`; `security/JwtAuthFilter.java:27–43` | PARTIAL: sub=email, role, uuid, iat/exp; chưa typ, thu hồi, kiểm user/role DB; thiếu role được mặc định ROLE_USER | NOT TESTED |
| Security | `config/SecurityConfig.java:37–69` | PARTIAL: stateless, BCrypt, ADMIN authority; toàn bộ auth/songs/files permitAll; chưa handler JSON 401/403 | NOT TESTED |
| Google/refresh/logout/me/profile/bootstrap | Glob toàn bộ `backend/src`, `AuthController.java:19–102` | MISSING; quyết định bootstrap đã chốt nhưng chưa triển khai, không còn blocker về chọn phương án D-08 | NOT TESTED |
| Health | `controller/AuthController.java:93–100` | PARTIAL: thực tế có status, framework, cloudStorage, totalUsers; **không có database**. count() truy vấn DB nhưng không có health DOWN mapping riêng | NOT TESTED |
| Catalog | `controller/SongController.java:94–136`, `model/Song.java:13–53`, `repository/SongRepository.java:10–12` | PARTIAL: list mảng và detail; thiếu catalog chuẩn hóa/paging/search/trending; detail 404 rỗng | NOT TESTED |
| GET ghi DB | `controller/SongController.java:41–87,94–96` | FAILED: list có thể list B2 và save song; không gọi GET trong audit | NOT TESTED |
| Upload/cover | `controller/AdminSongController.java:43–115,122–151` | PARTIAL: ADMIN, multipart, custom metadata và cover; thiếu MIME/magic validation, lỗi trả exception message; chưa transaction storage/DB | NOT TESTED |
| B2 | `config/BackblazeB2Config.java:18–66`; `service/BackblazeB2Service.java:55–143,167–197` | PARTIAL: fallback local khi lỗi, presign 2 giờ; isConnected chỉ kiểm client != null, không chứng minh kết nối | NOT TESTED |
| Local files/Range | `controller/SongController.java:144–173` | PARTIAL: ResourceRegion, cap 1MiB cả no-Range; thiếu containment check và xử lý 416 rõ ràng. Nguy cơ path traversal tĩnh, chưa chứng minh khai thác qua HTTP | NOT TESTED |
| ID3 | `service/Id3MetadataService.java:15–100`; `Id3MetadataResult.java:12–23` | PARTIAL: fallback filename/Unknown Artist/Single/Pop, ID3v2 hoặc v1, có log lỗi; v1 chưa đọc genre. Không đúng mô tả cũ “catch nuốt lỗi” | NOT TESTED |
| User data/batch | Glob `backend/src` chỉ có 3 controller, 2 entity, 2 repository, 3 service/result | MISSING: playlists/favorites/history/downloads/sync và ownership tương ứng | NOT TESTED |
| Tests/OpenAPI/Docker | Glob `backend/src`; `backend/pom.xml:115–126`; kiểm kê Git | MISSING tests source; dependency test có sẵn. Không có OpenAPI dependency trong pom | NOT TESTED |

## 3. ERD → PostgreSQL/Entity/Flutter

Nguồn BTL: mục 4.2.4, bảng 4.4, 4.31–4.42. Đối chiếu `DATABASE_DESIGN.md:29–37,47–170,177–236` và `music_app/lib/data/app_database.dart:83–111`.

| Bảng ERD | Flutter hiện tại | Backend hiện tại / đích theo 7 Phase | Trạng thái |
|---|---|---|---|
| users | TEXT id, cache profile | users BIGINT PK; uuid chuỗi public; email UNIQUE, role prefixed | PARTIAL; D-01/D-06 |
| playlists | INTEGER local PK, uuid, description, ownerId | V6: BIGINT PK, users FK, uuid mapping; localId không được caller gửi | MISSING; xung đột C-03 |
| playlist_songs | INTEGER PK, UNIQUE playlist/song, snapshot | V6 FK playlist/song; giữ không trùng bài theo schema client | MISSING; cần chốt chi tiết schema trước V6 |
| favorites | local songId PK, không có fav persisted | V6 PK(user_id,song_id), fav BOOLEAN, false giữ dòng | MISSING; D-03; wire 0/1 là C-04 |
| history | local PK, cap 100 | V6 BIGINT PK, user/song FK, cap 500, page 20/max50, tăng play_count | MISSING; D-04/D-13 |
| pending_sync | local queue, operationId, payloadJson, 11 op | Không tạo bảng nghiệp vụ pending_sync trên server; V7 sync_operations là sổ idempotency khác mục đích | EXISTING client / MISSING server store |
| songs_cache | SQLite cache local/online chung numeric id | songs V1 hiện có, V4 mở rộng; không sao chép songs_cache lên DB | PARTIAL; nguy cơ local songId trùng server ID |
| artists | SQLite name UNIQUE | V4 artists BIGINT PK | MISSING |
| albums | SQLite artistId FK | V4 albums BIGINT PK/FK artist | MISSING |
| genres | SQLite name UNIQUE, single genreId | V4 genres + songs.genre_id; không dùng song_genres cũ làm chuẩn | MISSING |
| downloads | đường dẫn/fileSize/status cục bộ | V6 metadata PK(user,song), không filePath/binary | MISSING; D-05/D-12 |
| settings | key/value local | Không có bảng backend theo phạm vi hiện tại | EXISTING client; không yêu cầu server |

V1 hiện **không có FK** giữa users và songs (`uploaded_by` là chuỗi), nên không có bằng chứng FK thực tế cho các bảng chưa tồn tại. Ba bài mẫu `mock_backend.py:38–72` có id 900001–900003, 1 artist, 1 album, 3 genre; không có user FK. D-01 được giữ; kiểm dữ liệu/FK đang nằm trong PostgreSQL vẫn NOT TESTED. Không import USERS hoặc catalog trong Phase 1.

## 4. Flutter contract thực tế

| Caller | Bằng chứng | Payload/response và lệch Backend |
|---|---|---|
| Auth | `features/auth/data/auth_repository.dart:31–94` | register/login/google, PUT profile; token+user; uuid fallback id; user.role USER/ADMIN. Google/profile MISSING backend |
| Logout | cùng file:69–74 | Chỉ xóa token client/signOut Google; không gọi server logout/refresh/me |
| Songs | `features/library/data/song_repository.dart:19–41` | GET songs chấp nhận List hoặc content; chưa tự fetch trang sau |
| Upload/cover/health | `screens/admin_screen.dart:191–242,486`; `core/network/api_client.dart:74–100` | multipart file/cover + metadata; health dùng khả năng gọi API, không đọc totalUsers |
| CREATE_PLAYLIST | `features/sync/data/sync_service.dart:85–102` | playlistUuid,name,description,createdAt,operationId; **không localId** |
| RENAME/DELETE/ADD/REMOVE | cùng file:103–117 | key ưu tiên playlistUuid, fallback playlistId local; DELETE operationId ở query |
| Favorite | cùng file:118–123; `data/app_database.dart:417–425,448–458` | songId,fav,operationId; **fav là số 1/0**, không phải JSON boolean |
| History | `features/sync/data/sync_service.dart:124–133` | POST PUSH_HISTORY(songId,playedAt) hoặc CLEAR_HISTORY; không dùng DELETE để clear |
| Downloads | cùng file:134–141 | POST op,songId,filePath,operationId; phải bỏ qua filePath trên server |
| Profile sync | cùng file:142–146 | displayName,operationId; không role |
| Batch fallback | cùng file:147–148 | object đơn op,payload,operationId; chưa gửi operations array cho 11 op chuẩn |
| Restore | cùng file:158–216 | 3 GET playlists/favorites/history chỉ nhận List, không paging loop; favorite/history cần songId,title,artist,album,data,durationMs,ownerId |
| Media | `player/player_controller.dart:223–241`; `services/download_service.dart:43`; `services/audio_cache_service.dart:95` | URL trực tiếp, không Bearer qua ApiClient, không xin streamToken |
| Queue | `data/app_database.dart:860–950` | operationId UUID v4; playlistUuid được bổ sung khi enqueue; max50, thứ tự createdAt |

Không khẳng định tất cả endpoint dự kiến đã được Flutter gọi. Không coi comment Firestore trong SyncService là implementation Firebase đang dùng.

## 5. Mâu thuẫn và cách xử lý

“ÁP DỤNG” dưới đây là cách diễn giải tài liệu theo quyết định đã chốt, không phải code đã sửa. Mục NEED DECISION chưa được nâng thành quyết định.

| Mã | Bằng chứng mâu thuẫn | Kết luận / hành động trước triển khai |
|---|---|---|
| C-01 | Phase 2 Task 2.3/2.4/2.8 và Phase 3 Task 3.6 còn đề xuất đổi role | ÁP DỤNG D-06: ROLE_USER/ROLE_ADMIN trong DB/entity/JWT/security; JSON user hiện USER/ADMIN giữ cho Flutter. Không sửa V1 |
| C-02 | Phase 1/2 mô tả health có database; source AuthController:93–100 không có | Sửa audit hiện trạng. D-14 vẫn OPEN; thêm DB health là việc Phase 2, không tuyên bố đã có, không tự bỏ totalUsers/framework |
| C-03 | Phase 6 yêu cầu localId; Flutter SyncService:96–101 gửi playlistUuid; fallback số local không phải server ID | NEED DECISION về uniqueness UUID theo user hay toàn hệ thống và legacy localId mapping; không giả định local PK là server PK |
| C-04 | D-03/Phase 6 boolean; AppDatabase:419,451 gửi 0/1 | Giữ BOOLEAN trong DB, fav=true/false theo D-03; đề xuất adapter chỉ nhận boolean hoặc 0/1. NEED DECISION về mở rộng wire validation; không tự dựa Jackson coercion |
| C-05 | Phase 6 page history 20/max50; Phase 7 restore cần đủ dữ liệu; Flutter:200–216 chỉ một GET/List | NEED DECISION: mảng ở từng trang vẫn chỉ restore 20/500. Không bỏ D-04 để trả toàn bộ; client paging ngoài phạm vi hoặc contract restore mới cần duyệt |
| C-06 | Phase 3 Task 3.3 thu hồi refresh; T6-22/E2E-13 kỳ vọng access JWT cũ 401 sau logout | NEED DECISION về revoke access (denylist/tokenVersion/session) hay hiệu lực tới exp. Xóa token client không chứng minh JWT cũ vô hiệu; không đánh PASS 401 với token cũ |
| C-07 | Phase 3 TTL15 phút, refresh rotation/reuse và bảng V3 còn “đề xuất cần xác nhận” | NEED DECISION về TTL access/refresh, transport, rotation/reuse policy; hiện access24h, chưa refresh. Không tự chốt đề xuất |
| C-08 | D-09 token chỉ stream; Phase 5 Task 5.4/5.8 cho download; public detail lại trả presign 2h | NEED DECISION về token được download và proxy/redirect. Không cấp media qua catalog public làm bỏ qua auth D-09; access typ và stream typ phải tách |
| C-09 | Phase 7 operation_id UNIQUE toàn cục nhưng T7-02 yêu cầu scope user | Đề xuất UNIQUE(user_id,operation_id), atomic mutation+success receipt, request fingerprint. NEED DECISION retention/replay conflict; không cam kết exactly-once vô hạn với TTL7 ngày |
| C-10 | 11 op Flutter dùng endpoint riêng; idempotency store chỉ dự kiến V7 | Idempotency phải bao phủ endpoint riêng lẫn batch, dùng chung service/store. Phase 6 không nghiệm thu replay history trước khi store sẵn sàng; điều phối ở roadmap |
| C-11 | Phase 4 T4-19 cần Phase6, T4-20 cần Phase7; checklist đòi tất cả PASS trước Phase5/6 | Tách nghiệm thu catalog và xác nhận liên Phase; hai test vẫn NOT TESTED đến Phase6/7, không xóa test hay tuyên bố toàn Phase4 DONE sớm |
| C-12 | Phase 7 batch array vs Flutter fallback object đơn; HTTP200 FAILED khiến _syncPending:51–53 mark done | NEED DECISION hỗ trợ legacy object/status hay bắt client update; batch chuẩn giữ max50, UNKNOWN_OP phải FAILED; không coi fallback đã tương thích |
| C-13 | Phase 3 đầu tài liệu ghi Password Change, bảng BLOCKED | ÁP DỤNG D-10: OUT OF SCOPE, không password endpoint |
| C-14 | Phase 5 5.9 đề xuất storage sync; Phase4 ghi chuyển Admin endpoint | ÁP DỤNG D-11: bỏ side effect GET; không tự thêm hai API Admin bị hoãn |
| C-15 | Phase 5 fallback genre chưa chốt, ảnh5MB/metadata_source và media format là đề xuất; ID3 hiện có log | NEED DECISION default genre và policy validation ảnh/audio, bổ sung schema/metadata provenance. Hiện Pop chỉ là source hiện trạng |
| C-16 | Phase 3 checklist T3-01..28 bỏ T3-29..32; Phase7 checklist E2E-01..14 bỏ 15/16 và biến thể b/c | Khi nghiệm thu phải bao phủ T3-01..32 và toàn E2E đã liệt kê; blocker không được coi như PASS |
| C-17 | DATABASE_DESIGN.md:206–210 song_genres, Firestore, timestamp khác bộ Phase | Theo 7 Phase: single genre_id, REST/PostgreSQL/B2, không Firebase. Epoch millis public giữ Flutter; không copy DDL cũ |
| C-18 | Flutter AppDatabase:492–524 cap100 và song local/online chung ID; backend500/FK songs | Cap local100 không thay D-04 server500. NEED DECISION khi sync bài local không có songs server; không gán trùng ID, không upload audio để chữa FK |
| C-19 | Phase2/5 nói thiếu B2 chạy mock; application.yml:48–52 dùng placeholder bắt buộc | PARTIAL/NOT TESTED: bean fallback không chứng minh startup được khi env unset; Phase2/5 phải test cấu hình thiếu/rỗng riêng |

D-14 (health totalUsers) và D-15 (CORS wildcard+credentials) vẫn OPEN. Không tự thay đổi trong audit. Các C-03..C-09/C-12/C-15/C-18 là đầu vào cần quyết định, không đổi D-01..D-13.

## 6. Kiểm tra Git và bảo toàn phạm vi

Đã chạy `git status --short`, `git diff` cho Backend, `git diff --numstat`, `git log --oneline -20` (repo hiện có 10 commit, HEAD f8af734), `git diff --check`. Không chép giá trị bí mật từ diff/lịch sử vào tài liệu. Diff ban đầu có 7 file tracked: pom 27/2; WaveBoxApplication 0/2; SecurityConfig 1/3; AuthController 0/28; JwtUtils 1/1; application.yml 33/29; tài liệu Phase3 cũ 343/1730 (thêm/xóa). V1 untracked có Git object hash `58302de2ba66cdd77f763ff9b6796eeffd2ef25d`.

Git đã có thay đổi ngoài docs từ trước; T1-05 phải kiểm **delta của phiên**, không yêu cầu xóa thay đổi người dùng để làm sạch status. Không reset, checkout, stage, commit/push. File BTL đã ở docs tại lần kiểm tra hiện tại; không di chuyển trong audit. Root .gitignore:1–50 không có quy tắc .env rõ ràng; check-ignore xác nhận backend/.env bị ignore ở cấu hình Git hiệu lực nhưng backend/.env.local không được xác nhận. Không suy ra mọi secret file đều được bảo vệ.

## 7. Nghiệm thu Phase 1

| Task/test | Trạng thái | Bằng chứng / điều kiện còn thiếu |
|---|---|---|
| Task1.1 / T1-01 audit | PASS (tĩnh) | Bảng mục2, file:dòng, không claim runtime |
| Task1.2 / T1-02 ERD | PASS (tĩnh) | Đủ 12 bảng mục3; đọc BTL thật, FK/dữ liệu DB NOT TESTED |
| Task1.3 / T1-03 Decision Log | PARTIAL | D-01..D-13 giữ; D-14/15 OPEN; mục5A + 5B ghi NEED DECISION |
| Task1.4 / T1-04 API Contract | PARTIAL | docs/API_CONTRACT.md phủ tất cả caller; wire/auth/restore còn NEED DECISION |
| Task1.5 Roadmap | PASS (tài liệu) | docs/IMPLEMENTATION_ROADMAP.md; dependency nghiệm thu ghi rõ |
| Task1.6 Flutter contract | PASS (audit), PARTIAL (tương thích) | Mục4/5; không sửa Flutter |
| T1-05 không sửa source | PASS về phạm vi ghi; so sánh Git tĩnh | Status và numstat 7 file tracked khớp trước/sau; hash V1 khớp; chỉ 5 tài liệu được ghi. Không có chứng nhận hash toàn repo; xem Phase1 mục13 |

Checklist: audit có bằng chứng [x]; ERD ánh xạ đủ [x]; DESIGN CONFLICT được xác nhận hết [ ]; D-01..D-08 đã chốt [x]; API Contract quyền/ownership đã lập [x], hết blocker [ ]; roadmap [x]; không sửa code/migration/database kiểm delta cuối phiên. Không chạy T2..T7/E2E trong Phase1. DỪNG, không thực hiện Phase2.
