-- Chờ xác minh schema/history và chọn V{next}; KHÔNG tự chạy trong Flyway locations.
-- Không cleanup: chủ dự án chọn giữ SUCCESS receipt khi chưa có policy lưu trữ mới.
CREATE TABLE sync_operations (
 user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 operation_id UUID NOT NULL,
 op VARCHAR(64) NOT NULL,
 payload_hash CHAR(64) NOT NULL,
 status VARCHAR(16) NOT NULL CHECK (status = 'SUCCESS'),
 processed_at BIGINT NOT NULL,
 result_code VARCHAR(64) NOT NULL,
 result_json TEXT NOT NULL,
 PRIMARY KEY(user_id, operation_id)
);
-- Mutation + receipt chỉ được ghi trong cùng transaction.
-- Serialize cùng user bằng FOR UPDATE users row trước check receipt/mutation.
-- Conflict fingerprint ->409; thất bại rollback cả mutation/receipt để retry.
