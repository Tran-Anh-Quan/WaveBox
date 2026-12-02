"""Chụp toàn trang GUI WaveBox Host Admin (full-page screenshot) + đăng nhập admin."""
import base64, json, os, subprocess, sys, time, urllib.request

sys.path.insert(0, r"d:\WaveBox\tool")
from cdp_helper import CDP

URL = sys.argv[1] if len(sys.argv) > 1 else "http://100.116.227.24:8899"
OUT = sys.argv[2] if len(sys.argv) > 2 else r"d:\WaveBox\_wb_gui_full.png"

try:
    urllib.request.urlopen("http://127.0.0.1:9222/json", timeout=3)
except Exception:
    subprocess.Popen([
        r"C:\Program Files\Google\Chrome\Application\chrome.exe",
        "--new-window", "--user-data-dir=C:\\Users\\K1lla\\AppData\\Local\\Temp\\wb_gui_chrome",
        "--remote-debugging-port=9222", "--window-size=1200,1400", URL,
    ])
    time.sleep(12)

c = CDP.__new__(CDP)
c.__init__(url_contains="8899")
c.cmd("Page.enable")
c.cmd("Runtime.enable")
c.cmd("Emulation.setDeviceMetricsOverride",
      {"width": 1200, "height": 1400, "deviceScaleFactor": 1, "mobile": False})

c.cmd("Page.navigate", {"url": URL})
time.sleep(6)

c.eval("""
(() => {
  document.getElementById('apiBase').value = 'http://100.116.227.24:8080';
  document.getElementById('email').value = 'admin@wavebox.com';
  document.getElementById('pass').value = 'admin123';
  document.getElementById('loginBtn').click();
  return 'submitted';
})()
""")
time.sleep(5)

# Full-page screenshot: lay chiều cao nội dung rồi set lại viewport.
h = c.eval("document.documentElement.scrollHeight")
c.cmd("Emulation.setDeviceMetricsOverride",
      {"width": 1200, "height": int(h or 1400), "deviceScaleFactor": 1, "mobile": False})
time.sleep(1.5)
c.shot(OUT)
print("SAVED", OUT, "height", h)
