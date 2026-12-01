# PHASE 5 — MEDIA STORAGE, STREAMING & DOWNLOAD API

## 🎯 Mục tiêu Phase 5

Hoàn thiện quản lý file nhạc trên Backblaze B2 (S3-compatible): cấu hình bucket và khóa truy cập qua biến môi trường, quản lý audio storage key, upload admin có kiểm soát, cấp URL truy cập hợp lệ, streaming hỗ trợ HTTP Range (206) và 416, kiểm tra quyền truy cập file, xử lý file không tồn tại, và API tải nhạc. Không lưu binary audio vào PostgreSQL.

Phụ thuộc: Phase 2 DONE, Phase 3 DONE, Phase 4 DONE (songs có `stream_url`).

## 1. NGUYÊN TẮC TRIỂN KHAI

- Audio và ảnh bìa lưu trên Backblaze B2. PostgreSQL chỉ lưu `storage_key` hoặc URL và metadata.
- Không lưu binary vào PostgreSQL.
- Không hardcode B2 key ID, application key, bucket. Lấy từ biến môi trường `B2_*`.
- Bucket private. Truy cập qua presigned URL có thời hạn hoặc qua endpoint stream có kiểm tra quyền.
- Mọi endpoint file phải kiểm tra: bài hát tồn tại, người dùng đã đăng nhập (nếu yêu cầu), không cho path traversal.
- Hai Role `ADMIN` / `USER` giữ nguyên. Chỉ `ADMIN` được upload và đổi ảnh bìa.
- Không thay đổi các phần Catalog ngoài việc đọc `stream_url`, `cover_url`.

## 2. ĐIỀU KIỆN BẮT ĐẦU

- Phase 2, 3, 4 DONE.
- Có bucket B2 thật hoặc quyết định dùng local mock storage cho dev (đã có cơ chế `mock-storage-dir`).
- Biến `B2_KEY_ID`, `B2_APPLICATION_KEY`, `B2_BUCKET_NAME`, `B2_ENDPOINT`, `B2_REGION` đã cấu hình qua môi trường.
- Nếu chưa có key thật: các Task cần B2 thật ghi `BLOCKED`, chỉ làm được chế độ local mock.

## 3. PHẠM VI PHASE 5

### CHỈ LÀM
- Cấu hình và kiểm chứng tích hợp B2 (`BackblazeB2Config`, `BackblazeB2Service`).
- Upload admin: validate định dạng, kích thước, đọc ID3, lưu lên B2 hoặc local mock.
- Cấp URL truy cập/tải nhạc (presigned hoặc endpoint có kiểm tra quyền).
- Streaming với HTTP Range, 206, 416.
- Xử lý file không tồn tại.
- Endpoint download.

### KHÔNG ĐƯỢC LÀM
- Playlist, Favorites, History (Phase 6).
- Batch sync (Phase 7).
- Lưu binary vào PostgreSQL.

## 4. TRẠNG THÁI ĐẦU VÀO PHASE 5

| Chức năng | Trạng thái | Bằng chứng |
|---|---|---|
| Cấu hình B2 qua env | PARTIAL | `application.yml` mục `backblaze.b2` dùng `${B2_*}` |
| S3Client / S3Presigner | PARTIAL | `config/BackblazeB2Config.java`: trả `null` nếu thiếu key (chế độ local). Chưa kiểm chứng kết nối B2 thật |
| Upload audio lên B2 | PARTIAL | `BackblazeB2Service.uploadAudio` và `uploadBytes`: nếu lỗi sẽ rơi xuống local mock (có thể âm thầm không đồng bộ) |
| Upload ảnh bìa | PARTIAL | `uploadCoverArt` tương tự |
| Đọc ID3 | PARTIAL | `service/Id3MetadataService.java` (chưa kiểm chứng với file thật) |
| Upload admin `POST /api/admin/songs/upload` | PARTIAL | `AdminSongController.uploadSong`: không validate định dạng, kích thước; trả `e.getMessage()` ra client |
| Cập nhật ảnh bìa admin | PARTIAL | `AdminSongController.updateSongCover` |
| Presigned URL | PARTIAL | `BackblazeB2Service.generatePresignedUrl` có TTL 2 giờ; có fallback trả URL gốc nếu lỗi |
| Stream local mock `/api/files/**` | PARTIAL | `SongController.streamMockFile`: trả 206 khi có Range, nhưng cắt 1MB mỗi lần, không trả 416, không kiểm tra path traversal |
| Path traversal | FAILED | `new File(mockStorageDir, path)` với `path` lấy từ URI không được chuẩn hóa. Cần kiểm chứng và sửa |
| Quyền truy cập file | MISSING | `/api/files/**` và `/api/songs/**` đang `permitAll` trong `SecurityConfig` |
| Endpoint download | MISSING | Không có endpoint `/api/songs/{id}/download` |
| Xử lý file không tồn tại | PARTIAL | `streamMockFile` trả 404; chưa có cho presigned URL |
| Ghi DB trong GET | FAILED | `SongController.syncFromBackblazeIfNeeded()` ghi DB khi GET `/api/songs` (đã ghi nhận ở Phase 4) |
| Test streaming | MISSING | Không có test |

## 5. CÁC TASK THỰC HIỆN

## TASK 5.1 — KIỂM CHỨNG CẤU HÌNH BACKBLAZE B2

### Mục tiêu
Xác nhận cấu hình B2 đúng, không có secret trong source, và biết rõ chế độ đang chạy (B2 thật hay local mock).

### Cách làm
1. Kiểm tra `application.yml`: endpoint, region, bucket, key đều là `${...}`.
2. Kiểm tra `.gitignore` chặn file chứa key.
3. Khởi động, đọc log `[Backblaze B2]` để biết đang ở chế độ nào.
4. Cấu hình bucket private. Không bật public listing.
5. Thử một lệnh list/put nhỏ bằng tool S3 trên bucket test (không dùng bucket production). Nếu không có key: `BLOCKED`.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T5-01 | Không có key trong source | Grep không thấy key |
| T5-02 | Khởi động với key thật | Log xác nhận kết nối |
| T5-03 | Thiếu key | Chạy mock local, không crash |

## TASK 5.2 — STORAGE KEY & CHUẨN HÓA TÊN FILE

### Mục tiêu
Mỗi file có `storage_key` duy nhất, không dùng tên file người dùng làm đường dẫn trực tiếp.

### Cách làm
1. Quy ước: `songs/{uuid}.{ext}` và `covers/{uuid}.{jpg|png}`.
2. Chuẩn hóa `ext` theo whitelist: `mp3`, `m4a`, `flac`, `wav`, `ogg`. Ảnh: `jpg`, `png`, `webp`.
3. Lưu `storage_key` vào DB. Hiện DB lưu `stream_url` đầy đủ; ghi rõ phương án: giữ `stream_url` để tương thích, bổ sung cột `storage_key` (migration `V5`, đề xuất kỹ thuật).
4. Không tin tên file từ client.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T5-04 | File tên `../../etc/passwd.mp3` | Storage key không chứa `..` |
| T5-05 | Ext không trong whitelist | 400 |

## TASK 5.3 — VALIDATE UPLOAD ADMIN

### Mục tiêu
Upload admin chỉ nhận file âm thanh và ảnh hợp lệ, giới hạn kích thước, trả lỗi rõ ràng.

### Cách làm
1. Giới hạn: `spring.servlet.multipart.max-file-size` hiện là 50MB (đã có trong `application.yml`). Giữ và ghi rõ.
2. Kiểm tra MIME và magic bytes của file audio, không chỉ đuôi file.
3. Ảnh bìa: whitelist `image/jpeg`, `image/png`, `image/webp`.
4. Thay `e.getMessage()` bằng thông báo chung, log chi tiết phía server (sửa `AdminSongController`).
5. Khi B2 upload lỗi: không âm thầm chuyển sang local mock trong môi trường production. Thêm cờ cấu hình (đề xuất) và trả lỗi rõ.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T5-06 | Upload MP3 hợp lệ bởi ADMIN | 200, có `song` |
| T5-07 | Upload bởi USER | 403 |
| T5-08 | Upload không có token | 401 |
| T5-09 | File `.exe` đổi tên `.mp3` | 400 |
| T5-10 | File vượt 50MB | 413 hoặc 400 |
| T5-11 | Lỗi B2 | Trả lỗi, không lộ stack trace |

## TASK 5.3B — METADATA BÀI HÁT

### Mục tiêu
Metadata của mỗi bài (tên, ca sĩ, album, thể loại, thời lượng, ảnh bìa) được backend quyết định theo thứ tự ưu tiên rõ ràng, lưu đúng vào các bảng ở Phase 4, có cơ chế sửa sau upload, và có dấu vết nguồn gốc dữ liệu.

### Nguyên tắc
- Backend là nguồn quyết định metadata. Flutter (`admin_screen.dart`, tự điền từ tên file) chỉ là gợi ý, không phải nguồn chính thức.
- Metadata không được làm hỏng upload: thiếu hoặc lỗi ID3 thì dùng giá trị dự phòng và ghi cảnh báo, không trả lỗi 500.
- Audio không bị thay đổi khi sửa metadata.

### Các trường metadata

| Trường | Bảng/cột đích (Phase 4) | Bắt buộc | Ghi chú |
|---|---|---|---|
| `title` | `songs.title` | Có | Tối đa 255 ký tự |
| `artist` | `artists.name` + `songs.artist_id` | Có | Find-or-create theo `name` |
| `album` | `albums.title` + `songs.album_id` | Có | Find-or-create theo `title` và `artist_id` |
| `genre` | `genres.name` + `songs.genre_id` | Có | Chỉ chọn từ danh sách đã có hoặc tạo mới theo quy tắc Phase 4 |
| `durationMs` | `songs.duration_ms` | Có | Lấy từ MP3 header; không đọc được thì ghi 0 và đánh dấu cảnh báo |
| `coverUrl` | `songs.cover_url` | Không | Có thể NULL |
| `format`, `fileSize` | `songs.format`, `songs.file_size` | Có | Lấy từ file upload |
| `metadataSource` | `songs.metadata_source` (đề xuất, V5) | Có | Giá trị: `ADMIN_INPUT`, `ID3V2`, `ID3V1`, `FILENAME`, `DEFAULT` |

### Thứ tự ưu tiên (áp dụng cho từng trường)
1. Giá trị admin gửi trong form upload hoặc khi sửa.
2. ID3v2 trong file MP3.
3. ID3v1 trong file MP3 (chỉ khi không có ID3v2).
4. Tên file theo dạng `Ca sĩ-Tên bài.mp3` (phần trước dấu `-` là artist, phần sau là title).
5. Giá trị mặc định: `title` = tên file không có đuôi; `artist` = `Unknown Artist`; `album` = `Single`; `genre` = giá trị mặc định do chủ dự án chốt (xem Decision Log).

Ghi `metadataSource` theo nguồn cao nhất đã dùng cho bài đó. Nếu admin gửi bất kỳ trường nào thì `metadataSource` = `ADMIN_INPUT`.

### Quy tắc ảnh bìa
1. Ảnh admin gửi lên (`cover`) ưu tiên hơn ảnh APIC trong ID3.
2. Whitelist MIME: `image/jpeg`, `image/png`, `image/webp`. Ngoài danh sách thì bỏ qua ảnh đó và ghi cảnh báo.
3. Giới hạn kích thước ảnh: 5MB (đề xuất kỹ thuật, khác với giới hạn 50MB của audio).
4. Ảnh lỗi hoặc không đọc được: `cover_url` = NULL, upload vẫn thành công.
5. Không lưu ảnh bìa dưới dạng binary trong PostgreSQL.

### Xử lý ID3 lỗi hoặc thiếu
- Lỗi đọc ID3: không trả 500. Ghi log `WARN` (không kèm nội dung file), dùng nguồn tiếp theo trong thứ tự ưu tiên.
- Bỏ khối `catch` nuốt lỗi hiện tại trong `Id3MetadataService` và thay bằng log có mức độ rõ ràng.
- Upload thành công nhưng metadata thuộc nguồn `FILENAME` hoặc `DEFAULT` thì admin cần được nhắc sửa (trả về cờ `needsReview = true` trong response).

### Sửa metadata sau upload
- Endpoint đề xuất: `PUT /api/admin/songs/{id}` (ADMIN).
- Body: các trường tùy chọn `title`, `artist`, `album`, `genre`. Trường không gửi thì giữ nguyên.
- Khi đổi `artist` hoặc `album` thì find-or-create lại và cập nhật `artist_id`, `album_id`. Album phải thuộc đúng artist.
- Cập nhật `metadataSource` = `ADMIN_INPUT` và ghi `updated_at`.
- Không thay đổi `stream_url`, `storage_key`, `duration_ms`.
- Nếu `id` không tồn tại: 404.

### Chuẩn hóa dữ liệu text
- `trim()`, gộp khoảng trắng liên tiếp, loại ký tự điều khiển (`\u0000`–`\u001F`).
- Chuỗi rỗng sau chuẩn hóa được coi là "không có giá trị" và chuyển sang nguồn tiếp theo.
- Giữ nguyên dấu tiếng Việt (UTF-8).

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T5-31 | MP3 có ID3v2 đủ title, artist, album, genre, ảnh APIC | 200; `metadataSource` = `ID3V2`; artist/album/genre gán đúng FK |
| T5-32 | MP3 không có tag, tên file `Sơn Tùng-Lạc trôi.mp3` | 200; artist = `Sơn Tùng`, title = `Lạc trôi`; `metadataSource` = `FILENAME` |
| T5-33 | MP3 không có tag, tên file không có `-` | 200; artist = `Unknown Artist`, album = `Single`; `needsReview` = true |
| T5-34 | Admin gửi `title` trong form, ID3 có title khác | Lưu giá trị admin gửi; `metadataSource` = `ADMIN_INPUT` |
| T5-35 | Ảnh `cover` gửi kèm, file MP3 có APIC | `cover_url` là ảnh admin gửi |
| T5-36 | Ảnh bìa là `image/gif` hoặc vượt 5MB | Bỏ qua ảnh; upload vẫn 200; `cover_url` = NULL hoặc lấy APIC |
| T5-37 | `PUT /api/admin/songs/{id}` đổi artist | `artist_id` đổi; `stream_url` không đổi |
| T5-38 | `PUT` bởi USER | 403 |
| T5-39 | `PUT` với id không tồn tại | 404 |
| T5-40 | Title chỉ có khoảng trắng hoặc ký tự điều khiển | Chuyển sang nguồn tiếp theo; không lưu chuỗi rỗng |

### Quyết định endpoint (Phase 5, áp dụng toàn bộ bộ tài liệu)
- Endpoint chuẩn phát nhạc: `GET /api/songs/{id}/stream`.
- Endpoint chuẩn tải nhạc: `GET /api/songs/{id}/download`.
- `/api/files/**` **bị bỏ**, không còn là endpoint công khai. Mọi file đi qua hai endpoint trên.
- **Xác thực stream (đã chốt):**
  1. Ưu tiên `Authorization: Bearer <JWT>` trong header.
  2. Khi thư viện phát nhạc không gắn được header (Flutter `player_controller.dart` đang dùng `Uri.parse(s.data)`), cho phép `?streamToken=<token>`.
  3. `streamToken` là token riêng, không phải JWT đăng nhập dài hạn: thời hạn ngắn (đề xuất 5 phút), chỉ có quyền stream đúng một `songId`, không dùng được cho API khác.
  4. Không ghi `streamToken` và không ghi query string có token vào log (cấu hình logging loại trừ `streamToken`).
  5. Cấp `streamToken` qua `GET /api/songs/{id}/stream-token` (USER/ADMIN, cần JWT). Client gọi endpoint này trước khi phát.
- Cần đổi `player_controller.dart` để lấy `streamToken` trước khi phát: đây là thay đổi Flutter ngoài phạm vi backend, ghi nhận như việc phía client.

## TASK 5.4 — CẤP URL TRUY CẬP / TẢI NHẠC

### Mục tiêu
Client nhận URL phát/tải có thời hạn, không lộ key B2.

### Cách làm
1. `GET /api/songs/{id}` trả `streamUrl` là presigned URL TTL 2 giờ (đã có, `generatePresignedUrl`). Giữ hành vi.
2. Không để presigned URL trong log.
3. Khi `s3Presigner == null` (mock): trả endpoint nội bộ `/api/songs/{id}/stream` thay vì URL file cục bộ trực tiếp. Đề xuất kỹ thuật thống nhất.
4. Nếu presign lỗi: trả lỗi 503 hoặc 500, không trả URL gốc của bucket private (hiện `generatePresignedUrl` trả URL gốc khi lỗi, cần sửa).
5. **Stream token (đã chốt):** `GET /api/songs/{id}/stream-token` (USER/ADMIN, cần JWT) trả `{ "streamToken", "expiresAt" }`.
   - Token là JWT riêng, `typ=stream`, `sub=userUuid`, `songId` trong claim, TTL 5 phút.
   - Chỉ chấp nhận ở `GET /api/songs/{id}/stream` và `GET /api/songs/{id}/download` với đúng `songId` trong claim.
   - Bị từ chối ở mọi endpoint khác (filter kiểm tra `typ`).
   - Không ghi token vào log, không đưa vào response lỗi.
6. Ưu tiên header `Authorization: Bearer <JWT>`. Chỉ dùng `?streamToken=` khi client không gắn được header (Flutter `player_controller.dart` hiện dùng `Uri.parse(s.data)`).

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T5-12 | Bài tồn tại | URL có chữ ký, hết hạn sau 2 giờ |
| T5-13 | Presign lỗi | Không trả URL bucket trần |
| T5-14 | Bài không tồn tại | 404 |
| T5-41 | `stream-token` của bài A gọi stream bài B | 401 hoặc 403 |
| T5-42 | `stream-token` hết hạn (sau 5 phút) | 401 |
| T5-43 | `stream-token` gọi `/api/admin/**` hoặc `/api/playlists/**` | 401 |
| T5-44 | Log server khi stream bằng `?streamToken=` | Không chứa chuỗi token |

## TASK 5.5 — STREAMING & HTTP RANGE (206 / 416)

### Mục tiêu
Endpoint stream hỗ trợ Range để tua nhạc, trả 206 đúng, trả 416 khi Range không hợp lệ.

### Cách làm
1. Chuẩn hóa endpoint: `GET /api/songs/{id}/stream` (kiểm tra quyền và tồn tại trước khi trả dữ liệu).
2. Nếu Range hợp lệ: trả 206, `Content-Range`, `Accept-Ranges: bytes`.
3. Nếu Range vượt kích thước: trả 416 với `Content-Range: bytes */{size}`.
4. Không cắt cứng 1MB như `streamMockFile` hiện tại trừ khi là chiến lược có chủ đích; ghi rõ kích thước chunk trong cấu hình.
5. Với B2 thật: stream qua presigned URL (client tự Range trực tiếp với B2) hoặc proxy qua backend có Range. Chọn một phương án, ghi trong Decision Log.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T5-15 | GET không Range | 200, `Accept-Ranges: bytes` |
| T5-16 | Range `bytes=0-1023` | 206, đúng độ dài |
| T5-17 | Range `bytes=999999999-` | 416 |
| T5-18 | Range sai cú pháp | 416 hoặc 400 theo chuẩn đã chốt |
| T5-19 | Tua giữa bài | 206 đúng offset |

## TASK 5.6 — KIỂM TRA QUYỀN & PATH TRAVERSAL CHO FILE

### Mục tiêu
Không đọc được file ngoài thư mục lưu trữ. Quyền truy cập file thống nhất với Role.

### Cách làm
1. Chuẩn hóa đường dẫn: `Path.normalize()`, kiểm tra kết quả nằm trong `mockStorageDir`.
2. Đổi `SecurityConfig`: bỏ `/api/files/**` khỏi `permitAll`. Endpoint file mock không còn là public route; mọi file đi qua `/api/songs/{id}/stream` và `/api/songs/{id}/download`.
3. `/api/songs/**` (danh mục, chi tiết) có thể công khai theo Phase 3. Stream và download yêu cầu `USER` hoặc `ADMIN` (JWT hoặc streamToken hợp lệ).
4. Path traversal: `songId` được map sang `stream_url`/storage key trong DB, không nhận đường dẫn từ client.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T5-20 | Gọi stream với `songId` không tồn tại hoặc chứa ký tự lạ (ví dụ `../../secret`) | 400 hoặc 404, không đọc được file |
| T5-21 | Stream không có token | 401 |
| T5-22 | Stream có token USER | 200/206 |
| T5-23 | Stream có token ADMIN | 200/206 |

## TASK 5.7 — FILE KHÔNG TỒN TẠI & LỖI STORAGE

### Mục tiêu
Trả lỗi rõ ràng khi file không có trong bucket hoặc local mock.

### Cách làm
1. Local mock: `file.exists()` false → 404 (đã có, giữ).
2. B2: `NoSuchKeyException` → 404; lỗi khác → 503.
3. Ghi log cảnh báo, không lộ đường dẫn nội bộ.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T5-24 | Bài có stream_url nhưng file bị xóa | 404 |
| T5-25 | B2 không phản hồi | 503 |

## TASK 5.8 — API DOWNLOAD

### Mục tiêu
`GET /api/songs/{id}/download` trả file đầy đủ với `Content-Disposition: attachment`, kiểm tra quyền.

### Cách làm
1. Yêu cầu đăng nhập (JWT hoặc streamToken đúng `songId`).
2. Tên file tải về sanitize, không chứa ký tự nguy hiểm.
3. Sau khi tải thành công, client gọi `POST /api/downloads` với `op=DOWNLOAD_SONG` (Phase 6, D-05 và D-12) để ghi metadata. Backend không nhận file nhạc từ client.
4. Không dùng lại logic stream Range cho download đầy đủ (hoặc hỗ trợ Range theo chuẩn, ghi rõ).

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T5-26 | Download bởi USER | 200, `attachment` |
| T5-27 | Download không token | 401 |
| T5-28 | Tên file có ký tự đặc biệt | Được sanitize |

## TASK 5.9 — XỬ LÝ GHI DB TRONG GET (GỠ SYNC B2 KHỎI LUỒNG ĐỌC)

### Mục tiêu
`GET /api/songs` không ghi DB. Đồng bộ file từ bucket chuyển sang endpoint quản trị hoặc job.

### Cách làm
1. Tách `syncFromBackblazeIfNeeded()` khỏi `SongController`.
2. `POST /api/admin/storage/sync` (ADMIN) CHƯA đưa vào contract chính thức (D-11). Chỉ bổ sung khi có yêu cầu từ chức năng hoặc giao diện Admin. Tạm thời không triển khai endpoint này.
3. Không tự động ghi khi người dùng chỉ đọc danh sách.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T5-29 | GET `/api/songs` không ghi DB | Số bản ghi không đổi |
| T5-30 | USER gọi `/api/admin/**` (ví dụ upload) | 403 |

## TASK 5.10 — TEST STORAGE & STREAMING

### Cách làm
1. Test unit `BackblazeB2Service` với S3 mock.
2. Test integration `SongStreamControllerTest` cho Range 206/416.
3. Test kiểm tra quyền và path traversal.
4. Kiểm thử HTTP thực tế: tải một đoạn Range và so sánh kích thước.

### DONE
```text
[ ] T5-01..T5-44 PASS (trừ mục BLOCKED do thiếu key B2 thật)
[ ] Có bằng chứng log, header response, và truy vấn DB
```

## 6. DONE CHECKLIST PHASE 5

```text
[ ] B2 cấu hình qua env, không secret trong source
[ ] Upload admin validate định dạng, kích thước
[ ] Metadata theo thứ tự ưu tiên (admin > ID3v2 > ID3v1 > tên file > mặc định), có `metadata_source`
[ ] Ảnh bìa validate MIME/kích thước; lỗi ảnh không làm hỏng upload
[ ] `PUT /api/admin/songs/{id}` sửa metadata, find-or-create artist/album/genre
[ ] Presigned URL không lộ bucket trần khi lỗi
[ ] Stream hỗ trợ Range 206 và 416
[ ] Path traversal bị chặn
[ ] Quyền file theo Role ADMIN/USER
[ ] File không tồn tại trả 404
[ ] Download có attachment và kiểm tra quyền
[ ] GET catalog không ghi DB
[ ] Không lưu binary vào PostgreSQL
[ ] Test T5-01..T5-44 có bằng chứng
```

## 7. ĐIỀU KIỆN PHASE 5 DONE

- Có thể tải và phát file audio hợp lệ qua Backend.
- Hỗ trợ tua nhạc (Range) đúng chuẩn.
- Kiểm soát quyền truy cập file.
- Nếu thiếu B2 thật: ghi `[BLOCKED]` cho phần B2 và kiểm chứng phần local mock.

## 8. DEPENDENCY

- Phụ thuộc: Phase 2, 3, 4.
- Là nền cho: Phase 6 (download/history liên quan), Phase 7 (kiểm thử streaming).

## 9. STOP RULE

Sau khi Phase 5 DONE và người dùng xác nhận, DỪNG.

Chỉ bắt đầu Phase 6 khi người dùng ghi rõ: `PHASE 5 DONE`.

## 10. KẾT QUẢ THỰC HIỆN 30/11/2026

**PARTIAL / BLOCKED, chưa DONE.** [Báo cáo Phase5](../REPORT/PHASE-5-MEDIA-STORAGE-STREAMING.md) có task5.1–5.10 gồm5.3B và T5-01..44.

- Local storage explicit B2_LOCAL_ENABLED, không B2-error fallback. Key UUID/whitelist/MIME/signature và đường dẫn local containment. B2 thật/private BLOCKED thiếu credentials/bucket test; không dùng client!=null làm evidence.
- StreamToken typ=stream/sub=uuid/songId/TTL300s; query token chỉ stream đúng bài, không download/API khác. Download access JWT trong khi C-08 còn mở; không tự áp nhánh tài liệu cho streamToken download.
- Local stream200/206/416, single-range, không cap1MiB; download attachment toàn file. /files đóng, matcher media trước public songs.
- Audio/admin lỗi chung, không raw exception. Upload/cover **503 trước ghi object** vì catalog/schema/policy metadata/ảnh/compensation chưa có; chưa metadataSource/FK/PUT. Không tự default Pop/5MiB hoặc tạo migration khi chưa history.
- C-08 proxy/presign distribution và C-15 policy vẫn NEED DECISION; B2/DB runtime NOT TESTED. Catalog GET không ghi, không admin storage sync, không download metadata Phase6.
- Build package PASS46 tests0 failures/errors/skipped sau sửa một lỗi Range phát hiện trong test. Local/unit/MVC không chứng minh B2/PostgreSQL/server HTTP thật. Không sửa Flutter/commit/push/migration cũ.

DỪNG tại Phase5, không triển khai Phase6.
