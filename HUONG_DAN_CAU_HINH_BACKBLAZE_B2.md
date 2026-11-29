# Hướng dẫn cấu hình Backblaze B2 cho WaveBox Backend (Spring Boot)

Hệ thống Backend của bạn được xây dựng bằng **Java Spring Boot 3** và tích hợp trực tiếp với **Backblaze B2** thông qua **AWS S3 SDK v2** (chuẩn tương thích S3 API).

---

## 1. Các bước lấy thông tin trên Backblaze B2

### Bước 1: Tạo Bucket lưu trữ
1. Đăng nhập vào trang quản trị: [https://www.backblaze.com/b2/cloud-storage.html](https://www.backblaze.com/b2/cloud-storage.html)
2. Vào mục **Buckets** ➔ Chọn **Create a Bucket**.
3. Điền thông tin:
   * **Bucket Unique Name:** Đặt tên bucket của bạn (ví dụ: `wavebox-music-storage-2026`).
   * **Files in Bucket are:** Chọn **Public** (để ứng dụng Flutter và mọi thiết bị có thể stream nhạc trực tiếp từ URL).
   * **Default Encryption:** Disable hoặc Enable (tùy ý).
   * **Object Lock:** Disable.
4. Bấm **Create a Bucket**.
5. Ghi lại:
   * **Bucket Name** (ví dụ: `wavebox-music-storage-2026`).
   * **Endpoint** (ví dụ: `s3.us-west-004.backblazeb2.com`).

---

### Bước 2: Tạo Application Key (Key ID & Application Key)
1. Trong menu bên trái, chọn **App Keys** ➔ Chọn **Add a New Application Key**.
2. Điền thông tin:
   * **Name of Key:** `wavebox-spring-backend`
   * **Allow access to Bucket(s):** Chọn đúng bucket vừa tạo ở Bước 1.
   * **Type of Access:** `Read and Write`.
3. Bấm **Create New Key**.
4. **LƯU Ý QUAN TRỌNG:** Sao chép ngay 2 thông tin sau (vì `applicationKey` chỉ hiện 1 lần duy nhất):
   * **keyID:** (Dãy ký tự dạng: `004a1b2c3d4e...`)
   * **applicationKey:** (Dãy ký tự bảo mật: `K004...`)

---

### Bước 3: Cấu hình CORS cho Bucket (Để app Flutter Web / Mobile tua nhạc mượt mà)
1. Tại danh sách **Buckets**, bấm vào **Bucket Settings** của bucket bạn vừa tạo.
2. Tìm mục **CORS Rules**, chọn **Custom CORS Rules** và dán đoạn JSON sau:
```json
[
  {
    "corsRuleName": "allowFromAll",
    "allowedOrigins": ["*"],
    "allowedOperations": [
      "s3_head",
      "s3_get"
    ],
    "allowedHeaders": ["*"],
    "exposeHeaders": [
      "ETag",
      "Content-Length",
      "Content-Type",
      "Content-Range",
      "Accept-Ranges"
    ],
    "maxAgeSeconds": 3600
  }
]
```
3. Bấm **Update Bucket**.

---

## 2. Cách điền cấu hình vào Spring Boot Backend

Có 2 cách rất đơn giản:

### Cách 1: Điền trực tiếp vào `backend/src/main/resources/application.yml`
Mở file `backend/src/main/resources/application.yml` và thay thế các giá trị:

```yaml
backblaze:
  b2:
    endpoint: https://s3.us-west-004.backblazeb2.com    # Thay bằng S3 Endpoint của bạn
    region: us-west-004                                 # Mã vùng (vd: us-west-004, eu-central-003)
    key-id: 004a1b2c3d4e5f60000000001                   # Dán keyID của bạn vào đây
    application-key: K004xyz123...                      # Dán applicationKey vào đây
    bucket-name: wavebox-music-storage-2026             # Tên Bucket của bạn
    download-url: https://f004.backblazeb2.com/file/wavebox-music-storage-2026
```

### Cách 2: Truyền qua Biến môi trường (Environment Variables)
Khi chạy trên server hoặc máy cá nhân:
```powershell
$env:B2_ENDPOINT="https://s3.us-west-004.backblazeb2.com"
$env:B2_REGION="us-west-004"
$env:B2_KEY_ID="your_key_id"
$env:B2_APPLICATION_KEY="your_application_key"
$env:B2_BUCKET_NAME="wavebox-music-storage"
$env:B2_DOWNLOAD_URL="https://f004.backblazeb2.com/file/wavebox-music-storage"
```

> **Lưu ý tiện lợi:** Nếu bạn chưa có tài khoản Backblaze ngay lập tức, Backend đã được lập trình sẵn **chế độ Mock Storage tự động**! Hệ thống sẽ tự lưu nhạc vào thư mục `./data/cloud_mock` và cấp link stream cục bộ để bạn có thể chạy thử app ngay mà không bị báo lỗi thiếu tài khoản.

---

## 3. Khởi động Backend Spring Boot

* **Cách 1 (Nhanh nhất):** Nháy đúp chuột vào file `run_spring_boot.bat` ở thư mục gốc `d:\app_music`.
* **Cách 2 (Bằng Terminal):**
```powershell
cd d:\app_music\backend
mvn spring-boot:run
```

Sau khi chạy, server sẽ hoạt động tại: **`http://localhost:8080`** (Android Emulator truy cập qua `http://10.0.2.2:8080`).
* **Tài khoản Admin:** `admin@wavebox.com` / `admin123` (Có quyền tải nhạc lên B2).
* **Tài khoản User:** `user@wavebox.com` / `user123` (Nghe trực tuyến và tải về offline).
* **H2 Console:** `http://localhost:8080/h2-console` (JDBC URL: `jdbc:h2:file:./data/waveboxdb`).
