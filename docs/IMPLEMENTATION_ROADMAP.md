# Implementation Roadmap Backend WaveBox — đầu ra Phase 1

Chủ dự án thực hiện toàn bộ Backend; không phân công thành viên khác. Bộ chuẩn là 7 tài liệu `docs/phase/`, không thay bằng roadmap 8 Phase cũ. Đây là lộ trình tài liệu, không phải bằng chứng đã triển khai. Phase1 hiện PARTIAL do contract còn NEED DECISION; dừng tại Phase1.

Tham chiếu: [audit và mâu thuẫn C-01..C-19](REPORT/PHASE-1-AUDIT.md), [kiến trúc](REPORT/PHASE-1-ARCHITECTURE.md), [API Contract](API_CONTRACT.md), [Decision Log mục5A và mở mục5B](phase/PHASE-1-AUDIT-ARCHITECTURE-API-CONTRACT.md).

| Phase / task | Đầu vào audit | Đầu ra tương lai | Gate và kiểm thử bắt buộc |
|---|---|---|---|
| 2 / 2.1–2.2 | H2 còn, PostgreSQL/env/Flyway chỉ tĩnh | PostgreSQL-only, env example không secret, bảo vệ env thực; không sửa V1 | T2-01/02 build/startup trên môi trường được duyệt; không chạy trong Phase1 |
| 2 / 2.3–2.5 | uuid chưa constraint, UserService/DTO thiếu | V2 additive kiểm dữ liệu null/trùng uuid, Long/BIGINT; ROLE_USER/ROLE_ADMIN giữ nguyên; DTO/service/BCrypt | T2-03..07 trên DB test trống và bản sao V1; không UPDATE role thành USER |
| 2 / 2.6–2.9 | Error handler thiếu, health không database, CORS OPEN | message-compatible errors, DB health được test, tài liệu chạy và báo cáo | T2-08; D-14/15 không tự đổi; schema validation/log bằng chứng; chỉ bắt đầu sau xác nhận Phase1 DONE |
| 3 / 3.1–3.4,3.6 | Auth/JWT partial, profile/me/refresh/logout thiếu | DTO auth, matcher chính xác, profile/ownership, phiên | C-06/07 phải chốt trước TTL/revocation/V3; T3-01..18,24..28; source typ/DB role phải được test, không mặc định đã bảo vệ |
| 3 / 3.5 | Google chưa có verify | ID token verify, audience config, linking policy | GOOGLE_CLIENT_ID và chính sách linking; T3-19..23 không được PASS nếu thiếu token/môi trường |
| 3 / 3.9,3.8 | Bootstrap code thiếu, D-08 đã chốt | Env bootstrap BCrypt, test toàn auth | T3-29..32 phải bổ sung vào gate, không chỉ01..28; không tài khoản mock/hardcode. Task3.7 OUT OF SCOPE D-10 |
| 4 / 4.1–4.8 | Songs legacy, artists/albums/genres thiếu, GET có side effect | V4 additive catalog, DTO/paging/search/trending/new, dev seed3 bài không USERS | D-01/02 giữ; C-08 ảnh hưởng streamUrl, C-15 default metadata; T4-01..18 là kiểm thử catalog tại Phase4; seed không chạy trong audit |
| 4 / 4.9 và liên Phase | T4-19/20 chưa có service history/store | Báo cáo catalog + lịch xác nhận liên Phase | T4-19 cần Phase6; T4-20 cần Phase7; chưa đánh toàn bộ T4-01..20 PASS tại Phase4 |
| 5 / 5.1–5.10 | Media/Range/B2 partial, legacy files public | V5 storage/metadata nếu được duyệt, validate upload, cover, stream/token/download, không binary DB | C-08/15 phải chốt; T5-01..44 bao gồm41..44 và31..40; B2 thật thiếu ghi BLOCKED, local mock không thay chứng minh B2 |
| 6 / 6.1–6.7 | User data/ownership thiếu | V6 additive, playlists/fav/history/download services; endpoints theo caller | C-03/04/05/18 và validation contract phải chốt; T6-01..33, history cap500/page20max50; D-03 false row; D-12 op/filePath |
| 7 / 7.1–7.4 | Batch/store thiếu, caller chuyên biệt, restore hạn chế | V7 shared idempotency receipts, batch max50, replay endpoint lẫn batch | C-09/10/12; T7-01..12; operation scope theo user, atomic history+count+receipt; T4-20 deferred |
| 7 / 7.5–7.8 | Tests/E2E/OpenAPI/release thiếu | Test suite, UI test có bằng chứng, dev docs/Docker, report | T7-13..16, toàn E2E-01..16 và07b/08b/08c/12b; không chỉ E2E01..14; C-05/06/08 phải có lời giải đã duyệt |

## 1. Thứ tự nghiệm thu và vòng phụ thuộc

Thứ tự xây dựng schema/service vẫn 2→3→4→5→6→7, bảo toàn V1. Không đổi migration number chỉ để làm test sớm. Tuy nhiên wording Phase4 yêu cầu toàn T4-01..20 trước Phase5 tạo vòng với T4-19/20 phụ thuộc Phase6/7. Đề xuất gate hai tầng: kiểm thử nội bộ catalog T4-01..18 trước tích hợp, còn T4-19/20 ghi DEFERRED/NOT TESTED và chỉ đóng sau Phase6/7. **NEED DECISION** xác nhận gate này trước khi coi Phase4 đủ điều kiện mở Phase5; không tự đánh Phase4 DONE để lách dependency.

Tương tự idempotency cần receipt chung cho endpoint Phase6 nhưng V7 mới dự kiến ở Phase7: Phase6 kiểm state/ownership, replay đúng một lần cho history được giữ BLOCKED đến Phase7; hoặc người dùng duyệt đưa hạ tầng receipt sớm bằng migration phù hợp (chưa thực hiện/không tự đổi V6/V7). Không đánh PASS E2E retry chỉ bằng fav upsert.

## 2. Điều kiện mở Phase2

- Người dùng xác nhận Phase1 sau khi đọc deliverables; hiện chưa có xác nhận và Phase1 chưa DONE.
- Chốt hoặc ghi rõ quyết định hoãn có chủ đích cho DESIGN/CONTRACT CONFLICT tại Phase1 mục5B, đặc biệt auth/revoke, media, restore và idempotency. D-14/15 vẫn OPEN không cản audit, nhưng phải review trước production.
- Kiểm lại Git trước khi triển khai; bảo toàn các sửa đổi backend có sẵn và V1 untracked, không sửa V1 đã tồn tại.
- Có môi trường Java17/Maven/PostgreSQL test, quyền DB tối thiểu, DB_PASSWORD/JWT_SECRET và cấu hình B2/mock qua môi trường; không ghi giá trị thật vào tài liệu. Chưa xác minh runtime; không dùng mật khẩu đã cung cấp để thao tác DB trong Phase1.
- Gỡ các câu đề xuất role conversion trái D-06 khi thực thi Phase2; health hiện trạng đúng là không có database field. C-01/C-02 phải được hiểu theo quyết định/source, không theo bảng snapshot cũ.

## 3. Bằng chứng và quy tắc dừng

Mỗi Phase báo file thay đổi, migration, command/test result, runtime riêng, blocker và checklist. T2-01..08, T3-01..32, T4-01..20, T5-01..44, T6-01..33, T7-01..16, E2E-01..16 và biến thể đều phải có kết quả khi tới gate tương ứng. NOT TESTED/BLOCKED không tương đương PASS. Không deploy production trong7 Phase; Docker dev/test theo Phase7. DỪNG tại Phase1; không tự build/startup/migrate để tiếp tục.
