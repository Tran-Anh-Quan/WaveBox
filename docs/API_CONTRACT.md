# API Contract WaveBox — Phase 1

Phiên bản audit 30/11/2026; trạng thái PARTIAL, chưa phải contract được triển khai đầy đủ. Chuẩn quyết định: [Phase 1 mục 5A](phase/PHASE-1-AUDIT-ARCHITECTURE-API-CONTRACT.md#5a-decision-log-chuẩn-tham-chiếu-cho-toàn-bộ-bộ-7-phase); mục 5B ghi NEED DECISION. Không có endpoint nào được kiểm chứng runtime trong phiên này. Báo cáo bằng chứng: [audit](REPORT/PHASE-1-AUDIT.md), [kiến trúc](REPORT/PHASE-1-ARCHITECTURE.md).

## 1. Quy ước chung

Base path `/api`, JSON UTF-8, request camelCase. Số id catalog/PK trả numeric Long; uuid user/playlist là public mapping, không thay PK BIGINT (D-01/D-02). Thời gian public hiện dùng epoch milliseconds. Không đưa password/hash, JWT secret, key storage vào response/log. Chỉ token được cấp cho client ở response auth/token tương ứng; tài liệu không chứa token thật.

Auth ký hiệu: P = public; U = Bearer access JWT hợp lệ ROLE_USER hoặc ROLE_ADMIN; A = chỉ ROLE_ADMIN; R = chứng thực bằng refresh credential, chi tiết chưa chốt. JSON user.role giữ USER/ADMIN như AuthController hiện tại; DB/entity/JWT/security giữ ROLE_USER/ROLE_ADMIN (D-06). Principal resolve user server; không dùng userId/ownerId từ body để chọn chủ dữ liệu. Mọi user API chỉ truy cập chính user, kể cả ADMIN. Playlist người khác trả404.

Trạng thái: HIỆN HỮU = có mapping source, chưa runtime; DỰ KIẾN = chưa có mapping; LOẠI = ngoài public contract. Mọi lỗi dự kiến có `{ "message": "..." }` (D-07), có thể thêm code; không thay bằng envelope khiến Flutter mất message. Các lỗi hiện hữu chưa đồng nhất phải được phân biệt với mục tiêu này.

Validation dự kiến: id song/artist/album là số nguyên dương vừa Long, không tồn tại404; malformed400; role ngoài enum không hợp lệ. Các field chủ tài nguyên và role phải bỏ qua/không bind vào DTO ghi; không được nâng quyền. Request JSON hỏng400. Endpoint U/A: thiếu/sai/hết hạn token401; U gọi A403. Lỗi server500, storage unavailable503, không lộ thông tin nội bộ. Source hiện chưa cấu hình JSON authentication entry point/access denied handler nên status/body thực tế 401/403 **NOT TESTED**, không suy từ contract.

## 2. DTO và pagination

| DTO | Trường cần giữ / mục tiêu | Bằng chứng / mức chốt |
|---|---|---|
| AuthResponse hiện tại | token, user | AuthController:43–53,82–90; register user không có photoUrl, login có photoUrl |
| User | email,displayName,photoUrl,uuid,role; không password | AuthController:45–50; DTO chuẩn dự kiến Phase2 |
| Song hiện tại | id,title,artist,album,genre,streamUrl,coverUrl,durationMs,fileSize,format,uploadedBy,createdAt | SongController:123–136; Song.java:13–53 |
| Song mở rộng | artistId,albumId,genreId,playCount,updatedAt | Phase4 Task4.1/4.2, DỰ KIẾN |
| Playlist | id numeric server,uuid,name,description,coverUrl,ownerId,createdAt,updatedAt; detail có songs | SyncService:163–175, Phase6 Task6.2; ownership server-derived |
| Favorite/History restore item | songId,title,artist,album,data,durationMs,ownerId; thêm likedAt/playedAt tương ứng | SyncService:179–216; data cần có vì caller không đọc streamUrl ở restore |
| Downloads metadata | songId,status,downloadedAt; không filePath hoặc local fileSize | Phase6 mục5.5; D-05/D-12 |
| Page<T> dự kiến catalog | content và thông tin page/size/totalElements/totalPages | content được SongRepository:39–41 chấp nhận; chi tiết envelope là đề xuất, NEED DECISION |

Pagination theo Phase4: songs page0,size20,max100; artist/album/search cần chốt default/max cụ thể. Trending/new-releases và Phase6 history/downloads default20,max50. page phải không âm; size dương. **NEED DECISION** khi vượt max:400 hay clamp; contract không tự chọn trong hai lựa chọn của Phase6. History sort playedAt DESC; playlist updatedAt DESC; songs createdAt DESC mặc định; sort/order chỉ whitelist, không nối SQL. Thứ tự phụ khi timestamp bằng nhau cần xác định ở implementation để paging ổn định.

Restore: GET playlists/favorites/history cần JSON array theo SyncService:160–216. Favorites chỉ fav=true. History vẫn phải giữ D-04 paging20/max50/cap500: mảng mỗi trang không đồng nghĩa restore đầy đủ. Chưa có lựa chọn đã duyệt cho paginated envelope/headers hay restore mở rộng. C-05 BLOCKED nghiệm thu restore đầy đủ. Không trả toàn500 ở một trang để lách D-04; không tự tạo endpoint restore mới.

## 3. API hiện hữu và thay đổi dự kiến

Các path bên dưới đều đầy đủ, status2xx hiện hữu lấy từ source; status mục tiêu ở API mới chưa được coi là đã chạy.

| Method / path | Trạng thái; auth | Request / validation | Response / status | Ownership / tương thích / nguồn |
|---|---|---|---|---|
| POST `/api/auth/register` | HIỆN HỮU; P | email,password,displayName; trim/lower email, có @; password>=6; role bị bỏ qua | 200 AuthResponse;400 email/password;409 email trùng | Luôn ROLE_USER; Phase3 DTO email validation chặt hơn dự kiến; AuthController:56–91, AuthRepository:31–39 |
| POST `/api/auth/login` | HIỆN HỮU; P | email,password | 200 AuthResponse;401 message chung sai tài khoản/mật khẩu | AuthController:30–53; không đổi token/user |
| GET `/api/health` | HIỆN HỮU; P | Không body | 200 status,framework,cloudStorage,totalUsers khi count thành công; chưa database field | AuthController:93–100. D-14 OPEN, không tự ẩn totalUsers; DB failure mapping chưa có |
| GET `/api/songs` | HIỆN HỮU; P | Hiện bỏ qua filter/paging; dự kiến search,genre,artistId,albumId,page,size,sort,order | Hiện200 Song[]; dự kiến pagination theo mục2 | SongController:94–100; **có side effect save DB**, không gọi audit; Phase4 phải gỡ |
| GET `/api/songs/{id}` | HIỆN HỮU; P | Long id | Hiện200 Song hoặc404 rỗng; dự kiến404 message | SongController:107–112; presign trong detail chưa đáp ứng media auth C-08 |
| POST `/api/admin/songs/upload` | HIỆN HỮU; A | multipart file bắt buộc,cover tùy chọn,title,artist,album,genre | 200 message,uploadedBy,role,storage,bucket,song;400 file rỗng;500 exception message hiện tại | AdminSongController:43–115; Phase5 validation/error chuẩn hóa; không phải upload downloads metadata |
| POST `/api/admin/songs/{id}/cover` | HIỆN HỮU; A | multipart cover bắt buộc; id numeric | 200 message,coverUrl,song;400 rỗng;404 rỗng;500 | AdminSongController:122–151; ảnh policy chưa chốt C-15 |
| GET `/api/files/**` | HIỆN HỮU nhưng LOẠI public contract | URI path/Range | Hiện200/206 ResourceRegion,404 rỗng | SongController:144–173; Phase5 thay bằng songId, không coi route này được phép trong contract mới |

## 4. Auth dự kiến — Phase 3

| Method / path | Auth | Request / validation | Response / status | Quy tắc / mức chốt |
|---|---|---|---|---|
| POST `/api/auth/google` | P | idToken bắt buộc; verify signature,issuer,audience,expiry | 200 token+user;400 thiếu;401 token sai; lỗi cấu hình không cấp JWT | Phase3 Task3.5; AuthRepository:49–59 đã gọi; thiếu GOOGLE_CLIENT_ID BLOCKED. Account linking/verified email policy chưa được đặc tả, NEED DECISION trước linking |
| POST `/api/auth/refresh` | R | Refresh credential; transport/body/cookie NEED DECISION | Dự kiến200 token,user/refreshToken theo schema cần duyệt;401 invalid/expired/reused | Phase3 Task3.3 đề xuất hash,rotation,reuse revoke; chưa được D-01..15 phê duyệt chi tiết; C-07 |
| POST `/api/auth/logout` | U và refresh được gửi kèm theo thiết kế Phase3 | Revoke refresh của chính user; transport chưa chốt | 2xx message, status200/204 NEED DECISION;401 credential không hợp lệ | Không hứa access JWT cũ lập tức401 (C-06); Flutter chưa gọi server logout |
| GET `/api/auth/me` | U | Không body; resolve user từ principal | 200 User;401 user/token không hợp lệ | Phase3 Task3.4; không nhận userId |
| PUT `/api/auth/profile` | U | displayName,photoUrl tùy chọn; sync thêm operationId. Không nhận role,email,uuid | 200 User hoặc envelope chưa chốt;400 invalid;401 | AuthRepository:62–67,SyncService:142–146 không đọc response; độ dài/url validation cụ thể NEED DECISION |

Không có PUT `/api/auth/password` (D-10). Bootstrap Admin không phải API: ADMIN_BOOTSTRAP_ENABLED/EMAIL/PASSWORD theo D-08; không hardcode hoặc public ADMIN register. Refresh TTL, access TTL15 phút thay24h, refresh store/reuse và cơ chế access revocation đều chưa được chốt; không coi logout chỉ xóa token client là thu hồi server.

## 5. Catalog dự kiến — Phase 4

Tất cả endpoint bảng này P, read-only, không ownership user, 200 khi hợp lệ;400 tham số sai; detail404 không tồn tại;500 lỗi chung. Không trả file/binary hoặc URL làm vô hiệu media authentication. Thiết kế DTO detail cụ thể ngoài trường đã có cần hoàn thiện sau C-08.

| Method / path | Request / paging | Response | Nguồn |
|---|---|---|---|
| GET `/api/artists` | page,size; giới hạn chưa chốt | Artist[]/Page<Artist> NEED DECISION; id,name,coverUrl,bio | Phase4 Task4.4; client chưa gọi trực tiếp |
| GET `/api/artists/{id}` | numeric id | Artist detail, albums và tác phẩm tiêu biểu; limit nested chưa chốt | Phase4 Task4.4 |
| GET `/api/albums` | artistId,releaseYear,page,size | Album list/Page; id,title,artistId,artistName,coverUrl,releaseYear | Phase4 Task4.4 |
| GET `/api/albums/{id}` | numeric id | Album kèm songs; nested paging chưa chốt | Phase4 Task4.4 |
| GET `/api/genres` | Không body | Genre[] id,name,coverUrl, không trùng name | Phase4 Task4.5 |
| GET `/api/search` | q,type=song/artist/album; query tham số hóa, không injection | Kết quả giới hạn theo type; wrapper/limit NEED DECISION | Phase4 Task4.6; LIKE chưa phải full-text engine |
| GET `/api/songs/trending` | page0,size20,max50 | Song list/Page, playCount DESC | Phase4 Task4.7; không tăng count khi GET |
| GET `/api/songs/new-releases` | page0,size20,max50 | Song list/Page, createdAt DESC | Phase4 Task4.7 |

Bổ sung validation/paging cho songs/list/detail ở mục3. Không tự thêm CRUD catalog Admin ngoài upload/cover/metadata đã nằm bộ Phase. T4-19 ghi history cần Phase6; T4-20 replay cần Phase7, chưa thể PASS tại Phase4.

## 6. Media và metadata dự kiến — Phase 5

| Method / path | Auth | Request / validation | Response / status | Căn cứ / giới hạn |
|---|---|---|---|---|
| GET `/api/songs/{id}/stream-token` | U | numeric id, không body | 200 streamToken,expiresAt;401 access sai;404 song thiếu | D-09: TTL5 phút,typ=stream,songId và user scope; expiresAt format epoch millis đề xuất cần thống nhất |
| GET `/api/songs/{id}/stream` | U hoặc streamToken đúng song | Range bytes hợp lệ, không nhận file path | 200 đầy đủ khi không Range;206 Content-Range/Accept-Ranges;416 bytes */size;400 range malformed chưa chốt;401/403 token scope;404 file/song;503 storage | Phase5 Task5.4–5.7. Proxy hay redirect/presign NEED DECISION C-08; token không dùng cho API khác |
| GET `/api/songs/{id}/download` | U; quyền streamToken ở download NEED DECISION | numeric id; sanitize filename | 200 file đầy đủ,Content-Disposition attachment;401;404;503 | D-05: audio về thiết bị; không tự ghi metadata khi chưa xác nhận tải. Range/resume download chưa chốt |
| PUT `/api/admin/songs/{id}` | A | JSON title,artist,album,genre tùy chọn; trim,không chuỗi rỗng | 200 Song/response envelope cần chốt;400;404;503 nếu storage liên quan | Phase5 Task5.3B; giữ stream/storage/duration; updatedAt,nguồn metadata; DỰ KIẾN, không còn chỉ đề xuất thêm endpoint |

Upload hiện hữu mở rộng: audio max50MB (multipart tổng request cũng50MB hiện tại), whitelist MIME/magic, cover policy5MB đề xuất; custom input > ID3v2 > ID3v1 > filename > default theo từng field. title max255. Find-or-create artist/album/genre và album đúng artist, UTF-8; metadata_source/needsReview là dự kiến V5, default genre NEED DECISION. 400 invalid,403 non-admin,413 file quá giới hạn (Phase5 còn cho phép400, cần chốt); cover lỗi fallback thay vì toàn upload fail theo policy chưa duyệt chi tiết C-15. Audio format ngoài MP3 cần chứng minh parser/thời lượng, không mặc định đã hỗ trợ chỉ nhờ đuôi file.

Không log token, query token, presigned URL. Không trả presigned2h từ catalog public để thay auth D-09 khi chưa chốt C-08. B2 error không âm thầm fallback production. `/api/files/**` deprecated/removed khỏi public contract. DELETE `/api/admin/songs/{id}` và POST `/api/admin/storage/sync` chưa nằm contract (D-11).

## 7. Dữ liệu cá nhân dự kiến — Phase 6

Tất cả yêu cầu U, scope user từ principal, kể cả ADMIN. Auth401/non-owner404, JSON error message; không có truy vấn theo userId client. FK song phải tồn tại server; song local-only NEED DECISION C-18.

| Method / path | Request / validation | Response / status mục tiêu | Quy tắc / compatibility |
|---|---|---|---|
| GET `/api/playlists` | Không body; sort updatedAt DESC; paging chưa chốt | 200 Playlist[] cho restore | SyncService:160–177; không tự đổi thành Page |
| POST `/api/playlists` | playlistUuid,name,description,createdAt,operationId theo caller; localId chỉ có trong Phase6 cũ | 201 Playlist mới; replay200/201 cần chốt receipt;400 invalid | C-03: không bắt localId chưa gửi; mapping UUID/localId cần duyệt; tên nonblank |
| GET `/api/playlists/{playlistKey}` | public playlistUuid; legacy server numeric fallback cần duyệt | 200 Playlist kèm songs;404 không có/quyền | Không coi local integer là server id |
| PUT `/api/playlists/{playlistKey}` | name,coverUrl theo Phase6; caller rename gửi playlistUuid,name,operationId | 200 Playlist;400;404 | Đổi của chính user; server cập nhật updatedAt |
| DELETE `/api/playlists/{playlistKey}` | operationId query | 2xx message/rỗng;200/204 và replay missing cần chốt | Cascade playlist_songs; ownership404 |
| POST `/api/playlists/{playlistKey}/songs` | songId,playlistUuid,operationId | 2xx;404 song/playlist; duplicate200 hay409 NEED DECISION | Không dùng POST /songs/{songId}; không trùng cặp playlist/song |
| DELETE `/api/playlists/{playlistKey}/songs/{songId}` | operationId query | 2xx;404 non-owner; status khi missing cần chốt | Replay phải cùng kết quả, không ghi thêm |
| GET `/api/favorites` | Không body; chỉ fav=true | 200 FavoriteRestoreItem[] | D-03; không trả false cho restore |
| POST `/api/favorites` | songId,fav,operationId | Dự kiến200 message/state;400 invalid;404 song | BOOLEAN và false giữ dòng, PK(user,song); wire0/1 cần adapter được duyệt C-04; không DELETE |
| GET `/api/history` | page0,size20,max50,playedAt DESC | 200 array/page chưa chốt C-05 | Max500/user D-04; không hứa restore500 từ một trang |
| POST `/api/history` | op=PUSH_HISTORY: songId,playedAt,operationId; op=CLEAR_HISTORY:operationId | Dự kiến200 message;400 unknown/malformed;404 song khi push | Cả hai op theo Flutter; push insert+play_count+cap cùng transaction; clear không decrement play_count D-13 |
| DELETE `/api/history` | Không body; idempotency transport query nếu cần duyệt | 2xx message/rỗng;200/204 cần chốt | Có trong Phase1/6; compatibility bổ sung, caller clear dùng POST |
| GET `/api/downloads` | page0,size20,max50 | 200 danh sách metadata; envelope cần chốt | Không restore audio máy cũ; chưa thấy caller GET downloads trong Flutter hiện tại |
| POST `/api/downloads` | op=DOWNLOAD_SONG/DELETE_DOWNLOAD,songId,operationId; filePath bỏ qua | Dự kiến200 message;400 op khác;404 song khi ghi | PK(user,song), upsert không trùng, xóa riêng user; không upload audio; không HTTP DELETE |

playedAt là epoch millis theo caller; quy tắc thời gian tương lai/giá trị thiếu NEED DECISION. Replay history với operationId không tăng play_count lần2. Validation operationId UUID, scope user và store ở mục8; dữ liệu không có operationId không được tuyên bố exactly-once. Idempotency fav/download là state upsert không thay thế receipt chống replay thao tác cũ ghi đè state mới.

## 8. Sync và idempotency — Phase 7

POST `/api/sync` (DỰ KIẾN,U) nhận operations array tối đa50, mỗi item operationId UUID,op,payload; response200 gồm results với operationId,status SUCCESS/FAILED,code,message cho từng item. Batch51 trả400 message;401 không JWT. Mỗi item một transaction, fail riêng; UNKNOWN_OP trả FAILED, không gọi đệ quy. Quy tắc empty batch/malformed item và lỗi envelope cần chốt trước implementation.

| op | Endpoint/service dùng chung | Payload nghiệp vụ |
|---|---|---|
| CREATE_PLAYLIST | POST /api/playlists | playlistUuid,name,description,createdAt |
| RENAME_PLAYLIST | PUT /api/playlists/{playlistKey} | playlistUuid,name |
| DELETE_PLAYLIST | DELETE /api/playlists/{playlistKey} | playlistUuid/khóa được map |
| ADD_TO_PLAYLIST | POST /api/playlists/{playlistKey}/songs | playlistUuid,songId |
| REMOVE_FROM_PLAYLIST | DELETE /api/playlists/{playlistKey}/songs/{songId} | playlistUuid,songId |
| TOGGLE_FAVORITE | POST /api/favorites | songId,fav |
| PUSH_HISTORY | POST /api/history | op,songId,playedAt |
| CLEAR_HISTORY | POST /api/history | op |
| DOWNLOAD_SONG | POST /api/downloads | op,songId; bỏ filePath |
| DELETE_DOWNLOAD | POST /api/downloads | op,songId; bỏ filePath |
| UPDATE_PROFILE | PUT /api/auth/profile | displayName; photoUrl theo auth DTO, không role |

Căn cứ caller: `music_app/lib/features/sync/data/sync_service.dart:85–148`. Hiện Flutter gửi từng endpoint và batch fallback dạng object đơn `{op,payload,operationId}`, chưa phải `{operations:[...]}`. `_syncPending:51–53` đánh done sau bất kỳ2xx, không đọc results.FAILED. C-12 NEED DECISION về compatibility legacy, không tuyên bố batch đã tích hợp.

OperationId body trên POST/PUT và query trên DELETE phải dùng chung receipt với batch, scope(user_id,operation_id), cùng mutation transaction, kết quả replay không sửa dữ liệu. Scope composite là đề xuất sửa mâu thuẫn T7-02/global UNIQUE, chưa schema hiện hữu. Quy tắc fingerprint conflict, retention (Phase7 đề xuất7 ngày), replay FAILED/đang xử lý và retry concurrency NEED DECISION C-09. Không xóa receipt rồi vẫn hứa idempotency vô hạn. Ownership kiểm trước khi trả receipt, không lộ kết quả user khác.

## 8A. Cập nhật triển khai Phase 3 — 30/11/2026

Mục này cập nhật trạng thái source auth, thay thế snapshot auth hiện hữu phía trên; không tự chốt C-06/C-07 hoặc account linking. Chưa có PostgreSQL runtime.

- POST `/api/auth/register`: RegisterRequest email NotBlank/Email/max255, normalize trim/lower; password min6/max72 ký tự và tối đa72 byte UTF-8 theo BCrypt; displayName tối đa255 theo schema. Bỏ qua field lạ, gồm role/uuid/email identity ngoài DTO. 200 `{token,user}`, USER;409 email trùng,400 input sai. Race email trùng dựa UNIQUE hiện hữu và handler409, chưa DB test.
- POST `/api/auth/login`: LoginRequest email/password, email normalize;200 `{token,user}`;401 chung sai email/mật khẩu,400 DTO sai. Password quá72 byte bị từ chối401. User có email,displayName,photoUrl,uuid,role; không hash/password, wire role USER/ADMIN.
- GET `/api/auth/me`: access token bắt buộc;200 UserResponse của principal,401 thiếu/sai token. PUT `/api/auth/profile`:200 UserResponse; chỉ displayName/photoUrl không-null mới cập nhật, max255 theo schema; null/omitted giữ nguyên. Không bind role/email/uuid/ownerId/operationId; operationId chưa receipt, không tuyên bố exactly-once. Policy URL/giá trị rỗng nâng cao vẫn NEED DECISION, chưa tự thêm.
- Access JWT: HMAC theo secret env, sub=email,uuid,role ROLE_USER/ROLE_ADMIN,typ=access,iat,exp. TTL vẫn86400000ms; chưa đổi15 phút. Filter kiểm chữ ký/hạn/type/identity rồi đối chiếu email/uuid/role với repository. Token cũ không có typ bị401, cần đăng nhập lại. Token refresh/stream bị401 trên API access, chưa có issuer refresh/stream.
- Security: public auth chỉ register/login/google (google chưa mapping); songs/files/health giữ hiện trạng. Các auth route còn lại yêu cầu access. Khách401, USER gọi admin403, ADMIN qua quyền (upload file rỗng vẫn400). Lỗi có message; token hợp lệ nhưng repository không khả dụng trả503. Authorization sai được từ chối cả trên public route; không bỏ qua token lỗi.
- Refresh/logout: **NEED DECISION**, chưa endpoint/store/migration. Phải chốt transport/TTL/rotation/reuse/concurrency và access revocation trước triển khai. Không khẳng định logout vô hiệu access JWT; hiện chưa có logout server. Không tự tạo V3 khi chưa Flyway history.
- Google: **BLOCKED**, thiếu GOOGLE_CLIENT_ID và policy provider identity/email collision/linking. Chưa endpoint hoặc verifier, T3-19..23 chưa kiểm chứng; không mock success hoặc tự link theo email.
- Bootstrap D-08: ADMIN_BOOTSTRAP_ENABLED mặc địnhfalse, EMAIL/PASSWORD qua env; khi bật kiểm cấu hình, PostgreSQL transaction advisory lock tuần tự hóa bootstrap, chỉ tạo nếu không Admin và email chưa tồn tại. Không nâng quyền collision; BCrypt; log không credentials và yêu cầu tắt flag. Lock/persistence chưa kiểm thử PostgreSQL thực tế.

Bằng chứng test và giới hạn: [báo cáo Phase3](REPORT/PHASE-3-AUTHENTICATION-SECURITY.md). Không sửa D-01..D-15; password change vẫn OUT OF SCOPE D-10.

## 8B. Cập nhật triển khai Phase 4 — phần tương thích V1

Phần này thay snapshot songs ở mục3; schema/history runtime chưa được kiểm tra. Chưa có artist/album/genre entity hoặc migration catalog. Không đổi D-01..D-15.

- GET `/api/songs`: `search` tìm title không phân biệt hoa thường, `%`/`_`/backslash được escape để tìm literal; `genre` so sánh bằng không phân biệt hoa thường. Criteria API, không nối SQL. search/genre tối đa255 ký tự. page mặc định0, size20, tối đa100; ngoài khoảng trả400 (lựa chọn implementation trong phạm vi Task4.3 cho phép400). sort allow-list `id,title,artist,album,genre,createdAt,durationMs`; order asc/desc, mặc định createdAt desc; thêm id cùng chiều để ổn định thứ tự. Null createdAt theo thứ tự mặc định PostgreSQL, không tự backfill timestamp.
- Response200 PageResponse gồm content,page,size,totalElements,totalPages; content chứa SongResponse scalar với các field legacy. Dạng content theo yêu cầu chọn/ghi rõ của Task4.3; chưa coi đây là phê duyệt paging artists/albums/restore.
- GET `/api/songs/{id}`: id Long dương,400 malformed/không dương,404 có message nếu thiếu;200 SongResponse. GET `/api/songs/new-releases`: page0,size20,max50,createdAt desc,id desc;400 size ngoài giới hạn.
- artistId/albumId hợp lệ hiện503 (schema quan hệ chưa sẵn sàng), malformed/không dương400; không bỏ qua filter và không query cột chưa tồn tại. Chưa hoàn thiện filter theo quan hệ.
- Catalog chỉ đọc DB, không sync B2, không presign hoặc sửa URL theo request host. streamUrl/coverUrl trả đúng giá trị đã lưu theo Phase4, không cấp quyền media mới. URL B2 private có thể chưa phát trực tiếp được; media authentication C-08/Phase5 vẫn chưa giải quyết.
- `/api/artists`, `/api/albums`, `/api/genres`, `/api/search` và trending chưa triển khai vì schema/history và contract paging còn BLOCKED/NEED DECISION. Không mô phỏng play_count=0, không dùng createdAt thay trending. N+1 quan hệ chưa có để kiểm; service hiện chỉ map scalar.
- Không seed hoặc legacy_mock_id khi chưa xác minh schema/constraint; không import USERS. T4-19 deferred Phase6, T4-20 deferred Phase7 theo yêu cầu hiện tại. Không có endpoint admin/storage/sync D-11.

Bằng chứng và giới hạn: [báo cáo Phase4](REPORT/PHASE-4-MUSIC-CATALOG-API.md). Chưa kiểm thử Flutter hoặc PostgreSQL.

## 8C. Cập nhật Phase 5 — local media, chưa B2 runtime

- GET `/api/songs/{id}/stream-token`: access JWT, song tồn tại, trả streamToken/expiresAt epoch millis; typ=stream/sub=userUuid/songId,TTL300s. Query streamToken chỉ được dùng GET đúng `/stream`; header access ưu tiên. Download vẫn yêu cầu access JWT vì C-08 chưa chốt quyền download của streamToken. Các API khác từ chối streamToken.
- Local GET `/api/songs/{id}/stream`:200 toàn file,206 single range đúng offset/length,416 malformed/out-of-bounds/multi-range với Content-Range bytes */size; Accept-Ranges bytes. Không cap1MiB. GET download:200 toàn file, Content-Disposition attachment sanitized UTF-8, không ghi metadata Phase6. Không hỗ trợ If-Range/ETag; Range download chưa áp dụng.
- `/api/files/**` đóng: security denyAll, controller không đọc file. Media matcher trước songs permitAll. Mapping local chỉ từ stored legacy localhost/files/songs safe key và realPath containment; missing404, unsupported B2 mapping503.
- B2_LOCAL_ENABLED mặc địnhfalse; local dev/test phải bật rõ. Thiếu credentials B2 báo cấu hình khi không local. Client có mặt chưa chứng minh private/connectivity. B2 put lỗi không fallback local; presign lỗi503 không trả URL gốc. Presign cũ TTL2h chưa exposed public catalog và mô hình quyền/TTL B2 còn NEED DECISION C-08; chưa proxy/redirect B2.
- **Upload/cover hiện503 trước storage write** khi dữ liệu không rỗng/hợp lệ, vì schema catalog/default genre/ảnh/metadata provenance/compensation chưa nghiệm thu. Audio sai MIME/magic/size400. Không claim upload hoàn thiện. PUT metadata chưa triển khai, C-15 còn NEED DECISION, không tự gán Pop hoặc5MiB. Không tự tạo migration/storage_key/metadata_source.

[Báo cáo Phase5](REPORT/PHASE-5-MEDIA-STORAGE-STREAMING.md) ghi ma trận44 case, PASS local/unit khác B2/PostgreSQL runtime. Không mock success B2 và không tuyên bố mọi presigned truy cập qua Backend.

## 8D. Phase 6 — lựa chọn chủ dự án và trạng thái triển khai

Chủ dự án đã chọn trong phiên Phase6: (1) UUID là playlist public key, localId tùy chọn/unique theo user, không lặp membership và add lại200; (2) history/downloads trả mảng từng trang cùng headers, restore Flutter hiện chưa đầy đủ, chờ Phase7; (3) fav nhận boolean hoặc số nguyên0/1 qua adapter nghiêm ngặt, DB vẫn BOOLEAN. Đây là làm rõ C-03/C-04/C-05, không đổi D-01..D-15. Numeric fallback playlist key chưa phê duyệt, hiện chỉ UUID. Header `X-Page`, `X-Page-Size`, `X-Has-Next`; page0,size20,max50, invalid400. Không trả đủ500 một trang. CORS D-15 không đổi: web cross-origin chưa đọc được header mới nếu chưa được expose; integration client còn chờ.

Code mới mặc định tắt bằng WAVEBOX_PERSONAL_DATA_ENABLED=false. Controller cá nhân yêu cầu access JWT theo chain hiện hữu; service chưa bật ->503 message. Migration SQL chờ ở db/pending/user_data_tables.sql **ngoài Flyway locations**, chưa có version/apply. Chưa thể coi endpoint hoạt động PostgreSQL hoặc Phase6 DONE.

Khi được bật sau nghiệm thu schema: playlist GET list array updatedAt/id desc, create201 gồm id/uuid/localId/name/description/coverUrl/createdAt/updatedAt; POST lại UUID/localId của chính user trả resource đã có (hiện201); UUID user khác không được chọn làm owner. detail thêm songs. Rename chỉ name/coverUrl; delete cascade membership. Query lấy principal email -> user_id, mọi playlist access có scope user. Không bypass ADMIN. Membership add/remove200, add trùng không thêm dòng. Foreign/nonexistent playlist404.

Favorite POST upsert cả false giữ dòng, GET chỉ true; fav string/decimal/ngoài0/1 ->400, không DELETE. Restore fields hiện songId/title/artist/album/genre/data/durationMs/likedAt; ownerId chưa map (cần đối chiếu caller trước nghiệm thu). History POST PUSH_HISTORY yêu cầu playedAt không âm (future-time policy chưa kiểm); optional durationPlayedMs không âm; CLEAR_HISTORY và DELETE dùng cùng clear service, không decrement count. Ghi history+atomic SQL increment songs.play_count+retention500 cùng transaction, order playedAt/id desc. Downloads chỉ metadata PKuser/song/status/downloadedAt; status ghi DOWNLOADED theo operation, filePath/ownerId không bind; DELETE_DOWNLOAD xóa riêng owner; không HTTP DELETE downloads/favorites. Schema status và các mapping vẫn chưa PostgreSQL test.

Mutations khóa dòng user trước thao tác; UNIQUE/PK/ON CONFLICT dự kiến chống trùng. Không chứng nhận concurrency/FK bằng unit test. Request có operationId hiện503 do receipt chưa có; không âm thầm bỏ qua rồi hứa exactly-once. Batch sync chưa triển khai. T4-19 chưa được đóng vì thiếu play_count schema/DB; T4-20 vẫn deferred Phase7.

T6-22 **CONTRACT CONFLICT / BLOCKED**: Phase3 chưa logout/refresh store hoặc access revocation. Thu hồi refresh không tự làm access JWT401. Không sửa token policy để khớp test; chỉ access invalid/expired/identity mismatch có cơ chế401 hiện tại.

[Báo cáo Phase6](REPORT/PHASE-6-USER-DATA-MANAGEMENT-API.md) ghi migration pending, test evidence và blocker. Phần này làm rõ lựa chọn mới, không tuyên bố runtime hoặc restore Flutter PASS.

## 8E. Phase 7 — boundary sync và lựa chọn receipt

Chủ dự án đã chọn: receipt UNIQUE/PK(user_id,operation_id); payload khác409 IDEMPOTENCY_CONFLICT; mutation lỗi rollback receipt để retry; giữ SUCCESS receipt, chưa cleanup tự động (không áp7 ngày); chỉ nhận batch operations array. Không thay D-01..D-15.

POST `/api/sync` authenticated: envelope chỉ operations array1..50; legacy object/empty/51 ->400 message. Item UUID sai FAILED/INVALID_OPERATION_ID; unknown FAILED/UNKNOWN_OP; payload không object FAILED/INVALID_PAYLOAD. Known op hợp lệ hiện FAILED/DEPENDENCY_NOT_READY vì chưa shared receipt/schema/dispatcher. Response200 `{results:[{operationId,status,code,message}]}` không đồng nghĩa batch thành công. Không endpoint mutation mới, không recursive dispatch. Client hiện chỉ đánh done theo HTTP2xx, chưa đọc results, nên chưa tích hợp.

SyncReceiptExecutor là scaffold tắt mặc định WAVEBOX_SYNC_RECEIPTS_ENABLED=false, không nối endpoint/batch. Composite receipt, canonical fingerprint semantic payload, REQUIRES_NEW, user lock và callback+SUCCESS receipt cùng transaction là source thiết kế, chưa PostgreSQL atomicity/concurrency/replay test. Semantic normalizer từng op chưa hoàn thiện; không hash raw transport để gây conflict giả. Pending SQL ngoài Flyway, chưa version/apply; không cleanup. Endpoint Phase6 operationId vẫn503; profile chưa receipt. T4-20 chưa đóng.

Restore vẫn mảng từng trang đã chọn Phase6. Client sync_service.dart160–216 chỉ đọc1 trang/không restore membership và bỏ playedAt; ownerId mapping chưa hoàn thiện. Không thể FULL E2E ACCEPTED khi không sửa Flutter; không tự trả500 history một trang, không thêm restore API/cursor. CLEAR_HISTORY POST đã cùng service Phase6; không decrement play_count.

[Báo cáo nghiệm thu Phase7](REPORT/PHASE-7-BATCH-SYNC-TESTING-RELEASE.md) gồm16 T7 cases/toàn bộ E2E và blocker. Không production-ready; OpenAPI chưa triển khai, Docker chưa duyệt, DB test/device thiếu.

## 9. Tài liệu API và điều kiện chốt

GET `/v3/api-docs` và Swagger UI DỰ KIẾN Phase7 dev/test;200 ở dev,404 khi tắt prod theo T7-13/14; route UI cụ thể và auth policy NEED DECISION. Không có dependency springdoc hiện tại.

Cần duyệt C-03..C-09,C-12,C-15,C-18 và chi tiết response/validation được ghi rõ NEED DECISION ở trên. Không biến đề xuất thành D-16 mới tự động. Hiện hữu có thể PARTIAL/FAILED so với mục tiêu; compile/tests/runtime toàn bộ NOT TESTED. T1-04 bao phủ endpoint PASS về kiểm kê; chốt contract đầy đủ PARTIAL, Phase1 chưa DONE. Không triển khai Phase2 trong tài liệu này.
