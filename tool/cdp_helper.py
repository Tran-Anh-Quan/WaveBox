import json, base64, urllib.request, socket, os, sys, time

class CDP:
    def __init__(self, url_contains=None):
        targets = json.load(urllib.request.urlopen("http://127.0.0.1:9222/json"))
        pages = [t for t in targets if t["type"] == "page" and t["url"] != "about:blank"]
        if url_contains:
            page = next((t for t in pages if url_contains in t["url"]), pages[0] if pages else None)
        else:
            page = pages[0] if pages else None
        if page is None:
            raise RuntimeError("Khong tim thay page target tren Chrome (CDP 9222)")
        _, rest = page["webSocketDebuggerUrl"].split("://", 1)
        hostport, path = rest.split("/", 1)
        host, port = hostport.split(":")
        key = base64.b64encode(os.urandom(16)).decode()
        self.s = socket.create_connection((host, int(port)))
        self.s.sendall((f"GET /{path} HTTP/1.1\r\nHost: {hostport}\r\nUpgrade: websocket\r\n"
                        f"Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\n"
                        f"Sec-WebSocket-Version: 13\r\n\r\n").encode())
        buf = b""
        while b"\r\n\r\n" not in buf:
            buf += self.s.recv(4096)
        self.id = 0

    def _send(self, p):
        d = json.dumps(p).encode()
        m = os.urandom(4)
        h = bytearray([0x81])
        n = len(d)
        if n < 126:
            h.append(0x80 | n)
        elif n < 65536:
            h.append(0x80 | 126); h += n.to_bytes(2, "big")
        else:
            h.append(0x80 | 127); h += n.to_bytes(8, "big")
        h += m
        self.s.sendall(bytes(h) + bytes(b ^ m[i % 4] for i, b in enumerate(d)))

    def _recv(self):
        h = self.s.recv(2)
        ln = h[1] & 0x7F
        if ln == 126: ln = int.from_bytes(self.s.recv(2), "big")
        elif ln == 127: ln = int.from_bytes(self.s.recv(8), "big")
        p = b""
        while len(p) < ln:
            p += self.s.recv(ln - len(p))
        return json.loads(p)

    def cmd(self, method, params=None):
        self.id += 1
        want = self.id
        self._send({"id": want, "method": method, "params": params or {}})
        while True:
            m = self._recv()
            if m.get("id") == want:
                if "error" in m:
                    raise RuntimeError(m["error"])
                return m.get("result", {})

    def eval(self, expr):
        r = self.cmd("Runtime.evaluate",
                     {"expression": expr, "returnByValue": True, "awaitPromise": True})
        return r.get("result", {}).get("value")

    def shot(self, path):
        r = self.cmd("Page.captureScreenshot", {"format": "png"})
        with open(path, "wb") as f:
            f.write(base64.b64decode(r["data"]))
        return path

    def click(self, x, y):
        for t in ("mousePressed", "mouseReleased"):
            self.cmd("Input.dispatchMouseEvent",
                     {"type": t, "x": x, "y": y, "button": "left", "clickCount": 1})
        time.sleep(0.4)

    def type_text(self, text):
        for ch in text:
            self.cmd("Input.dispatchKeyEvent", {"type": "keyDown", "text": ch})
            self.cmd("Input.dispatchKeyEvent", {"type": "keyUp", "text": ch})
            time.sleep(0.02)
