import json
import urllib.request

BASE = "http://127.0.0.1:8080"


def get(path, timeout=5):
    with urllib.request.urlopen(BASE + path, timeout=timeout) as r:
        return json.loads(r.read().decode())


print("=== /api/network/interfaces")
for item in get("/api/network/interfaces"):
    kind = item["type"]
    url = f"http://{item['address']}:8080"
    print(f"  {kind:10s} {item['address']:16s} {item['interfaceName']}")

print()
print("=== Probe tung dia chi (mo phong logic ConnectionDiscovery)")
candidates = []
for item in get("/api/network/interfaces"):
    candidates.append((item["type"], f"http://{item['address']}:8080"))
candidates.append(("usb", "http://127.0.0.1:8080"))
candidates.append(("emulator", "http://10.0.2.2:8080"))

for kind, url in candidates:
    try:
        with urllib.request.urlopen(url + "/api/health", timeout=3) as r:
            ok = r.status == 200
    except Exception:
        ok = False
    print(f"  {kind:10s} {url:28s} -> {'ONLINE' if ok else 'offline'}")

print()
print("=== Phan loai che do theo URL (mo phong connectionKindOfUrl)")


def kind_of(url):
    host = url.split("//")[1].split(":")[0]
    if host == "10.0.2.2":
        return "emulator"
    if host in ("127.0.0.1", "localhost"):
        return "usb"
    if "onrender.com" in host:
        return "cloud"
    if host.startswith("100."):
        return "tailscale"
    return "lan"


for kind, url in candidates:
    print(f"  {url:28s} -> {kind_of(url)}")
