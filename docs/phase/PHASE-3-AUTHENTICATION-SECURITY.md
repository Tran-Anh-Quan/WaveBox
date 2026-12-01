# PHASE 3 — AUTHENTICATION & SECURITY

## 🎯 Mục tiêu Phase 3

Hoàn thiện hệ thống tài khoản và bảo mật API: Register, Login, Google Sign-In (xác minh ID Token ở Backend), JWT Access Token, Refresh Token, Logout, `/me`, Update Profile, Password Change (nếu thuộc yêu cầu), kiểm tra quyền theo hai Role `ADMIN` / `USER` và ownership.

Phụ thuộc: Phase 1 DONE, Phase 2 DONE.

## 1. NGUYÊN TẮC TRIỂN KHAI

- Giữ đúng hai Role `ADMIN` và `USER`. Không thêm Role nào khác.
- Role không bao giờ lấy từ request body của đăng ký hoặc cập nhật profile.
- Không lưu password plaintext. Dùng BCrypt.
- Không hardcode JWT secret, Google Client ID/secret. Lấy từ biến môi trường.
- Phân quyền thực hiện ở Backend (Spring Security + kiểm tra ownership trong Service), không chỉ dựa vào Flutter.
- Không tự tạo tài khoản Admin mặc định có mật khẩu cố định. Cơ chế tạo Admin theo D-08 (Phase 1).
- Đăng xuất phải vô hiệu hóa được refresh token (không chỉ xóa phía client).
- Không tự chuyển sang Firebase/Firestore.

## 2. ĐIỀU KIỆN BẮT ĐẦU

- Phase 2 DONE, PostgreSQL và Flyway chạy được.
- D-06 (cách lưu Role) và D-08 (cơ chế tạo Admin) đã chốt. Nếu chưa chốt: BLOCKED.
- Biến môi trường `JWT_SECRET` đủ độ dài tối thiểu 256 bit (32 ký tự trở lên).
- Có `GOOGLE_CLIENT_ID` cho việc xác minh Google ID Token. Nếu chưa có: Task 3.5 ghi `BLOCKED`, các task khác vẫn làm được.

## 3. PHẠM VI PHASE 3

### CHỈ LÀM
- Register, Login, Google Sign-In, JWT, Refresh Token, Logout, `/me`, Update Profile, Password Change.
- Spring Security filter chain và phân quyền theo Role.
- Kiểm tra ownership cho dữ liệu người dùng (nền tảng, các Phase 6 áp dụng cụ thể).

### KHÔNG ĐƯỢC LÀM
- Catalog (Phase 4), Stream/B2 (Phase 5), Playlist/Favorites/History (Phase 6), Batch sync (Phase 7).
- Thay đổi Flutter.

## 4. TRẠNG THÁI ĐẦU VÀO PHASE 3

| Chức năng | Trạng thái | Bằng chứng |
|---|---|---|
| Register `/api/auth/register` | PARTIAL | `AuthController.register`: validate email, password >= 6, gán `ROLE_USER` cứng, không nhận `role` từ body. Chưa có `@Valid`, chưa có DTO. Chưa kiểm chứng runtime |
| Login `/api/auth/login` | PARTIAL | `AuthController.login`: so sánh BCrypt, trả JWT. Chưa có DTO, chưa có refresh token |
| Google Sign-In `/api/auth/google` | MISSING | Không có endpoint trong source |
| Xác minh Google ID Token | MISSING | Không có code verify |
| JWT Access Token | PARTIAL | `JwtUtils.generateToken`, `validateToken`. Secret lấy từ `security.jwt.secret` không default (đã sửa working tree). Claims có `role`, `uuid` |
| JwtAuthFilter | PARTIAL | `security/JwtAuthFilter.java` gán authority từ claim `role`. Không kiểm tra user còn tồn tại trong DB |
| Refresh Token | MISSING | Không có |
| Logout | MISSING | Không có endpoint, không có cơ chế thu hồi |
| `/api/auth/me` | MISSING | Không có. Cần làm ở Task 3.4 |
| `/api/auth/refresh`, `/api/auth/logout` | MISSING | Không có. Làm ở Task 3.3 và 3.4 |
| Update Profile `PUT /api/auth/profile` | MISSING | Không có trong `AuthController` (đã bị xóa seed, không thêm profile). Flutter có gọi |
| Password Change | BLOCKED | Chưa rõ có trong yêu cầu hay không, cần xác nhận |
| SecurityConfig | PARTIAL | `SecurityConfig.java`: `/api/songs/**` và `/api/files/**` đang `permitAll`. `/api/files/**` sẽ bỏ ở Phase 5; `/api/admin/**` yêu cầu `ROLE_ADMIN` |
| `@PreAuthorize` admin | EXISTING / VERIFIED (tĩnh) | `AdminSongController` có `@PreAuthorize("hasAuthority('ROLE_ADMIN')")` |
| Ngăn User tự gửi role | PARTIAL | `register` không đọc `role`, `profile` chưa tồn tại |
| Tài khoản Admin khởi tạo an toàn | BLOCKED | Seed cũ đã bị gỡ khỏi working tree, chưa có cơ chế thay thế (D-08) |
| Kiểm tra ownership | MISSING | Chưa có cơ chế cho dữ liệu cá nhân (sẽ áp dụng Phase 6) |
| Test auth | MISSING | Không có thư mục test |

Ghi chú: Role đang lưu `ROLE_USER` / `ROLE_ADMIN`; authority Spring dùng cùng chuỗi. Nếu D-06 đổi sang `USER`/`ADMIN` thì phải đồng bộ `hasAuthority`, JWT claim, JwtAuthFilter và `@PreAuthorize` trong cùng một đợt.

## 5. CÁC TASK THỰC HIỆN

## TASK 3.1 — REGISTER & LOGIN CHUẨN HÓA (DTO + VALIDATION)

### Mục tiêu
Register/Login dùng DTO có validation, giữ tương thích response với Flutter (`token`, `user`).

### Cách làm
1. Tạo `features/auth/dto/RegisterRequest.java`, `LoginRequest.java` với `@NotBlank`, `@Email`, `@Size(min=6)`.
2. Tạo `AuthResponse` gồm `token`, `user` (`UserResponse` từ Phase 2, không có password).
3. Trong `AuthController.register`: bỏ qua mọi trường `role` trong request, luôn gán `USER`.
4. Trong `login`: thông báo lỗi chung "Sai email hoặc mật khẩu" (không tiết lộ email có tồn tại hay không).
5. Giữ đường dẫn `/api/auth/register`, `/api/auth/login`.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T3-01 | Đăng ký hợp lệ | 200, có token, role = USER |
| T3-02 | Đăng ký với `"role":"ADMIN"` trong body | Role lưu vào DB vẫn là USER |
| T3-03 | Email trùng | 409 |
| T3-04 | Password < 6 ký tự | 400 |
| T3-05 | Login sai mật khẩu | 401, thông báo chung |

### DONE
```text
[ ] DTO có validation
[ ] Role không nhận từ request
[ ] T3-01..T3-05 PASS
```

## TASK 3.2 — JWT ACCESS TOKEN & JWT FILTER

### Mục tiêu
Access Token ký HMAC, có thời hạn ngắn, JwtAuthFilter xác thực đúng và kiểm tra user còn tồn tại.

### Cách làm
1. `JwtUtils`: giữ `generateToken`, `validateToken`. Thời hạn access token cấu hình qua `security.jwt.expiration-ms` (đề xuất giảm từ 24 giờ xuống 15 phút, cần ghi Decision Log).
2. Claims tối thiểu: `sub` (email hoặc uuid), `role`, `uuid`, `typ=access`.
3. `JwtAuthFilter`: chỉ chấp nhận token có `typ=access`. Nếu cần, tra cứu user để xác nhận tồn tại (đề xuất).
4. Không chấp nhận token hết hạn hoặc sai chữ ký.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T3-06 | Token hợp lệ gọi `/api/admin/**` với role ADMIN | Được phép |
| T3-07 | Token không có header | 401 |
| T3-08 | Token sai chữ ký | 401 |
| T3-09 | Token hết hạn | 401 |
| T3-10 | Token refresh gọi API thường | 401 |

## TASK 3.3 — REFRESH TOKEN & QUẢN LÝ PHIÊN

### Mục tiêu
Refresh token lưu an toàn trong DB, có thể thu hồi khi logout, có rotation.

### Cách làm
1. Tạo migration `V3__refresh_tokens.sql` (additive): bảng `refresh_tokens` với `id`, `user_id` FK → `users.id`, `token_hash` UNIQUE, `expires_at`, `revoked_at`, `created_at`. Lưu hash, không lưu token gốc.
2. Entity, Repository, Service `RefreshTokenService`.
3. Endpoint `POST /api/auth/refresh`: đổi refresh token cũ sang mới (rotation), đánh dấu token cũ đã dùng.
4. Nếu refresh token đã bị dùng lại: thu hồi toàn bộ phiên của user đó.

> Đề xuất kỹ thuật (không có trong BTL): bảng `refresh_tokens` và cơ chế rotation không được mô tả trong BTL. Cần người dùng xác nhận.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T3-11 | Refresh hợp lệ | Trả access token mới và refresh token mới |
| T3-12 | Dùng lại refresh token cũ | 401, thu hồi phiên |
| T3-13 | Refresh token hết hạn | 401 |
| T3-14 | DB chỉ có `token_hash` | Không có token gốc trong DB |

## TASK 3.4 — LOGOUT, /ME, UPDATE PROFILE

### Mục tiêu
Logout thu hồi refresh token. `/me` trả user hiện tại từ JWT. Profile cập nhật được `displayName` và `photoUrl`, không đổi Role.

### Cách làm
1. `POST /api/auth/logout`: thu hồi refresh token được gửi kèm.
2. `GET /api/auth/me`: lấy user theo `uuid` hoặc email từ JWT, trả `UserResponse`.
3. `PUT /api/auth/profile`: nhận `displayName`, `photoUrl`. Không nhận `role`, `email`, `uuid`. Dùng DTO riêng để tránh mass assignment.
4. Đảm bảo chỉ user đăng nhập mới cập nhật được profile của chính mình.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T3-15 | Logout rồi dùng refresh cũ | 401 |
| T3-16 | `/me` không có token | 401 |
| T3-17 | Profile gửi `"role":"ADMIN"` | Role không đổi, vẫn USER |
| T3-18 | Profile cập nhật displayName | DB đổi đúng, không đổi user khác |

## TASK 3.5 — GOOGLE SIGN-IN & XÁC MINH ID TOKEN

### Mục tiêu
`POST /api/auth/google` nhận `idToken`, backend xác minh chữ ký, issuer, audience, hạn dùng trước khi cấp JWT nội bộ.

### Cách làm
1. Thêm thư viện xác minh Google ID Token (đề xuất kỹ thuật, cần chốt phiên bản tương thích Spring Boot 3.2.5).
2. Cấu hình `GOOGLE_CLIENT_ID` qua biến môi trường.
3. Nếu token hợp lệ: tìm user theo email; nếu chưa có thì tạo user với role `USER`, mật khẩu ngẫu nhiên đã hash (không dùng để đăng nhập bằng mật khẩu).
4. Trả `token` + `user` giống login.
5. Nếu thiếu `GOOGLE_CLIENT_ID`: trả lỗi cấu hình rõ ràng, không cấp token.

> Lưu ý: `mock_backend.py` có `/api/auth/google` giả lập, luôn tạo `google.user@gmail.com`. Không được dùng logic mock này trong Backend thật.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T3-19 | idToken hợp lệ | 200, token nội bộ |
| T3-20 | idToken sai chữ ký | 401 |
| T3-21 | idToken sai audience | 401 |
| T3-22 | idToken hết hạn | 401 |
| T3-23 | Thiếu idToken | 400 |

**Trạng thái:** BLOCKED nếu chưa có Google Client ID.

## TASK 3.6 — PHÂN QUYỀN ROLE ADMIN / USER

### Mục tiêu
Hai Role được áp dụng nhất quán ở Spring Security, JWT, PostgreSQL và ownership.

### Ma trận quyền

| Chức năng | ADMIN | USER | Khách |
|---|---|---|---|
| `/api/auth/register`, `/login`, `/google` | Có | Có | Có |
| `/api/auth/me`, `/profile`, `/logout` | Có | Có | Không |
| `/api/songs`, `/api/songs/{id}` | Có | Có | Có (công khai) |
| `/api/admin/**` | Có | Không (403) | Không (401) |
| Dữ liệu cá nhân (Phase 6) | Chỉ dữ liệu của chính mình | Chỉ dữ liệu của chính mình | Không |

### Cách làm
1. Thống nhất chuỗi Role theo D-06 (đề xuất `ADMIN`/`USER` trong DB, authority `ROLE_ADMIN`/`ROLE_USER` trong Spring để tương thích `hasAuthority`).
2. Kiểm tra `SecurityConfig` đúng thứ tự matcher.
3. Ghi test cho cả hai Role.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T3-24 | USER gọi `/api/admin/songs/upload` | 403 |
| T3-25 | ADMIN gọi `/api/admin/songs/upload` | Không 403 |
| T3-26 | Request không JWT gọi `/api/admin/**` | 401 |
| T3-27 | JWT role không hợp lệ (ví dụ `SUPER_ADMIN`) | Bị từ chối |
| T3-28 | Role trong JWT khác role trong DB | Bị từ chối (đề xuất kiểm tra lại DB) |

## TASK 3.7 — PASSWORD CHANGE (OUT OF SCOPE – FUTURE ENHANCEMENT, D-10)

- Không triển khai `PUT /api/auth/password` trong phạm vi hiện tại.
- Lý do: Flutter hiện không có chức năng đổi mật khẩu (đã kiểm tra `music_app/lib`).
- Chỉ xem xét lại khi Flutter có chức năng đổi mật khẩu cần tích hợp.

## TASK 3.9 — BOOTSTRAP TÀI KHOẢN ADMIN (D-08)

### Mục tiêu
Có tài khoản ADMIN đầu tiên mà không hardcode tài khoản hay mật khẩu trong source.

### Cách làm
1. Biến môi trường (ví dụ): `ADMIN_BOOTSTRAP_ENABLED`, `ADMIN_BOOTSTRAP_EMAIL`, `ADMIN_BOOTSTRAP_PASSWORD`. Không có giá trị mặc định cho mật khẩu.
2. Khi khởi động: nếu cờ bật VÀ chưa có user nào có role `ROLE_ADMIN` VÀ email bootstrap chưa tồn tại, tạo user `ROLE_ADMIN` với mật khẩu hash BCrypt.
3. Nếu đã có Admin: không làm gì, ghi log INFO.
4. Sau khi tạo thành công: ghi log yêu cầu tắt `ADMIN_BOOTSTRAP_ENABLED` (hoặc đặt `false`) ở lần triển khai kế tiếp.
5. Không có API đăng ký công khai nhận `role` ADMIN (đã có ở Task 3.1).
6. Không log mật khẩu.

### Test cases
| ID | Kiểm tra | PASS |
|---|---|---|
| T3-29 | Bật cờ, DB chưa có Admin | Tạo một ADMIN, mật khẩu trong DB là BCrypt |
| T3-30 | Bật cờ, đã có Admin | Không tạo thêm |
| T3-31 | Tắt cờ | Không tạo Admin |
| T3-32 | Thiếu `ADMIN_BOOTSTRAP_PASSWORD` khi bật | Khởi động báo lỗi cấu hình rõ ràng |

## TASK 3.8 — TEST AUTH & SECURITY

### Mục tiêu
Có test tự động và kiểm thử HTTP thực tế cho toàn bộ luồng auth.

### Cách làm
1. `AuthControllerTest` (MockMvc) cho register, login, validation.
2. `JwtUtilsTest` cho sign, validate, expiry, sai chữ ký.
3. `SecurityIntegrationTest` cho phân quyền ADMIN/USER/không token.
4. Kiểm thử thủ công bằng HTTP client và đối chiếu bảng `users`, `refresh_tokens` trong PostgreSQL.

### DONE
```text
[ ] T3-01..T3-28 PASS (trừ mục BLOCKED có lý do)
[ ] Có bằng chứng log test và truy vấn PostgreSQL
```

## 6. DONE CHECKLIST PHASE 3

```text
[ ] Register: DTO, validation, role luôn USER
[ ] Login: trả token và user, lỗi chung
[ ] JWT: ký HMAC, secret từ env, hết hạn
[ ] Refresh token: rotation, lưu hash, thu hồi khi logout
[ ] Logout thu hồi phiên
[ ] /me trả đúng user
[ ] Profile không nhận role
[ ] Google Sign-In xác minh ID Token (hoặc BLOCKED có lý do)
[ ] Ma trận ADMIN/USER được kiểm chứng
[ ] Không có tài khoản mặc định mật khẩu cố định
[ ] Task 3.9: bootstrap Admin qua env, BCrypt, chỉ khi chưa có Admin, có cơ chế tắt (D-08)
[ ] Test T3-01..T3-28 có bằng chứng
[ ] Không triển khai Phase 4 trở lên
```

## 7. ĐIỀU KIỆN PHASE 3 DONE

- Đăng ký, đăng nhập thường, Google Login (nếu không BLOCKED), refresh, logout, profile hoạt động với PostgreSQL thực tế.
- Người dùng A không đọc hoặc sửa tài khoản B.
- Không tuyên bố DONE nếu chưa có bằng chứng runtime.

## 8. DEPENDENCY

- Phụ thuộc: Phase 1, Phase 2.
- Là nền cho: Phase 4 (kiểm tra quyền ADMIN với catalog), Phase 5 (kiểm tra quyền truy cập file), Phase 6 (ownership dữ liệu cá nhân), Phase 7 (kiểm thử security).

## 9. STOP RULE

Sau khi Phase 3 DONE và người dùng xác nhận, DỪNG.

Chỉ bắt đầu Phase 4 khi người dùng ghi rõ: `PHASE 3 DONE`.

## 10. KẾT QUẢ THỰC HIỆN 30/11/2026

**PARTIAL / BLOCKED, chưa DONE.** Đã triển khai phần độc lập được yêu cầu, không mặc định Phase1/2 DONE. [Báo cáo Phase3](../REPORT/PHASE-3-AUTHENTICATION-SECURITY.md) có file thay đổi, task3.1–3.9, ma trận T3-01..32 và giới hạn kiểm thử.

- Register/login DTO @Valid, ROLE_USER bắt buộc, token/user tương thích; /me/profile lấy identity từ principal, chống mass assignment.
- JWT typ=access, signature/expiry/identity/role đối chiếu DB qua repository; TTL24h giữ nguyên, token cũ thiếu typ cần login lại. Security JSON401/403 và matcher auth cụ thể.
- Bootstrap env/BCrypt, chỉ tạo khi chưa Admin/email, không promote collision; advisory transaction lock PostgreSQL chưa runtime test.
- Unit/MVC filter-chain tests PASS; không PostgreSQL/full startup. Test dùng mock repository không được tính persistence thực.
- Refresh/rotation/logout NEED DECISION C-06/C-07 (TTL/transport/reuse/access revocation), chưa store/migration/endpoint. Không tự coi access JWT vô hiệu sau logout.
- Google BLOCKED vì thiếu GOOGLE_CLIENT_ID và policy provider identity/email collision. Không mock success, không tự link email.
- D-06 áp dụng ROLE_USER/ROLE_ADMIN xuyên code/DB; bỏ qua mọi nhánh đổi role ở kế hoạch cũ. D-10 password change OUT OF SCOPE. Health/CORS giữ nguyên.
- Env DB runtime/test và JWT_SECRET chưa có; schema/history chưa kiểm, không tạo migration version giả định và không sửa V1. Không sửa Flutter/Phase4+, không commit/push/reset/drop.

DỪNG sau Phase3; chưa đủ điều kiện đánh checklist toàn bộ DONE.
