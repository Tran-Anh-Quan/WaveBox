# Báo cáo Phase 5 — Media & Storage

30/11/2026. **PARTIAL / BLOCKED — chưa DONE**. Không Flutter/Phase6/sync/commit/push hoặc thay dữ liệu hiện hữu.

## Dependency và phạm vi

Đã đọc Phase5, source B2/config/ID3/AdminSongController/SongController/JWT/security, contract và các blocker Phase2–4 đang hiện hành. Git status/stat đầu phiên có11 tracked file sửa và nhiều file untracked từ phiên trước. DB_URL/TEST_DB_URL/B2_ENDPOINT/B2_KEY_ID/B2_APPLICATION_KEY/B2_BUCKET_NAME/JWT_SECRET đều thiếu trong tiến trình. Không kết nối DB/B2 hoặc chạy startup full app. Source chỉ V1 không chứng minh history thực tế; không tạo/apply migration. V1 hash trước/sau kiểm riêng.

B2 private, quyền bucket test và khả năng kết nối thật **BLOCKED**. S3 client khác null không chứng minh kết nối: method isConnectedToB2 hiện chỉ là kiểm có client, không sử dụng làm evidence. Không list/put/delete bucket production. Không xóa tài sản hiện hữu.

C-08 **NEED DECISION**: proxy/redirect/presign public TTL2h và quyền streamToken dùng download. Local triển khai streamToken chỉ stream theo D-09; download yêu cầu access JWT. Không tự chọn mô hình B2 hoặc đưa presign vào public catalog. C-15 **NEED DECISION**: default genre, giới hạn ảnh, metadata_source/needsReview schema; normalized catalog/FK Phase4 chưa có.

## Triển khai theo task

| Task | Kết quả |
|---|---|
|5.1 | Config local-enabled mặc địnhfalse; thiếu B2 bắt buộc báo cấu hình, local phải bật rõ ràng. Chưa startup/B2 private test |
|5.2 | Key songs/covers UUID, whitelist ext/MIME/signature, không tên client thành đường dẫn; chưa storage_key migration |
|5.3 | Audio50MiB, MIME/magic checks; lỗi admin chung không raw exception. **Upload/cover tạm503** trước storage write vì metadata/compensation chưa đủ |
|5.3B | BLOCKED normalized catalog/schema/policy; bỏ genre Pop tự gán và log ID3 exception. Chưa priority metadataSource/FK/PUT metadata |
|5.4 | streamToken typ=stream,sub=uuid,songId,TTL300s; access/header ưu tiên. Presign lỗi không trả URL gốc. B2 URL distribution policy còn mở |
|5.5 | Local200 đầy đủ,206 một Range,416 malformed/out-of-bounds/multi-range; không cap1MiB |
|5.6 | /api/files denyAll + handler404; media matcher đặt trước songs public. Local key/normalize/realPath containment |
|5.7 | Local missing404, unsupported B2 mapping503; chưa remote NoSuchKey/proxy |
|5.8 | Local download access JWT, toàn file, attachment sanitized UTF-8; không ghi download metadata |
|5.9 | Catalog vẫn DB readOnly, không admin storage sync D-11 |
|5.10 | Unit/MockMvc local và security; PostgreSQL/B2/server HTTP thật NOT TESTED |

StreamToken query chỉ ở GET /api/songs/{positiveId}/stream; bị401 khi dùng download hoặc API khác, typ=stream qua Bearer cũng401. User UUID resolve repository phải đúng1 dòng, không chọn bừa khi UUID trùng (unique migration Phase2 chưa có). User không tồn tại401; access JWT vẫn kiểm role/UUID DB. Chưa rate-limit token issuance. Query/path token không được trả lỗi, không có logging query trong code mới; chưa capture log/end-to-end infra nên T5-44 chưa PASS.

LocalAudio chỉ resolve stored URL prefix legacy localhost/api/files/songs/{safe-key}; không nhận file path từ client, không fetch URL tùy ý. Cover prefix không được stream như audio. Symlink containment kiểm realPath, nhưng chưa có symlink race/concurrent filesystem test; storage directory phải chỉ server ghi. Local không đồng nghĩa production fallback. B2 put lỗi IOException chung và không local write. Presign TTL vẫn2h trong method cũ, chưa exposed catalog, chưa kiểm chữ ký/permission B2 thật; không khẳng định mọi truy cập presigned sẽ qua backend.

Range một khoảng được trả byte[] đúng offset/length; hiện nạp đoạn được yêu cầu vào bộ nhớ, giới hạn upload50MiB nhưng legacy file có thể lớn hơn, cần streaming tối ưu/concurrent load test trước production. Không-Range và download dùng FileSystemResource. Multi-range chọn416, chưa hỗ trợ multipart/byteranges. Download hiện trả toàn file kể cả có Range. Chưa ETag/If-Range.

**Upload behavior thay đổi:** ADMIN valid audio hiện503 trước ghi object; USER403/anonymous401 theo security. Cover nonempty503, không orphan mới. Code legacy upload tồn tại sau guard luônfalse, chưa được coi hoàn thiện; cần thay bằng orchestration transaction/compensation đã test khi metadata foundation có. Không báo upload PASS hoặc tính đây là compensation hoàn chỉnh. PUT metadata chưa mapping. Không tự áp5MiB hoặc default genre mới. Chữ ký container chỉ kiểm header, không phải giải mã audio đầy đủ hoặc xác minh codec; M4A ftyp/OGG container chưa chứng minh duration parser.

## T5-01..T5-44

PASS chỉ mức đã ghi, không PostgreSQL/B2 runtime.

| ID | Trạng thái/bằng chứng |
|---|---|
|01 | PARTIAL: cấu hình qua env và không thêm secret; chưa full secret scan/history |
|02 | BLOCKED B2 credentials/private bucket test |
|03 | PARTIAL local explicit code/unit; thiếu key không âm thầm mock, full startup NOT TESTED |
|04 | PASS unit tên ../../secret.mp3 -> UUID key |
|05 | PARTIAL whitelist implementation; chưa test mọi extension |
|06 | BLOCKED upload valid503 metadata/compensation |
|07–08 | PASS MVC regression USER403/guest401 |
|09 | PASS unit MZ giả MP3 bị từ chối |
|10 | NOT TESTED boundary50MiB/multipart413; có guard size |
|11 | PASS S3 mock put failure không fallback, lỗi chung; B2 thật BLOCKED |
|12 | BLOCKED presign2h end-to-end/private object |
|13 | PASS unit no-presigner không trả URL gốc; SDK presigner failure branch NOT TESTED |
|14 | NOT TESTED media missing-song404 riêng; có lookup implementation |
|15 | PASS local MockMvc200 full file >2MiB/length/Accept-Ranges |
|16 | PASS local range1024 byte exact body/Content-Range |
|17 | PASS local beyond EOF416 |
|18 | PASS local malformed/multi-range416 |
|19 | PASS local offset100..1123 exact bytes |
|20 | PASS local stored traversal404; HTTP encoded traversal/security firewall chưa đầy đủ |
|21 | PASS MVC missing auth stream401 |
|22–23 | PARTIAL security matcher/code, chưa combined controller+real auth200/206 cho cả2 role |
|24 | PASS local file deleted404 |
|25 | BLOCKED B2 unavailable read/proxy; upload failure mock riêng |
|26 | PARTIAL local attachment/full body PASS, combined USER auth chưa test |
|27 | NOT TESTED explicit download anonymous assertion; matcher access-required |
|28 | PASS local title CR/LF/slash sanitized attachment |
|29 | PASS regression catalog mock only reads; DB count NOT TESTED |
|30 | PASS MVC USER upload403 |
|31 | BLOCKED ID3v2 real fixture/FK/metadataSource |
|32–34 | BLOCKED upload priority/filename/default provenance; không gán genre tự ý |
|35–36 | BLOCKED APIC/cover priority và policy ảnh |
|37 | BLOCKED PUT metadata/FK/schema |
|38 | NOT TESTED PUT metadata chưa mapping; không coi403 từ matcher là đủ implementation |
|39 | BLOCKED PUT missing404 chưa mapping |
|40 | NOT TESTED normalize/fallback priority |
|41 | PASS MVC tokenA sang songB401 |
|42 | PASS JWT unit expired stream; TTL300s assertion |
|43 | PASS JWT unit stream không access; MVC query token /me401 và download401 |
|44 | NOT TESTED log capture/full server/proxy; code mới không log token/query |

## File và lệnh

Sửa BackblazeB2Config, BackblazeB2Service, Id3MetadataService, AdminSongController, SongController, SecurityConfig, JwtUtils, JwtAuthFilter, UserRepository; application.yml/.env.example. Thêm MediaValidation, MediaController, MediaControllerTest, StorageSafetyTest; mở rộng JwtUtilsTest/AuthSecurityTest. Đường dẫn Java dưới backend/src/main/java/com/wavebox, test dưới backend/src/test/java/com/wavebox. Cập nhật API_CONTRACT, backend/README, Phase5 và báo cáo này.

`mvn -f backend/pom.xml -B test` đầu:45 tests1 failure (Range206 thành500), không che giấu FAILED. Đã sửa body Range ResourceRegion sang byte[] và thêm TTL test; `mvn -f backend/pom.xml -B package` cuối **BUILD SUCCESS46 tests0 failures/errors/skipped**, exit0,Maven19.167s. `git diff --check` PASS; lint4 file media/storage/filter không lỗi; V1 hash trước/sau `58302de2ba66cdd77f763ff9b6796eeffd2ef25d` khớp. Các tracked source ngoài phạm vi như pom/AuthController/WaveBoxApplication và music_app docs giữ numstat baseline; không chứng nhận byte-level toàn repo. Tests tạo file trong @TempDir và key/password ngẫu nhiên trong bộ nhớ; không đọc/ghi data/cloud_mock thật, không network storage, không log token/password test. Không kiểm Flutter.

Phase2–4 vẫn PARTIAL. Cần env/test DB, schema/history/backup, policy C-08/C-15, catalog mappings rồi hoàn thiện upload compensation/migration/metadata/B2/HTTP và các case NOT TESTED trước DONE. **DỪNG sau Phase5, không Phase6.**
