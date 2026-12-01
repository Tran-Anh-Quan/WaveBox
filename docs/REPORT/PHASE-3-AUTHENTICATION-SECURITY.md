# Báo cáo Phase 3 — Authentication & Security

30/11/2026. **PARTIAL / BLOCKED, chưa DONE**. Phạm vi Backend/tài liệu, không Flutter/Phase4+, không Agent phụ/commit/push/reset/drop. Kế thừa User, repository, UserService, JWT/filter, SecurityConfig và PasswordEncoder hiện hữu.

## 1. Dependency thực tế

Đọc Phase3, Decision Log/contract Phase1, báo cáo Phase2 và source/diff trước sửa. Phase1 và2 vẫn PARTIAL về quyết định/runtime; không tự đóng gate. Env DB_PASSWORD/JWT_SECRET/TEST_DB_URL/TEST_DB_USERNAME/TEST_DB_PASSWORD/GOOGLE_CLIENT_ID hiện không có (chỉ kiểm presence, không in giá trị). Không dùng env giả để startup hoặc báo DB PASS.

C-06/C-07 **NEED DECISION**: TTL access/refresh, transport, rotation/reuse/concurrent refresh và access JWT sau logout. Chưa làm refresh/logout, store hash hoặc migration. Thu hồi refresh không mặc nhiên thu hồi access; hiện không endpoint logout server. TTL access giữ24h. Google **BLOCKED**: thiếu Client ID và policy provider identity/email collision/linking; không verifier, endpoint hay mock success. Không tự link user qua email.

Schema/history/Flyway/duplicate UUID chưa đọc được, không tạo version migration mới. V1 giữ nguyên. Không startup full application, PostgreSQL/DML/DDL/API thật; chỉ MVC slice với mock repository.

## 2. Những gì đã triển khai

- RegisterRequest/LoginRequest/AuthResponse/ProfileRequest trong dto hiện tại; không tạo tầng auth/JWT config trùng. Register role injection bị bỏ qua; ROLE_USER luôn do UserService gán. BCrypt và giới hạn72 byte UTF-8. Register/login giữ200 token/user, wire role USER/ADMIN, DB/entity/JWT vẫn ROLE_USER/ROLE_ADMIN. Password/token DTO không để lộ qua toString.
- AuthController dùng constructor injection; @Valid register/login; trùng email409, sai credentials401 chung. GET /me và PUT /profile dùng principal email và repository server. Profile chỉ bind displayName/photoUrl, không-null mới cập nhật, không lấy chủ tài khoản từ body. max255 theo schema; URL/empty policy chi tiết còn chờ contract, không tự đặt chuẩn mới. Response200 UserResponse không password. operationId chưa có receipt, không tuyên bố idempotency.
- JwtUtils giữ các method hiện hữu; thêm claim typ=access, yêu cầu exp/iat/sub/uuid và role hợp lệ; signature/expiry do JJWT. Secret kiểm khi khởi tạo bean, không default; TTL dương. Không phát refresh/stream token trong Phase3 chưa đủ dependency.
- JwtAuthFilter parse access một lần, đối chiếu email/uuid/role với repository, user không tồn tại hoặc mismatch401. Malformed/signature/type/expiry401, repository unavailable503. Không log header/token; principal vẫn email để tương thích upload. Token cũ không typ cần đăng nhập lại. Token lỗi bị từ chối cả khi gọi public endpoint.
- SecurityConfig chỉ public register/login/google thay auth wildcard; routes songs/files/health,CORS giữ hiện trạng. JSON401/403 có message. /me/profile và auth route khác cần xác thực. Google public matcher chưa có mapping, không thể coi provider integration đã chạy.
- Bootstrap D-08 dùng env flag mặc địnhfalse; kiểm email/password khi bật; chỉ tạo ROLE_ADMIN nếu chưa có Admin và email chưa tồn tại; collision báo lỗi, không nâng quyền. BCrypt, không log email/password, yêu cầu tắt flag sau tạo. Transaction PostgreSQL advisory lock tuần tự hóa nhiều bootstrap instance; chưa kiểm chứng DB lock/concurrency thực tế. Không có schema mới. Hai instance ứng dụng bootstrap hợp tác cùng key; không cam kết chặn thao tác cấp Admin ngoài luồng này.
- Tắt UserDetailsServiceAutoConfiguration mặc định vì JWT riêng, tránh user/password development tự sinh; không tạo security config/PasswordEncoder thứ hai. MVC slice cũng exclude riêng vì slice import auto-config độc lập.
- GlobalExceptionHandler thêm AuthenticationException401 chung; health giữ nguyên status/framework/cloudStorage/totalUsers. Password change không triển khai D-10.

## 3. File của phiên

Sửa: WaveBoxApplication.java, controller/AuthController.java, config/SecurityConfig.java, security/JwtUtils.java, security/JwtAuthFilter.java, repository/UserRepository.java (existsByRole), service/UserService.java (updateProfile), common/exception/GlobalExceptionHandler.java; backend/.env.example, backend/README.md, docs/API_CONTRACT.md, docs/phase/PHASE-3-AUTHENTICATION-SECURITY.md.

Thêm: dto/RegisterRequest.java,LoginRequest.java,AuthResponse.java,ProfileRequest.java; service/AdminBootstrap.java; test/security/JwtUtilsTest.java,AuthSecurityTest.java; test/service/AdminBootstrapTest.java; báo cáo này. Các đường dẫn Java tương đối backend/src/main/java/com/wavebox; test tương đối backend/src/test/java/com/wavebox. Không đổi pom/dependency trong Phase3, không sửa User/Role/V1/Song/catalog/media source.

## 4. Kiểm thử và task

`mvn -f backend/pom.xml -B test` lần đầu: BUILD SUCCESS26 tests0 failures/errors/skipped. `mvn -f backend/pom.xml -B clean package`: BUILD SUCCESS27 tests0 failures/errors/skipped, tạo executable JAR, Maven25.361s. Lần build này MVC slice còn auto-generate development user; đã loại auto-config trong MVC test riêng và chạy lại package **Lần cuối `mvn -f backend/pom.xml -B package`: BUILD SUCCESS,27 tests,0 failures,0 errors,0 skipped, exit0, Maven15.935s; log không còn generated development password.**

Bộ test: FoundationConfigurationTest4,GlobalExceptionHandlerTest3,UserServiceTest3 giữ từ Phase2; JwtUtilsTest4,AuthSecurityTest8,AdminBootstrapTest5 mới. Tests mật mã dùng key/password sinh trong bộ nhớ, không credentials thật; không in token/password ứng dụng. MVC filter chain là thật, UserRepository/B2/SongRepository mock. Không dùng H2 hoặc DB thật. Các log development password do Boot ở lần test đầu là dữ liệu test tự sinh, không phải credentials ứng dụng; lần cuối phải xác nhận không còn.

| Task | Trạng thái |
|---|---|
| 3.1 | Triển khai, MVC PASS; PostgreSQL persistence chưa test |
| 3.2 | JWT/filter triển khai, unit/MVC PASS; full startup DB chưa test |
| 3.3 | NEED DECISION/BLOCKED, chưa refresh/store/migration |
| 3.4 | /me/profile MVC PASS; logout BLOCKED theo3.3 |
| 3.5 | BLOCKED, không Google Client ID/account linking policy |
| 3.6 | ROLE_ADMIN/ROLE_USER và permission MVC PASS; PostgreSQL chưa test |
| 3.7 | OUT OF SCOPE D-10 |
| 3.9 | Code/unit PASS; lock/startup/persistence thực NOT TESTED |
| 3.8 | Unit/MVC PASS, HTTP server/PostgreSQL thực BLOCKED |

## 5. Ma trận T3-01..T3-32

PASS unit/MVC bên dưới không phải PASS PostgreSQL/runtime. Không skip test để báo toàn bộ32 PASS; những case chưa có implementation ghi đúng trạng thái.

| ID | Bằng chứng | Trạng thái |
|---|---|---|
| T3-01 | AuthSecurityTest register200/token/user | PASS MVC, DB NOT TESTED |
| T3-02 | Body role ADMIN, capture User vẫn ROLE_USER/BCrypt | PASS MVC, DB NOT TESTED |
| T3-03 | existsByEmail mock ->409 | PASS MVC; UNIQUE race DB NOT TESTED |
| T3-04 | Password ngắn400 | PASS MVC |
| T3-05 | Sai password/không email đều401 thông báo chung | PASS MVC |
| T3-06 | ADMIN token đến upload file rỗng400, qua quyền | PASS MVC; không upload/storage thật |
| T3-07 | Không token admin401 | PASS MVC |
| T3-08 | Sai signature401 | PASS unit/MVC |
| T3-09 | Expired401 | PASS unit/MVC |
| T3-10 | Signed refresh/stream type401 | PASS unit/MVC, issuer refresh chưa làm |
| T3-11 | Refresh hợp lệ | NEED DECISION/NOT TESTED |
| T3-12 | Refresh reuse | NEED DECISION/NOT TESTED |
| T3-13 | Refresh expiry | NEED DECISION/NOT TESTED |
| T3-14 | DB refresh hash | BLOCKED/NOT TESTED, chưa bảng |
| T3-15 | Logout/reuse refresh | NEED DECISION/NOT TESTED |
| T3-16 | /me không token401 | PASS MVC |
| T3-17 | Profile role injection vẫn USER | PASS MVC |
| T3-18 | Updated principal User, không lookup email body | PASS MVC; DB2-user persistence NOT TESTED |
| T3-19 | Google token thật valid | BLOCKED/NOT TESTED |
| T3-20 | Google signature invalid | BLOCKED/NOT TESTED |
| T3-21 | Google audience invalid | BLOCKED/NOT TESTED |
| T3-22 | Google expiry | BLOCKED/NOT TESTED |
| T3-23 | Google thiếu idToken400 | BLOCKED/NOT TESTED, chưa endpoint |
| T3-24 | USER multipart upload403 | PASS MVC |
| T3-25 | ADMIN upload không403, file rỗng400 | PASS MVC |
| T3-26 | Anonymous admin401 | PASS MVC |
| T3-27 | Signed SUPER_ADMIN401 | PASS unit/MVC |
| T3-28 | Token role khác repository401 | PASS MVC |
| T3-29 | Bootstrap enabled capture ROLE_ADMIN BCrypt | PASS unit, DB/lock NOT TESTED |
| T3-30 | Admin có sẵn không save | PASS unit |
| T3-31 | Disabled không repository interaction | PASS unit |
| T3-32 | Thiếu password báo exception cấu hình | PASS unit; full startup NOT TESTED |

Kiểm thêm: token thiếu typ/identity/expiration; user đã xóa; UUID khác; weak signing key; email bootstrap collision không promote. Chưa test JWT datasource outage503, bootstrap advisory lock concurrent PostgreSQL hoặc đầy đủ startup configurations; không tuyên bố những phần đó PASS.

## 6. Bảo toàn và điều kiện còn thiếu

Git status/diff trước sửa có7 tracked file sửa và các file Phase2/docs untracked. Giữ thay đổi người dùng; không sửa Flutter hoặc music_app/docs. V1 hash trước/sau `58302de2ba66cdd77f763ff9b6796eeffd2ef25d` khớp. `git diff --check` PASS; lint5 file auth/config mới sửa không có lỗi. Pom25/7,application.yml42/29 và tài liệu music_app343/1730 giữ numstat baseline Phase3; các thay đổi auth đúng phạm vi mô tả. Không chứng nhận byte-level cho toàn repo. Không commit/push/reset/checkout. Không migration/DDL/DML/runtime DB. Build Maven clean chỉ xóa target build, không DB.

Cần chốt C-06/C-07 và Google identity policy, cung cấp env thật/test DB riêng, kiểm schema/history/backup rồi kiểm thử PostgreSQL/startup/HTTP/2-user ownership/constraint/concurrency trước DONE. Không thực hiện Phase4+. **DỪNG tại Phase3.**
