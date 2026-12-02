"""Chụp màn hình GUI WaveBox Host Admin qua Chrome DevTools Protocol."""
import base64, json, os, subprocess, sys, time, urllib.request

sys.path.insert(0, r"d:\WaveBox\tool")
from cdp_helper import CDP

URL = sys.argv[1] if len(sys.argv) > 1 else "http://100.116.227.24:8899"
OUT = sys.argv[2] if len(sys.argv) > 2 else r"d:\WaveBox\_wb_gui.png"

# Dam bao Chrome dang chay voi remote debugging.
try:
    urllib.request.urlopen("http://127.0.0.1:9222/json", timeout=3)
except Exception:
    subprocess.Popen([
        r"C:\Program Files\Google\Chrome\Application\chrome.exe",
        "--new-window", "--user-data-dir=C:\\Users\\K1lla\\AppData\\Local\\Temp\\wb_gui_chrome",
        "--remote-debugging-port=9222", "--window-size=1200,1400", URL,
    ])
    time.sleep(12)

targets = json.load(urllib.request.urlopen("http://127.0.0.1:9222/json"))
page = next((t for t in targets if t["type"] == "page" and t["url"] != "about:blank"), None)
if page is None:
    print("NO PAGE TARGET")
    sys.exit(1)

c = CDP.__new__(CDP)
c.__init__()
c.cmd("Page.enable")
c.cmd("Runtime.enable")

# Mo trang moi neu trang hien tai khong phai GUI.
if page["url"] != URL:
    c.cmd("Page.navigate", {"url": URL})
    time.sleep(5)

# Dang nhap admin de GUI hien thi du lieu that.
c.eval(f"""
(() => {{
  const base = '{URL}'.replace('8899','8080').replace('http://','http://');
  document.getElementById('apiBase').value = base;
  document.getElementById('email').value = 'admin@wavebox.com';
  document.getElementById('pass').value = 'admin123';
  return 'filled';
}})()
""")
time.sleep(0.5)
c.click(0, 0)  # ensure focus
c.eval("document.getElementById('loginBtn').click(); 'clicked'")
time.sleep(4)

c.shot(OUT)
print("SAVED", OUT)
