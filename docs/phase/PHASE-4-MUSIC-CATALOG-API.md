# PHASE 4 — MUSIC DATABASE & CATALOG API

## 🎯 Mục tiêu Phase 4

Xây dựng kho dữ liệu âm nhạc trực tuyến trên PostgreSQL: bảng `songs`, `artists`, `albums`, `genres` theo quan hệ ERD trong BTL; API danh sách, chi tiết, album, nghệ sĩ, thể loại, tìm kiếm, trending, new releases; pagination, sorting, filtering; seed dữ liệu Development/Test.

Phụ thuộc: Phase 2 DONE, Phase 3 DONE (kiểm tra quyền ADMIN cho API quản trị catalog).

## 1. NGUYÊN TẮC TRIỂN KHAI

- Mọi thay đổi schema bằng Flyway migration mới (`V4`, `V5`, ...). Không sửa `V1`.
- Bảng `songs` hiện có (V1) được giữ và mở rộng, không tạo bảng trùng tên với cấu trúc khác.
- Quan hệ theo ERD BTL: `artists (1)–(N) albums`, `albums` và `genres` liên kết với `songs` qua `artistId`, `albumId`, `genreId`.
- Không tạo Entity/Repository/Service trùng lặp với code đã có (`model/Song.java`, `repository/SongRepository.java`, `controller/SongController.java`). Phải mở rộng, không tạo lại.
- Hai Role `ADMIN` và `USER` được giữ nguyên. Chỉ `ADMIN` được ghi catalog (create/update/delete). `USER` và khách chỉ đọc.
- Không tự thêm thuộc tính ngoài ERD. Đề xuất kỹ thuật phải ghi rõ.

## 2. ĐIỀU KIỆN BẮT ĐẦU

- Phase 2 và Phase 3 DONE.
- Đã đọc ERD BTL mục 4.2.4 (Bảng 4.4, 4.37–4.40).
- Đã chốt D-01 (kiểu ID). Nếu chưa chốt: Task 4.1 BLOCKED.
- Có PostgreSQL dev chạy được.

## 3. PHẠM VI PHASE 4

### CHỈ LÀM
- Schema và Entity `artists`, `albums`, `genres`, mở rộng `songs`.
- API catalog đọc: songs, song detail, artists, albums, genres, search, trending, new-releases.
- Pagination, sorting, filtering.
- Seed dữ liệu mẫu cho dev/test (từ `mock_backend.py`, qua migration hoặc seeder có kiểm soát).

### KHÔNG ĐƯỢC LÀM
- Stream file, Range, B2 presigned URL (Phase 5). Phase 4 chỉ trả `streamUrl` đã lưu; không tạo endpoint phát nhạc.
- Playlist, Favorites, History (Phase 6).
- Đồng bộ batch (Phase 7).
- Flutter.

## 4. TRẠNG THÁI ĐẦU VÀO PHASE 4

| Hạng mục | Trạng thái | Bằng chứng |
|---|---|---|
| Bảng `songs` | PARTIAL | V1 có `id, title, artist, album, genre, stream_url, cover_url, duration_ms, file_size, format, uploaded_by, created_at`. Chưa có `artist_id`, `album_id`, `genre_id`, `play_count`, `updated_at` theo ERD |
| Entity `Song` | PARTIAL | `model/Song.java`: `artist`, `album`, `genre` là String, không có quan hệ JPA |
| `SongRepository` | PARTIAL | `findAllByOrderByCreatedAtDesc` |
| `GET /api/songs` | PARTIAL | `SongController.getAllSongs`: không phân trang, không lọc, không tìm kiếm. Gọi `syncFromBackblazeIfNeeded()` trong GET (side effect, cần tách) |
| `GET /api/songs/{id}` | PARTIAL | `SongController.getSongById` trả Song, chưa có DTO |
| Bảng `artists` | MISSING | Không có migration |
| Bảng `albums` | MISSING | Không có migration |
| Bảng `genres` | MISSING | Không có migration |
| Artists API | MISSING | Không có controller |
| Albums API | MISSING | Không có controller |
| Genres API | MISSING | Không có controller |
| Search API | MISSING | Không có endpoint |
| Trending API | MISSING | Không có `play_count` và endpoint |
| New Releases API | MISSING | Không có endpoint (có `created_at` trong songs) |
| Pagination / Sorting / Filtering | MISSING | Chưa có |
| Seed dữ liệu mẫu | MISSING | `mock_backend.py` có 3 bài `SoundHelix Cloud Track 1–3` (id 900001–900003), không có migration seed |
| Admin upload | PARTIAL | `AdminSongController` (Phase 5 xử lý sâu hơn) |

Ghi chú: `SongController.syncFromBackblazeIfNeeded()` tự động thêm bài từ bucket B2 vào DB khi có key thật. Đây là hành vi ghi DB trong luồng GET, cần ghi nhận rủi ro và chuyển sang job/endpoint Admin ở Phase 5.

## 5. DỮ LIỆU MẪU TRONG PROJECT (`mock_backend.py`)

### 5.1 Vị trí và cấu trúc
- File: `mock_backend.py` ở thư mục gốc repository (`D:\Code Full\DACN_CNPM_N05\WaveBox\mock_backend.py`).
- Biến `SONGS` là danh sách 3 dict, mỗi bài có: `id`, `title`, `artist`, `album`, `genre`, `streamUrl`, `coverUrl`, `durationMs`, `format`.
- File có dữ liệu `USERS` (tài khoản mẫu). **Không được import tài khoản từ mock vào PostgreSQL.** Trước khi thực hiện Phase 4, cần đọc lại file để xác nhận cấu trúc và các tài khoản mật khẩu cố định nếu có (chưa xác minh trong bước tạo tài liệu này).

### 5.2 Quy tắc ánh xạ

| Trường mock | Bảng/cột PostgreSQL | Quy tắc |
|---|---|---|
| `title` | `songs.title` | Trực tiếp |
| `artist` | `artists.name` + `songs.artist_id` | Tạo artist nếu chưa có (UNIQUE theo `name`) |
| `album` | `albums.title` + `songs.album_id` | Tạo album nếu chưa có, gắn `artist_id` |
| `genre` | `genres.name` + `songs.genre_id` | Tạo genre nếu chưa có (UNIQUE theo `name`) |
| `streamUrl` | `songs.stream_url` | Trực tiếp. Chỉ là URL demo SoundHelix, ghi nhận là dữ liệu test |
| `coverUrl` | `songs.cover_url` | Trực tiếp (hiện `null`) |
| `durationMs` | `songs.duration_ms` | Trực tiếp |
| `format` | `songs.format` | Trực tiếp |
| `id` (900001..) | Không dùng làm PK | PK do IDENTITY sinh. Lưu `legacy_mock_id` nếu cần idempotent import (đề xuất kỹ thuật) |

### 5.3 Import an toàn, không trùng lặp
- Seed bằng Flyway migration có điều kiện (`INSERT ... ON CONFLICT DO NOTHING`) hoặc seeder Java chạy khi profile `dev`/`test`. Không chạy trên production.
- UNIQUE trên `artists.name`, `genres.name`, `songs.stream_url` (hoặc `legacy_mock_id`) để tránh trùng khi chạy lại.
- Không xóa dữ liệu có sẵn. Không TRUNCATE.

### 5.4 Cách xác minh sau import
- `SELECT count(*) FROM songs WHERE legacy_mock_id BETWEEN 900001 AND 900003` = 3.
- Mỗi song có `artist_id`, `album_id`, `genre_id` không NULL.
- Chạy lại seed lần 2: số lượng không đổi.

### 5.5 Xử lý lỗi
- Nếu seed lỗi, rollback transaction, ghi log, không để DB ở trạng thái nửa vời.

## 6. CÁC TASK THỰC HIỆN

## TASK 4.1 — SCHEMA CATALOG THEO ERD (MIGRATION V4)

### Mục tiêu
Tạo `artists`, `albums`, `genres` và mở rộng `songs` theo ERD, không sửa V1.

### Cách làm
1. Chốt D-01 trước (kiểu ID). Đề xuất `BIGINT IDENTITY`.
2. Tạo `V4__catalog_schema.sql`:
   - `artists (id PK, name UNIQUE NOT NULL, cover_url, bio)`.
   - `genres (id PK, name UNIQUE NOT NULL, cover_url)`.
   - `albums (id PK, title NOT NULL, artist_id FK → artists.id, artist_name, cover_url, release_year)`.
   - `ALTER TABLE songs ADD COLUMN artist_id, album_id, genre_id` (FK, NULL cho dữ liệu cũ), `play_count BIGINT DEFAULT 0`, `updated_at BIGINT DEFAULT 0`, `legacy_mock_id BIGINT UNIQUE NULL` (đề xuất kỹ thuật).
3. Không xóa cột `artist`, `album`, `genre` (String) của V1 để giữ tương thích. Ghi rõ là cột cũ, sẽ đồng bộ bằng backfill.

### Ràng buộc ERD
- `albums.artistId → artists.id`.
- `songs.artistId → artists.id`, `songs.albumId → albums.id`, `songs.genreId → genres.id`.
- Các FK cho phép NULL với dữ liệu cũ, ghi rõ trong migration.

### DONE
```text
[ ] V4 chạy SUCCESS trên DB trống và DB đã có V1..V3
[ ] Không sửa V1..V3
[ ] Hibernate validate PASS với Entity mới
```

## TASK 4.2 — ENTITY, DTO, REPOSITORY, SERVICE CATALOG

### Mục tiêu
Tạo Entity, DTO, Repository, Service cho Artist, Album, Genre, Song mở rộng; không trùng với `model/Song.java` hiện có.

### Cách làm
1. Mở rộng `model/Song.java`: thêm quan hệ `@ManyToOne` tới `Artist`, `Album`, `Genre`. Giữ các trường String cũ để tương thích giai đoạn chuyển đổi.
2. Tạo `Artist`, `Album`, `Genre` entity và repository tương ứng.
3. DTO: `SongResponse`, `SongDetailResponse`, `ArtistResponse`, `AlbumResponse`, `GenreResponse`, `PageResponse<T>`.
4. Service: `CatalogService` (đọc). Mapping DTO bắt buộc, không trả Entity trực tiếp.
5. Không đưa logic `syncFromBackblazeIfNeeded` vào service catalog đọc (xử lý ở Phase 5).

### DONE
```text
[ ] Không có Entity trùng lặp
[ ] Không trả Entity thô ra API
```

## TASK 4.3 — SONG API: LIST, DETAIL, PAGINATION, SORT, FILTER

### Mục tiêu
`GET /api/songs` có phân trang, sắp xếp, lọc; `GET /api/songs/{songId}` trả chi tiết.

### Cách làm
1. `GET /api/songs?search=&genre=&artistId=&albumId=&page=0&size=20&sort=createdAt&order=desc`.
2. Giới hạn `size` tối đa 100 để tránh tải quá lớn.
3. Tách `syncFromBackblazeIfNeeded()` ra khỏi GET, chuyển sang Phase 5. Trong Phase 4 chỉ đọc DB.
4. `GET /api/songs/{songId}` trả 404 khi không tồn tại (đã có, giữ hành vi).
5. Hình thức response: BTL ghi nhận "trả về mảng JSON hoặc đối tượng có khóa content khi phân trang". Chọn một dạng thống nhất theo API Contract (D-07 Phase 1) và ghi rõ.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T4-01 | Danh sách mặc định | 200, có phân trang |
| T4-02 | size > 100 | Bị giới hạn hoặc 400 |
| T4-03 | Filter theo genre | Chỉ trả bài đúng thể loại |
| T4-04 | Chi tiết bài tồn tại | 200 |
| T4-05 | Chi tiết bài không tồn tại | 404 |
| T4-06 | GET không ghi vào DB | Số bản ghi không đổi |

## TASK 4.4 — ARTISTS & ALBUMS API

### Mục tiêu
`GET /api/artists`, `GET /api/artists/{id}` (kèm album và tác phẩm tiêu biểu), `GET /api/albums`, `GET /api/albums/{id}` (kèm danh sách bài).

### Cách làm
1. Lọc album theo `artistId`, `releaseYear`; có phân trang.
2. Chi tiết artist trả album liên quan.
3. Chi tiết album trả danh sách bài thuộc album.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T4-07 | Artist tồn tại | 200, có album |
| T4-08 | Album theo artistId | Đúng artist |
| T4-09 | Album không tồn tại | 404 |

## TASK 4.5 — GENRES API

### Mục tiêu
`GET /api/genres` trả danh sách thể loại (Pop, Ballad, Indie, EDM, Rock, Lo-Fi theo BTL) để Flutter lưu vào bảng `genres` cục bộ.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T4-10 | Danh sách không trùng tên | Không có tên trùng |

## TASK 4.6 — SEARCH API

### Mục tiêu
`GET /api/search?q=&type=song|artist|album` tìm toàn văn trên server.

### Cách làm
1. Tìm theo `LIKE` không phân biệt hoa thường trên `songs.title`, `artists.name`, `albums.title`.
2. Tham số `type` giới hạn 3 giá trị; giá trị khác trả 400.
3. Giới hạn số kết quả.
4. Không dùng nối chuỗi SQL. Dùng Spring Data/JPQL có tham số.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T4-11 | Tìm theo tên bài | Có kết quả đúng |
| T4-12 | type không hợp lệ | 400 |
| T4-13 | Ký tự đặc biệt `%`, `'` | Không lỗi SQL, không injection |

## TASK 4.7 — TRENDING & NEW RELEASES

### Mục tiêu
- `GET /api/songs/trending`: sắp xếp theo `play_count` giảm dần.
- `GET /api/songs/new-releases`: sắp xếp theo `created_at` giảm dần.

### Cách làm
1. **Nguồn `play_count` (đã thống nhất):** Phase 4 chỉ đọc cột này. Cột chỉ tăng khi `POST /api/history` (Phase 6) ghi một lượt nghe, trong cùng transaction với insert history. Sự kiện đồng bộ `PUSH_HISTORY` của `POST /api/sync` (Phase 7) cũng đi qua cùng service và tăng đúng một lần (idempotent theo `operationId`).
2. `GET /api/songs/trending` và `GET /api/songs/new-releases` là công khai, không cần JWT.
3. Giới hạn số kết quả: mặc định 20, tối đa 50, cùng quy ước phân trang với Phase 6.
4. Trending có thể trả về `play_count` trong DTO để Flutter hiển thị; không trả dữ liệu của user nào.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T4-14 | Trending giảm dần | Đúng thứ tự play_count |
| T4-15 | New releases giảm dần | Đúng thứ tự created_at |
| T4-19 | Ghi một lượt history | `play_count` tăng đúng 1 |
| T4-20 | Gửi lại cùng `operationId` (sync) | `play_count` không tăng thêm |

## TASK 4.8 — SEED DỮ LIỆU MẪU DEV/TEST

### Mục tiêu
Có 3 bài mẫu từ `mock_backend.py` trong DB dev/test, không có tài khoản mật khẩu cố định.

### Cách làm
1. Viết seed theo mục 5.2–5.5.
2. Chỉ chạy ở profile `dev`/`test`, không ở production.
3. Không import `USERS` từ mock.
4. Không dùng `streamUrl` SoundHelix cho môi trường production (ghi cảnh báo trong README).

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T4-16 | Seed lần 1 | 3 bài, 1 artist (T. Schürger), 1 album (WaveBox Cloud), 3 genre (Pop, EDM, Acoustic) | 
| T4-17 | Seed lần 2 | Không tăng số bản ghi |
| T4-18 | Quan hệ FK | Mọi bài có artist/album/genre hợp lệ |

## TASK 4.9 — KIỂM THỬ CATALOG

### Cách làm
1. Test tự động: repository, service, controller (MockMvc).
2. Test phân quyền: `USER`/khách đọc được; `ADMIN` ghi được (nếu có API ghi catalog); user thường bị 403 khi ghi.
3. Kiểm tra trên PostgreSQL thật.

### DONE
```text
[ ] T4-01..T4-20 PASS, có bằng chứng
[ ] Flutter lấy được danh sách và chi tiết bài qua API (kiểm thử ở Phase 7)
```

## 7. DONE CHECKLIST PHASE 4

```text
[ ] TASK 4.1 — Schema V4 chạy được
[ ] TASK 4.2 — Entity/DTO/Repository/Service không trùng
[ ] TASK 4.3 — Songs list/detail có phân trang, lọc, sắp xếp
[ ] TASK 4.4 — Artists và Albums API
[ ] TASK 4.5 — Genres API
[ ] TASK 4.6 — Search API an toàn
[ ] TASK 4.7 — Trending và New Releases
[ ] TASK 4.8 — Seed dev/test không có tài khoản mật khẩu cố định
[ ] TASK 4.9 — Test T4-01..T4-20 PASS
[ ] GET không ghi DB
[ ] Không triển khai Stream/Playlist
```

## 8. ĐIỀU KIỆN PHASE 4 DONE

- Catalog API trả đúng dữ liệu từ PostgreSQL.
- Quan hệ artists/albums/genres/songs khớp ERD.
- Có bằng chứng test và truy vấn DB.
- Không tuyên bố DONE khi chưa test runtime.

## 9. DEPENDENCY

- Phụ thuộc: Phase 2, Phase 3.
- Là nền cho: Phase 5 (songs có `stream_url`), Phase 6 (favorites, history tham chiếu `songs.id`), Phase 7.

## 10. STOP RULE

Sau khi Phase 4 DONE và người dùng xác nhận, DỪNG.

Chỉ bắt đầu Phase 5 khi người dùng ghi rõ: `PHASE 4 DONE`.

## 11. KẾT QUẢ THỰC HIỆN 30/11/2026

**PARTIAL / BLOCKED — chưa DONE.** [Báo cáo Phase4](../REPORT/PHASE-4-MUSIC-CATALOG-API.md) ghi đầy đủ task4.1–4.9/T4-01..20, thay đổi và bằng chứng.

- Phase2–3 vẫn PARTIAL; env DB runtime/test thiếu, chưa thể kiểm schema/Flyway history, không tạo version migration giả định.
- Phần tương thích V1 đã làm: CatalogService readOnly, SongResponse/PageResponse, mở rộng repository hiện hữu, GET songs paging/sort allow-list/search/genre/detail404 và new-releases.
- Catalog GET chỉ đọc, bỏ sync B2 và presign; không admin/storage/sync D-11. Streaming /files giữ nguyên. Không sửa User/Song/schema/Role/Flutter.
- artists/albums/genres, FK/filter quan hệ/backfill, play_count/trending và seed BLOCKED; không query legacy_mock_id hoặc cột chưa có. artistId/albumId hợp lệ503, sai400, không giả vờ đã filter.
- Đã đọc lại SONGS mock:3 bài/1 artist/1 album/3 genre; không import USERS, không chạy seed production. Strategy chống trùng cần schema/constraint đã kiểm.
- T4-19 **DEFERRED Phase6**, T4-20 **DEFERRED Phase7** theo yêu cầu hiện tại; không triển khai history/sync trong Phase4. Các checklist phía trên không được hiểu là cần làm sớm Phase6/7.
- Unit/MVC phần đã triển khai và regression PASS; PostgreSQL/schema/FK/seed/Flutter NOT TESTED. Không đánh toàn bộ T4-01..18 PASS bằng mock.

DỪNG tại Phase4, không triển khai Phase5.
