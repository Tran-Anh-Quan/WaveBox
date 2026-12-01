# Báo cáo Phase 2 — nền tảng Backend/PostgreSQL

Ngày 30/11/2026. Trạng thái **PARTIAL / BLOCKED, chưa DONE**. Thực hiện phần độc lập an toàn theo prompt cho phép tiếp tục khi dependency chưa đủ. Chủ dự án thực hiện toàn bộ Backend; không Agent phụ, không sửa Flutter, không commit/push/reset/checkout.

## 1. Dependency và môi trường

Đã đọc lại Phase1, API Contract, architecture/audit và roadmap. Phase1 mục5B/13 vẫn PARTIAL, không mặc định DONE vì có file. Các conflict auth/media/sync để nguyên, không tự chốt. D-01/D-06/D-07 đủ rõ cho service/error nền tảng. D-14/D-15 OPEN.

`java -version`: Temurin17.0.20.1; `mvn -version`: Maven3.9.16, Java17.0.20.1. Kiểm tra chỉ hiện diện env, không in giá trị: DB_URL/DB_USERNAME/DB_PASSWORD/JWT_SECRET/TEST_DB_URL/TEST_DB_USERNAME/TEST_DB_PASSWORD đều thiếu trong tiến trình. Không dùng credentials từ chat để khởi tạo target test khi chưa có database/user được xác định. psql/docker không có trên PATH tại lần kiểm tra; không kết luận máy không cài PostgreSQL.

Không startup, không JDBC/API, không migration, không DDL/DML. Chưa đọc được schema/Flyway history nên không xác nhận V2 còn trống trên DB. Source chỉ có V1; **không tạo V2** và không thêm UNIQUE entity khi schema chưa được kiểm tra. Kế hoạch preflight/backup/duplicate-null uuid nằm trong backend/README.md mục3. Không tự sửa UUID, không chuyển role, không sửa V1.

## 2. Thay đổi của phiên

| File | Thay đổi |
|---|---|
| backend/pom.xml | Gỡ dependency H2 runtime, giữ PostgreSQL/Flyway và dependency khác |
| backend/.gitignore | Chặn .env/.env.*, .local-data; cho phép .env.example |
| backend/.env.example | Tên biến runtime/test trống, không credentials; không giả định Boot tự nạp dotenv |
| backend/src/main/java/com/wavebox/dto/UserResponse.java | DTO email/displayName/photoUrl/uuid/role, không password |
| backend/src/main/java/com/wavebox/service/UserService.java | create/find/map; trim/lower email, ROLE_USER, BCrypt qua bean hiện hữu, transaction; UUID default User giữ nguyên |
| backend/src/main/java/com/wavebox/common/response/ErrorResponse.java | code,message,timestamp,path |
| backend/src/main/java/com/wavebox/common/exception/GlobalExceptionHandler.java | Validation/MVC400, integrity409, generic500, access denied403; lỗi generic, không log exception message/stack; path không query |
| backend/src/main/resources/application.yml | Chỉ bổ sung logging INFO, SQL/bind hạn chế; không thay datasource/JWT/B2/Flyway |
| backend/src/test/java/com/wavebox/service/UserServiceTest.java | BCrypt/ROLE_USER/DTO, normalize, invalid không write |
| backend/src/test/java/com/wavebox/common/GlobalExceptionHandlerTest.java | validation, JSON hỏng,409,500,405 giữ đúng status và message |
| backend/src/test/java/com/wavebox/common/FoundationConfigurationTest.java | Bean BCrypt hiện hữu, CORS không đổi, placeholder thiếu không fallback, YAML OFF đúng string |
| backend/src/test/resources/application-test.yml | TEST_DB_* riêng, không fallback dev; chưa có integration test dùng profile |
| backend/README.md | Build/runbook/env/preflight read-only, migration an toàn và test còn chờ |
| docs/phase/PHASE-2-BACKEND-CORE-POSTGRESQL.md | Ghi kết quả thực hiện và dependency/blocker, không đánh checklist chưa đủ |
| docs/REPORT/PHASE-2-BACKEND-CORE.md | Báo cáo này |

UserService chưa nối vào register/login để không refactor auth ngoài Phase2. JSON role DTO là USER/ADMIN cho Flutter; entity/DB vẫn ROLE_USER/ROLE_ADMIN. Không tạo PasswordEncoder thứ hai. Song/User/repositories/schema không cần sửa khi chưa có schema thực tế để đối chiếu constraint mới. Service giới hạn BCrypt72 byte để tránh cắt âm thầm; chỉ áp dụng service mới, chưa đổi register hiện hữu.

Handler không thay catch/response trực tiếp của AdminSongController, nên nguy cơ lộ exception ở media cũ còn ở Phase5. Handler không thay auth filter/error chain. Logging mới chỉ nền tảng, không khẳng định đã che mọi log storage/token của source cũ.

## 3. Task 2.1–2.9

| Task | Trạng thái | Bằng chứng / thiếu |
|---|---|---|
| 2.1 | PASS build/Java/PostgreSQL-only artifact | Maven package success; JAR có postgresql42.6.2/flyway9.22.3, không h2 |
| 2.2 | PARTIAL | .env.example/ignore xong, placeholder required được test; startup thiếu env chưa test context |
| 2.3 | BLOCKED | Chưa DB/schema/history/duplicate UUID; không tạo hoặc apply version chưa kiểm tra |
| 2.4 | PARTIAL | Service/DTO có unit tests; constraint UUID/persistence chưa thực hiện |
| 2.5 | PASS unit | Dùng PasswordEncoder bean SecurityConfig hiện hữu, encode/match test |
| 2.6 | PASS unit/MockMvc standalone | message-compatible400/409/500, không chi tiết nội bộ; chưa full-context HTTP |
| 2.7 | PARTIAL/BLOCKED | Logging cơ bản xong; CORS/health giữ nguyên. Task yêu cầu database field nhưng cấm đổi response; chờ thống nhất contract, không tự thêm field |
| 2.8 | PARTIAL | Unit tests PASS; context/PostgreSQL integration chưa viết/chạy khi chưa có target an toàn |
| 2.9 | PASS tài liệu | Runbook và report có điều kiện startup/preflight, không khẳng định runtime |

Health hiện vẫn status/framework/cloudStorage/totalUsers tại AuthController:93–100, không database. D-14 chỉ giữ totalUsers; mâu thuẫn của Task2.7 về mở rộng health được ghi BLOCKED, chưa đổi thành quyết định. CORS wildcard+credentials giữ nguyên D-15.

## 4. Lệnh và kết quả

- `mvn -f backend/pom.xml -B test`: BUILD SUCCESS,6 tests,0 failure/error/skipped (lần đầu).
- `mvn -f backend/pom.xml -B clean package`: BUILD SUCCESS,9 tests,0 failure/error/skipped; tạo executable JAR. Lệnh shell tổng có exit1 do `git check-ignore backend/.env.example` trả1 khi file **không bị ignore** đúng mong đợi; không phải Maven fail.
- `git check-ignore backend/.env backend/.env.local backend/.local-data/auth.trace.db`: cả3 bị ignore; .env.example không ignore.
- `jar tf ... | Select-String ...`: postgresql42.6.2,flyway-core9.22.3; không H2.
- `mvn -f backend/pom.xml -B package` lần cuối: BUILD SUCCESS, **10 tests, 0 failure, 0 error, 0 skipped**, exit0, tổng Maven8.064s. FoundationConfigurationTest4, GlobalExceptionHandlerTest3, UserServiceTest3; báo cáo XML/text ở backend/target/surefire-reports. Test YAML xác nhận OFF là chuỗi, không boolean.

Có warning commons-logging trùng spring-jcl và JVM CDS Mockito; không lỗi build, không tự mở rộng dependency cleanup. Tests standalone không bật context/Flyway. Mật khẩu unit test sinh ngẫu nhiên chỉ kiểm BCrypt, không dùng làm env runtime hoặc báo PASS database giả.

## 5. Ma trận T2-01..T2-08

| ID | Kết quả | Bằng chứng |
|---|---|---|
| T2-01 | PASS | Maven clean package success,Java17 |
| T2-02 | BLOCKED / NOT TESTED | Thiếu env, Phase1 chưa đủ, không startup |
| T2-03 | BLOCKED / NOT TESTED | Chưa schema/history/version; chưa migration mới |
| T2-04 | NOT TESTED | Chưa Hibernate context với PostgreSQL |
| T2-05 | NOT TESTED | Mockito save không thay persistence thực |
| T2-06 | NOT TESTED | Email UNIQUE chỉ có V1/source, chưa thử PostgreSQL test |
| T2-07 | PASS unit; persistence NOT TESTED | Service và bean BCrypt encode/match PASS |
| T2-08 | BLOCKED | Chưa database field/health runtime, giữ D-14 theo prompt |

Không đánh toàn Phase2 DONE. Cần target PostgreSQL test riêng và env thật, preflight/backup/schema/history, quyết định về health để đóng Task2.7, và giải quyết dependency Phase1. Sau đó mới xác định version migration, kiểm duplicate/null UUID, viết/chạy integration tests trên DB trống và bản sao V1, không DB thật làm fixture.

## 6. Git trước/sau

Trước phiên đã có7 tracked file sửa: pom,WaveBoxApplication,SecurityConfig,AuthController,JwtUtils,application.yml và music_app/docs/PHASE3 cũ. Phiên chỉ đổi thêm pom (gỡ H2),application.yml(logging), các file Backend/docs mới kể trên. Numstat các tracked file còn lại giữ: WaveBoxApplication0/2,SecurityConfig1/3,AuthController0/28,JwtUtils1/1,tài liệu cũ343/1730. V1 hash trước/sau `58302de2ba66cdd77f763ff9b6796eeffd2ef25d`. `git diff --check` không lỗi ở lần kiểm tra. Không chứng nhận clean Git vì thay đổi người dùng còn nguyên. Không sửa Flutter hoặc Phase3–7.

**DỪNG tại Phase2, không triển khai Phase3.**
