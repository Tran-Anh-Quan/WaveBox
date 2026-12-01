"""Mock Spring Boot backend cho app_music - phục vụ kiểm thử UC 8.x + RBAC Admin.

Chạy:  python mock_backend.py
Listen: 0.0.0.0:8080  (Android emulator truy cập qua 10.0.2.2:8080)

Endpoints:
  POST /api/auth/register       {email, password, displayName} -> {token, user}
  POST /api/auth/login          {email, password}               -> {token, user}
  POST /api/auth/google         {idToken}                       -> {token, user}
  PUT  /api/auth/profile        {displayName, photoUrl}         -> {user}
  POST /api/admin/songs/upload  (Authorization: Bearer <token>) -> {message, uploadedBy, role}
  GET  /api/health                                              -> {status}
"""
import json
import threading
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

USERS = {
    "admin@wavebox.com": {
        "password": "admin123",
        "displayName": "WaveBox Administrator",
        "photoUrl": None,
        "uuid": "admin-uuid-0000-0000",
        "role": "ADMIN",
    },
    "user@wavebox.com": {
        "password": "user123",
        "displayName": "Standard Listener",
        "photoUrl": None,
        "uuid": "user-uuid-1111-1111",
        "role": "USER",
    },
}          # email -> {password, displayName, photoUrl, uuid, role}
TOKENS = {}         # token -> email
LOCK = threading.Lock()
SONGS = [
    {
        "id": 900001,
        "title": "SoundHelix Cloud Track 1",
        "artist": "T. Schürger",
        "album": "WaveBox Cloud",
        "genre": "Pop",
        "streamUrl": "https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3",
        "coverUrl": None,
        "durationMs": 372000,
        "format": "mp3",
    },
    {
        "id": 900002,
        "title": "SoundHelix Cloud Track 2",
        "artist": "T. Schürger",
        "album": "WaveBox Cloud",
        "genre": "EDM",
        "streamUrl": "https://www.soundhelix.com/examples/mp3/SoundHelix-Song-2.mp3",
        "coverUrl": None,
        "durationMs": 425000,
        "format": "mp3",
    },
    {
        "id": 900003,
        "title": "SoundHelix Cloud Track 3",
        "artist": "T. Schürger",
        "album": "WaveBox Cloud",
        "genre": "Acoustic",
        "streamUrl": "https://www.soundhelix.com/examples/mp3/SoundHelix-Song-3.mp3",
        "coverUrl": None,
        "durationMs": 349000,
        "format": "mp3",
    },
]


def issue_token(email):
    token = "mock-jwt-" + uuid.uuid4().hex
    TOKENS[token] = email
    return token


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        print("[mock] " + fmt % args, flush=True)

    def _read_json(self):
        length = int(self.headers.get("Content-Length") or 0)
        if not length:
            return {}
        try:
            return json.loads(self.rfile.read(length).decode("utf-8"))
        except Exception:
            return {}

    def _send(self, code, payload):
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _authed_email(self):
        header = self.headers.get("Authorization") or ""
        if header.startswith("Bearer "):
            return TOKENS.get(header[7:].strip())
        return None

    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/api/health":
            self._send(200, {"status": "UP", "users": len(USERS)})
        elif path == "/api/songs":
            with LOCK:
                self._send(200, list(SONGS))
        else:
            self._send(404, {"message": "Not found"})

    def do_POST(self):
        body = self._read_json()
        path = self.path.split("?")[0]

        if path == "/api/auth/register":
            email = (body.get("email") or "").strip().lower()
            password = body.get("password") or ""
            displayName = (body.get("displayName") or email.split("@")[0]).strip()
            if not email or "@" not in email:
                return self._send(400, {"message": "Email không hợp lệ"})
            if len(password) < 6:
                return self._send(400, {"message": "Mật khẩu phải có ít nhất 6 ký tự"})
            with LOCK:
                if email in USERS:
                    return self._send(409, {"message": "Email đã được đăng ký"})
                USERS[email] = {
                    "password": password,
                    "displayName": displayName,
                    "photoUrl": None,
                    "uuid": str(uuid.uuid4()),
                    "role": "USER",
                }
            token = issue_token(email)
            return self._send(200, {"token": token, "user": _user_payload(email)})

        if path == "/api/auth/login":
            email = (body.get("email") or "").strip().lower()
            password = body.get("password") or ""
            with LOCK:
                user = USERS.get(email)
            if user is None or user["password"] != password:
                return self._send(401, {"message": "Sai email hoặc mật khẩu"})
            token = issue_token(email)
            return self._send(200, {"token": token, "user": _user_payload(email)})

        if path == "/api/auth/google":
            id_token = body.get("idToken") or ""
            if not id_token:
                return self._send(400, {"message": "Thiếu Google idToken"})
            email = "google.user@gmail.com"
            with LOCK:
                if email not in USERS:
                    USERS[email] = {
                        "password": uuid.uuid4().hex,
                        "displayName": "Google User",
                        "photoUrl": None,
                        "uuid": str(uuid.uuid4()),
                        "role": "USER",
                    }
            token = issue_token(email)
            return self._send(200, {"token": token, "user": _user_payload(email)})

        if path == "/api/admin/songs/upload":
            email = self._authed_email()
            if email is None:
                return self._send(401, {"message": "Yêu cầu đăng nhập trước khi thực hiện"})
            with LOCK:
                user = USERS.get(email)
            if not user or user.get("role") != "ADMIN":
                return self._send(403, {"message": "Truy cập bị từ chối: Chỉ tài khoản ADMIN mới có quyền tải nhạc lên"})
            return self._send(200, {
                "message": "Xác thực quyền ADMIN thành công. Sẵn sàng nhận file để đọc ID3 tag và upload lên Backblaze B2.",
                "uploadedBy": email,
                "role": "ADMIN"
            })

        self._send(404, {"message": "Not found"})

    def do_PUT(self):
        body = self._read_json()
        path = self.path.split("?")[0]
        if path == "/api/auth/profile":
            email = self._authed_email()
            if email is None:
                return self._send(401, {"message": "Chưa đăng nhập"})
            with LOCK:
                user = USERS.get(email)
                if user is None:
                    return self._send(404, {"message": "Không tìm thấy user"})
                if body.get("displayName") is not None:
                    user["displayName"] = body["displayName"]
                if body.get("photoUrl") is not None:
                    user["photoUrl"] = body["photoUrl"]
            return self._send(200, {"user": _user_payload(email)})
        self._send(404, {"message": "Not found"})


def _user_payload(email):
    user = USERS[email]
    return {
        "email": email,
        "displayName": user["displayName"],
        "photoUrl": user["photoUrl"],
        "uuid": user["uuid"],
        "role": user.get("role", "USER"),
    }


if __name__ == "__main__":
    server = ThreadingHTTPServer(("0.0.0.0", 8080), Handler)
    print("[mock] backend mock dang listen tren 0.0.0.0:8080", flush=True)
    server.serve_forever()
