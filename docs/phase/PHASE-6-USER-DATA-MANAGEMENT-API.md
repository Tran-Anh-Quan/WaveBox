# PHASE 6 — USER DATA MANAGEMENT API (PLAYLISTS, FAVORITES, HISTORY, DOWNLOADS)

## 🎯 Mục tiêu Phase 6

Xây dựng API dữ liệu cá nhân của người dùng trên PostgreSQL theo ERD BTL: `playlists`, `playlist_songs`, `favorites`, `history`, và `downloads` (theo D-05). Mọi dữ liệu thuộc về một `USER` và được kiểm tra ownership nghiêm ngặt.

Phụ thuộc: Phase 2, 3, 4, 5 DONE.

## 1. NGUYÊN TẮC TRIỂN KHAI

- Mọi API trong Phase này yêu cầu JWT. Không có endpoint nào trả dữ liệu cá nhân cho khách.
- Ownership: mọi truy vấn lấy `user_id` từ JWT (principal), không nhận `userId` từ client. Mọi thao tác đọc/sửa/xóa phải có điều kiện `user_id = :currentUser`.
- Khi tài nguyên tồn tại nhưng thuộc user khác: trả 404 (không lộ sự tồn tại), không trả 403.
- Hai Role `ADMIN` / `USER`: `ADMIN` không được đọc dữ liệu cá nhân của `USER` qua API người dùng. Nếu cần quản trị dữ liệu, dùng API `/api/admin/**` riêng (ngoài phạm vi Phase này, ghi nhận là đề xuất).
- Mọi thay đổi schema bằng Flyway mới, không sửa V1–V5.
- Không tự chuyển sang Firebase/Firestore.

## 2. ĐIỀU KIỆN BẮT ĐẦU

- Phase 2, 3, 4, 5 DONE.
- Đã chốt: D-03 (`fav BOOLEAN`, `PRIMARY KEY (user_id, song_id)`), D-12 (downloads dùng `POST` với `op`), D-04 (giới hạn lịch sử **500 bản ghi/user**, phân trang mặc định 20, tối đa 50 mỗi trang), D-05 (**Phương án A**: backend lưu metadata download, không lưu file nhạc).
- Nếu chưa chốt: các Task liên quan BLOCKED.

## 3. PHẠM VI PHASE 6

### CHỈ LÀM
- Playlists CRUD và quản lý bài trong playlist.
- Favorites thêm, bỏ, liệt kê.
- History ghi nhận lượt nghe và liệt kê.
- Downloads (metadata tải về) theo D-05.
- Profile liên quan đến dữ liệu cá nhân đã thuộc Phase 3.

### KHÔNG ĐƯỢC LÀM
- Batch sync `POST /api/sync` (Phase 7). Phase 6 chỉ làm endpoint chuyên biệt.
- Đồng bộ với Firestore.
- Thay đổi Flutter.

## 4. TRẠNG THÁI ĐẦU VÀO PHASE 6

| Chức năng | Trạng thái | Bằng chứng |
|---|---|---|
| Bảng `playlists` | MISSING | Không có migration |
| Bảng `playlist_songs` | MISSING | Không có migration |
| Bảng `favorites` | MISSING | Không có migration |
| Bảng `history` | MISSING | Không có migration |
| Bảng `downloads` | MISSING | Không có migration (phạm vi chờ D-05) |
| Playlist API `/api/playlists/**` | MISSING | Không có controller |
| Favorites API `/api/favorites/**` | MISSING | Không có controller |
| History API `/api/history/**` | MISSING | Không có controller |
| Downloads API `/api/downloads/**` | MISSING | Không có controller, Flutter có gọi |
| Ownership check | MISSING | Chưa có cơ chế |
| Test dữ liệu cá nhân | MISSING | Không có test |

## 5. ERD ÁP DỤNG (BTL, MỤC 4.2.4, BẢNG 4.32–4.35, 4.41)

Các cấu trúc sau được lấy từ BTL. Phần đánh dấu **[ĐỀ XUẤT]** là bổ sung kỹ thuật, không có trong BTL.

### 5.1 `playlists` (BTL Bảng 4.32)
- Trường ERD: `id` (PK), `name`, `localId` (khóa đồng bộ cục bộ), `uuid`, `createdAt`, `updatedAt`, `coverUrl`, `userId` (theo quan hệ User–Playlist).
- Ánh xạ PostgreSQL: `id BIGINT IDENTITY`, `user_id BIGINT NOT NULL FK → users.id`, `uuid UNIQUE`, `local_id`, `name`, `cover_url`, `created_at`, `updated_at`.
- **[ĐỀ XUẤT]** `UNIQUE (user_id, local_id)` để chống trùng khi đồng bộ.

### 5.2 `playlist_songs` (BTL Bảng 4.33)
- Quan hệ N–N giữa `playlists` và `songs`.
- Ánh xạ: `playlist_id FK`, `song_id FK → songs.id`, `position`, `added_at`.
- **[ĐỀ XUẤT]** `PRIMARY KEY (playlist_id, song_id)` hoặc `UNIQUE (playlist_id, song_id)`. Cần chốt theo ERD (nếu bài có thể lặp trong playlist thì dùng `id` riêng).
- Quy tắc: xóa playlist thì xóa `playlist_songs` (ON DELETE CASCADE).

### 5.3 `favorites` (BTL Bảng 4.34)
- ERD ghi `songId` làm PK đơn. Theo D-03 (đã chốt): dùng `PRIMARY KEY (user_id, song_id)` và cột `fav BOOLEAN NOT NULL`.
- `fav=true` đánh dấu yêu thích; `fav=false` bỏ đánh dấu (giữ dòng, không xóa). Trạng thái lưu theo cặp user–song, không đặt trên bảng `songs`.
- FK: `user_id → users.id`, `song_id → songs.id` ON DELETE CASCADE.

### 5.4 `history` (BTL Bảng 4.35)
- ERD: lưu lượt nghe. Giới hạn số bản ghi: đã chốt D-04 là 500 bản ghi/user (BTL ghi 100 ở mô tả bảng, 500 ở luồng đồng bộ).
- Ánh xạ: `id BIGINT IDENTITY`, `user_id FK`, `song_id FK`, `played_at`, `duration_played_ms`.
- Giới hạn (D-04 đã chốt): giữ tối đa **500 bản ghi gần nhất** cho mỗi user. Sau khi insert, xóa các bản ghi cũ hơn 500 dòng gần nhất trong cùng transaction.
- Phân trang: `GET /api/history?page=0&size=20`. Mặc định `size=20`, tối đa `size=50`, vượt quá thì trả 400 hoặc giới hạn về 50 (chốt trong API Contract). Sắp xếp `played_at` giảm dần.

### 5.5 `downloads` (BTL Bảng 4.41)
- ERD mô tả là dữ liệu cục bộ: `songId` (PK), `filePath`, `fileSize`, `format`, `status`, `downloadedAt`.
- **D-05 và D-12 (đã chốt):** Flutter gọi `POST /api/downloads` với `op`. Backend lưu metadata lượt tải theo từng cặp User–Song. File nhạc được tải và lưu offline trên thiết bị, **không upload file nhạc lên Backend**.
- Bảng `downloads` chỉ có: `user_id`, `song_id`, `status`, `downloaded_at`, PK `(user_id, song_id)`. Không có `file_path`, `file_size` cục bộ.

## 6. CÁC TASK THỰC HIỆN

## TASK 6.1 — MIGRATION V6 CHO USER DATA

### Mục tiêu
Tạo bảng `playlists`, `playlist_songs`, `favorites`, `history`, và `downloads` theo ERD và các quyết định đã chốt (D-02, D-03, D-04, D-05, D-12).

### Cách làm
1. Các quyết định D-03, D-04, D-05, D-12 đã chốt; không cần chờ.
2. Tạo `V6__user_data_tables.sql` (additive).
3. Bảo đảm FK `ON DELETE CASCADE` khi xóa user hoặc song (ghi rõ hành vi khi xóa song có trong playlist).
4. Index: `(user_id, updated_at)` cho playlists; `(user_id, played_at)` cho history.

### DONE
```text
[ ] V6 SUCCESS trên DB trống và DB đã có V1..V5
[ ] Không sửa V1..V5
[ ] Hibernate validate PASS
```

## TASK 6.2 — PLAYLIST API

### Mục tiêu
CRUD playlist và quản lý bài trong playlist, chỉ trên dữ liệu của chính user.

### Endpoint
| Method | Path | Quyền | Mô tả |
|---|---|---|---|
| GET | `/api/playlists` | USER, ADMIN (dữ liệu của chính mình) | Liệt kê, sắp xếp `updatedAt` giảm dần |
| POST | `/api/playlists` | USER, ADMIN | Tạo, body `localId`, `name`; trả playlist kèm `uuid` |
| GET | `/api/playlists/{playlistKey}` | Chủ sở hữu | Chi tiết kèm bài và ảnh bìa |
| PUT | `/api/playlists/{playlistKey}` | Chủ sở hữu | Đổi tên, ảnh bìa |
| DELETE | `/api/playlists/{playlistKey}` | Chủ sở hữu | Xóa, cascade `playlist_songs` (theo `sync_service.dart`, `DELETE_PLAYLIST` gọi endpoint này) |
| POST | `/api/playlists/{playlistKey}/songs` | Chủ sở hữu | Body `{ "songId" }`, thêm bài, kiểm tra `songId` tồn tại (theo `sync_service.dart`) |
| DELETE | `/api/playlists/{playlistKey}/songs/{songId}` | Chủ sở hữu | Bỏ bài (theo `sync_service.dart`) |

`{playlistKey}` là `playlistUuid` (Flutter gửi `playlistUuid`; khi thiếu thì dùng id server). Đây là căn cứ từ `sync_service.dart` dòng 91–93, thay cho mẫu `{playlistId}` cũ.

Ghi chú: thao tác thêm bài đi qua `POST /api/playlists/{playlistKey}/songs` (không phải `/songs/{songId}`), vì đó là dạng Flutter đang gọi.

### Quy tắc
- `localId` chống trùng khi POST lại (idempotent theo `(user_id, local_id)`). Trả lại playlist đã có, không tạo trùng.
- Thêm bài đã có trong playlist: không tạo dòng trùng, trả 200 hoặc 409 (chốt trong API Contract).
- Playlist không thuộc user: 404.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T6-01 | USER tạo playlist | 201, có uuid |
| T6-02 | POST lại cùng `localId` | Không tạo trùng |
| T6-03 | USER A đọc playlist của B | 404 |
| T6-04 | USER A sửa playlist của B | 404, dữ liệu B không đổi |
| T6-05 | Thêm `songId` không tồn tại | 404 hoặc 400 |
| T6-06 | Thêm bài đã có | Không tạo dòng trùng |
| T6-07 | Xóa playlist | `playlist_songs` bị xóa theo |
| T6-08 | Không token | 401 |

## TASK 6.3 — FAVORITES API

### Endpoint
| Method | Path | Quyền | Mô tả |
|---|---|---|---|
| GET | `/api/favorites` | Đã đăng nhập | Danh sách bài có `fav=true` của chính user (trả mảng, khớp `restoreFromCloud`) |
| POST | `/api/favorites` | Đã đăng nhập | Body `{ "songId", "fav" }`. Upsert theo `(user_id, song_id)`, idempotent (khớp `sync_service.dart` gọi `POST /api/favorites`) |

Ghi chú: chuẩn là `POST /api/favorites` với `fav` (D-03), đúng theo `sync_service.dart`. Không hỗ trợ `DELETE /api/favorites/{songId}`.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T6-09 | Thêm yêu thích hai lần | Chỉ một dòng (`PK (user_id, song_id)`) |
| T6-10 | `POST /api/favorites` với `fav=false` cho bài đang thích | Dòng vẫn tồn tại với `fav=false`; bài không còn trong `GET /api/favorites` |
| T6-11 | User A xem favorites của B | Không có dữ liệu của B |
| T6-12 | Hai user cùng thích một bài | Hai dòng, không xung đột |
| T6-26 | Gửi `fav=false` cho bài chưa từng có dòng | Không lỗi; tạo dòng `fav=false` hoặc không tạo, nhưng `GET` không trả bài đó |
| T6-27 | Gọi `DELETE /api/favorites/{songId}` | 405 hoặc 404 (không hỗ trợ DELETE) |
| T6-28 | Sau khi `fav=false`, `restoreFromCloud` (GET) không khôi phục bài đó | Bài không xuất hiện |

## TASK 6.4 — HISTORY API

### Endpoint
| Method | Path | Quyền | Mô tả |
|---|---|---|---|
| GET | `/api/history` | Đã đăng nhập | Lịch sử của chính user, mới nhất trước |
| POST | `/api/history` | Đã đăng nhập | Ghi một lượt nghe |
| DELETE | `/api/history` | Đã đăng nhập | Xóa toàn bộ lịch sử của chính user |

### Quy tắc
- Mỗi lượt nghe ghi một dòng. Sau khi ghi, cắt bớt về tối đa 500 bản ghi (D-04) trong cùng transaction.
- Khi ghi lượt nghe, tăng `songs.play_count` (đề xuất kỹ thuật, phục vụ Trending ở Phase 4). Thực hiện trong cùng transaction.
- Không chấp nhận `userId` từ client.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T6-13 | Ghi lượt nghe | Có dòng, `play_count` tăng 1 |
| T6-14 | Ghi lượt thứ 501 | Chỉ còn 500 bản ghi mới nhất |
| T6-15 | Xóa lịch sử | Chỉ xóa của chính user |
| T6-16 | Bài bị xóa trước đó | Dòng history tương ứng xử lý theo quy tắc FK (chốt trong Task 6.1) |
| T6-24 | `GET /api/history` không truyền size | Trả tối đa 20 bản ghi |
| T6-25 | `size=51` | Không trả quá 50 bản ghi (400 hoặc giới hạn 50, theo API Contract) |

## TASK 6.5 — DOWNLOADS API (THEO D-05)

### Trạng thái
Đã chốt D-05 Phương án A. Không còn BLOCKED.

### Endpoint (Phương án A)
| Method | Path | Quyền | Mô tả |
|---|---|---|---|
| GET | `/api/downloads?page=0&size=20` | Đã đăng nhập | Danh sách metadata tải của chính user, phân trang (mặc định 20, tối đa 50) |
| POST | `/api/downloads` | Đã đăng nhập | Body `{ "op", "songId" }`. `op` là `DOWNLOAD_SONG` (ghi nhận tải) hoặc `DELETE_DOWNLOAD` (gỡ ghi nhận). Khớp `sync_service.dart` (D-12) |

Không có HTTP DELETE cho downloads. Thao tác gỡ được thực hiện bằng `POST` với `op=DELETE_DOWNLOAD`.

### Quy tắc
- Backend không nhận và không lưu file nhạc. Không có `file_path`, `file_size` cục bộ. Trường `filePath` gửi kèm từ Flutter bị bỏ qua.
- File nhạc được tải qua `GET /api/songs/{id}/download` (Phase 5) và lưu offline trên thiết bị Flutter.
- `op` không thuộc hai giá trị trên thì trả 400 với `{ "message": ... }` (D-07).
- `DOWNLOAD_SONG` lặp lại cho cùng `songId` không tạo dòng trùng (PK `(user_id, song_id)`).
- Metadata được quản lý riêng theo từng cặp User–Song.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T6-17 | `POST /api/downloads` với `op=DOWNLOAD_SONG` | Có dòng với `user_id` đúng |
| T6-18 | Cột `file_path`, `file_size` | Không tồn tại trong schema |
| T6-23 | `DOWNLOAD_SONG` cùng `songId` hai lần | Chỉ một dòng |
| T6-29 | `POST /api/downloads` với `op=DELETE_DOWNLOAD` | Dòng của chính user bị gỡ |
| T6-30 | `op` không hợp lệ (ví dụ `FOO`) | 400, `message` rõ ràng |
| T6-31 | User A gỡ download của User B (cùng `songId`) | Không ảnh hưởng dữ liệu B |
| T6-32 | Gọi `DELETE /api/downloads/{songId}` | 405 hoặc 404 (không hỗ trợ) |
| T6-33 | `filePath` gửi kèm `DOWNLOAD_SONG` | Bị bỏ qua, không lưu |

## TASK 6.6 — TEST OWNERSHIP & PHÂN QUYỀN DỮ LIỆU CÁ NHÂN

### Mục tiêu
Chứng minh không có lỗ hổng IDOR giữa các user.

### Cách làm
1. Tạo hai user `USER-A`, `USER-B` và một `ADMIN`.
2. Thử đọc, sửa, xóa tài nguyên của nhau bằng id hợp lệ.
3. Thử gọi API dữ liệu cá nhân bằng token `ADMIN`: không được đọc dữ liệu của `USER` qua API người dùng.
4. Ghi kết quả PASS/FAIL cho từng trường hợp.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T6-19 | A đọc playlist của B | 404 |
| T6-20 | A gửi `POST /api/favorites` với `fav=false` cho bài mà B đã thích | Dữ liệu favorites của B không đổi |
| T6-21 | ADMIN đọc history của USER qua API người dùng | Không trả dữ liệu của USER khác |
| T6-22 | Token đã thu hồi (logout) gọi API cá nhân | 401 |

## TASK 6.7 — TEST TÍCH HỢP PHASE 6

### Cách làm
1. Test tự động: repository, service, controller (MockMvc) cho playlist, favorites, history.
2. Kiểm tra trên PostgreSQL thật với FK, UNIQUE, CASCADE.
3. Truy vấn trực tiếp DB để đối chiếu số bản ghi sau thao tác.

### DONE
```text
[ ] T6-01..T6-33 PASS
[ ] Có bằng chứng log và truy vấn PostgreSQL
```

## 7. DONE CHECKLIST PHASE 6

```text
[ ] Migration V6 chạy được, không sửa V1..V5
[ ] Playlist CRUD và playlist_songs hoạt động đúng ownership
[ ] Favorites: PK (user_id, song_id), `fav=true/false`, không dùng DELETE
[ ] History giới hạn 500 bản ghi, phân trang 20/50, ghi play_count
[ ] Downloads theo D-05 và D-12: `POST /api/downloads` với `op`, không dùng DELETE
[ ] Không có IDOR giữa user
[ ] ADMIN không đọc dữ liệu cá nhân của USER qua API người dùng
[ ] Test T6-01..T6-33 có bằng chứng
```

## 8. ĐIỀU KIỆN PHASE 6 DONE

- Dữ liệu cá nhân được lưu đúng theo ERD và các đề xuất đã chốt.
- Ownership được kiểm chứng bằng test có hai user.
- Không tuyên bố DONE khi chưa có bằng chứng runtime.

## 9. DEPENDENCY

- Phụ thuộc: Phase 2, 3, 4, 5.
- Là nền cho: Phase 7 (batch sync dùng các bảng và service của Phase 6).

## 10. STOP RULE

Sau khi Phase 6 DONE và người dùng xác nhận, DỪNG.

Chỉ bắt đầu Phase 7 khi người dùng ghi rõ: `PHASE 6 DONE`.

## 11. KẾT QUẢ THỰC HIỆN

**PARTIAL / BLOCKED, chưa DONE.** [Báo cáo Phase6](../REPORT/PHASE-6-USER-DATA-MANAGEMENT-API.md) có task6.1–6.7 và T6-01..33, không coi mock là PostgreSQL PASS.

Chủ dự án chọn UUID public/localId tùy chọn unique theo user; không lặp bài/add lại200; history/downloads mảng từng trang kèm headers; fav boolean hoặc số nguyên0/1 adapter. D-01..D-15 giữ nguyên. Numeric playlist fallback chưa chọn. Restore Flutter chưa đầy đủ, chờ Phase7.

Có pending SQL ngoài Flyway, service JDBC transactional/owner scope/lock/upsert/history+play_count+retention và controller. Tính năng mặc định tắt WAVEBOX_PERSONAL_DATA_ENABLED=false ->503 khi authenticated; chỉ bật sau schema/migration/test được nghiệm thu. Request operationId503 vì chưa receipt, không tuyên bố exactly-once hoặc Flutter sync hoạt động.

Thiếu DB/test env nên chưa đọc schema/history, không gán version hoặc apply migration, không chạy PostgreSQL33 cases. Phase2–5 chưa DONE, songs.play_count chưa schema. Build49 tests PASS chỉ regression/unit. T6-22 CONTRACT CONFLICT/BLOCKED với logout/access revocation Phase3; không sửa policy. T4-19 chưa đóng, T4-20 DEFERRED Phase7.

Không sửa Flutter/batch sync/DB data/migration cũ/commit/push. DỪNG sau Phase6.
