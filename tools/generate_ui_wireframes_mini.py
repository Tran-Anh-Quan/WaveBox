# -*- coding: utf-8 -*-
"""
Sinh bộ wireframe giao diện TỐI GIẢN cho ứng dụng WaveBox.

Vẽ theo phong cách bản wireframe chuẩn (đơn sắc, nét mảnh, không màu):
  - Nền trắng, đường viền xám mảnh
  - Khối ảnh = hình chữ nhật có đường chéo X
  - Khối chữ = các đường kẻ ngang mảnh
  - Nút = hộp viền có chữ
  - Biểu tượng = hình tròn / gạch chéo nhỏ, không dùng icon đầy màu

Đầu ra cho mỗi màn hình:
  docs/wireframes/mini/<ten>.svg     — vector (Inkscape / Illustrator)
  docs/wireframes/mini/<ten>.png     — raster 1x
  docs/wireframes/mini/<ten>@2x.png  — raster 2x (nhúng vào tài liệu Word)

Chạy:  python tools/generate_ui_wireframes_mini.py
"""

import os
import re
import math
import time
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "docs", "wireframes", "mini")

# ----------------------------------------------------------------------------
# Thuộc tính nét vẽ — đơn sắc, tối giản
# ----------------------------------------------------------------------------
C_PAPER = "#FFFFFF"   # nền giấy
C_INK = "#2B2B2B"     # nét chính / chữ đậm
C_LINE = "#6E6E6E"   # nét phụ (đường chéo, khung ảnh)
C_SOFT = "#A8A8A8"   # đường kẻ chữ, chi tiết nhạt
C_FAINT = "#D8D8D8"  # lưới / nền bản đồ

FONT_REG = r"C:\Windows\Fonts\arial.ttf"
FONT_BOLD = r"C:\Windows\Fonts\arialbd.ttf"

W = 680          # chiều rộng trang wireframe
PAD = 34          # lề trong
SW = 1.4          # bề dày nét chính
SW_THIN = 1.0     # bề dày nét mảnh


def esc(s):
    return (s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
             .replace('"', "&quot;"))


def fmt(v):
    if isinstance(v, float):
        v = round(v, 2)
        if v == int(v):
            v = int(v)
    return str(v)


class Svg:
    """Bộ sinh SVG tối giản."""

    def __init__(self, width=W, height=800):
        self.w = width
        self.h = height
        self.parts = []

    # -- hình cơ bản -----------------------------------------------------
    def rect(self, x, y, w, h, fill="none", stroke="none", rx=0, sw=1,
             dash=None):
        a = [f'<rect x="{fmt(x)}" y="{fmt(y)}" width="{fmt(w)}" height="{fmt(h)}"']
        if rx:
            a.append(f'rx="{fmt(rx)}"')
        a.append(f'fill="{fill}"')
        if stroke != "none":
            a.append(f'stroke="{stroke}" stroke-width="{fmt(sw)}"')
        if dash:
            a.append(f'stroke-dasharray="{dash}"')
        a.append("/>")
        self.parts.append(" ".join(a))

    def circle(self, cx, cy, r, fill="none", stroke="none", sw=1):
        a = [f'<circle cx="{fmt(cx)}" cy="{fmt(cy)}" r="{fmt(r)}" fill="{fill}"']
        if stroke != "none":
            a.append(f'stroke="{stroke}" stroke-width="{fmt(sw)}"')
        a.append("/>")
        self.parts.append(" ".join(a))

    def line(self, x1, y1, x2, y2, stroke=C_INK, sw=1, cap="butt"):
        self.parts.append(
            f'<line x1="{fmt(x1)}" y1="{fmt(y1)}" x2="{fmt(x2)}" y2="{fmt(y2)}" '
            f'stroke="{stroke}" stroke-width="{fmt(sw)}" stroke-linecap="{cap}"/>')

    def polyline(self, pts, stroke=C_INK, sw=1, closed=False, fill="none"):
        d = " ".join(f"{fmt(x)},{fmt(y)}" for x, y in pts)
        tag = "polygon" if closed else "polyline"
        self.parts.append(
            f'<{tag} points="{d}" fill="{fill}" stroke="{stroke}" '
            f'stroke-width="{fmt(sw)}" stroke-linejoin="round"/>')

    def path(self, d, stroke=C_INK, fill="none", sw=1):
        self.parts.append(
            f'<path d="{d}" fill="{fill}" stroke="{stroke}" '
            f'stroke-width="{fmt(sw)}" stroke-linecap="round" '
            f'stroke-linejoin="round"/>')

    # -- chữ ------------------------------------------------------------
    def text(self, x, y, s, size=13, fill=C_INK, weight="normal", anchor="start",
             spacing=0):
        a = [f'<text x="{fmt(x)}" y="{fmt(y)}" '
             f'font-family="Arial, Helvetica, sans-serif" '
             f'font-size="{fmt(size)}" fill="{fill}"']
        if weight != "normal":
            a.append(f'font-weight="{weight}"')
        if anchor != "start":
            a.append(f'text-anchor="{anchor}"')
        if spacing:
            a.append(f'letter-spacing="{fmt(spacing)}"')
        a.append(f">{esc(s)}</text>")
        self.parts.append(" ".join(a))

    def render(self):
        head = (f'<?xml version="1.0" encoding="UTF-8"?>\n'
                f'<svg xmlns="http://www.w3.org/2000/svg" '
                f'width="{self.w}" height="{self.h}" '
                f'viewBox="0 0 {self.w} {self.h}">\n')
        return head + "\n".join(self.parts) + "\n</svg>\n"

    def save(self, path):
        with open(path, "w", encoding="utf-8") as f:
            f.write(self.render())


# ----------------------------------------------------------------------------
# KHỐI DỰNG SẴN
# ----------------------------------------------------------------------------
def image_box(s, x, y, w, h, cross=True, rx=0):
    """Khối ảnh: hình chữ nhật + đường chéo X (đúng như mẫu)."""
    s.rect(x, y, w, h, stroke=C_LINE, sw=SW, rx=rx)
    if cross:
        s.line(x, y, x + w, y + h, C_LINE, SW_THIN)
        s.line(x + w, y, x, y + h, C_LINE, SW_THIN)


def text_lines(s, x, y, w, count=3, gap=13, lengths=None, sw=SW_THIN,
               color=C_SOFT):
    """Các đường kẻ ngang đại diện cho đoạn chữ."""
    for i in range(count):
        ww = lengths[i] if lengths and i < len(lengths) else w
        s.line(x, y + i * gap, x + ww, y + i * gap, color, sw)


def para(s, x, y, w, count=3, gap=13, last_ratio=0.7):
    """Đoạn chữ nhiều dòng, dòng cuối ngắn hơn."""
    lengths = [w] * count
    if count:
        lengths[-1] = w * last_ratio
    text_lines(s, x, y, w, count, gap, lengths)


def button(s, x, y, w, h, label, size=12, bold=True):
    """Nút viền, chữ canh giữa."""
    s.rect(x, y, w, h, stroke=C_INK, sw=SW, rx=3)
    s.text(x + w / 2, y + h / 2 + size * 0.36, label, size, C_INK,
           "bold" if bold else "normal", anchor="middle")


def pill_button(s, x, y, w, h, label, size=12):
    """Nút bo tròn (kiểu chip / CTA)."""
    s.rect(x, y, w, h, stroke=C_INK, sw=SW, rx=h / 2)
    s.text(x + w / 2, y + h / 2 + size * 0.36, label, size, C_INK, "bold",
           anchor="middle")


def icon_box(s, cx, cy, r=9, kind="circle"):
    """Biểu tượng tối giản: hình tròn rỗng + nét chéo nhỏ bên trong."""
    if kind == "circle":
        s.circle(cx, cy, r, stroke=C_INK, sw=SW)
        s.line(cx - r * 0.45, cy - r * 0.45, cx + r * 0.45, cy + r * 0.45,
               C_INK, SW_THIN)
        s.line(cx + r * 0.45, cy - r * 0.45, cx - r * 0.45, cy + r * 0.45,
               C_INK, SW_THIN)
    elif kind == "square":
        s.rect(cx - r, cy - r, r * 2, r * 2, stroke=C_INK, sw=SW, rx=2)
        s.line(cx - r, cy - r, cx + r, cy + r, C_INK, SW_THIN)
        s.line(cx + r, cy - r, cx - r, cy + r, C_INK, SW_THIN)
    elif kind == "tri":
        s.polyline([(cx, cy - r), (cx + r, cy + r * 0.75),
                    (cx - r, cy + r * 0.75)], C_INK, SW, closed=True)
    elif kind == "dot":
        s.circle(cx, cy, r * 0.55, stroke=C_INK, sw=SW)
    elif kind == "bars":
        for i in range(3):
            s.line(cx - r, cy - r + i * r, cx + r, cy - r + i * r, C_INK,
                   SW_THIN)


def map_box(s, x, y, w, h):
    """Khối bản đồ: lưới đường mờ + vị trí ghim."""
    s.rect(x, y, w, h, stroke=C_LINE, sw=SW_THIN)
    for i in range(1, 6):
        gx = x + w * i / 6
        s.line(gx, y, gx - w * 0.12, y + h, C_FAINT, SW_THIN)
    for i in range(1, 4):
        gy = y + h * i / 4
        s.line(x, gy, x + w, gy - h * 0.08, C_FAINT, SW_THIN)
    # ghim vị trí
    cx, cy = x + w * 0.55, y + h * 0.5
    s.path(f"M {cx-8} {cy+7} L {cx} {cy-9} L {cx+8} {cy+7} Z", stroke=C_INK,
           sw=SW)
    s.circle(cx, cy + 1, 2.4, stroke=C_INK, sw=SW_THIN)


def avatar(s, cx, cy, r=18):
    s.circle(cx, cy, r, stroke=C_LINE, sw=SW)
    s.circle(cx, cy - r * 0.3, r * 0.34, stroke=C_LINE, sw=SW_THIN)
    s.path(f"M {cx-r*0.7} {cy+r*0.85} Q {cx-r*0.7} {cy+r*0.15} {cx} {cy+r*0.15} "
           f"Q {cx+r*0.7} {cy+r*0.15} {cx+r*0.7} {cy+r*0.85}", stroke=C_LINE,
           sw=SW_THIN)


def header_bar(s, title, right=None, right_label=None, h=74, logo=True):
    """Thanh tiêu đề: LOGO bên trái, menu/nút bên phải."""
    s.line(PAD, h, W - PAD, h, C_INK, SW)
    if logo:
        s.text(PAD, h / 2 + 7, "WAVEBOX", 17, C_INK, "bold", spacing=1.5)
    if right:
        # mỗi mục được đặt trong ô riêng, tính ngược từ mép phải để không đè
        # lên nút bên phải
        btn_w = 96 if right_label else 0
        x = W - PAD - btn_w - 12
        for lb in reversed(right):
            wd = len(lb) * 7.2 + 16
            x -= wd
            s.text(x + wd / 2, h / 2 + 4, lb, 11, C_INK, spacing=0.8,
                   anchor="middle")
            x -= 8
    if right_label:
        bw = 96
        s.rect(W - PAD - bw, h / 2 - 15, bw, 30, stroke=C_INK, sw=SW, rx=3)
        s.text(W - PAD - bw / 2, h / 2 + 5, right_label, 11, C_INK, "bold",
               anchor="middle")


def section_title(s, x, y, label, w=None, size=14, align="start"):
    """Tiêu đề khối: chữ đậm + gạch chân mảnh bên dưới."""
    if align == "middle" and w:
        s.text(x + w / 2, y, label, size, C_INK, "bold", anchor="middle")
    else:
        s.text(x, y, label, size, C_INK, "bold")
    tw = len(label) * size * 0.58
    if align == "middle" and w:
        s.line(x + w / 2 - tw / 2, y + 7, x + w / 2 + tw / 2, y + 7, C_INK,
               SW_THIN)
    else:
        s.line(x, y + 7, x + tw, y + 7, C_INK, SW_THIN)


def divider(s, x1, x2, y):
    s.line(x1, y, x2, y, C_LINE, SW_THIN)


def nav_row(s, x, y, w, h, items, selected=0):
    """Hàng điều hướng dưới cùng: 4 mục, mục đang chọn có gạch dưới."""
    seg = w / len(items)
    for i, (lb, kind) in enumerate(items):
        cx = x + seg * i + seg / 2
        icon_box(s, cx, y + h * 0.38, 8, kind)
        s.text(cx, y + h - 10, lb, 11, C_INK, "bold" if i == selected
               else "normal", anchor="middle")
        if i == selected:
            s.line(cx - 22, y + h - 2, cx + 22, y + h - 2, C_INK, SW)


def mini_player(s, y, title="Nắng Trong Mắt", artist="Sơn Tùng M-TP"):
    """MiniPlayer — card nổi ngay trên hàng điều hướng."""
    x = PAD
    h = 60
    w = W - 2 * PAD
    s.rect(x, y, w, h, stroke=C_INK, sw=SW_THIN, rx=4)
    image_box(s, x + 8, y + 8, 44, 44, cross=False)
    s.line(x + 15, y + 15, x + 45, y + 45, C_LINE, SW_THIN)
    s.line(x + 45, y + 15, x + 15, y + 45, C_LINE, SW_THIN)
    s.text(x + 62, y + 24, title, 12, C_INK, "bold")
    s.text(x + 62, y + 40, artist, 10, C_SOFT)
    s.circle(x + w - 62, y + 30, 13, stroke=C_INK, sw=SW)
    s.polyline([(x + w - 67, y + 24), (x + w - 55, y + 30), (x + w - 67, y + 36)],
               C_INK, SW)
    s.polyline([(x + w - 32, y + 24), (x + w - 24, y + 30), (x + w - 32, y + 36)],
               C_INK, SW)
    # thanh tiến trình mảnh
    s.line(x, y + h - 3, x + w * 0.38, y + h - 3, C_INK, SW_THIN)
    s.line(x + w * 0.38, y + h - 3, x + w, y + h - 3, C_FAINT, SW_THIN)


# ----------------------------------------------------------------------------
# MÀN HÌNH 1 — Trang chủ / Khám phá
# ----------------------------------------------------------------------------
def screen_home_explore():
    s = Svg(W, 1010)
    s.rect(0, 0, W, 1010, fill=C_PAPER)
    header_bar(s, "Trang chủ", right=["KHÁM PHÁ", "THƯ VIỆN", "PLAYLIST"],
               right_label="CÁ NHÂN")
    # thanh tìm kiếm
    s.rect(PAD, 100, W - 2 * PAD, 42, stroke=C_INK, sw=SW, rx=3)
    icon_box(s, PAD + 22, 121, 7, "circle")
    s.line(PAD + 27, 126, PAD + 33, 132, C_INK, SW_THIN)
    s.text(PAD + 44, 126, "Tìm bài hát, nghệ sĩ, album...", 12, C_SOFT)
    # chip thể loại
    x = PAD
    for i, lb in enumerate(["Tất cả", "Pop", "Ballad", "Indie", "EDM",
                            "Rock", "Video MP4"]):
        wd = len(lb) * 6.6 + 22
        s.rect(x, 160, wd, 28, stroke=C_INK if i == 0 else C_LINE,
               sw=SW if i == 0 else SW_THIN, rx=14)
        s.text(x + wd / 2, 179, lb, 11, C_INK if i == 0 else C_SOFT,
               "bold" if i == 0 else "normal", anchor="middle")
        x += wd + 10
    # khối hero
    s.text(W / 2, 236, "HEADLINE", 40, C_INK, "bold", anchor="middle",
           spacing=1)
    s.text(W / 2, 262, "Lorem ipsum dolor sit amet, consectetur adipiscing",
           12, C_INK, anchor="middle")
    button(s, W / 2 - 62, 284, 124, 34, "GET STARTED", 12)
    # dải 3 thẻ
    section_title(s, PAD, 372, "THỊNH HÀNH")
    cw = (W - 2 * PAD - 40) / 3
    for i in range(3):
        cx = PAD + i * (cw + 20)
        image_box(s, cx, 392, cw, 108)
        text_lines(s, cx, 518, cw, 2, 14, [cw * 0.9, cw * 0.55])
    divider(s, PAD, W - PAD, 552)
    # hai cột: ảnh + chữ | chữ + ảnh
    section_title(s, PAD, 584, "MỚI PHÁT HÀNH")
    colw = (W - 2 * PAD - 30) / 2
    imgw = 132
    image_box(s, PAD, 604, imgw, 92)
    text_lines(s, PAD + imgw + 18, 618, colw - imgw - 18, 4, 15,
               [colw - imgw - 18, colw - imgw - 30, colw - imgw - 18,
                colw - imgw - 36])
    divider(s, W / 2, W / 2, 604)
    divider(s, W / 2, W / 2, 720)
    tx = W / 2 + 12
    text_lines(s, tx, 618, colw - imgw - 30, 4, 15,
               [colw - imgw - 30, colw - imgw - 42, colw - imgw - 30,
                colw - imgw - 48])
    image_box(s, W - PAD - imgw, 604, imgw, 92)
    # khối "giới thiệu" + bản đồ
    divider(s, PAD, W - PAD, 742)
    s.text(PAD, 782, "GIỚI THIỆU", 14, C_INK, "bold")
    s.line(PAD, 789, PAD + 78, 789, C_INK, SW_THIN)
    para(s, PAD, 808, 190, 2, 15, 0.72)
    divider(s, W / 2, W / 2, 760)
    map_box(s, W / 2 + 16, 764, W / 2 - PAD - 16, 112)
    # bottomNavigationBar: MiniPlayer + NavigationBar
    mini_player(s, 900)
    nav_row(s, PAD, 962, W - 2 * PAD, 48,
            [("Khám phá", "tri"), ("Thư viện", "square"),
             ("Playlist", "bars"), ("Cá nhân", "circle")], selected=0)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 2 — Thư viện
# ----------------------------------------------------------------------------
def screen_home_library():
    s = Svg(W, 940)
    s.rect(0, 0, W, 940, fill=C_PAPER)
    header_bar(s, "Thư viện", right=["BÀI HÁT", "ĐÃ TẢI", "NGHỆ SĨ", "ALBUM"])
    y = 108
    for i, (lb, act) in enumerate([("Bài hát máy", True),
                                    ("Đã tải", False),
                                    ("Nghệ sĩ", False),
                                    ("Album", False)]):
        x = PAD + i * 150
        if act:
            s.line(x, y, x + 88, y, C_INK, SW)
        s.text(x, y - 10, lb, 12, C_INK, "bold" if act else "normal")
    divider(s, PAD, W - PAD, y + 6)
    # danh sách bài hát
    ly = y + 30
    for i in range(5):
        image_box(s, PAD, ly, 54, 54, cross=False)
        s.line(PAD + 8, ly + 8, PAD + 46, ly + 46, C_LINE, SW_THIN)
        s.line(PAD + 46, ly + 8, PAD + 8, ly + 46, C_LINE, SW_THIN)
        text_lines(s, PAD + 72, ly + 14, 230, 2, 14, [230, 130])
        icon_box(s, W - PAD - 70, ly + 27, 8, "circle")
        icon_box(s, W - PAD - 30, ly + 27, 8, "bars")
        if i < 4:
            divider(s, PAD, W - PAD, ly + 66)
        ly += 78
    # nút thêm
    button(s, W - PAD - 150, 540, 150, 38, "CHỌN FILE", 12)
    # thẻ nghệ sĩ / album
    divider(s, PAD, W - PAD, 610)
    section_title(s, PAD, 646, "NGHỆ SĨ")
    cw = (W - 2 * PAD - 24) / 2
    for i in range(2):
        cx = PAD + i * (cw + 24)
        image_box(s, cx, 664, cw, 84)
        text_lines(s, cx, 766, cw, 2, 14, [cw * 0.8, cw * 0.5])
    divider(s, PAD, W - PAD, 806)
    mini_player(s, 830)
    nav_row(s, PAD, 892, W - 2 * PAD, 48,
            [("Khám phá", "tri"), ("Thư viện", "square"),
             ("Playlist", "bars"), ("Cá nhân", "circle")], selected=1)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 3 — Cá nhân
# ----------------------------------------------------------------------------
def screen_home_me():
    s = Svg(W, 940)
    s.rect(0, 0, W, 940, fill=C_PAPER)
    header_bar(s, "Cá nhân", right_label="ĐĂNG XUẤT")
    # hồ sơ
    avatar(s, PAD + 34, 124, 30)
    text_lines(s, PAD + 80, 112, 240, 2, 16, [200, 140])
    divider(s, PAD, W - PAD, 178)
    # 2 nút
    button(s, PAD, 198, 150, 36, "SỬA HỒ SƠ", 12)
    button(s, PAD + 170, 198, 150, 36, "ĐỒNG BỘ", 12)
    # menu dạng hàng
    divider(s, PAD, W - PAD, 262)
    rows = [("Đồng bộ ngay", "square"), ("Khôi phục từ đám mây", "circle"),
            ("Playlist của tôi", "bars"), ("Bài hát yêu thích", "circle"),
            ("Nhạc đã tải", "square")]
    ry = 282
    for lb, kind in rows:
        icon_box(s, PAD + 16, ry + 14, 9, kind)
        s.text(PAD + 40, ry + 19, lb, 13, C_INK)
        s.path(f"M {W-PAD-14} {ry+8} L {W-PAD-8} {ry+14} L {W-PAD-14} {ry+20}",
               stroke=C_INK, sw=SW)
        divider(s, PAD, W - PAD, ry + 34)
        ry += 44
    # lịch sử nghe
    divider(s, PAD, W - PAD, ry + 4)
    s.text(PAD, ry + 36, "NGHE GẦN ĐÂY", 14, C_INK, "bold")
    s.line(PAD, ry + 43, PAD + 108, ry + 43, C_INK, SW_THIN)
    hy = ry + 60
    for i in range(3):
        image_box(s, PAD, hy, 46, 46, cross=False)
        s.line(PAD + 7, hy + 7, PAD + 39, hy + 39, C_LINE, SW_THIN)
        s.line(PAD + 39, hy + 7, PAD + 7, hy + 39, C_LINE, SW_THIN)
        text_lines(s, PAD + 64, hy + 12, 250, 2, 13, [220, 120])
        icon_box(s, W - PAD - 16, hy + 23, 8, "bars")
        if i < 2:
            divider(s, PAD, W - PAD, hy + 58)
        hy += 70
    mini_player(s, 830)
    nav_row(s, PAD, 892, W - 2 * PAD, 48,
            [("Khám phá", "tri"), ("Thư viện", "square"),
             ("Playlist", "bars"), ("Cá nhân", "circle")], selected=3)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 4 — Trình phát
# ----------------------------------------------------------------------------
def screen_player():
    s = Svg(W, 900)
    s.rect(0, 0, W, 900, fill=C_PAPER)
    header_bar(s, "ĐANG PHÁT", right_label="HẸN GIỜ")
    # ảnh bìa lớn
    image_box(s, (W - 300) / 2, 104, 300, 300, rx=2)
    # tiêu đề
    s.text(W / 2, 444, "Nắng Trong Mắt", 22, C_INK, "bold", anchor="middle")
    s.text(W / 2, 466, "Sơn Tùng M-TP — Hồng Trần", 13, C_INK,
           anchor="middle")
    # thanh tiến trình
    s.line(PAD + 20, 508, W - PAD - 20, 508, C_SOFT, SW_THIN)
    s.circle(PAD + 20 + (W - 2 * PAD - 40) * 0.36, 508, 6, stroke=C_INK, sw=SW)
    s.text(PAD + 20, 532, "01:24", 11, C_INK)
    s.text(W - PAD - 20, 532, "03:42", 11, C_INK, anchor="end")
    # thanh âm lượng
    s.line(PAD + 40, 562, W - PAD - 40, 562, C_SOFT, SW_THIN)
    s.circle(PAD + 40 + (W - 2 * PAD - 80) * 0.7, 562, 5, stroke=C_INK, sw=SW)
    # cụm điều khiển
    cy = 626
    s.line(PAD + 60, cy, PAD + 90, cy, C_INK, SW)
    s.polyline([(PAD + 66, cy - 10), (PAD + 60, cy), (PAD + 66, cy + 10)], C_INK,
               SW)
    s.polyline([(PAD + 90, cy - 10), (PAD + 84, cy), (PAD + 90, cy + 10)], C_INK,
               SW)
    s.circle(W / 2, cy, 30, stroke=C_INK, sw=SW)
    s.polyline([(W / 2 - 8, cy - 12), (W / 2 + 11, cy), (W / 2 - 8, cy + 12)],
               C_INK, SW)
    s.polyline([(W - PAD - 90, cy - 10), (W - PAD - 84, cy),
                (W - PAD - 90, cy + 10)], C_INK, SW)
    s.polyline([(W - PAD - 66, cy - 10), (W - PAD - 60, cy),
                (W - PAD - 66, cy + 10)], C_INK, SW)
    # hàng danh sách chờ
    divider(s, PAD, W - PAD, 690)
    s.text(PAD, 726, "DANH SÁCH CHỜ", 14, C_INK, "bold")
    s.line(PAD, 733, PAD + 116, 733, C_INK, SW_THIN)
    s.text(W - PAD, 726, "12 bài", 12, C_SOFT, anchor="end")
    qy = 748
    for i in range(3):
        image_box(s, PAD, qy, 44, 44, cross=False)
        s.line(PAD + 7, qy + 7, PAD + 37, qy + 37, C_LINE, SW_THIN)
        s.line(PAD + 37, qy + 7, PAD + 7, qy + 37, C_LINE, SW_THIN)
        text_lines(s, PAD + 62, qy + 12, 240, 2, 13, [210, 110])
        if i == 0:
            s.rect(PAD + 62, qy + 30, 44, 4, fill=C_INK)
        divider(s, PAD, W - PAD, qy + 56)
        qy += 50
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 5 — Tìm kiếm
# ----------------------------------------------------------------------------
def screen_search():
    s = Svg(W, 840)
    s.rect(0, 0, W, 840, fill=C_PAPER)
    header_bar(s, "Tìm kiếm", right=["BÀI HÁT", "NGHỆ SĨ", "ALBUM", "ĐÃ LƯU"])
    s.rect(PAD, 100, W - 2 * PAD, 44, stroke=C_INK, sw=SW, rx=3)
    icon_box(s, PAD + 24, 122, 8, "circle")
    s.line(PAD + 30, 128, PAD + 37, 135, C_INK, SW_THIN)
    s.text(PAD + 50, 127, "Tên bài hát, nghệ sĩ, album...", 13, C_SOFT)
    s.line(PAD + W - 2 * PAD - 28, 115, PAD + W - 2 * PAD - 18, 129, C_INK,
           SW_THIN)
    s.line(PAD + W - 2 * PAD - 18, 115, PAD + W - 2 * PAD - 28, 129, C_INK,
           SW_THIN)
    # chip
    x = PAD
    for i, lb in enumerate(["Tất cả thể loại", "Pop", "Ballad", "Indie", "EDM"]):
        wd = len(lb) * 6.6 + 22
        s.rect(x, 166, wd, 28, stroke=C_INK if i == 0 else C_LINE,
               sw=SW if i == 0 else SW_THIN, rx=14)
        s.text(x + wd / 2, 185, lb, 11, C_INK if i == 0 else C_SOFT,
               "bold" if i == 0 else "normal", anchor="middle")
        x += wd + 10
    # kết quả
    ry = 222
    for i in range(4):
        image_box(s, PAD, ry, 56, 56, cross=False)
        s.line(PAD + 9, ry + 9, PAD + 47, ry + 47, C_LINE, SW_THIN)
        s.line(PAD + 47, ry + 9, PAD + 9, ry + 47, C_LINE, SW_THIN)
        text_lines(s, PAD + 74, ry + 14, 250, 2, 14, [230, 140])
        icon_box(s, W - PAD - 70, ry + 28, 8, "circle")
        icon_box(s, W - PAD - 28, ry + 28, 8, "bars")
        if i < 3:
            divider(s, PAD, W - PAD, ry + 68)
        ry += 80
    # trạng thái rỗng
    divider(s, PAD, W - PAD, 566)
    s.rect(PAD, 590, W - 2 * PAD, 176, stroke=C_LINE, sw=SW_THIN, dash="5 4")
    icon_box(s, W / 2, 630, 16, "circle")
    s.text(W / 2, 686, "KHÔNG TÌM THẤY KẾT QUẢ", 13, C_INK, "bold",
           anchor="middle")
    s.text(W / 2, 710, "Thử từ khóa khác hoặc bỏ lọc thể loại.", 11, C_SOFT,
           anchor="middle")
    button(s, W / 2 - 60, 724, 120, 32, "XÓA LỌC", 11)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 6 — Danh sách playlist
# ----------------------------------------------------------------------------
def screen_playlists():
    s = Svg(W, 800)
    s.rect(0, 0, W, 800, fill=C_PAPER)
    header_bar(s, "Playlist của tôi", right_label="TẠO MỚI")
    # thẻ playlist
    y = 108
    for i in range(3):
        s.rect(PAD, y, W - 2 * PAD, 92, stroke=C_INK, sw=SW_THIN, rx=2)
        image_box(s, PAD + 14, y + 16, 60, 60)
        text_lines(s, PAD + 92, y + 26, 240, 2, 15, [210, 120])
        icon_box(s, W - PAD - 46, y + 46, 8, "square")
        icon_box(s, W - PAD - 20, y + 46, 8, "bars")
        y += 104
    # trạng thái rỗng
    divider(s, PAD, W - PAD, 440)
    s.rect(PAD, 466, W - 2 * PAD, 206, stroke=C_LINE, sw=SW_THIN, dash="5 4")
    icon_box(s, W / 2, 512, 16, "bars")
    s.text(W / 2, 570, "CHƯA CÓ PLAYLIST NÀO", 13, C_INK, "bold", anchor="middle")
    s.text(W / 2, 594, "Tạo playlist đầu tiên để gom nhạc", 11, C_SOFT,
           anchor="middle")
    s.text(W / 2, 612, "theo tâm trạng.", 11, C_SOFT, anchor="middle")
    button(s, W / 2 - 70, 632, 140, 32, "TẠO PLAYLIST", 11)
    # hàng mẫu
    divider(s, PAD, W - PAD, 686)
    s.text(PAD, 722, "PLAYLIST MẪU", 14, C_INK, "bold")
    s.line(PAD, 729, PAD + 104, 729, C_INK, SW_THIN)
    cw = (W - 2 * PAD - 24) / 2
    for i in range(2):
        cx = PAD + i * (cw + 24)
        image_box(s, cx, 742, cw, 44)
    return s


# ----------------------------------------------------------------------------
# MÀN HỌC 7 — Chi tiết playlist
# ----------------------------------------------------------------------------
def screen_playlist_detail():
    s = Svg(W, 840)
    s.rect(0, 0, W, 840, fill=C_PAPER)
    header_bar(s, "Chi tiết playlist", right_label="PHÁT")
    # thẻ đầu trang
    s.rect(PAD, 100, W - 2 * PAD, 104, stroke=C_INK, sw=SW, rx=2)
    image_box(s, PAD + 18, 122, 60, 60)
    s.text(PAD + 96, 146, "Nhạc chill buổi tối", 17, C_INK, "bold")
    s.text(PAD + 96, 170, "24 bài hát", 12, C_SOFT)
    # danh sách bài
    y = 232
    for i in range(4):
        s.text(PAD + 4, y + 26, str(i + 1), 12, C_SOFT)
        image_box(s, PAD + 30, y, 50, 50, cross=False)
        s.line(PAD + 38, y + 8, PAD + 72, y + 42, C_LINE, SW_THIN)
        s.line(PAD + 72, y + 8, PAD + 38, y + 42, C_LINE, SW_THIN)
        text_lines(s, PAD + 96, y + 14, 240, 2, 14, [220, 130])
        icon_box(s, W - PAD - 20, y + 25, 8, "bars")
        divider(s, PAD, W - PAD, y + 62)
        y += 74
    # bảng chọn bài (sheet)
    divider(s, PAD, W - PAD, 540)
    s.rect(PAD, 562, W - 2 * PAD, 12, stroke=C_LINE, sw=SW_THIN, rx=6)
    s.text(PAD, 610, "THÊM BÀI VÀO PLAYLIST", 14, C_INK, "bold")
    s.line(PAD, 617, PAD + 184, 617, C_INK, SW_THIN)
    y = 636
    for i in range(3):
        image_box(s, PAD, y, 44, 44, cross=False)
        s.line(PAD + 7, y + 7, PAD + 37, y + 37, C_LINE, SW_THIN)
        s.line(PAD + 37, y + 7, PAD + 7, y + 37, C_LINE, SW_THIN)
        text_lines(s, PAD + 60, y + 10, 220, 2, 13, [200, 110])
        s.circle(W - PAD - 20, y + 22, 9, stroke=C_INK, sw=SW)
        y += 56
    button(s, W - PAD - 140, 800, 140, 34, "THÊM BÀI", 11)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 8 — Đăng nhập
# ----------------------------------------------------------------------------
def screen_login():
    s = Svg(W, 840)
    s.rect(0, 0, W, 840, fill=C_PAPER)
    header_bar(s, "Đăng nhập", right_label="ĐĂNG KÝ")
    # logo tròn
    s.circle(W / 2, 132, 30, stroke=C_INK, sw=SW)
    s.line(W / 2 - 13, 132, W / 2 + 13, 132, C_INK, SW_THIN)
    s.line(W / 2, 119, W / 2, 145, C_INK, SW_THIN)
    s.text(W / 2, 202, "CHÀO MỪNG TRỞ LẠI", 24, C_INK, "bold", anchor="middle")
    s.text(W / 2, 226, "Đăng nhập để mở khóa nội dung online", 12, C_SOFT,
           anchor="middle")
    s.text(W / 2, 244, "và đồng bộ dữ liệu", 12, C_SOFT, anchor="middle")
    # form
    fy = 280
    for lb in ["Email", "Mật khẩu"]:
        s.text(PAD, fy, lb.upper(), 10, C_SOFT, spacing=1)
        s.rect(PAD, fy + 10, W - 2 * PAD, 44, stroke=C_INK, sw=SW, rx=3)
        fy += 78
    # thông báo lỗi
    s.rect(PAD, fy, W - 2 * PAD, 40, stroke=C_INK, sw=SW_THIN, rx=3)
    icon_box(s, PAD + 20, fy + 20, 7, "tri")
    s.text(PAD + 38, fy + 25, "Sai email hoặc mật khẩu", 11, C_INK)
    fy += 60
    button(s, PAD, fy, W - 2 * PAD, 44, "ĐĂNG NHẬP", 13)
    fy += 58
    button(s, PAD, fy, W - 2 * PAD, 44, "TIẾP TỤC VỚI GOOGLE", 12)
    fy += 66
    s.text(W / 2, fy, "Chưa chạy backend vẫn dùng được nhạc offline.", 11, C_SOFT,
           anchor="middle")
    # trạng thái
    divider(s, PAD, W - PAD, 676)
    s.text(PAD, 710, "TRẠNG THÁI", 13, C_INK, "bold")
    s.line(PAD, 717, PAD + 78, 717, C_INK, SW_THIN)
    s.text(W - PAD, 710, "●", 14, C_INK, anchor="end")
    para(s, PAD, 736, W - 2 * PAD, 3, 16, 0.6)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 15 — Đăng ký
# ----------------------------------------------------------------------------
def screen_register():
    s = Svg(W, 900)
    s.rect(0, 0, W, 900, fill=C_PAPER)
    header_bar(s, "Đăng ký", right_label="ĐĂNG NHẬP")
    # logo tròn
    s.circle(W / 2, 132, 30, stroke=C_INK, sw=SW)
    s.line(W / 2 - 13, 132, W / 2 + 13, 132, C_INK, SW_THIN)
    s.line(W / 2, 119, W / 2, 145, C_INK, SW_THIN)
    s.text(W / 2, 202, "TẠO TÀI KHOẢN", 24, C_INK, "bold", anchor="middle")
    s.text(W / 2, 226, "Đăng ký để đồng bộ playlist, yêu thích", 12, C_SOFT,
           anchor="middle")
    s.text(W / 2, 244, "và lịch sử trên mọi thiết bị", 12, C_SOFT,
           anchor="middle")
    # form — 3 trường (thêm “Tên hiển thị”)
    fy = 280
    for lb in ["Tên hiển thị", "Email", "Mật khẩu"]:
        s.text(PAD, fy, lb.upper(), 10, C_SOFT, spacing=1)
        s.rect(PAD, fy + 10, W - 2 * PAD, 44, stroke=C_INK, sw=SW, rx=3)
        fy += 70
    # thông báo lỗi
    s.rect(PAD, fy, W - 2 * PAD, 40, stroke=C_INK, sw=SW_THIN, rx=3)
    icon_box(s, PAD + 20, fy + 20, 7, "tri")
    s.text(PAD + 38, fy + 25, "Email đã tồn tại hoặc mật khẩu dưới 6 ký tự",
           11, C_INK)
    fy += 60
    button(s, PAD, fy, W - 2 * PAD, 44, "ĐĂNG KÝ", 13)
    fy += 58
    button(s, PAD, fy, W - 2 * PAD, 44, "TIẾP TỤC VỚI GOOGLE", 12)
    fy += 66
    s.text(W / 2, fy, "Chưa chạy backend vẫn dùng được nhạc offline.", 11, C_SOFT,
           anchor="middle")
    # trạng thái
    divider(s, PAD, W - PAD, 736)
    s.text(PAD, 770, "TRẠNG THÁI", 13, C_INK, "bold")
    s.line(PAD, 777, PAD + 78, 777, C_INK, SW_THIN)
    s.text(W - PAD, 770, "●", 14, C_INK, anchor="end")
    para(s, PAD, 796, W - 2 * PAD, 3, 16, 0.6)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 9 — Chi tiết bài hát
# ----------------------------------------------------------------------------
def screen_song_detail():
    s = Svg(W, 860)
    s.rect(0, 0, W, 860, fill=C_PAPER)
    header_bar(s, "Chi tiết bài hát", right_label="YÊU THÍCH")
    # ảnh bìa
    image_box(s, (W - 260) / 2, 100, 260, 260, rx=2)
    s.text(W / 2, 400, "Nắng Trong Mắt", 22, C_INK, "bold", anchor="middle")
    s.text(W / 2, 422, "Sơn Tùng M-TP — Hồng Trần", 13, C_SOFT,
           anchor="middle")
    # bảng thông tin
    divider(s, PAD, W - PAD, 452)
    s.text(PAD, 486, "THÔNG TIN", 13, C_INK, "bold")
    s.line(PAD, 493, PAD + 68, 493, C_INK, SW_THIN)
    rows = [("Nguồn", "Trực tuyến — streaming"), ("Nghệ sĩ", "Sơn Tùng M-TP"),
            ("Album", "Hồng Trần - Những Ngày Mưa"),
            ("Thời lượng", "03:42"), ("Dung lượng", "3.7 MB"),
            ("Trạng thái", "Chưa tải về máy")]
    ry = 516
    for lb, vl in rows:
        s.text(PAD, ry, lb, 12, C_SOFT)
        s.text(PAD + 150, ry, vl, 12, C_INK, "bold")
        divider(s, PAD, W - PAD, ry + 12)
        ry += 32
    # tệp trên thiết bị
    divider(s, PAD, W - PAD, 712)
    s.text(PAD, 746, "TỆP TRÊN THIẾT BỊ", 13, C_INK, "bold")
    s.line(PAD, 753, PAD + 148, 753, C_INK, SW_THIN)
    s.text(PAD, 778, "/storage/emulated/0/Music/...", 11, C_SOFT)
    # nút
    button(s, PAD, 800, (W - 2 * PAD - 14) / 2, 40, "TẢI VỀ MÁY", 11)
    button(s, PAD + (W - 2 * PAD - 14) / 2 + 14, 800, (W - 2 * PAD - 14) / 2, 40,
           "XÓA BẢN TẢI", 11)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 10 — Album / Nghệ sĩ
# ----------------------------------------------------------------------------
def screen_catalog_detail():
    s = Svg(W, 880)
    s.rect(0, 0, W, 880, fill=C_PAPER)
    header_bar(s, "Album / Nghệ sĩ", right_label="PHÁT")
    # thẻ album
    s.rect(PAD, 100, W - 2 * PAD, 104, stroke=C_INK, sw=SW, rx=2)
    image_box(s, PAD + 18, 122, 60, 60)
    s.text(PAD + 96, 146, "Hồng Trần - Những Ngày Mưa", 16, C_INK, "bold")
    s.text(PAD + 96, 170, "Sơn Tùng M-TP — 8 bài", 12, C_SOFT)
    # danh sách bài
    y = 232
    for i in range(3):
        image_box(s, PAD, y, 54, 54, cross=False)
        s.line(PAD + 9, y + 9, PAD + 45, y + 45, C_LINE, SW_THIN)
        s.line(PAD + 45, y + 9, PAD + 9, y + 45, C_LINE, SW_THIN)
        text_lines(s, PAD + 72, y + 14, 250, 2, 14, [230, 140])
        icon_box(s, W - PAD - 20, y + 27, 8, "circle")
        divider(s, PAD, W - PAD, y + 66)
        y += 78
    # thẻ nghệ sĩ
    divider(s, PAD, W - PAD, 476)
    s.text(PAD, 512, "NGHỆ SĨ NỔI BẬT", 13, C_INK, "bold")
    s.line(PAD, 519, PAD + 122, 519, C_INK, SW_THIN)
    s.rect(PAD, 540, W - 2 * PAD, 96, stroke=C_INK, sw=SW_THIN, rx=2)
    avatar(s, PAD + 44, 588, 28)
    s.text(PAD + 92, 580, "Sơn Tùng M-TP", 16, C_INK, "bold")
    s.rect(PAD + 92, 594, 120, 22, stroke=C_LINE, sw=SW_THIN, rx=11)
    s.text(PAD + 152, 609, "2 album • 12 bài", 10, C_SOFT, anchor="middle")
    # khối tác phẩm tiêu biểu
    divider(s, PAD, W - PAD, 660)
    s.text(PAD, 696, "TÁC PHẨM TIÊU BIỂU", 13, C_INK, "bold")
    s.line(PAD, 703, PAD + 152, 703, C_INK, SW_THIN)
    cw = (W - 2 * PAD - 24) / 2
    for i in range(2):
        cx = PAD + i * (cw + 24)
        image_box(s, cx, 722, cw, 100)
        text_lines(s, cx, 838, cw, 1, 12, [cw * 0.85])
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 11 — Yêu thích
# ----------------------------------------------------------------------------
def screen_favorites():
    s = Svg(W, 800)
    s.rect(0, 0, W, 800, fill=C_PAPER)
    header_bar(s, "Bài hát yêu thích", right_label="PHÁT TẤT CẢ")
    s.text(PAD, 104, "24 bài", 12, C_SOFT)
    divider(s, PAD, W - PAD, 116)
    y = 140
    for i in range(3):
        image_box(s, PAD, y, 56, 56, cross=False)
        s.line(PAD + 9, y + 9, PAD + 47, y + 47, C_LINE, SW_THIN)
        s.line(PAD + 47, y + 9, PAD + 9, y + 47, C_LINE, SW_THIN)
        text_lines(s, PAD + 74, y + 14, 250, 2, 14, [230, 140])
        icon_box(s, W - PAD - 20, y + 28, 9, "circle")
        divider(s, PAD, W - PAD, y + 68)
        y += 80
    # trạng thái rỗng
    divider(s, PAD, W - PAD, 400)
    s.rect(PAD, 424, W - 2 * PAD, 160, stroke=C_LINE, sw=SW_THIN, dash="5 4")
    icon_box(s, W / 2, 470, 16, "circle")
    s.text(W / 2, 522, "CHƯA CÓ BÀI YÊU THÍCH", 13, C_INK, "bold",
           anchor="middle")
    s.text(W / 2, 546, "Chạm biểu tượng trái tim để thêm", 11, C_SOFT,
           anchor="middle")
    s.text(W / 2, 564, "bài hát vào danh sách này.", 11, C_SOFT, anchor="middle")
    # đề xuất
    divider(s, PAD, W - PAD, 616)
    s.text(PAD, 652, "GỢI Ý CHO BẠN", 13, C_INK, "bold")
    s.line(PAD, 659, PAD + 122, 659, C_INK, SW_THIN)
    cw = (W - 2 * PAD - 24) / 2
    for i in range(2):
        cx = PAD + i * (cw + 24)
        image_box(s, cx, 676, cw, 96)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 12 — Video
# ----------------------------------------------------------------------------
def screen_video():
    s = Svg(W, 760)
    s.rect(0, 0, W, 760, fill=C_PAPER)
    header_bar(s, "Video MP4")
    # khung video
    s.rect(PAD, 100, W - 2 * PAD, 300, stroke=C_INK, sw=SW, rx=2)
    s.rect(PAD + 8, 108, W - 2 * PAD - 16, 284, stroke=C_LINE, sw=SW_THIN)
    icon_box(s, W / 2, 250, 20, "tri")
    s.text(W / 2, 330, "Chọn file MP4 từ máy", 13, C_INK, anchor="middle")
    s.text(W / 2, 352, "hoặc mở video mẫu online", 13, C_SOFT, anchor="middle")
    # thanh tiến trình
    s.line(PAD + 20, 432, W - PAD - 20, 432, C_SOFT, SW_THIN)
    s.circle(PAD + 20 + (W - 2 * PAD - 40) * 0.22, 432, 6, stroke=C_INK, sw=SW)
    s.text(PAD + 20, 456, "00:42", 11, C_INK)
    s.text(W - PAD - 20, 456, "03:08", 11, C_INK, anchor="end")
    # điều khiển
    cy = 510
    s.polyline([(W / 2 - 74, cy - 10), (W / 2 - 82, cy), (W / 2 - 74, cy + 10)],
               C_INK, SW)
    s.polyline([(W / 2 - 66, cy - 10), (W / 2 - 74, cy), (W / 2 - 66, cy + 10)],
               C_INK, SW)
    s.circle(W / 2, cy, 28, stroke=C_INK, sw=SW)
    s.polyline([(W / 2 - 7, cy - 11), (W / 2 + 10, cy), (W / 2 - 7, cy + 11)],
               C_INK, SW)
    s.polyline([(W / 2 + 74, cy - 10), (W / 2 + 82, cy), (W / 2 + 74, cy + 10)],
               C_INK, SW)
    s.polyline([(W / 2 + 66, cy - 10), (W / 2 + 74, cy), (W / 2 + 66, cy + 10)],
               C_INK, SW)
    s.text(W / 2, 560, "Nút phát / dừng kèm thanh tiến trình", 11, C_SOFT,
           anchor="middle")
    button(s, PAD, 596, W - 2 * PAD, 42, "CHỌN VIDEO MP4 TỪ MÁY", 12)
    divider(s, PAD, W - PAD, 672)
    s.text(PAD, 706, "DÙNG VIDEO_PLAYER", 12, C_INK, "bold")
    s.line(PAD, 713, PAD + 138, 713, C_INK, SW_THIN)
    para(s, PAD, 732, W - 2 * PAD, 1, 14, 0.85)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 13 — Hệ thống thiết kế
# ----------------------------------------------------------------------------
def screen_design_system():
    s = Svg(W, 900)
    s.rect(0, 0, W, 900, fill=C_PAPER)
    header_bar(s, "Design System")
    # bảng màu
    section_title(s, PAD, 108, "BẢNG MÀU")
    cw = (W - 2 * PAD - 24) / 3
    palette = [("#0E0A1F", "Nền ứng dụng"), ("#7C3AED", "Màu thương hiệu"),
               ("#EC4899", "Gradient đích"), ("#1C1535", "Mặt thẻ"),
               ("#F6F3FF", "Nền (sáng)"), ("#FFFFFF", "Mặt thẻ (sáng)")]
    for i, (hexv, name) in enumerate(palette):
        cx = PAD + (i % 3) * (cw + 12)
        cy = 126 + (i // 3) * 84
        s.rect(cx, cy, 54, 44, stroke=C_INK, sw=SW_THIN, rx=3)
        s.text(cx, cy + 60, hexv, 10, C_INK, "bold")
        s.text(cx, cy + 74, name, 9, C_SOFT)
    # bo góc
    divider(s, PAD, W - PAD, 300)
    section_title(s, PAD, 336, "BO GÓC")
    gw = (W - 2 * PAD - 36) / 4
    for i, (r, lb) in enumerate([(8, "rSm 8"), (12, "rMd 12"), (16, "rLg 16"),
                                 (24, "rXl 24")]):
        x = PAD + i * (gw + 12)
        s.rect(x, 354, gw, 44, stroke=C_INK, sw=SW_THIN, rx=r)
        s.text(x + gw / 2, 416, lb, 10, C_SOFT, anchor="middle")
    # lưới khoảng cách
    divider(s, PAD, W - PAD, 442)
    section_title(s, PAD, 478, "KHOẢNG CÁCH")
    s.text(PAD, 504, "8 — 12 — 16 — 20 — 24 px", 12, C_INK)
    s.text(W - PAD, 504, "Chip bo tròn 999", 12, C_SOFT, anchor="end")
    # component
    divider(s, PAD, W - PAD, 528)
    section_title(s, PAD, 564, "COMPONENT")
    comps = ["GradientArt", "SourcePill", "SectionHeader", "EmptyState",
             "SongTile", "GradientHeaderCard", "MenuCard", "DetailRow"]
    for i, nm in enumerate(comps):
        x = PAD + (i % 2) * ((W - 2 * PAD) / 2)
        y = 584 + (i // 2) * 46
        w = (W - 2 * PAD) / 2 - 12
        s.rect(x, y, w, 36, stroke=C_LINE, sw=SW_THIN, rx=2)
        s.rect(x + 8, y + 8, 20, 20, stroke=C_INK, sw=SW_THIN, rx=2)
        s.text(x + 38, y + 23, nm, 11, C_INK)
    # trạng thái
    divider(s, PAD, W - PAD, 764)
    section_title(s, PAD, 800, "TRẠNG THÁI")
    states = ["Đang tải", "Thành công", "Đang xử lý", "Lỗi phát nhạc",
              "Mất mạng"]
    for i, st in enumerate(states):
        y = 820 + i * 15
        s.text(PAD, y, st, 10, C_SOFT)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 14 — Chụp ảnh bìa playlist
# ----------------------------------------------------------------------------
def screen_playlist_cover():
    s = Svg(W, 800)
    s.rect(0, 0, W, 800, fill=C_PAPER)
    header_bar(s, "Ảnh bìa playlist")
    # khung xem trước
    s.rect(PAD, 100, W - 2 * PAD, 220, stroke=C_INK, sw=SW, rx=3)
    s.rect(PAD + 12, 112, W - 2 * PAD - 24, 196, stroke=C_LINE, sw=SW_THIN)
    s.text(W / 2, 190, "KHUNG ẢNH 1:1", 13, C_INK, "bold", anchor="middle")
    s.text(W / 2, 212, "ảnh được cắt và bo góc 16", 11, C_SOFT,
           anchor="middle")
    # nguồn ảnh
    divider(s, PAD, W - PAD, 344)
    s.text(PAD, 378, "NGUỒN ẢNH", 13, C_INK, "bold")
    s.line(PAD, 385, PAD + 82, 385, C_INK, SW_THIN)
    opts = [("Chụp từ thư viện", True), ("Tự động từ 4 bài đầu", False),
            ("Dùng màu thương hiệu", False)]
    for i, (lb, sel) in enumerate(opts):
        y = 404 + i * 30
        if sel:
            s.rect(PAD, y, W - 2 * PAD, 26, stroke=C_INK, sw=SW_THIN, rx=3)
        s.circle(PAD + 20, y + 13, 7, stroke=C_INK if sel else C_LINE, sw=SW_THIN)
        if sel:
            s.circle(PAD + 20, y + 13, 3, fill=C_INK)
        s.text(PAD + 38, y + 18, lb, 12, C_INK if sel else C_SOFT)
    # bộ chỉnh sửa
    divider(s, PAD, W - PAD, 502)
    s.text(PAD, 536, "CHỈNH SỬA", 13, C_INK, "bold")
    s.line(PAD, 543, PAD + 78, 543, C_INK, SW_THIN)
    edits = ["Cắt ảnh", "Xoay", "Bộ lọc", "Lưu ảnh"]
    gw = (W - 2 * PAD - 36) / 4
    for i, lb in enumerate(edits):
        x = PAD + i * (gw + 12)
        s.rect(x, 558, gw, 52, stroke=C_LINE, sw=SW_THIN, rx=3)
        icon_box(s, x + gw / 2, 578, 7, "circle")
        s.text(x + gw / 2, 604, lb, 10, C_SOFT, anchor="middle")
    # thanh tiến trình + nút
    divider(s, PAD, W - PAD, 640)
    s.line(PAD, 664, W - PAD, 664, C_LINE, SW_THIN)
    s.circle(PAD + (W - 2 * PAD) * 0.45, 664, 5, stroke=C_INK, sw=SW)
    s.text(PAD, 688, "Độ phóng 45%", 11, C_SOFT)
    button(s, PAD, 708, W - 2 * PAD, 38, "CHỤP VÀ LƯU ẢNH BÌA", 12)
    s.text(W / 2, 766, "Lưu coverUrl cục bộ → ghi vào hàng đợi pending_sync",
           10, C_SOFT, anchor="middle")
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 16 — Chế độ kết nối máy host
# ----------------------------------------------------------------------------
def screen_connection_settings():
    s = Svg(W, 900)
    s.rect(0, 0, W, 900, fill=C_PAPER)
    header_bar(s, "Kết nối máy host", right_label="DÒ LẠI")
    # giải thích
    s.text(PAD, 108, "Ba đường tới cùng một máy host:", 12, C_SOFT)
    s.text(PAD, 128, "LAN Tailscale · LAN cùng Wi-Fi · cáp USB", 12, C_INK,
           "bold")
    s.text(PAD, 150, "Qua cáp USB cần adb reverse tcp:8080 tcp:8080", 10, C_SOFT)
    divider(s, PAD, W - PAD, 168)

    # trạng thái quét
    s.text(PAD, 194, "TRẠNG THÁI", 13, C_INK, "bold")
    s.line(PAD, 201, PAD + 78, 201, C_INK, SW_THIN)
    s.text(PAD, 226, "○ Đang quét mạng nội bộ và dò máy host...", 11, C_SOFT)

    # danh sách chế độ
    modes = [
        ("LAN TAILSCALE", "Tailscale", "100.85.226.49", "Sẵn sàng", True),
        ("LAN CÙNG WI-FI", "Wi-Fi", "192.171.8.35", "Sẵn sàng", False),
        ("QUA CÁP USB", "USB (adb reverse)", "127.0.0.1:8080", "Chưa kiểm tra",
         False),
        ("EMULATOR / CLOUD", "Emulator", "10.0.2.2:8080", "Không phản hồi",
         False),
    ]
    y = 252
    for group, label, detail, status, selected in modes:
        s.text(PAD, y, group, 10, C_SOFT, spacing=1)
        y += 16
        s.rect(PAD, y, W - 2 * PAD, 58, stroke=C_INK if selected else C_LINE,
               sw=SW if selected else SW_THIN, rx=3)
        icon_box(s, PAD + 26, y + 22, 8, "dot")
        s.text(PAD + 46, y + 22, label, 13, C_INK, "bold")
        s.text(PAD + 46, y + 42, detail, 11, C_SOFT)
        s.text(W - PAD - 60, y + 22, status, 10, C_SOFT, anchor="end")
        s.circle(W - PAD - 24, y + 22, 8,
                 stroke=C_INK if selected else C_LINE,
                 sw=SW if selected else SW_THIN)
        if selected:
            s.circle(W - PAD - 24, y + 22, 4, fill=C_INK)
        y += 74

    # nhập tay
    divider(s, PAD, W - PAD, y + 4)
    s.text(PAD, y + 30, "NHẬP ĐỊA CHỈ THỦ CÔNG", 13, C_INK, "bold")
    s.line(PAD, y + 37, PAD + 148, y + 37, C_INK, SW_THIN)
    s.rect(PAD, y + 52, W - 2 * PAD, 44, stroke=C_LINE, sw=SW_THIN, rx=3)
    s.text(PAD + 14, y + 80, "http://192.171.8.35:8080", 12, C_SOFT)
    half = (W - 2 * PAD - 12) / 2
    button(s, PAD, y + 110, half, 40, "THỬ KẾT NỐI", 11)
    button(s, PAD + half + 12, y + 110, half, 40, "CHỌN", 11)
    # nút chính
    pill_button(s, PAD, y + 166, W - 2 * PAD, 44, "DÙNG CHẾ ĐỘ NÀY", 13)
    s.text(W / 2, y + 236, "Lưu server_url + connection_mode vào SharedPreferences",
           10, C_SOFT, anchor="middle")
    return s


# ----------------------------------------------------------------------------
# BẢNG MÀN HÌNH
# ----------------------------------------------------------------------------
SCREENS = [
    ("01_home_explore", screen_home_explore),
    ("02_home_library", screen_home_library),
    ("03_home_me", screen_home_me),
    ("04_player", screen_player),
    ("05_search", screen_search),
    ("06_playlists", screen_playlists),
    ("07_playlist_detail", screen_playlist_detail),
    ("08_login", screen_login),
    ("09_song_detail", screen_song_detail),
    ("10_catalog_detail", screen_catalog_detail),
    ("11_favorites", screen_favorites),
    ("12_video", screen_video),
    ("13_design_system", screen_design_system),
    ("14_playlist_cover", screen_playlist_cover),
    ("15_register", screen_register),
    ("16_connection_settings", screen_connection_settings),
]


# ----------------------------------------------------------------------------
# BỘ RENDER SVG -> PNG (bộ tối giản, không cần gradient)
# ----------------------------------------------------------------------------
class SvgRenderer:
    """Render SVG tối giản sang PNG bằng Pillow."""

    def __init__(self, width, height, scale=1):
        self.w = width
        self.h = height
        self.scale = scale
        self.img = Image.new("RGBA", (width * scale, height * scale),
                             (255, 255, 255, 255))
        self.d = ImageDraw.Draw(self.img, "RGBA")
        self._alpha_layer = None

    @staticmethod
    def _hex(c, default=(43, 43, 43, 255)):
        if not c or c == "none":
            return None
        if c.startswith("#"):
            h = c[1:]
            if len(h) == 3:
                h = "".join(ch * 2 for ch in h)
            return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)
        return default

    def _p(self, v):
        return v * self.scale

    def _alpha_ctx(self):
        if self._alpha_layer is None:
            self._alpha_layer = Image.new(
                "RGBA", (self.w * self.scale, self.h * self.scale), (0, 0, 0, 0))
        return ImageDraw.Draw(self._alpha_layer, "RGBA")

    def _flush_alpha(self):
        if self._alpha_layer is not None:
            self.img.alpha_composite(self._alpha_layer)
            self._alpha_layer = None

    def draw_rect(self, x, y, w, h, fill, stroke, sw, rx, dash):
        box = [self._p(x), self._p(y), self._p(x + w), self._p(y + h)]
        f = self._hex(fill)
        if f is not None:
            if rx:
                self.d.rounded_rectangle(box, radius=self._p(rx), fill=f)
            else:
                self.d.rectangle(box, fill=f)
        if stroke and stroke != "none":
            sc = self._hex(stroke)
            if sc:
                if dash:
                    self._dashed_rect(box, sc, sw, rx)
                elif rx:
                    self.d.rounded_rectangle(box, radius=self._p(rx), outline=sc,
                                            width=max(1, int(self._p(sw))))
                else:
                    self.d.rectangle(box, outline=sc,
                                     width=max(1, int(self._p(sw))))

    def _dashed_rect(self, box, sc, sw, rx):
        x0, y0, x1, y1 = box
        w = max(1, int(self._p(sw)))
        on, off = self._p(4), self._p(3)
        # cạnh trên + phải
        self._dash_line((x0, y0), (x1, y0), sc, w, on, off)
        self._dash_line((x1, y0), (x1, y1), sc, w, on, off)
        self._dash_line((x1, y1), (x0, y1), sc, w, on, off)
        self._dash_line((x0, y1), (x0, y0), sc, w, on, off)

    def _dash_line(self, p1, p2, sc, w, on, off):
        x1, y1 = p1
        x2, y2 = p2
        L = math.hypot(x2 - x1, y2 - y1) or 1
        ux, uy = (x2 - x1) / L, (y2 - y1) / L
        pos = 0.0
        while pos < L:
            seg = min(on, L - pos)
            self.d.line([x1 + ux * pos, y1 + uy * pos,
                         x1 + ux * (pos + seg), y1 + uy * (pos + seg)],
                        fill=sc, width=w)
            pos += on + off

    def draw_circle(self, cx, cy, r, fill, stroke, sw):
        box = [self._p(cx - r), self._p(cy - r), self._p(cx + r), self._p(cy + r)]
        f = self._hex(fill)
        if f is not None:
            self.d.ellipse(box, fill=f)
        sc = self._hex(stroke) if stroke and stroke != "none" else None
        if sc:
            self.d.ellipse(box, outline=sc, width=max(1, int(self._p(sw))))

    def draw_line(self, x1, y1, x2, y2, stroke, sw):
        sc = self._hex(stroke)
        if not sc:
            return
        self.d.line([self._p(x1), self._p(y1), self._p(x2), self._p(y2)],
                    fill=sc, width=max(1, int(self._p(sw))))

    def draw_poly(self, pts, stroke, fill, sw, closed):
        ppts = [(self._p(x), self._p(y)) for x, y in pts]
        f = self._hex(fill) if fill and fill != "none" else None
        if f is not None:
            self.d.polygon(ppts, fill=f)
        sc = self._hex(stroke) if stroke and stroke != "none" else None
        if sc:
            self.d.line(ppts + ([ppts[0]] if closed else []), fill=sc,
                        width=max(1, int(self._p(sw))), joint="curve")

    def draw_text(self, x, y, s, size, fill, weight, anchor, spacing):
        f = self._hex(fill)
        if f is None:
            return
        path = FONT_BOLD if weight == "bold" else FONT_REG
        fs = max(6, int(round(self._p(size))))
        try:
            font = ImageFont.truetype(path, fs)
        except OSError:
            font = ImageFont.load_default()
        try:
            bbox = self.d.textbbox((0, 0), s, font=font)
        except Exception:
            bbox = (0, 0, len(s) * fs // 2, fs)
        tw = bbox[2] - bbox[0]
        th = bbox[3] - bbox[1]
        if anchor == "middle":
            px = self._p(x) - tw / 2 - bbox[0]
        elif anchor == "end":
            px = self._p(x) - tw - bbox[0]
        else:
            px = self._p(x) - bbox[0]
        py = self._p(y) - th / 2 - bbox[1]
        if spacing:
            cx = px
            for ch in s:
                self.d.text((cx, py), ch, font=font, fill=f)
                cb = self.d.textbbox((0, 0), ch, font=font)
                cx += (cb[2] - cb[0]) + self._p(spacing)
        else:
            self.d.text((px, py), s, font=font, fill=f)

    def draw_path(self, d, stroke, fill, sw):
        subpaths = self._parse_path(d)
        for pts, closed in subpaths:
            if len(pts) >= 2:
                self.draw_poly(pts, stroke, "none", sw, closed)
        f = self._hex(fill) if fill and fill != "none" else None
        if f is not None:
            for pts, closed in subpaths:
                if closed and len(pts) >= 3:
                    self.draw_poly(pts, "none", f, sw, True)

    def _parse_path(self, d):
        subpaths = []
        cur_pts = []
        closed = False
        cur = (0.0, 0.0)
        start = (0.0, 0.0)
        for sub in re.findall(r"[MLQAZmlqaz][^MLQAZmlqaz]*", d):
            cmd = sub[0]
            nums = [float(v) for v in re.findall(r"-?\d*\.?\d+", sub[1:])]
            if cmd == "M" and len(nums) >= 2:
                if len(cur_pts) >= 2:
                    subpaths.append((cur_pts, closed))
                cur_pts = []
                closed = False
                cur = (nums[0], nums[1])
                start = cur
                cur_pts.append(cur)
            elif cmd == "L" and len(nums) >= 2:
                cur = (nums[0], nums[1])
                cur_pts.append(cur)
            elif cmd == "Q" and len(nums) >= 4:
                cur_pts.extend(self._quad_pts(cur, nums[0], nums[1],
                                               nums[2], nums[3]))
                cur = (nums[2], nums[3])
            elif cmd == "A" and len(nums) >= 7:
                cur_pts.extend(self._arc_points(cur, nums[0], nums[1], nums[2],
                                                nums[3], nums[4], nums[5],
                                                nums[6]))
                cur = (nums[5], nums[6])
            elif cmd == "Z":
                if len(cur_pts) >= 2:
                    cur_pts.append(start)
                    closed = True
                    subpaths.append((cur_pts, closed))
                    cur_pts = []
                    closed = False
                    cur = start
        if len(cur_pts) >= 2:
            subpaths.append((cur_pts, closed))
        return subpaths

    def _quad_pts(self, p0, x1, y1, x2, y2):
        x0, y0 = p0
        pts = []
        for i in range(1, 13):
            t = i / 12
            mt = 1 - t
            pts.append((mt * mt * x0 + 2 * mt * t * x1 + t * t * x2,
                        mt * mt * y0 + 2 * mt * t * y1 + t * t * y2))
        return pts

    def _arc_points(self, p0, rx, ry, rot, laf, sf, x, y):
        x0, y0 = p0
        if rx == 0 or ry == 0:
            return [(x, y)]
        dx = (x0 - x) / 2
        dy = (y0 - y) / 2
        lam = (dx * dx) / (rx * rx) + (dy * dy) / (ry * ry)
        if lam > 1:
            rx *= math.sqrt(lam)
            ry *= math.sqrt(lam)
        num = rx * rx * ry * ry - rx * rx * dy * dy - ry * ry * dx * dx
        den = rx * rx * dy * dy + ry * ry * dx * dx
        if den == 0 or num < 0:
            return [(x, y)]
        coef = math.sqrt(max(0.0, num / den))
        if laf == sf:
            coef = -coef
        cxp = coef * rx * dy / ry
        cyp = -coef * ry * dx / rx
        cxp += (x0 + x) / 2
        cyp += (y0 + y) / 2
        a1 = math.atan2((dy - cyp) / ry, (dx - cxp) / rx)
        a2 = math.atan2((-dy - cyp) / ry, (-dx - cxp) / rx)
        d = a2 - a1
        if sf == 0 and d > 0:
            d -= 2 * math.pi
        elif sf == 1 and d < 0:
            d += 2 * math.pi
        out = []
        n = 24
        for i in range(n + 1):
            a = a1 + d * i / n
            out.append((cxp + rx * math.cos(a), cyp + ry * math.sin(a)))
        return out


# ----------------------------------------------------------------------------
# Parse SVG -> vẽ PNG
# ----------------------------------------------------------------------------
ATTR_RE = re.compile(r'([a-zA-Z_:][-a-zA-Z0-9_:.]*)\s*=\s*"([^"]*)"')
TAG_RE = re.compile(
    r"<(rect|circle|line|polyline|polygon|path|text)\b([^>]*?)(?:/>|>(.*?)</\1>)",
    re.S)


def render_svg_to_png(svg_path, png_path, scale=1):
    with open(svg_path, "r", encoding="utf-8") as f:
        data = f.read()
    W_ = int(re.search(r'width="(\d+)"', data).group(1))
    H_ = int(re.search(r'height="(\d+)"', data).group(1))
    r = SvgRenderer(W_, H_, scale)

    for m in TAG_RE.finditer(data):
        tag = m.group(1)
        attrs = dict(ATTR_RE.findall(m.group(2)))
        body = m.group(3) or ""
        if tag == "rect":
            r.draw_rect(
                float(attrs.get("x", 0)), float(attrs.get("y", 0)),
                float(attrs.get("width", 0)), float(attrs.get("height", 0)),
                attrs.get("fill", "none"), attrs.get("stroke", "none"),
                float(attrs.get("stroke-width", 1)),
                float(attrs.get("rx", 0)),
                attrs.get("stroke-dasharray", "").replace(",", " ") or None)
        elif tag == "circle":
            r.draw_circle(float(attrs.get("cx", 0)), float(attrs.get("cy", 0)),
                          float(attrs.get("r", 0)), attrs.get("fill", "none"),
                          attrs.get("stroke", "none"),
                          float(attrs.get("stroke-width", 1)))
        elif tag == "line":
            r.draw_line(float(attrs.get("x1", 0)), float(attrs.get("y1", 0)),
                        float(attrs.get("x2", 0)), float(attrs.get("y2", 0)),
                        attrs.get("stroke", "none"),
                        float(attrs.get("stroke-width", 1)))
        elif tag in ("polyline", "polygon"):
            pts = []
            for p in attrs.get("points", "").split():
                if "," in p:
                    a, b = p.split(",")
                    pts.append((float(a), float(b)))
            r.draw_poly(pts, attrs.get("stroke", "none"),
                        attrs.get("fill", "none"),
                        float(attrs.get("stroke-width", 1)),
                        tag == "polygon")
        elif tag == "path":
            d = attrs.get("d", "") or body.strip()
            r.draw_path(d, attrs.get("stroke", "none"), attrs.get("fill", "none"),
                        float(attrs.get("stroke-width", 1)))
        elif tag == "text":
            txt = (body or "").strip()
            txt = (txt.replace("&amp;", "&").replace("&lt;", "<")
                      .replace("&gt;", ">").replace("&quot;", '"'))
            r.draw_text(float(attrs.get("x", 0)), float(attrs.get("y", 0)), txt,
                        float(attrs.get("font-size", 12)),
                        attrs.get("fill", "#2B2B2B"),
                        attrs.get("font-weight", "normal"),
                        attrs.get("text-anchor", "start"),
                        float(attrs.get("letter-spacing", 0) or 0))
    r._flush_alpha()
    ok = save_png(r.img.convert("RGB"), png_path)
    return r.img.size if ok else None


def save_png(img, path, retries=5, delay=0.4):
    """Lưu PNG, thử lại nếu tệp đang bị khoá bởi trình xem ảnh của IDE."""
    last = None
    for _ in range(retries):
        try:
            img.save(path, "PNG")
            return True
        except OSError as e:
            last = e
            time.sleep(delay)
    print(f"  !! Khong ghi duoc {os.path.basename(path)}: {last}")
    return False


# ----------------------------------------------------------------------------
# MAIN
# ----------------------------------------------------------------------------
def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    made = []
    failed = []
    for name, fn in SCREENS:
        svg = fn()
        svg_path = os.path.join(OUT_DIR, name + ".svg")
        svg.save(svg_path)
        png_path = os.path.join(OUT_DIR, name + ".png")
        size = render_svg_to_png(svg_path, png_path, 1)
        size2 = render_svg_to_png(svg_path,
                                  os.path.join(OUT_DIR, name + "@2x.png"), 2)
        if size is None or size2 is None:
            failed.append(name)
        made.append((name, size or (0, 0)))
        if size:
            print(f"  {name}.svg  +  {name}.png {size[0]}x{size[1]}  +  {name}@2x.png")
        else:
            print(f"  {name}.svg  (khong ghi duoc PNG)")
    print(f"\nĐã sinh {len(made)} wireframe tối giản vào {OUT_DIR}")
    if failed:
        print(f"!! {len(failed)} màn hình thiếu bản PNG: {', '.join(failed)}")
        print("   Đóng ảnh đang mở trong trình xem ảnh rồi chạy lại.")


if __name__ == "__main__":
    main()
