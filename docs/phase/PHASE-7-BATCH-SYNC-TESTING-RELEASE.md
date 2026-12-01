# PHASE 7 — BATCH SYNC, TESTING & BACKEND RELEASE

## 🎯 Mục tiêu Phase 7

Hoàn thiện đồng bộ hai chiều giữa Flutter (SQLite + `pending_sync`) và Backend qua `POST /api/sync`; xử lý idempotency bằng `operationId`/`localId`/`uuid`; kiểm thử toàn bộ Backend; kiểm thử tích hợp trực tiếp với ứng dụng WaveBox trên thiết bị/emulator; phát hành Backend ở trạng thái sẵn sàng.

Phụ thuộc: Phase 1–6 DONE.

## 1. NGUYÊN TẮC TRIỂN KHAI

- Batch sync dùng lại service của Phase 6 (playlist, favorites, history). Không viết logic ghi dữ liệu trùng lặp.
- Mọi thao tác batch phải idempotent: gửi lại cùng `operationId` không tạo bản ghi trùng.
- Mỗi thao tác trong batch xử lý độc lập; lỗi một thao tác không làm hỏng toàn bộ batch, nhưng phải trả kết quả từng thao tác.
- Ownership: mọi thao tác trong batch dùng `user_id` từ JWT, không tin `userId` trong payload.
- Hai Role `ADMIN` / `USER` giữ nguyên. Không tạo Role mới.
- Không dùng Firebase/Firestore. Backend là nguồn đồng bộ.
- Không tự thêm release/deploy vượt phạm vi. Docker chỉ ở mức Dockerfile và `docker-compose` cho môi trường dev/test (Task 7.8), không deploy production.
- Mọi thay đổi Flutter phía client phải được ghi rõ là việc phía client và không nằm trong phạm vi Backend: lấy `streamToken` trước khi phát (Phase 5), bỏ `filePath` khỏi payload download (D-12), giữ hình dạng `fav` và `op` (D-03, D-12).

## 2. ĐIỀU KIỆN BẮT ĐẦU

- Phase 1 đến Phase 6 DONE.
- Đã chốt định dạng batch và idempotency trong API Contract (Phase 1).
- Có thiết bị hoặc emulator Android chạy app Flutter (`baseUrl` 10.0.2.2:8080 hoặc IP LAN).
- Có tài khoản test `ADMIN` và `USER` tạo qua quy trình an toàn theo D-08 (không dùng tài khoản mật khẩu cố định).

## 3. PHẠM VI PHASE 7

### CHỈ LÀM
- `POST /api/sync` batch.
- Bảng hoặc cơ chế ghi nhận `operationId` đã xử lý (idempotency store).
- Kiểm thử tổng thể Backend (unit, integration, security).
- Kiểm thử tích hợp với ứng dụng Flutter WaveBox.
- Báo cáo phát hành Backend.

### KHÔNG ĐƯỢC LÀM
- Thêm chức năng mới ngoài 7 Phase.
- Sửa Flutter ngoài phạm vi cần thiết để kiểm thử tích hợp (nếu cần sửa, phải có yêu cầu riêng từ người dùng).

## 4. TRẠNG THÁI ĐẦU VÀO PHASE 7

| Chức năng | Trạng thái | Bằng chứng |
|---|---|---|
| `POST /api/sync` | MISSING | Không có controller |
| Idempotency `operationId` | MISSING | Không có bảng hoặc cơ chế |
| Hàng đợi phía Flutter `pending_sync` | EXISTING (phía client) | BTL mục 4.2.4, Bảng 4.36. Cần kiểm chứng trong `music_app/lib` |
| `SyncService` phía Flutter | EXISTING (phía client) | `music_app/lib/features/sync/data/sync_service.dart`: `_push` có 11 nhánh `op`, `restoreFromCloud` gọi `/api/playlists`, `/api/favorites`, `/api/history` |
| Kiểm thử tự động Backend | MISSING | `backend/src/test` không tồn tại |
| Kiểm thử tích hợp Flutter | MISSING | Chưa có |
| Tài liệu release | MISSING | Không có |

## 5. HỢP ĐỒNG BATCH SYNC

Nguồn: BTL mục đặc tả API (API-SYN) và luồng đồng bộ tổng quát (mục 4.2.4), Bảng 4.36.

### Request đề xuất
```json
{
  "operations": [
    {
      "operationId": "uuid-string",
      "op": "CREATE_PLAYLIST | RENAME_PLAYLIST | DELETE_PLAYLIST | ADD_TO_PLAYLIST | REMOVE_FROM_PLAYLIST | TOGGLE_FAVORITE | PUSH_HISTORY | CLEAR_HISTORY | DOWNLOAD_SONG | DELETE_DOWNLOAD | UPDATE_PROFILE",
      "payload": { }
    }
  ]
}
```

Danh sách `op` trên lấy từ `music_app/lib/features/sync/data/sync_service.dart` (`_push`, các `case`). `op` không nằm trong danh sách trả `FAILED` với mã `UNKNOWN_OP`. Nhánh `default` của Flutter gửi `POST /api/sync` với chính `op` đó; Backend không được coi đây là đường ghi dữ liệu mới.

Ánh xạ `op` → endpoint chuyên biệt (Backend xử lý nội bộ bằng service Phase 6):

| op | Flutter gọi trực tiếp | Service backend |
|---|---|---|
| CREATE_PLAYLIST | `POST /api/playlists` | PlaylistService.create |
| RENAME_PLAYLIST | `PUT /api/playlists/{playlistKey}` | PlaylistService.update |
| DELETE_PLAYLIST | `DELETE /api/playlists/{playlistKey}` | PlaylistService.delete |
| ADD_TO_PLAYLIST | `POST /api/playlists/{playlistKey}/songs` | PlaylistService.addSong |
| REMOVE_FROM_PLAYLIST | `DELETE /api/playlists/{playlistKey}/songs/{songId}` | PlaylistService.removeSong |
| TOGGLE_FAVORITE | `POST /api/favorites` (`songId`, `fav`) | FavoriteService |
| PUSH_HISTORY | `POST /api/history` | HistoryService.add |
| CLEAR_HISTORY | `POST /api/history` (`op`) | HistoryService.clear |
| DOWNLOAD_SONG | `POST /api/downloads` (`op`, `songId`) | DownloadService.record |
| DELETE_DOWNLOAD | `POST /api/downloads` (`op`, `songId`) | DownloadService.remove |
| UPDATE_PROFILE | `PUT /api/auth/profile` | UserService.updateProfile |

Căn cứ: Decision Log D-03, D-05, D-07, D-12, D-13 tại Phase 1 mục 5A. Đây là chuẩn tham chiếu duy nhất.

Ghi chú contract cần xử lý ở Task 7.1:
- `CLEAR_HISTORY` gửi `POST /api/history` với `op`. Backend chấp nhận hình dạng này (giữ theo Flutter, không đổi).
- `DOWNLOAD_SONG` và `DELETE_DOWNLOAD` gửi `filePath` cục bộ. Theo D-05, backend **bỏ qua** `filePath`, không lưu.
- `DELETE_PLAYLIST` và `REMOVE_FROM_PLAYLIST` gắn `?operationId=` trên query string. Backend nhận `operationId` từ query hoặc body (giữ theo Flutter).
- `restoreFromCloud` gọi `GET /api/playlists`, `GET /api/favorites`, `GET /api/history` và kỳ vọng mảng JSON.
- `default` nhánh gửi thẳng `/api/sync` có thể gây vòng lặp đệ quy nếu backend không xử lý; Task 7.3 phải đảm bảo mọi `op` lạ trả `FAILED`.

Các giá trị `op` được lấy từ BTL Bảng 4.36 (`op`) và luồng đồng bộ (mục 4.2.4). Danh sách chính xác phải đối chiếu với `music_app/lib` ở Task 7.1 trước khi chốt. Nếu Flutter dùng tên khác, ghi `DATABASE/CONTRACT CONFLICT` và chốt trong Decision Log.

### Response đề xuất
```json
{
  "results": [
    { "operationId": "uuid-string", "status": "SUCCESS | FAILED", "code": "...", "message": "..." }
  ]
}
```

Giới hạn: tối đa 50 thao tác mỗi batch (theo mô tả SyncService trong BTL, Bảng 4.36). Quá giới hạn trả 400.

### Retry
- Client retry tối đa 5 lần (theo BTL). Backend không quyết định số lần retry, chỉ bảo đảm idempotency.
- Mất kết nối giữa chừng: `operationId` đã xử lý trả `SUCCESS` ở lần gửi lại (không ghi trùng).

## 6. CÁC TASK THỰC HIỆN

## TASK 7.1 — ĐỐI CHIẾU HỢP ĐỒNG SYNC VỚI FLUTTER

### Mục tiêu
Xác định chính xác tên `op`, payload và response mà Flutter đang gửi, tránh lệch giữa Backend và client.

### Cách làm
1. Đọc `music_app/lib` tìm `SyncService`, `pending_sync`, `ApiClient`, các hàm gọi `/api/sync`, `/api/playlists`, `/api/favorites`, `/api/history`, `/api/downloads`.
2. Lập bảng: `op` → endpoint chuyên biệt tương ứng → payload.
3. Ghi `CONTRACT CONFLICT` nếu tên hoặc cấu trúc khác với tài liệu.
4. Chốt trong Decision Log.

### DONE
```text
[ ] Bảng ánh xạ op → endpoint → payload đã có bằng chứng file:dòng Flutter
[ ] Không còn CONTRACT CONFLICT chưa xử lý
```

## TASK 7.2 — IDEMPOTENCY STORE

### Mục tiêu
Ghi nhận `operationId` đã xử lý để gửi lại không tạo bản ghi trùng.

### Cách làm
1. Migration `V7__sync_operations.sql`: bảng `sync_operations` với `operation_id` (UUID, UNIQUE), `user_id` FK, `op`, `status`, `processed_at`, `result_code`. (Đề xuất kỹ thuật, không có trong BTL.)
2. Khi nhận operation: nếu `(user_id, operation_id)` đã có và `SUCCESS` → trả `SUCCESS` ngay, không xử lý lại.
3. Thời gian lưu operation: quy định trong API Contract (đề xuất 7 ngày) và có job dọn dẹp.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T7-01 | Gửi cùng operationId hai lần | Chỉ một bản ghi tác động |
| T7-02 | operationId của user khác | Không bị coi là trùng với user hiện tại |

## TASK 7.3 — `POST /api/sync` BATCH

### Mục tiêu
Nhận danh sách thao tác, xử lý từng thao tác bằng service của Phase 6, trả kết quả từng thao tác.

### Cách làm
1. Tạo `SyncController` (`POST /api/sync`), yêu cầu JWT.
2. Validate: số lượng tối đa 50, `operationId` định dạng UUID, `op` thuộc danh sách cho phép.
3. Với mỗi thao tác: kiểm tra idempotency (Task 7.2), gọi service tương ứng (`PlaylistService`, `FavoriteService`, `HistoryService`, `UserService`), ghi kết quả.
4. Một thao tác lỗi không làm rollback thao tác khác (mỗi thao tác một transaction).
5. `userId` lấy từ JWT, không nhận từ payload.
6. `UPDATE_PROFILE` gọi `UserService.updateProfile` (cùng logic với `PUT /api/auth/profile` của Phase 3); không cho phép thay đổi `role`.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T7-03 | Batch gồm 3 thao tác hợp lệ | 3 kết quả `SUCCESS` |
| T7-04 | Batch có 1 thao tác lỗi | Chỉ thao tác đó `FAILED`, các thao tác khác vẫn `SUCCESS` |
| T7-05 | Batch 51 thao tác | 400 |
| T7-06 | `op` không hợp lệ | Thao tác đó `FAILED`, mã lỗi rõ ràng |
| T7-07 | Payload chứa `userId` của user khác | Bị bỏ qua, dữ liệu ghi vào chính user đăng nhập |
| T7-08 | `UPDATE_PROFILE` với `role: ADMIN` | Role không đổi |
| T7-09 | Không token | 401 |
| T7-10 | Gửi lại toàn bộ batch đã thành công | Không tạo bản ghi trùng, trả SUCCESS |

## TASK 7.4 — ĐỒNG BỘ TRẠNG THÁI RETRY VÀ KHÔI PHỤC

### Mục tiêu
Bảo đảm luồng restore (`restoreFromCloud`) lấy đúng dữ liệu playlist, favorites, history của user mới đăng nhập.

### Cách làm
1. Xác nhận `GET /api/playlists`, `GET /api/favorites`, `GET /api/history` trả đủ dữ liệu cho restore.
2. Không trả dữ liệu downloads cục bộ của máy cũ (theo BTL: nhạc đã tải không tự khôi phục).
3. Kiểm tra phân trang khi dữ liệu lớn.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T7-11 | Đăng nhập thiết bị mới, restore | Có đủ playlist, favorites, history |
| T7-12 | Tài khoản không có dữ liệu | Trả danh sách rỗng, không lỗi |

## TASK 7.5 — KIỂM THỬ TỰ ĐỘNG TOÀN BACKEND

### Cách làm
1. Chạy toàn bộ `mvn test`.
2. Bổ sung test còn thiếu cho các Phase trước, ưu tiên: auth, phân quyền ADMIN/USER, ownership, Range/416, sync idempotency.
3. Đo độ phủ ở mức đề xuất (không đặt chỉ tiêu cụ thể nếu chưa có căn cứ).

### DONE
```text
[ ] mvn test PASS
[ ] Có báo cáo test
```

## TASK 7.6 — KIỂM THỬ TÍCH HỢP VỚI ỨNG DỤNG WAVEBOX (BẮT BUỘC)

Không được chỉ dựa vào build hoặc Postman để kết luận hoàn chỉnh.

### Môi trường
- Backend chạy với PostgreSQL thật, Flyway đã áp dụng đủ V1..V7.
- Ứng dụng Flutter chạy trên Android emulator (`http://10.0.2.2:8080`) hoặc thiết bị thật (IP LAN).
- Tài khoản test: một `ADMIN` và một `USER` tạo qua quy trình an toàn.

### Kịch bản kiểm thử

| ID | Thao tác trên ứng dụng | Kiểm tra Backend / DB | PASS khi |
|---|---|---|---|
| E2E-01 | Mở app, đăng ký tài khoản mới | `users` có bản ghi mới, role = USER | Đăng nhập thành công |
| E2E-02 | Đăng nhập tài khoản USER | JWT hợp lệ, `/api/auth/me` đúng | Vào Trang chủ |
| E2E-03 | Xem danh sách bài hát | GET `/api/songs` 200 | Hiển thị đúng dữ liệu DB |
| E2E-04 | Mở chi tiết bài | GET `/api/songs/{id}` 200 | Hiển thị đúng |
| E2E-05 | Phát nhạc online | Stream/presigned URL 206 | Phát được, tua được |
| E2E-06 | Tạo playlist, thêm bài | `playlists`, `playlist_songs` đúng | Hiển thị đúng |
| E2E-07 | Thích bài (`POST /api/favorites`, `fav=true`) | `favorites` có dòng `fav=true` | Màn Yêu thích đúng |
| E2E-07b | Bỏ thích bài (`POST /api/favorites`, `fav=false`) | Dòng giữ nguyên với `fav=false`; không có HTTP DELETE | Bài biến khỏi màn Yêu thích |
| E2E-08 | Nghe xong bài | `history` có dòng, `play_count` tăng | Màn Lịch sử đúng |
| E2E-08b | Tải bài về máy (`POST /api/downloads`, `op=DOWNLOAD_SONG`) | `downloads` có dòng (user, song) | Hiển thị đã tải |
| E2E-08c | Gỡ tải (`POST /api/downloads`, `op=DELETE_DOWNLOAD`) | Dòng bị gỡ, chỉ của user đang đăng nhập | Không còn hiển thị đã tải |
| E2E-09 | Tắt mạng, thao tác playlist, bật mạng | `pending_sync` gửi lên, `/api/sync` SUCCESS | Trạng thái synced |
| E2E-10 | Đăng nhập máy mới | Restore từ backend | Có dữ liệu playlist, favorites, history |
| E2E-11 | Đăng nhập ADMIN, upload bài | Upload thành công, bài xuất hiện trong catalog | Bài hiển thị với USER |
| E2E-15 | Phân trang lịch sử (`GET /api/history?page=0&size=20`) | Tối đa 20 bản ghi, mới nhất trước | Hiển thị đúng và tải thêm trang sau |
| E2E-16 | Ownership: USER A đăng nhập, không thấy favorites/downloads/playlist của USER B | Truy vấn DB khớp `user_id` của A | Không lộ dữ liệu chéo |
| E2E-12 | Đăng nhập USER, thử truy cập API admin qua app (hoặc gọi trực tiếp) | 403 | USER không có chức năng admin |
| E2E-12b | USER gọi `/api/admin/**` không có token | 401 | Không lộ dữ liệu |
| E2E-13 | Đăng xuất rồi gọi API cá nhân | 401 | Không lộ dữ liệu |
| E2E-14 | Đối chiếu DB sau mỗi luồng | Bảng khớp với hành vi trên app | Không sai lệch |

### Ghi chú
- Mỗi kịch bản cần ghi: thời điểm, request/response chính, truy vấn SQL dùng để đối chiếu.
- Nếu một kịch bản FAIL, ghi vào báo cáo và đưa vào Task sửa lỗi trước khi release.

## TASK 7.7 — BÁO CÁO PHÁT HÀNH BACKEND

### Nội dung báo cáo
1. Danh sách endpoint cuối cùng (khớp API Contract).
2. Danh sách migration V1..V7 và trạng thái.
3. Kết quả test tự động và test E2E.
4. Các mục `BLOCKED`, `FAILED` còn lại và lý do.
5. Các Decision Log (D-01..D-08 và phát sinh mới).
6. Hướng dẫn chạy (`backend/README.md`) và biến môi trường.
7. Cảnh báo bảo mật còn tồn tại (nếu có).

### DONE
```text
[ ] Báo cáo có bằng chứng
[ ] Không còn FAILED chưa xử lý trong phạm vi Backend
```

## TASK 7.8 — SWAGGER/OPENAPI, LOGGING, DOCKER DEV

### Mục tiêu
Tài liệu API tự sinh, log an toàn, môi trường dev/test chạy lại được bằng một lệnh.

### Cách làm
1. **Swagger/OpenAPI (đề xuất kỹ thuật):** thêm `springdoc-openapi` tương thích Spring Boot 3.2.5. Expose `/v3/api-docs` và Swagger UI. Chỉ bật ở profile `dev`/`test`; ở profile khác tắt bằng cấu hình.
2. **Logging:** mức mặc định `INFO`; không log password, JWT, `streamToken`, query string chứa token, presigned URL. Thêm bộ lọc loại trừ hoặc che (mask) các tham số `token`, `streamToken`.
3. **Docker dev (đề xuất kỹ thuật):** `Dockerfile` build backend và `docker-compose.yml` cho PostgreSQL dev. Không có volume production, không có secret trong file. Biến môi trường lấy từ `.env` không commit.
4. Ghi `README` hướng dẫn chạy (đã có ở Task 7.7).
5. Tài liệu API phải khớp API Contract ở Phase 1: `POST /api/favorites` với `fav`, `POST /api/downloads` với `op`, `POST /api/playlists/{playlistKey}/songs`, `GET /api/songs/{id}/stream-token`. Không mô tả `DELETE /api/favorites` hay `DELETE /api/downloads`.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T7-13 | `GET /v3/api-docs` ở profile `dev` | 200 |
| T7-14 | Swagger tắt ở profile `prod` | 404 |
| T7-15 | Log khi gọi `?streamToken=` | Không chứa chuỗi token |
| T7-16 | `docker compose up` trên máy trống (dev) | PostgreSQL và backend khởi động, Flyway V1..V7 chạy |

## 7. DONE CHECKLIST PHASE 7

```text
[ ] Đối chiếu hợp đồng sync với Flutter theo Decision Log Phase 1 mục 5A (D-03, D-05, D-07, D-12, D-13), không còn CONTRACT CONFLICT
[ ] Idempotency store hoạt động
[ ] POST /api/sync batch xử lý từng thao tác độc lập
[ ] Ownership trong batch được giữ
[ ] Restore từ backend hoạt động
[ ] mvn test PASS
[ ] E2E-01..E2E-14 PASS, có bằng chứng
[ ] Báo cáo phát hành đầy đủ
[ ] Task 7.8: Swagger chỉ bật ở dev/test, log không lộ token, docker compose dev chạy được
```

## 8. ĐIỀU KIỆN PHASE 7 DONE

- Backend chạy ổn định với PostgreSQL thật.
- Ứng dụng WaveBox kiểm thử thành công với hai Role `ADMIN` và `USER`.
- Dữ liệu trên PostgreSQL khớp với thao tác trên ứng dụng.
- Không tuyên bố DONE khi chưa có bằng chứng E2E.

## 9. DEPENDENCY

- Phụ thuộc: Phase 1 đến Phase 6.
- Là giai đoạn cuối của lộ trình Backend WaveBox.

## 10. STOP RULE

Sau khi Phase 7 DONE và người dùng xác nhận, DỪNG.

Không tự chuyển sang công việc khác. Chờ người dùng xác nhận toàn bộ bộ 7 Phase.

## 11. KẾT QUẢ THỰC HIỆN — CHƯA NGHIỆM THU

**PARTIAL / BLOCKED, không PHASE7 DONE.** [Báo cáo Phase7](../REPORT/PHASE-7-BATCH-SYNC-TESTING-RELEASE.md) ghi coverage Task7.1–7.8, T7-01..16 và mọi E2E bổ sung.

Đã đối chiếu11 op/query-body/restore/pending_sync. Chủ dự án chọn receipt composite(user,operationId), payload khác409, failure rollback/retry, SUCCESS giữ chưa cleanup; chỉ batch operations array. Không áp retention7 ngày/Docker chưa duyệt.

Có authenticated sync boundary1..50, validation per-item/UNKNOWN_OP, known op FAILED/DEPENDENCY_NOT_READY. Receipt executor/pending SQL tắt/chưa apply/chưa nối service endpoint+batch; không SUCCESS giả, không nói đã atomic/replay-safe bằng mock. Active source chỉ migrationV1, không V1..V7 runtime.

DB/JWT/test env thiếu; ADB devices danh sách rỗng; không app E2E. Restore client chỉ1 trang/không results.FAILED, owner/member mapping và auth logout policy còn conflict. OpenAPI chưa triển khai; token logging runtime NOT TESTED. T4-20 chưa đóng, T6-22 conflict không thay policy.

BACKEND UNIT/MVC BUILD PASS không FULL E2E ACCEPTED. Không sửa Flutter/data/migration cũ/commit/push/deploy production. DỪNG sau báo cáo Phase7.
