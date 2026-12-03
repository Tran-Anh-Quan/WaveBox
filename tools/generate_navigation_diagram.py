# -*- coding: utf-8 -*-
"""
Ve so do dieu huong man hinh cua ung dung WaveBox.

Xuat: docs/So_do_dieu_huong_WaveBox.png

Dung Pillow de ve truc tiep: hop - duong keo goc - mui ten.
Font Arial ho tro day du dau tieng Viet.
"""

import os
from PIL import Image, ImageDraw, ImageFont

# ----------------------------------------------------------------------------
# Cau hinh
# ----------------------------------------------------------------------------
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "docs")
OUT_PNG = os.path.join(OUT_DIR, "So_do_dieu_huong_WaveBox.png")
OUT_PNG_HD = os.path.join(OUT_DIR, "So_do_dieu_huong_WaveBox_2x.png")

SCALE = 2  # render ban 2 lan de in sac net

# Bang mau
C_BG = "#FFFFFF"
C_TITLE = "#111827"
C_BOX_FILL = "#F5F3FF"
C_BOX_LINE = "#7C3AED"
C_LEAF_FILL = "#FFFFFF"
C_LEAF_LINE = "#4B5563"
C_NOTE_FILL = "#F9FAFB"
C_NOTE_LINE = "#9CA3AF"
C_TEXT = "#111827"
C_SUB = "#4B5563"

FONT_REG = r"C:\Windows\Fonts\arial.ttf"
FONT_BOLD = r"C:\Windows\Fonts\arialbd.ttf"
FONT_ITAL = r"C:\Windows\Fonts\ariali.ttf"

# Duong keo: mau theo tab nguon
LANE_COLORS = ["#7C3AED", "#0891B2", "#EA580C", "#16A34A"]


def F(size, bold=False, italic=False):
    path = FONT_BOLD if bold else (FONT_ITAL if italic else FONT_REG)
    return ImageFont.truetype(path, size * SCALE)


# ----------------------------------------------------------------------------
# Tien ich ve
# ----------------------------------------------------------------------------
def text_w(d, s, font):
    b = d.textbbox((0, 0), s, font=font)
    return b[2] - b[0]


def ctext(d, cx, y, s, font, fill=C_TEXT):
    """Canh giua chu theo truc ngang, neo 'ma'."""
    d.text((cx * SCALE, y * SCALE), s, font=font, fill=fill, anchor="ma")


def rbox(d, x, y, w, h, fill, outline, width=2, radius=9):
    d.rounded_rectangle(
        [x * SCALE, y * SCALE, (x + w) * SCALE, (y + h) * SCALE],
        radius=radius * SCALE, fill=fill, outline=outline, width=width * SCALE)


def _arrow_head(d, x, y, ux, uy, color, size=9):
    import math
    a = math.atan2(uy, ux)
    p1 = (x, y)
    p2 = (x - size * math.cos(a - 0.40), y - size * math.sin(a - 0.40))
    p3 = (x - size * math.cos(a + 0.40), y - size * math.sin(a + 0.40))
    d.polygon([(p1[0] * SCALE, p1[1] * SCALE),
               (p2[0] * SCALE, p2[1] * SCALE),
               (p3[0] * SCALE, p3[1] * SCALE)], fill=color)


def poly_arrow(d, pts, color, width=2, head=9):
    """Duong goc nhieu doan, mui ten tai diem cuoi."""
    for i in range(len(pts) - 1):
        d.line([(pts[i][0] * SCALE, pts[i][1] * SCALE),
                (pts[i + 1][0] * SCALE, pts[i + 1][1] * SCALE)],
               fill=color, width=width * SCALE)
    (x1, y1), (x2, y2) = pts[-2], pts[-1]
    import math
    dx, dy = x2 - x1, y2 - y1
    L = math.hypot(dx, dy) or 1
    _arrow_head(d, x2, y2, dx / L, dy / L, color, head)


# ----------------------------------------------------------------------------
# So do
# ----------------------------------------------------------------------------
def build():
    W = 1440
    img = Image.new("RGB", (W * SCALE, 4000 * SCALE), C_BG)
    d = ImageDraw.Draw(img)

    f_title = F(27, bold=True)
    f_sec = F(16, bold=True)
    f_box = F(17, bold=True)
    f_leaf = F(14, bold=True)
    f_sub = F(12)
    f_small = F(11)
    f_note = F(13)

    # ---------------- Tieu de ----------------
    ctext(d, W / 2, 32, "Sơ đồ điều hướng màn hình", f_title)
    ctext(d, W / 2, 68, "Ứng dụng WaveBox — Flutter (MVVM)", f_note, C_SUB)
    d.line([(70 * SCALE, 98 * SCALE), ((W - 70) * SCALE, 98 * SCALE)],
           fill="#E5E7EB", width=2 * SCALE)

    cx = W / 2

    # ---------------- Khởi động ----------------
    sw, sh = 240, 44
    sx, sy = cx - sw / 2, 124
    rbox(d, sx, sy, sw, sh, "#FFFFFF", "#6B7280", width=2, radius=10)
    ctext(d, cx, sy + 13, "Khởi động ứng dụng", f_box)

    # ---------------- HomeScreen ----------------
    hw, hh = 640, 136
    hx, hy = cx - hw / 2, 224
    rbox(d, hx, hy, hw, hh, C_BOX_FILL, C_BOX_LINE, width=3, radius=14)
    ctext(d, cx, hy + 18, "HomeScreen  (main.dart)", F(20, bold=True), C_BOX_LINE)
    ctext(d, cx, hy + 54, "Container → SafeArea → IndexedStack", f_sub, C_SUB)
    ctext(d, cx, hy + 78, "Thanh dưới: MiniPlayer + NavigationBar (4 tab)", f_sub, C_SUB)
    ctext(d, cx, hy + 104, "Màn hình gốc — giữ 4 tab bằng IndexedStack", F(11, italic=True), C_SUB)

    poly_arrow(d, [(cx, sy + sh), (cx, hy)], "#374151", width=2, head=10)

    # ---------------- 4 tab ----------------
    tab_w, tab_h = 250, 96
    gap = 26
    tabs_x0 = cx - (tab_w * 4 + gap * 3) / 2
    tab_y = 440

    tab_defs = [
        ("KHÁM PHÁ", "tab 0", "Lưới bài hát, chip thể loại,\nThịnh hành, Mới phát hành"),
        ("THƯ VIỆN", "tab 1", "4 tab: Bài hát máy, Đã tải,\nNghệ sĩ, Album"),
        ("PLAYLIST", "tab 2", "Mở bằng push sang\nPlaylistsScreen"),
        ("CÁ NHÂN", "tab 4", "Hồ sơ, đồng bộ, lịch sử,\nyêu thích, nhạc đã tải"),
    ]

    # ---------------- Duong keo HomeScreen -> cac tab ----------------
    # Mot duong "bus" ngang chay duoi canh duoi cua HomeScreen, roi moi tab
    # noi xuong bang 1 doan doc nho. Nhu vay mui ten tach duoc vao giua tung o tab.
    bus_y = hy + hh + 30
    home_bottom = hy + hh
    first_tcx = tabs_x0 + tab_w / 2
    last_tcx = tabs_x0 + 3 * (tab_w + gap) + tab_w / 2

    # canh phai cua HomeScreen -> xuong bus -> ngang sang phai
    d.line([(cx * SCALE, home_bottom * SCALE), (cx * SCALE, bus_y * SCALE)],
           fill="#374151", width=2 * SCALE)
    # duong ngang bus noi giua 4 tam o tab
    d.line([(first_tcx * SCALE, bus_y * SCALE), (last_tcx * SCALE, bus_y * SCALE)],
           fill="#374151", width=2 * SCALE)

    for i, (title, tab, note) in enumerate(tab_defs):
        tx = tabs_x0 + i * (tab_w + gap)
        tcx = tx + tab_w / 2
        rbox(d, tx, tab_y, tab_w, tab_h, C_BOX_FILL, C_BOX_LINE, width=3, radius=12)
        ctext(d, tcx, tab_y + 14, title, f_box, C_BOX_LINE)
        ctext(d, tcx, tab_y + 40, f"({tab})", F(11, italic=True), C_SUB)
        for j, ln in enumerate(note.split("\n")):
            ctext(d, tcx, tab_y + 60 + j * 15, ln, f_small, C_SUB)
        # doan doc tu bus xuong giua o tab, ket thuc bang mui ten
        poly_arrow(d, [(tcx, bus_y), (tcx, tab_y)], "#374151", width=2, head=9)

    # ---------------- Man hinh con ----------------
    leaf_w = 320
    leaf_x = W - 70 - leaf_w
    leaf_y0 = 620

    # nguon: ten -> (chi so tab)
    leaves = [
        ("SearchScreen", 0, "4 tab: Bài hát / Nghệ sĩ /\nAlbum / Đã lưu"),
        ("VideoScreen", 0, "phát video MP4"),
        ("SongDetailScreen", 1, "tải về / xóa bản tải"),
        ("ArtistDetailScreen", 1, "tác phẩm tiêu biểu"),
        ("AlbumDetailScreen", 1, "danh sách bài hát"),
        ("PlaylistDetailScreen", 2, "thêm / gỡ bài"),
        ("LoginScreen", 3, "đăng nhập / đăng ký / Google"),
        ("FavoritesScreen", 3, "vuốt để bỏ thích"),
        ("PlayerScreen", 0, "mở từ MiniPlayer hoặc khi phát bài\n— có danh sách chờ (queue)"),
    ]

    leaf_h = 54
    vgap = 22
    positions = []
    y = leaf_y0
    for name, src, note in leaves:
        nl = note.count("\n") + 1
        h = leaf_h + (nl - 1) * 16
        positions.append((name, src, y, h, note))
        y += h + vgap

    # ve cac hop con truoc
    for name, src, ly, lh, note in positions:
        rbox(d, leaf_x, ly, leaf_w, lh, C_LEAF_FILL, C_LEAF_LINE, width=2, radius=9)
        ctext(d, leaf_x + leaf_w / 2, ly + 9, name, f_leaf)
        for j, ln in enumerate(note.split("\n")):
            ctext(d, leaf_x + leaf_w / 2, ly + 30 + j * 16, ln, f_small, C_SUB)

    # ---------------- Duong keo ----------------
    # Moi tab co 1 "truc" (lane) rieng, ve duoi hang tab.
    # Duong xuat phat tu CANH PHAI cua tab -> ngang xuong duoi -> truc doc ->
    # ngang vao canh trai cua hop con. Cac truc tach nhau 44px nen khong cat nhau.
    # Thu tu truc: tab 0 gan ben phai nhat (de rong cho 3 truc con lai ben trai).
    lane_base = leaf_x - 170
    lane_x = {0: lane_base - 0 * 44, 1: lane_base - 1 * 44,
              2: lane_base - 2 * 44, 3: lane_base - 3 * 44}

    # Duong ngang chay ngay duoi hang tab (tranh cat qua cac hop tab)
    bus_y = tab_y + tab_h + 26

    for name, src, ly, lh, note in positions:
        color = LANE_COLORS[src]
        lx = lane_x[src]
        mid = ly + lh / 2
        tx = tabs_x0 + src * (tab_w + gap) + tab_w   # canh phai cua tab
        # Duong keo ket thuc bang mui ten tai canh trai hop con
        poly_arrow(d, [(tx, tab_y + tab_h),
                       (tx, bus_y),
                       (lx, bus_y),
                       (lx, mid),
                       (leaf_x - 4, mid)],
                   color=color, width=2, head=9)
        # dau "+" nho tai diem goc duong keo (ben phai duong ngang)
        mx = leaf_x - 44
        my = mid
        d.line([(mx * SCALE, my * SCALE), ((mx + 14) * SCALE, my * SCALE)],
               fill=color, width=2 * SCALE)
        d.line([((mx + 4) * SCALE, (my - 5) * SCALE),
                ((mx + 4) * SCALE, (my + 5) * SCALE)],
               fill=color, width=2 * SCALE)

    # ---------------- Khoi luong phu ----------------
    note_y = y + 14
    nh = 132
    rbox(d, 70, note_y, W - 140, nh, C_NOTE_FILL, C_NOTE_LINE, width=2, radius=10)
    d.text((90 * SCALE, (note_y + 14) * SCALE),
           "Luồng phụ (không đi qua thanh điều hướng)",
           font=f_sec, fill=C_TEXT)
    d.text((90 * SCALE, (note_y + 44) * SCALE),
           "Media Notification (just_audio_background / audio_service)",
           font=F(13, bold=True), fill=C_TEXT)
    d.text((108 * SCALE, (note_y + 70) * SCALE),
           "──▶  Điều khiển Phát / Tạm dừng / Bài trước / Bài sau",
           font=f_note, fill=C_SUB)
    d.text((108 * SCALE, (note_y + 94) * SCALE),
           "──▶  Mở lại PlayerScreen từ MediaSession",
           font=f_note, fill=C_SUB)

    # ---------------- Chu thich ----------------
    leg_y = note_y + nh + 16
    d.text((70 * SCALE, leg_y * SCALE), "Chú thích:",
           font=F(13, bold=True), fill=C_TEXT)
    d.text((160 * SCALE, leg_y * SCALE),
           "Các chỉ số tab 0–3 tương ứng với NavigationBar; màn hình con được mở "
           "bằng Navigator.push. Màu mỗi đường nối khớp với màu đường nối của tab nguồn.",
           font=f_note, fill=C_SUB)

    total_h = leg_y + 44
    img = img.crop((0, 0, W * SCALE, int(total_h * SCALE)))
    return img.resize((W, int(total_h)), Image.LANCZOS)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    img = build()
    img.save(OUT_PNG, "PNG")
    print(f"Da tao: {OUT_PNG}")
    print(f"Kich thuoc: {img.size[0]} x {img.size[1]} px")

    # Ban do phong giai cao (2 lan) de in va nhung vao tai lieu
    hi = img.resize((img.size[0] * 2, img.size[1] * 2), Image.LANCZOS)
    hi.save(OUT_PNG_HD, "PNG")
    print(f"Da tao: {OUT_PNG_HD}")
    print(f"Kich thuoc: {hi.size[0]} x {hi.size[1]} px")


if __name__ == "__main__":
    main()
