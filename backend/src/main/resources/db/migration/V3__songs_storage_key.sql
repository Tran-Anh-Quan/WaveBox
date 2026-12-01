-- Additive sau V2: khóa object trên B2 (private bucket) để import idempotent và presign theo key.
-- Không đổi stream_url, không đổi ROLE_*, không đụng V1/V2.
ALTER TABLE songs ADD COLUMN storage_key VARCHAR(512);
CREATE UNIQUE INDEX ux_songs_storage_key ON songs(storage_key) WHERE storage_key IS NOT NULL;
