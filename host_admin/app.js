/* WaveBox Host Admin — GUI quản lý file nhạc trên máy host.
 *
 * Chạy được từ máy host hoặc từ điện thoại qua Tailscale (mở bằng trình
 * duyệt, không cần cài app). Mọi thao tác upload/xoá đều gọi API của
 * Spring Boot backend, nên cần đăng nhập tài khoản admin trước.
 */
'use strict';

const $ = (id) => document.getElementById(id);
const LS = {
  base: 'wb_admin_api_base',
  token: 'wb_admin_token',
  theme: 'wb_admin_theme',
};

const state = {
  base: localStorage.getItem(LS.base) || `${location.protocol}//${location.hostname}:8080`,
  token: localStorage.getItem(LS.token) || '',
  folder: 'songs',
  files: [],
  queue: [],
};

/* ------------------------------------------------------------------ utils */
const fmtBytes = (b) => {
  if (!b && b !== 0) return '—';
  const u = ['B', 'KB', 'MB', 'GB'];
  let i = 0, n = Number(b);
  while (n >= 1024 && i < u.length - 1) { n /= 1024; i++; }
  return `${n < 10 && i > 0 ? n.toFixed(1) : Math.round(n)} ${u[i]}`;
};
const fmtDate = (ms) => (ms ? new Date(ms).toLocaleString('vi-VN') : '—');
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => (
  { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

let toastTimer;
function toast(msg, kind = '') {
  const el = $('toast');
  el.textContent = msg;
  el.className = `toast show ${kind}`;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { el.className = 'toast'; }, 3200);
}

/** Gọi API của backend, tự gắn JWT nếu đã đăng nhập. */
async function api(path, opts = {}) {
  const headers = { ...(opts.headers || {}) };
  if (state.token) headers.Authorization = `Bearer ${state.token}`;
  if (opts.json !== undefined) {
    headers['Content-Type'] = 'application/json';
    opts.body = JSON.stringify(opts.json);
  }
  let res;
  try {
    res = await fetch(`${state.base}${path}`, { ...opts, headers });
  } catch (e) {
    // fetch() chỉ reject ở tầng mạng (backend chưa chạy, sai địa chỉ, CORS
    // chặn) — trình duyệt không cho biết lý do cụ thể. Báo rõ để người dùng
    // biết cần bật backend chứ không tưởng sai mật khẩu.
    throw new Error(
      `Không kết nối được backend tại ${state.base}. `
      + 'Hãy chạy BAU_HOST.bat (hoặc start_host.ps1) để bật Spring Boot trên cổng 8080, '
      + 'rồi kiểm tra lại địa chỉ API ở ô "API Base".');
  }
  const text = await res.text();
  let data = null;
  try { data = text ? JSON.parse(text) : null; } catch { data = { message: text }; }
  if (!res.ok) {
    if (res.status === 401) setConnected(false, 'Token hết hạn');
    throw new Error(data?.message || `HTTP ${res.status}`);
  }
  return data;
}

function setConnected(on, label) {
  const el = $('conn');
  el.className = `pill ${on ? 'pill-on' : 'pill-off'}`;
  el.innerHTML = `<i></i>${esc(label || (on ? 'Đã kết nối' : 'Chưa kết nối'))}`;
}

/* ------------------------------------------------------------------ login */
$('loginBtn').onclick = async () => {
  const msg = $('loginMsg');
  msg.textContent = ''; msg.className = 'msg';
  const email = $('email').value.trim();
  const pass = $('pass').value;
  if (!email || !pass) { msg.textContent = 'Nhập email và mật khẩu.'; msg.className = 'msg err'; return; }
  try {
    state.base = $('apiBase').value.trim() || state.base;
    localStorage.setItem(LS.base, state.base);
    const r = await api('/api/auth/login', { method: 'POST', json: { email, password: pass } });
    state.token = r.token;
    localStorage.setItem(LS.token, state.token);
    setConnected(true, `Admin: ${r.user.email}`);
    msg.textContent = 'Đăng nhập thành công.'; msg.className = 'msg ok';
    await refreshAll();
  } catch (e) {
    setConnected(false, 'Chưa kết nối');
    msg.textContent = `Đăng nhập thất bại: ${e.message}`; msg.className = 'msg err';
  }
};

$('saveBase').onclick = () => {
  state.base = $('apiBase').value.trim() || state.base;
  localStorage.setItem(LS.base, state.base);
  toast(`Đã lưu API: ${state.base}`, 'ok');
};

$('apiBase').value = state.base;

/* ------------------------------------------------- chế độ kết nối */
/* Chọn chế độ kết nối giữa: LAN Tailscale (IP 100.x), LAN cùng Wi-Fi
 * (IP nội bộ) hay qua cáp USB (adb reverse -> 127.0.0.1). Máy host tự công bố
 * danh sách IP qua endpoint công khai /api/network/interfaces.
 */
const modeState = { tailscale: null, lan: null, usb: 'http://127.0.0.1:8080' };

/** Đọc danh sách IP của máy host để để đấy độ chế độ. */
async function loadHostInterfaces() {
  const msg = $('modeMsg');
  msg.textContent = 'Đang dò máy host...'; msg.className = 'msg';
  // Thử truyền đến API base hiện tại trước; nếu không được thì
  // thử loopback — GUI thưỗng chạy ngay trên máy host.
  const candidates = [state.base, `${location.protocol}//${location.hostname}:8080`, 'http://127.0.0.1:8080'];
  for (const base of candidates) {
    if (!base) continue;
    try {
      const res = await fetch(`${base}/api/network/interfaces`);
      if (!res.ok) continue;
      const list = await res.json();
      if (!Array.isArray(list) || !list.length) continue;
      modeState.tailscale = null;
      modeState.lan = null;
      list.forEach((it) => {
        const url = `http://${it.address}:8080`;
        if (it.type === 'tailscale' && !modeState.tailscale) modeState.tailscale = url;
        if (it.type === 'lan' && !modeState.lan) modeState.lan = url;
      });
      $('addrTailscale').textContent = modeState.tailscale
        ? new URL(modeState.tailscale).host : 'chưa có';
      $('addrLan').textContent = modeState.lan
        ? new URL(modeState.lan).host : 'chưa có';
      const found = [modeState.tailscale, modeState.lan].filter(Boolean).length;
      msg.textContent = found
        ? `Tìm thấy ${found} đường chối tới máy host.`
        : 'Máy host không có IP LAN/Tailscale nào để dùng.';
      msg.className = found ? 'msg ok' : 'msg';
      return true;
    } catch { /* thử đường khác */ }
  }
  msg.textContent = 'Không gối được backend để dò IP máy host.';
  msg.className = 'msg err';
  return false;
}

$('modeScanBtn').onclick = loadHostInterfaces;

document.querySelectorAll('.mode-chip').forEach((chip) => {
  chip.onclick = async () => {
    const mode = chip.dataset.mode;
    if (mode !== 'usb' && !modeState[mode]) {
      // Chưa dò để biết IP đúng dùng đấu tiên.
      await loadHostInterfaces();
      if (!modeState[mode]) {
        toast(`Không có IP cho chế độ "${mode}".`, 'err');
        return;
      }
    }
    const url = modeState[mode];
    if (!url) return;
    $('apiBase').value = url;
    state.base = url;
    localStorage.setItem(LS.base, url);
    toast(`Đã chuyển sang ${mode === 'usb' ? 'Qua cáp USB' : (mode === 'tailscale' ? 'LAN Tailscale' : 'LAN cùng Wi-Fi')}: ${url}`, 'ok');
    $('modeMsg').textContent = `API hiện tại ${url}.`;
    $('modeMsg').className = 'msg ok';
  };
});

// Dò sẵ để sẽ đọc đẹa cáy để để cã đảy để bố.
loadHostInterfaces();

/* ------------------------------------------------------------------ theme */
$('themeBtn').onclick = () => {
  const light = document.body.classList.toggle('light');
  localStorage.setItem(LS.theme, light ? 'light' : 'dark');
};
if (localStorage.getItem(LS.theme) === 'light') document.body.classList.add('light');

/* ------------------------------------------------------------------ upload */
const drop = $('drop');
const fileInput = $('fileInput');

drop.onclick = () => fileInput.click();
fileInput.onchange = () => { addFiles(fileInput.files); fileInput.value = ''; };

['dragenter', 'dragover'].forEach((ev) => drop.addEventListener(ev, (e) => {
  e.preventDefault(); drop.classList.add('over');
}));
['dragleave', 'drop'].forEach((ev) => drop.addEventListener(ev, (e) => {
  e.preventDefault(); drop.classList.remove('over');
}));
drop.addEventListener('drop', (e) => addFiles(e.dataTransfer.files));

function addFiles(list) {
  for (const f of list) {
    if (!f.size) continue;
    state.queue.push({ file: f, state: 'pending', note: '' });
  }
  renderQueue();
}

function renderQueue() {
  const el = $('queue');
  if (!state.queue.length) { el.innerHTML = ''; $('uploadBtn').disabled = true; return; }
  el.innerHTML = state.queue.map((q, i) => `
    <div class="qitem">
      <span class="qname" title="${esc(q.file.name)}">${esc(q.file.name)}</span>
      <span class="qsize">${fmtBytes(q.file.size)}</span>
      <span class="qstate q-${q.state}">${q.state === 'work' ? 'Đang tải' : q.state === 'ok' ? 'OK' : q.state === 'err' ? 'Lỗi' : 'Chờ'}</span>
      <button class="btn btn-ghost btn-sm" data-rm="${i}">✕</button>
    </div>`).join('');
  el.querySelectorAll('[data-rm]').forEach((b) => {
    b.onclick = () => { state.queue.splice(Number(b.dataset.rm), 1); renderQueue(); };
  });
  $('uploadBtn').disabled = !state.queue.some((q) => q.state === 'pending' || q.state === 'err');
}

$('uploadBtn').onclick = async () => {
  if (!state.token) { toast('Cần đăng nhập admin trước khi tải lên.', 'err'); return; }
  const pending = state.queue.filter((q) => q.state === 'pending' || q.state === 'err');
  const fd = new FormData();
  pending.forEach((q) => fd.append('file', q.file));
  const t = $('ovTitle').value.trim();
  const a = $('ovArtist').value.trim();
  const al = $('ovAlbum').value.trim();
  const g = $('ovGenre').value.trim();
  if (t) fd.append('title', t);
  if (a) fd.append('artist', a);
  if (al) fd.append('album', al);
  if (g) fd.append('genre', g);

  const msg = $('upMsg');
  pending.forEach((q) => { q.state = 'work'; q.note = ''; });
  renderQueue();

  // Gửi từng file một để biết chính xác file nào lỗi.
  let ok = 0, failed = 0;
  for (const q of pending) {
    const one = new FormData();
    one.append('file', q.file);
    if (t) one.append('title', t);
    if (a) one.append('artist', a);
    if (al) one.append('album', al);
    if (g) one.append('genre', g);
    try {
      await api('/api/admin/songs/upload', { method: 'POST', body: one });
      q.state = 'ok';
      ok++;
    } catch (e) {
      q.state = 'err';
      q.note = e.message;
      failed++;
    }
    renderQueue();
  }
  msg.textContent = `Xong: ${ok} thành công, ${failed} lỗi.`;
  msg.className = failed ? 'msg err' : 'msg ok';
  state.queue = state.queue.filter((q) => q.state !== 'ok');
  renderQueue();
  await refreshAll();
};

/* ------------------------------------------------------------------ files */
document.querySelectorAll('.tab').forEach((tab) => {
  tab.onclick = () => {
    document.querySelectorAll('.tab').forEach((t) => t.classList.remove('active'));
    tab.classList.add('active');
    state.folder = tab.dataset.folder;
    loadFiles();
  };
});

$('refreshBtn').onclick = () => refreshAll();

async function loadFiles() {
  const wrap = $('fileTable');
  wrap.innerHTML = '<div class="empty">Đang tải…</div>';
  try {
    const r = await api(`/api/admin/files?folder=${encodeURIComponent(state.folder)}`);
    state.files = r.items || [];
    $('storageRoot').textContent = `Thư mục: ${r.root}${r.root ? ' / ' : ''}${r.folder}`;
    if (!state.files.length) {
      wrap.innerHTML = '<div class="empty">Thư mục trống — chưa có file nào.</div>';
      return;
    }
    wrap.innerHTML = `
      <table>
        <thead><tr>
          <th>Tên file</th><th class="num">Dung lượng</th><th>Sửa lần cuối</th><th></th>
        </tr></thead>
        <tbody>${state.files.map((f) => `
          <tr>
            <td class="fname">${esc(f.name)}</td>
            <td class="num">${fmtBytes(f.size)}</td>
            <td>${fmtDate(f.modified)}</td>
            <td class="act">
              <button class="btn btn-danger btn-sm" data-del="${esc(f.name)}">Xoá</button>
            </td>
          </tr>`).join('')}
        </tbody>
      </table>`;
    wrap.querySelectorAll('[data-del]').forEach((b) => {
      b.onclick = async () => {
        const name = b.dataset.del;
        if (!confirm(`Xoá file "${name}" khỏi host?`)) return;
        try {
          const r = await api(`/api/admin/files/${state.folder}/${encodeURIComponent(name)}`, { method: 'DELETE' });
          toast(`${r.message} (${fmtBytes(r.freedBytes)})`, 'ok');
          loadFiles();
          loadStats();
        } catch (e) {
          toast(`Xoá thất bại: ${e.message}`, 'err');
        }
      };
    });
  } catch (e) {
    wrap.innerHTML = `<div class="empty">Lỗi tải danh sách: ${esc(e.message)}</div>`;
  }
}

/* ------------------------------------------------------------------ songs */
async function loadSongs() {
  const wrap = $('songTable');
  wrap.innerHTML = '<div class="empty">Đang tải…</div>';
  try {
    const r = await api('/api/songs');
    const items = Array.isArray(r) ? r : (r?.items || r?.content || []);
    if (!items.length) {
      wrap.innerHTML = '<div class="empty">Chưa có bài nào trong catalog.</div>';
      return;
    }
    wrap.innerHTML = `
      <table>
        <thead><tr>
          <th>Tiêu đề</th><th>Ca sĩ</th><th>Album</th>
          <th class="num">Thời lượng</th><th class="num">Lượt nghe</th><th></th>
        </tr></thead>
        <tbody>${items.map((s) => `
          <tr>
            <td>${esc(s.title)}</td>
            <td>${esc(s.artist || '—')}</td>
            <td>${esc(s.album || '—')}</td>
            <td class="num">${s.duration_ms ? Math.round(s.duration_ms / 1000) + 's' : '—'}</td>
            <td class="num">${s.play_count ?? 0}</td>
            <td class="act">
              <button class="btn btn-danger btn-sm" data-delsong="${s.id}">Xoá</button>
            </td>
          </tr>`).join('')}
        </tbody>
      </table>`;
    wrap.querySelectorAll('[data-delsong]').forEach((b) => {
      b.onclick = async () => {
        const id = b.dataset.delsong;
        if (!confirm(`Xoá bài #${id} khỏi catalog (kèm file) ?`)) return;
        try {
          await api(`/api/admin/songs/${id}`, { method: 'DELETE' });
          toast('Đã xoá bài khỏi catalog.', 'ok');
          loadSongs(); loadStats(); loadFiles();
        } catch (e) {
          toast(`Xoá thất bại: ${e.message}`, 'err');
        }
      };
    });
  } catch (e) {
    wrap.innerHTML = `<div class="empty">Lỗi tải danh sách: ${esc(e.message)}</div>`;
  }
}

/* ------------------------------------------------------------------ stats */
async function loadStats() {
  try {
    const st = await api('/api/admin/files/stats');
    $('sAudio').textContent = st.audioCount;
    $('sAudioSize').textContent = fmtBytes(st.audioBytes);
    $('sCover').textContent = st.coverCount;
  } catch { /* chưa đăng nhập -> bỏ qua */ }
  try {
    const r = await api('/api/songs');
    const items = Array.isArray(r) ? r : (r?.items || r?.content || []);
    $('sDb').textContent = items.length;
  } catch { $('sDb').textContent = '—'; }
}

async function refreshAll() {
  await Promise.all([loadStats(), loadFiles(), loadSongs(), loadConnections()]);
}

/* ------------------------------------------------------- connection log */
$('connRefreshBtn').onclick = () => loadConnections();
$('connClearBtn').onclick = async () => {
  if (!state.token) { toast('Cần đăng nhập admin trước.', 'err'); return; }
  try {
    await api('/api/admin/connections', { method: 'DELETE' });
    toast('Đã xoá log kết nối.', 'ok');
    loadConnections();
  } catch (e) {
    toast(`Xoá log thất bại: ${e.message}`, 'err');
  }
};

/** Chuẩn hoá status thành nhóm màu: ok / warn / err. */
function statusClass(code) {
  if (code >= 500) return 'st-err';
  if (code >= 400) return 'st-warn';
  return 'st-ok';
}

/** Rút gọn endpoint cho cột "path" (bỏ tiền tố /api/songs/<id>). */
function shortPath(path) {
  return String(path || '')
    .replace(/^\/api\/songs\/\d+/, '/api/songs/:id')
    .replace(/^\/api\/admin\//, '/admin/');
}

async function loadConnections() {
  const wrap = $('connTable');
  const stats = $('connStats');
  if (!state.token) {
    stats.innerHTML = '';
    wrap.innerHTML = '<div class="empty">Cần đăng nhập admin để xem log kết nối.</div>';
    return;
  }
  try {
    const r = await api('/api/admin/connections?limit=200');
    const entries = r.entries || [];
    const clients = r.clients || [];
    const upMin = Math.floor((r.uptimeMs || 0) / 60000);

    stats.innerHTML = `
      <div class="conn-stat"><b>${r.total ?? 0}</b><span>Request</span></div>
      <div class="conn-stat ${r.errors ? 'err' : ''}"><b>${r.errors ?? 0}</b><span>Lỗi</span></div>
      <div class="conn-stat"><b>${clients.length}</b><span>Client</span></div>
      <div class="conn-stat"><b>${upMin}p</b><span>Backend chạy</span></div>`;

    if (!entries.length) {
      wrap.innerHTML = '<div class="empty">Chưa có kết nối nào được ghi nhận.</div>';
      return;
    }

    wrap.innerHTML = `
      <table>
        <thead><tr>
          <th>Giờ</th><th>IP</th><th>Thiết bị</th>
          <th>Yêu cầu</th><th>Status</th><th>Tài khoản</th><th class="num">Thời gian</th>
        </tr></thead>
        <tbody>${entries.map((e) => `
          <tr class="log-row">
            <td class="log-time">${esc(e.time)}</td>
            <td class="log-ip">${esc(e.ip)}</td>
            <td class="log-dev">${esc(e.device)}</td>
            <td class="log-path">${esc(e.method)} ${esc(shortPath(e.path))}</td>
            <td><span class="st ${statusClass(e.status)}">${e.status}</span></td>
            <td>${esc(e.user)}</td>
            <td class="num log-note">${esc(e.note || '')}</td>
          </tr>`).join('')}
        </tbody>
      </table>`;
  } catch (e) {
    stats.innerHTML = '';
    wrap.innerHTML = `<div class="empty">Lỗi tải log kết nối: ${esc(e.message)}</div>`;
  }
}

/* ------------------------------------------------------------------ boot */
(async function init() {
  if (state.token) {
    try {
      const me = await api('/api/auth/me');
      setConnected(true, `Admin: ${me.email || me.displayName || 'đã đăng nhập'}`);
      $('email').value = me.email || '';
      await refreshAll();
    } catch {
      state.token = '';
      localStorage.removeItem(LS.token);
      setConnected(false, 'Chưa kết nối');
    }
  } else {
    setConnected(false, 'Chưa kết nối');
  }
})();

// Tự làm mới log kết nối mỗi 5s để thấy request của app ngay khi app phát nhạc.
setInterval(() => {
  if (state.token) loadConnections();
}, 5000);
