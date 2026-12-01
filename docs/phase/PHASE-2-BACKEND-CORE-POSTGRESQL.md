# PHASE 2 — BACKEND CORE & POSTGRESQL FOUNDATION

## 🎯 Mục tiêu Phase 2

Đưa Backend Spring Boot về nền tảng ổn định: chỉ dùng PostgreSQL, Flyway quản lý schema, cấu hình qua biến môi trường, và tầng Entity / Repository / Service / Exception nền tảng. Phase 2 không triển khai JWT, Catalog hay User Data.

Phụ thuộc: Phase 1 DONE.

## 1. NGUYÊN TẮC TRIỂN KHAI

- Đọc source trước khi sửa. Không xóa class, method, migration đã tồn tại.
- Không sửa migration `V1__create_users_and_songs.sql` nếu đã áp dụng vào bất kỳ DB nào. Mọi thay đổi schema dùng migration `V2`, `V3`, ... (additive, backward-compatible).
- Không DROP DATABASE, không TRUNCATE, không xóa Docker volume, không reset DB để né lỗi.
- Không hardcode secret. Mật khẩu DB, JWT secret, B2 key đều lấy từ biến môi trường.
- Không thêm dependency không cần thiết cho Phase 2.
- Giữ hai Role `ADMIN` và `USER`. Phase 2 chỉ chuẩn bị cột/ràng buộc Role trong bảng `users`, không đổi logic phân quyền (thuộc Phase 3).

## 2. ĐIỀU KIỆN BẮT ĐẦU

- Phase 1 DONE và người dùng xác nhận.
- Có Java 17, Maven, PostgreSQL (local hoặc Docker) để chạy kiểm thử.
- Working tree hiện có thay đổi chưa commit trong `backend/` (pom.xml, application.yml, SecurityConfig, AuthController, JwtUtils, WaveBoxApplication). Phải xác nhận trạng thái này trước khi sửa tiếp.
- Nếu thiếu biến môi trường `DB_PASSWORD`, `JWT_SECRET`: dừng và báo BLOCKED, không dùng giá trị mặc định.

## 3. PHẠM VI PHASE 2

### CHỈ LÀM

- Gỡ H2 khỏi `backend/pom.xml` (hiện `FAILED`: H2 còn scope runtime trong khi cấu hình đã chuyển PostgreSQL).
- Hoàn thiện cấu hình PostgreSQL qua biến môi trường, `ddl-auto: validate`, Flyway.
- Bổ sung migration `V2` cho các cột/ràng buộc nền tảng của `users` (ví dụ `uuid` UNIQUE, ràng buộc role CHECK khớp với Role `ADMIN`/`USER` theo D-06 sau khi chốt).
- Chuẩn hóa Entity `User`, `Song` với schema thực tế.
- Repository, Service nền tảng cho User.
- Global Exception Handler, response lỗi thống nhất (D-07).
- Health check (`/api/health`) hiển thị trạng thái DB.
- CORS, logging cơ bản.
- Test: build, startup, Flyway, persistence User.

### KHÔNG ĐƯỢC LÀM

- JWT filter, login/register logic đầy đủ, refresh token, logout, /me, profile, Google Sign-In (Phase 3).
- Catalog, Artists, Albums, Genres, Search (Phase 4).
- Stream, Range, B2 presigned URL (Phase 5).
- Playlist, Favorites, History, Downloads (Phase 6).
- Batch sync (Phase 7).
- Bất kỳ thay đổi Flutter nào.

## 4. TRẠNG THÁI ĐẦU VÀO PHASE 2

| Hạng mục | Trạng thái | Bằng chứng |
|---|---|---|
| Spring Boot 3.2.5 / Java 17 | EXISTING / VERIFIED (tĩnh) | `pom.xml` |
| Datasource PostgreSQL + env var | PARTIAL | `application.yml` (`DB_URL`, `DB_USERNAME`, `DB_PASSWORD`) |
| H2 dependency | FAILED | `pom.xml`, scope runtime |
| Flyway dependency + cấu hình | PARTIAL | `pom.xml` có `flyway-core`; `application.yml` đã bật `validate-on-migrate` |
| Migration V1 | PARTIAL | `V1__create_users_and_songs.sql` (thiếu `uuid` UNIQUE; `role` CHECK dùng `ROLE_USER`/`ROLE_ADMIN`) |
| User Entity | PARTIAL | `model/User.java` (`uuid` có default random, role enum `Role`) |
| UserRepository | EXISTING / VERIFIED (tĩnh) | `repository/UserRepository.java` (`findByEmail`, `existsByEmail`) |
| Password encoder BCrypt | PARTIAL | Bean trong `SecurityConfig.java`, chưa tách `PasswordConfig` |
| UserService | MISSING | Không có file service cho User |
| Global Exception Handler | MISSING | Không có `@ControllerAdvice` |
| Health check | PARTIAL | `AuthController.health()` trả `status`, `database`, `cloudStorage`, `totalUsers` (dòng 98–99). Chưa kiểm tra DB thực sự |
| CORS | PARTIAL | `SecurityConfig.java` `allowedOriginPatterns("*")` kết hợp `allowCredentials(true)`. Không có quyết định trong Decision Log; xem D-15 |
| Thư mục test | MISSING | `backend/src/test` không tồn tại |

## 5. CÁC TASK THỰC HIỆN

## TASK 2.1 — KIỂM TRA VÀ CHUẨN HÓA NỀN TẢNG SPRING BOOT

### Mục tiêu
Build được bằng Maven với Java 17, không có dependency thừa.

### Cách làm
1. Xác nhận trạng thái git: `git status --short backend/`.
2. Gỡ `com.h2database:h2` khỏi `backend/pom.xml`.
3. Giữ `spring-boot-starter-validation`, `spring-boot-starter-security` (Phase 3 dùng).
4. Kiểm tra `flyway-core` không bị khai báo trùng version.
5. Chạy `mvn -f backend/pom.xml clean package -DskipTests`.

### File liên quan
`backend/pom.xml`, `backend/src/main/java/com/wavebox/WaveBoxApplication.java`.

### Input / Output
- Input: pom hiện tại.
- Output: build PASS, không còn H2.

### DONE
```text
[ ] H2 đã gỡ khỏi pom.xml
[ ] mvn clean package PASS
[ ] Java 17 được xác nhận
```

---

## TASK 2.2 — CẤU HÌNH POSTGRESQL QUA BIẾN MÔI TRƯỜNG

### Mục tiêu
Kết nối PostgreSQL chỉ qua biến môi trường, không có mật khẩu trong source.

### Cách làm
1. Giữ `application.yml` theo cấu trúc hiện tại: `DB_URL`, `DB_USERNAME`, `DB_PASSWORD`, `JWT_SECRET`, `B2_*`.
2. Tạo `backend/.env.example` (không chứa giá trị thật).
3. Xác nhận `.gitignore` chặn `.env` thực (file `.gitignore` gốc đã tồn tại; cần kiểm tra có chặn `.env` hay không).
4. Tách profile `application-local.yml` nếu cần (đề xuất kỹ thuật, không bắt buộc).
5. Không để `JWT_SECRET` có default trong `JwtUtils` (hiện đã bỏ default trong working tree, cần giữ).

### File liên quan
`backend/src/main/resources/application.yml`, `backend/.env.example` (mới), `.gitignore`.

### DONE
```text
[ ] Không có secret trong source
[ ] .env thật bị .gitignore chặn
[ ] Khởi động báo lỗi rõ ràng nếu thiếu DB_PASSWORD
```

---

## TASK 2.3 — FLYWAY & SCHEMA USER (V2)

### Mục tiêu
Flyway áp dụng schema User đúng với ERD (bảng `users`) mà không sửa V1.

### Cách làm
1. Giữ nguyên `V1__create_users_and_songs.sql`. Không sửa file này.
2. Tạo `V2__users_constraints.sql` (additive) với các thay đổi sau, sau khi D-01 và D-06 đã chốt:
   - Thêm `UNIQUE` cho `uuid` (nếu chưa có; V1 đang khai báo `uuid VARCHAR(255)` không UNIQUE).
   - Thay CHECK role nếu D-06 chọn `ADMIN`/`USER`. Phải đổi giá trị dữ liệu cũ (`ROLE_USER` → `USER`) bằng câu UPDATE có điều kiện, ghi rõ trong migration. Đây là thao tác có rủi ro, cần backup trước và chạy trên bản sao DB.
3. Không xóa bảng `songs` ở Phase này. Bảng `songs` được chuyển đổi ở Phase 4.

### Lưu ý sai lệch
- V1 có `CHECK (role IN ('ROLE_USER', 'ROLE_ADMIN'))`, còn yêu cầu tại mục 4.4 của prompt là hai Role `ADMIN`, `USER`. Đây là sai lệch cần xác nhận D-06 trước khi viết V2.

### DONE
```text
[ ] V1 không bị sửa
[ ] V2 chạy thành công trên DB trống
[ ] V2 chạy thành công trên DB đã có V1 (kiểm tra bằng bản sao)
[ ] flyway_schema_history có đúng V1, V2
```

---

## TASK 2.4 — ENTITY / DTO / REPOSITORY / SERVICE CHO USER

### Mục tiêu
User Entity khớp bảng `users` và không lộ `password` ra ngoài.

### Cách làm
1. `model/User.java`: giữ `@Id @GeneratedValue(IDENTITY)`, `email` UNIQUE, `password` NOT NULL, `uuid` UNIQUE, `role` `@Enumerated(STRING)`.
2. Tạo DTO `UserResponse` (email, displayName, photoUrl, uuid, role). Không có trường `password`.
3. `UserRepository` giữ `findByEmail`, `existsByEmail`.
4. Tạo `UserService` với các hàm: `createUser(email, rawPassword, displayName)` (luôn gán `ROLE_USER`), `findByEmail`, `toResponse(user)`.
5. Hash mật khẩu bằng `PasswordEncoder` (BCrypt). Không lưu plaintext.

### Lưu ý
- Hai enum `Role.ROLE_USER` / `ROLE_ADMIN` hiện tại chưa khớp hoàn toàn với yêu cầu hai Role `ADMIN`/`USER` nếu D-06 chốt đổi. Phải chốt trước khi viết mã.

### DONE
```text
[ ] UserResponse không có password
[ ] createUser luôn gán USER
[ ] Mật khẩu được hash BCrypt
```

---

## TASK 2.5 — PASSWORD ENCODER & CONFIG

### Mục tiêu
Tách BCrypt bean sang `config/PasswordConfig.java` (đề xuất tổ chức lại, không bắt buộc), tránh phụ thuộc vào `SecurityConfig` cho Phase 2.

### Cách làm
- Giữ hoặc chuyển bean `PasswordEncoder` (`BCryptPasswordEncoder`).
- Không thay đổi cấu hình filter chain (thuộc Phase 3).

### DONE
```text
[ ] Bean PasswordEncoder hoạt động
[ ] Test match/encode PASS
```

---

## TASK 2.6 — GLOBAL EXCEPTION HANDLER & RESPONSE LỖI

### Mục tiêu
Lỗi trả về có định dạng thống nhất theo D-07, không lộ stack trace.

### Cách làm
1. Tạo `common/exception/GlobalExceptionHandler.java` với `@RestControllerAdvice`.
2. Xử lý: `MethodArgumentNotValidException` (400), `DataIntegrityViolationException` (409), `Exception` chung (500, không trả stack trace).
3. Tạo `common/response/ErrorResponse.java` theo D-07: `code`, `message`, `timestamp`, `path`.
4. Giữ trường `message` cho tương thích Flutter.

### Lưu ý
- `AdminSongController.uploadSong` hiện trả `e.getMessage()` trực tiếp. Ghi nhận, sửa ở Phase 5.

### DONE
```text
[ ] Lỗi validation trả 400 đúng format
[ ] Không có stack trace trong response
```

---

## TASK 2.7 — HEALTH CHECK & CORS & LOGGING

### Mục tiêu
`/api/health` báo trạng thái ứng dụng và DB, không lộ thông tin nhạy cảm.

### Cách làm
1. Health: giữ endpoint `GET /api/health` tại `AuthController.health()` (không tách controller, không đổi hành vi hiện có để tránh breaking change). Hiện trả `status`, `database`, `cloudStorage`, `totalUsers` (`AuthController.java` dòng 98–99).
2. Không đổi cấu trúc Health trong Phase 2 vì Decision Log và yêu cầu đã xác nhận không quy định thay đổi. Việc ẩn `totalUsers` được ghi là khuyến nghị OPEN (D-14), chỉ thực hiện khi có quyết định riêng.
3. CORS: giữ nguyên cấu hình hiện tại trong `SecurityConfig.java` trong phạm vi Phase 2 vì Decision Log không có quyết định về CORS. Ghi nhận rủi ro `allowedOriginPatterns("*")` kết hợp `allowCredentials(true)` là OPEN (D-15), kiểm tra lại trước khi triển khai production; không thay đổi nếu không có yêu cầu được xác nhận và kiểm thử với Flutter.
4. Logging: cấu hình mức log cơ bản trong `application.yml`, không log password, JWT, `streamToken`, hay query string chứa token (xem Task 7.8).

### DONE
```text
[ ] /api/health trả UP và database UP
[ ] Health: `/api/health` trả `status` và `database` (UP/DOWN); `totalUsers` giữ nguyên hoặc ẩn theo D-14 (OPEN)
[ ] CORS: không thay đổi trong Phase 2; rủi ro ghi nhận theo D-15 (OPEN)
```

---

## TASK 2.8 — TEST BACKEND CORE & POSTGRESQL

### Mục tiêu
Có test tự động cho build, startup, Flyway và persistence User.

### Cách làm
1. Tạo `backend/src/test/resources/application-test.yml` trỏ tới PostgreSQL test (biến môi trường riêng, không dùng DB dev).
2. Viết test:
   - `WaveBoxApplicationTests`: context load.
   - `FlywayMigrationTest`: V1, V2 áp dụng, `flyway_schema_history` đúng.
   - `UserRepositoryTest`: save, findByEmail, existsByEmail, email UNIQUE.
   - `UserServiceTest`: createUser gán `ROLE_USER` (hoặc `USER` theo D-06), mật khẩu được hash.
   - `HealthCheckTest`: `/api/health` trả UP.

### Test cases

| ID | Kiểm tra | PASS | FAIL |
|---|---|---|---|
| T2-01 | Build | `mvn package` thành công | Lỗi compile |
| T2-02 | Startup | App khởi động, log không lỗi Hibernate | Context fail |
| T2-03 | Flyway | V1, V2 đều SUCCESS | Migration lỗi |
| T2-04 | Hibernate validate | Không lỗi schema mismatch | Validation fail |
| T2-05 | Persistence User | Save và đọc lại đúng | Sai dữ liệu |
| T2-06 | Email UNIQUE | Email trùng bị từ chối | Cho phép trùng |
| T2-07 | Password hash | Lưu hash, không plaintext | Lưu plaintext |
| T2-08 | Health trả `status`, `database` | Có đủ hai trường; không lỗi | Thiếu `status` hoặc `database` |

### DONE
```text
[ ] Toàn bộ T2-01..T2-08 PASS, có log đính kèm
```

---

## TASK 2.9 — TÀI LIỆU RUN & BÁO CÁO PHASE 2

### Mục tiêu
Có hướng dẫn chạy và báo cáo Phase 2.

### Cách làm
1. Viết `backend/README.md`: yêu cầu Java 17, PostgreSQL, biến môi trường, lệnh build, lệnh chạy, lệnh test.
2. Viết `docs/REPORT/PHASE-2-BACKEND-CORE.md` với bằng chứng test.

### DONE
```text
[ ] README đủ để chạy lại từ đầu
[ ] Báo cáo Phase 2 có bằng chứng
```

---

## 6. DONE CHECKLIST PHASE 2

```text
[ ] TASK 2.1 — Build PASS, H2 đã gỡ
[ ] TASK 2.2 — Cấu hình PostgreSQL qua env, không secret trong source
[ ] TASK 2.3 — V2 chạy được, V1 không bị sửa
[ ] TASK 2.4 — UserResponse không lộ password, createUser gán USER
[ ] TASK 2.5 — BCrypt hoạt động
[ ] TASK 2.6 — Exception handler theo D-07
[ ] TASK 2.7 — Health trả status và database; CORS giữ nguyên, rủi ro ghi nhận D-15
[ ] TASK 2.8 — Test T2-01..T2-08 PASS
[ ] TASK 2.9 — README và báo cáo
[ ] Không triển khai chức năng Phase 3 trở lên
[ ] Không thay đổi Flutter
[ ] Git status kiểm tra trước khi kết thúc
```

## 7. ĐIỀU KIỆN PHASE 2 DONE

- Spring Boot RUNNING, Java 17, build PASS.
- PostgreSQL CONNECTED, Flyway SUCCESS, Hibernate validate SUCCESS.
- User save/query/UUID PASS.
- BCrypt encode/match PASS, không lưu plaintext.
- Health trả UP cho `status` và `database`.
- Nếu tiêu chí chưa thực hiện được, ghi `[BLOCKED]`, `[FAILED]` hoặc `[NOT TESTED]`.
- Không được tuyên bố DONE chỉ vì ứng dụng khởi động thành công.

## 8. DEPENDENCY

- Phụ thuộc: Phase 1 DONE.
- Là nền cho: Phase 3 (Authentication), Phase 4 (Catalog), Phase 5 (Media), Phase 6 (User Data), Phase 7 (Sync & Release).

## 9. STOP RULE

Sau khi Phase 2 DONE và người dùng xác nhận, DỪNG.

Không tự triển khai JWT, Register/Login đầy đủ, Refresh Token, Logout, Profile, Google Sign-In. Chỉ bắt đầu Phase 3 khi người dùng ghi rõ: `PHASE 2 DONE`.

## 10. KẾT QUẢ THỰC HIỆN 30/11/2026

**PARTIAL / BLOCKED — chưa DONE.** Phase1 vẫn PARTIAL; thực hiện phần nền tảng độc lập theo yêu cầu mới cho phép tiếp tục an toàn. Không mặc định Phase1 DONE và không chốt conflict auth/media/sync.

- Task2.1: gỡ H2; Java17/Maven3.9.16; build package PASS, JAR chỉ PostgreSQL/Flyway trong nhóm database đã kiểm.
- Task2.2: thêm backend/.env.example và .gitignore; env bắt buộc hiện thiếu, startup NOT TESTED.
- Task2.3: BLOCKED — chưa có target/schema/Flyway history để kiểm version và duplicate UUID; không tạo/apply V2, không sửa V1, không thêm constraint entity trước schema.
- Task2.4: UserService/UserResponse có test; luôn ROLE_USER, BCrypt, giữ UUID; persistence/UNIQUE chưa test. Chưa nối lại auth controller trong Phase2.
- Task2.5: tái sử dụng PasswordEncoder bean hiện hữu, test encode/match PASS; không bean trùng.
- Task2.6: ErrorResponse/GlobalExceptionHandler có message, unit/MockMvc tests PASS, không lộ exception detail.
- Task2.7: logging cơ bản đã bổ sung; giữ health/CORS. Hiện health không có database; yêu cầu vừa thêm field vừa giữ cấu trúc là conflict, BLOCKED cho tiêu chí DB health; D-14/D-15 vẫn OPEN.
- Task2.8: 10 unit/MockMvc tests PASS, không skipped; không Spring context/PostgreSQL integration. T2-02..06/T2-08 chưa đủ bằng chứng.
- Task2.9: [runbook](../../backend/README.md) và [báo cáo chi tiết](../REPORT/PHASE-2-BACKEND-CORE.md) đã viết, có bảng file/lệnh/T2-01..08/blocker.

D-06 luôn ROLE_USER/ROLE_ADMIN trong code/DB; mọi nhánh hướng dẫn đổi role ở phần kế hoạch phía trên **không áp dụng**. Không sửa enum/CHECK/V1. Không sửa Flutter, không database/migration/startup, không commit/push/reset/checkout. DỪNG sau phần Phase2 có thể thực hiện; không sang Phase3.
