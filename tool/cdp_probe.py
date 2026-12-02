"""Drive the WaveBox web app through Chrome DevTools Protocol to verify the
app <-> backend flow over the host LAN IP (http://192.12.11.95:8080)."""
import sys, time, json
sys.path.insert(0, r"d:\WaveBox\tool")
from cdp_helper import CDP

c = CDP()
c.cmd("Page.enable")
c.cmd("Runtime.enable")

# Flutter web renders on canvas; enable the semantics tree so elements become
# queryable in the DOM (this is what the accessibility placeholder does).
c.eval("""
(() => {
  const ph = document.querySelector('flt-semantics-placeholder');
  if (ph) { ph.click(); return 'clicked placeholder'; }
  return 'no placeholder';
})()
""")
time.sleep(2)

def dump_tree():
    return c.eval("""
    (() => {
      const out = [];
      document.querySelectorAll('flt-semantics, [role], [aria-label]').forEach(e => {
        const t = (e.getAttribute('aria-label') || e.innerText || '').trim();
        if (t) out.push({tag: e.tagName, role: e.getAttribute('role'), label: t,
                         x: e.getBoundingClientRect().x, y: e.getBoundingClientRect().y,
                         w: e.getBoundingClientRect().width, h: e.getBoundingClientRect().height});
      });
      return JSON.stringify(out);
    })()
    """)

print("=== semantics tree ===")
tree = json.loads(dump_tree() or "[]")
for n in tree:
    print(f"  [{n['role']}] {n['label'][:60]!r} @({n['x']:.0f},{n['y']:.0f}) {n['w']:.0f}x{n['h']:.0f}")

print("\n=== viewport ===")
print(c.eval("JSON.stringify({w: innerWidth, h: innerHeight, dpr: devicePixelRatio})"))
c.shot(r"d:\WaveBox\_wb_cdp_before.png")
