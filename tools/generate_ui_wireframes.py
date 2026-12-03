# -*- coding: utf-8 -*-
"""
Sinh bộ wireframe giao diện cho ứng dụng WaveBox.

Mỗi màn hình được vẽ theo đúng code Flutter thực tế:
  screens/home_screen.dart, player_screen.dart, search_screen.dart,
  playlists_screen.dart, features/auth/view/login_screen.dart,
  services/download_service.dart (SongDetailScreen), screens/catalog_detail.dart,
  screens/favorites_screen.dart, screens/video_screen.dart.

Đầu ra (mỗi màn hình):
  docs/wireframes/<ten>.svg     — vector, chỉnh sửa được bằng Inkscape/Illustrator
  docs/wireframes/<ten>.png     — raster 1x
  docs/wireframes/<ten>@2x.png  — raster 2x (để nhúng vào tài liệu Word)

Chạy:  python tools/generate_ui_wireframes.py
"""

import os
import re
import math
import time
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "docs", "wireframes")

# ----------------------------------------------------------------------------
# Bảng màu — lấy đúng từ core/theme/app_theme.dart
# ----------------------------------------------------------------------------
C_BG = "#0E0A1F"          # nền tối
C_CARD = "#1C1535"        # mặt thẻ tối
C_LINE = "#372C63"        # viền thẻ
C_TXT = "#FFFFFF"
C_TXT_DIM = "#A9A0C9"     # chữ phụ
C_TXT_MUTE = "#6F6590"    # nhãn
C_SEED = "#7C3AED"        # tím thương hiệu
C_PINK = "#EC4899"        # hồng
C_LILAC = "#A78BFA"       # màu chữ phụ
C_GREEN = "#34D399"
C_RED = "#F87171"
C_AMBER = "#FBBF24"

FONT_REG = r"C:\Windows\Fonts\arial.ttf"
FONT_BOLD = r"C:\Windows\Fonts\arialbd.ttf"

W = 440          # chiều rộng khung màn hình
PAD = 16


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
    """Bộ sinh SVG. Mỗi màn hình là một Svg riêng."""

    def __init__(self, width=W, height=800):
        self.w = width
        self.h = height
        self.parts = []

    def rect(self, x, y, w, h, fill="none", stroke="none", rx=0, sw=1,
             opacity=None, dash=None):
        a = [f'<rect x="{fmt(x)}" y="{fmt(y)}" width="{fmt(w)}" height="{fmt(h)}"']
        if rx:
            a.append(f'rx="{fmt(rx)}"')
        a.append(f'fill="{fill}"')
        if stroke != "none":
            a.append(f'stroke="{stroke}" stroke-width="{fmt(sw)}"')
        if dash:
            a.append(f'stroke-dasharray="{dash}"')
        if opacity is not None:
            a.append(f'opacity="{fmt(opacity)}"')
        a.append("/>")
        self.parts.append(" ".join(a))

    def circle(self, cx, cy, r, fill="none", stroke="none", sw=1, opacity=None):
        a = [f'<circle cx="{fmt(cx)}" cy="{fmt(cy)}" r="{fmt(r)}" fill="{fill}"']
        if stroke != "none":
            a.append(f'stroke="{stroke}" stroke-width="{fmt(sw)}"')
        if opacity is not None:
            a.append(f'opacity="{fmt(opacity)}"')
        a.append("/>")
        self.parts.append(" ".join(a))

    def line(self, x1, y1, x2, y2, stroke, sw=1, dash=None, cap="round",
             opacity=None):
        a = [f'<line x1="{fmt(x1)}" y1="{fmt(y1)}" x2="{fmt(x2)}" y2="{fmt(y2)}"',
             f'stroke="{stroke}" stroke-width="{fmt(sw)}" stroke-linecap="{cap}"']
        if dash:
            a.append(f'stroke-dasharray="{dash}"')
        if opacity is not None:
            a.append(f'opacity="{fmt(opacity)}"')
        a.append("/>")
        self.parts.append(" ".join(a))

    def polyline(self, pts, stroke, sw=1, fill="none", closed=False):
        d = " ".join(f"{fmt(x)},{fmt(y)}" for x, y in pts)
        tag = "polygon" if closed else "polyline"
        self.parts.append(
            f'<{tag} points="{d}" fill="{fill}" stroke="{stroke}" '
            f'stroke-width="{fmt(sw)}" stroke-linejoin="round"/>')

    def path(self, d, stroke="none", fill="none", sw=1, cap="round"):
        self.parts.append(
            f'<path d="{d}" fill="{fill}" stroke="{stroke}" stroke-width="{fmt(sw)}" '
            f'stroke-linecap="{cap}" stroke-linejoin="round"/>')

    def text(self, x, y, s, size=12, fill=C_TXT, weight="normal", anchor="start",
             spacing=0, opacity=None, style=""):
        a = [f'<text x="{fmt(x)}" y="{fmt(y)}" font-family="Arial, Helvetica, sans-serif"',
             f'font-size="{fmt(size)}" fill="{fill}"']
        if weight != "normal":
            a.append(f'font-weight="{weight}"')
        if anchor != "start":
            a.append(f'text-anchor="{anchor}"')
        if spacing:
            a.append(f'letter-spacing="{fmt(spacing)}"')
        if opacity is not None:
            a.append(f'opacity="{fmt(opacity)}"')
        if style:
            a.append(style)
        a.append(f">{esc(s)}</text>")
        self.parts.append(" ".join(a))

    def render(self):
        defs = (
            '<defs>'
            '<linearGradient id="brand" x1="0" y1="0" x2="1" y2="1">'
            f'<stop offset="0%" stop-color="{C_SEED}"/>'
            f'<stop offset="100%" stop-color="{C_PINK}"/>'
            '</linearGradient>'
            '<linearGradient id="hdr" x1="0" y1="0" x2="0" y2="1">'
            '<stop offset="0%" stop-color="#2A1658"/>'
            f'<stop offset="100%" stop-color="{C_BG}"/>'
            '</linearGradient>'
            '<linearGradient id="plyr" x1="0" y1="0" x2="0" y2="1">'
            '<stop offset="0%" stop-color="#3B1D8F"/>'
            f'<stop offset="100%" stop-color="{C_BG}"/>'
            '</linearGradient>'
            '</defs>')
        head = (f'<?xml version="1.0" encoding="UTF-8"?>\n'
                f'<svg xmlns="http://www.w3.org/2000/svg" '
                f'width="{self.w}" height="{self.h}" '
                f'viewBox="0 0 {self.w} {self.h}">\n')
        return head + defs + "\n" + "\n".join(self.parts) + "\n</svg>\n"

    def save(self, path):
        with open(path, "w", encoding="utf-8") as f:
            f.write(self.render())


# ----------------------------------------------------------------------------
# Bộ ký hiệu giao diện (icon vector đơn giản)
# ----------------------------------------------------------------------------
def icon_home(s, cx, cy, r, color):
    s.path(f"M {cx-r} {cy+r*0.1} L {cx} {cy-r*0.7} L {cx+r} {cy+r*0.1} "
           f"M {cx-r*0.72} {cy-r*0.05} L {cx-r*0.72} {cy+r*0.75} "
           f"L {cx+r*0.72} {cy+r*0.75} L {cx+r*0.72} {cy-r*0.05}",
           stroke=color, sw=1.6)


def icon_library(s, cx, cy, r, color):
    s.rect(cx - r * 0.7, cy - r * 0.7, r * 0.5, r * 1.4, stroke=color, sw=1.5, rx=1)
    s.rect(cx - r * 0.05, cy - r * 0.7, r * 0.5, r * 1.4, stroke=color, sw=1.5, rx=1)
    s.path(f"M {cx+r*0.75} {cy-r*0.7} L {cx+r*0.75} {cy+r*0.55} "
           f"Q {cx+r*0.2} {cy+r*0.8} {cx+r*0.2} {cy+r*0.3}",
           stroke=color, sw=1.5)


def icon_queue(s, cx, cy, r, color):
    for dy in (-0.5, 0, 0.5):
        s.line(cx - r * 0.7, cy + r * dy, cx + r * 0.25, cy + r * dy, color, 1.5)
    s.circle(cx + r * 0.62, cy - r * 0.5, r * 0.22, fill=color)
    s.path(f"M {cx+r*0.62} {cy-r*0.28} L {cx+r*0.62} {cy+r*0.5} "
           f"L {cx+r*0.45} {cy+r*0.32}", stroke=color, sw=1.4)


def icon_person(s, cx, cy, r, color):
    s.circle(cx, cy - r * 0.35, r * 0.38, stroke=color, sw=1.6)
    s.path(f"M {cx-r*0.75} {cy+r*0.8} "
           f"Q {cx-r*0.75} {cy+r*0.1} {cx} {cy+r*0.1} "
           f"Q {cx+r*0.75} {cy+r*0.1} {cx+r*0.75} {cy+r*0.8}",
           stroke=color, sw=1.6)


def icon_search(s, cx, cy, r, color):
    s.circle(cx - r * 0.15, cy - r * 0.15, r * 0.55, stroke=color, sw=1.7)
    s.line(cx + r * 0.26, cy + r * 0.26, cx + r * 0.72, cy + r * 0.72, color, 1.7)


def icon_mic(s, cx, cy, r, color):
    s.rect(cx - r * 0.3, cy - r * 0.8, r * 0.6, r * 1.0, stroke=color, sw=1.5,
           rx=r * 0.3)
    s.path(f"M {cx-r*0.6} {cy+r*0.1} A {r*0.6} {r*0.6} 0 0 0 {cx+r*0.6} {cy+r*0.1}",
           stroke=color, sw=1.5)
    s.line(cx, cy + r * 0.7, cx, cy + r * 0.95, color, 1.5)


def icon_music(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.1} {cy+r*0.5} L {cx-r*0.1} {cy-r*0.7} "
           f"L {cx+r*0.65} {cy-r*0.9} L {cx+r*0.65} {cy+r*0.3}",
           stroke=color, sw=1.7)
    s.circle(cx - r * 0.4, cy + r * 0.52, r * 0.3, fill=color)
    s.circle(cx + r * 0.35, cy + r * 0.32, r * 0.3, fill=color)


def icon_heart(s, cx, cy, r, color, filled=False):
    """Tim: 2 cung bo + duong gan cong. Ve bang duong, khong dung fill (fill
    se bi renderer to mau nen)."""
    left = [(cx - r * 0.95, cy - r * 0.15),
            (cx - r * 0.80, cy - r * 0.62),
            (cx - r * 0.34, cy - r * 0.68),
            (cx, cy - r * 0.30),
            (cx + r * 0.34, cy - r * 0.68),
            (cx + r * 0.80, cy - r * 0.62),
            (cx + r * 0.95, cy - r * 0.15),
            (cx, cy + r * 0.85)]
    s.polyline(left, color, sw=1.8 if not filled else 2.2, closed=True)


def icon_more(s, cx, cy, r, color):
    for dy in (-0.6, 0, 0.6):
        s.circle(cx, cy + r * dy, r * 0.16, fill=color)


def icon_play(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.55} {cy-r*0.8} L {cx+r*0.75} {cy} L {cx-r*0.55} {cy+r*0.8} Z",
           fill=color)


def icon_pause(s, cx, cy, r, color):
    s.rect(cx - r * 0.55, cy - r * 0.8, r * 0.36, r * 1.6, fill=color, rx=1)
    s.rect(cx + r * 0.19, cy - r * 0.8, r * 0.36, r * 1.6, fill=color, rx=1)


def icon_skip_prev(s, cx, cy, r, color):
    s.path(f"M {cx+r*0.5} {cy-r*0.7} L {cx-r*0.35} {cy} L {cx+r*0.5} {cy+r*0.7} Z",
           fill=color)
    s.rect(cx - r * 0.65, cy - r * 0.7, r * 0.16, r * 1.4, fill=color)


def icon_skip_next(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.5} {cy-r*0.7} L {cx+r*0.35} {cy} L {cx-r*0.5} {cy+r*0.7} Z",
           fill=color)
    s.rect(cx + r * 0.49, cy - r * 0.7, r * 0.16, r * 1.4, fill=color)


def icon_shuffle(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.8} {cy-r*0.5} L {cx+r*0.2} {cy+r*0.5} "
           f"L {cx+r*0.5} {cy+r*0.5}", stroke=color, sw=1.6)
    s.path(f"M {cx-r*0.8} {cy+r*0.5} L {cx+r*0.2} {cy-r*0.5} "
           f"L {cx+r*0.5} {cy-r*0.5}", stroke=color, sw=1.6)
    s.path(f"M {cx+r*0.45} {cy-r*0.85} L {cx+r*0.85} {cy-r*0.5} "
           f"L {cx+r*0.45} {cy-r*0.15}", stroke=color, sw=1.6)
    s.path(f"M {cx+r*0.45} {cy+r*0.15} L {cx+r*0.85} {cy+r*0.5} "
           f"L {cx+r*0.45} {cy+r*0.85}", stroke=color, sw=1.6)


def icon_repeat(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.7} {cy-r*0.35} L {cx-r*0.7} {cy-r*0.6} "
           f"Q {cx-r*0.7} {cy-r*0.8} {cx-r*0.45} {cy-r*0.8} "
           f"L {cx+r*0.45} {cy-r*0.8} "
           f"Q {cx+r*0.7} {cy-r*0.8} {cx+r*0.7} {cy-r*0.55} "
           f"L {cx+r*0.7} {cy+r*0.4} "
           f"Q {cx+r*0.7} {cy+r*0.65} {cx+r*0.45} {cy+r*0.65} "
           f"L {cx-r*0.45} {cy+r*0.65} "
           f"Q {cx-r*0.7} {cy+r*0.65} {cx-r*0.7} {cy+r*0.4}",
           stroke=color, sw=1.5)


def icon_back(s, cx, cy, r, color):
    s.path(f"M {cx+r*0.5} {cy-r*0.7} L {cx-r*0.4} {cy} L {cx+r*0.5} {cy+r*0.7}",
           stroke=color, sw=1.8)


def icon_down(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.7} {cy-r*0.4} L {cx} {cy+r*0.45} L {cx+r*0.7} {cy-r*0.4}",
           stroke=color, sw=1.9)


def icon_volume(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.8} {cy-r*0.28} L {cx-r*0.45} {cy-r*0.28} "
           f"L {cx-r*0.05} {cy-r*0.7} L {cx-r*0.05} {cy+r*0.7} "
           f"L {cx-r*0.45} {cy+r*0.28} L {cx-r*0.8} {cy+r*0.28} Z", fill=color)
    s.path(f"M {cx+r*0.2} {cy-r*0.4} A {r*0.5} {r*0.5} 0 0 1 {cx+r*0.2} {cy+r*0.4}",
           stroke=color, sw=1.5)


def icon_volume_off(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.8} {cy-r*0.28} L {cx-r*0.45} {cy-r*0.28} "
           f"L {cx-r*0.05} {cy-r*0.7} L {cx-r*0.05} {cy+r*0.7} "
           f"L {cx-r*0.45} {cy+r*0.28} L {cx-r*0.8} {cy+r*0.28} Z", fill=color)
    s.line(cx + r * 0.15, cy - r * 0.45, cx + r * 0.85, cy + r * 0.45, color, 1.6)
    s.line(cx + r * 0.85, cy - r * 0.45, cx + r * 0.15, cy + r * 0.45, color, 1.6)


def icon_download(s, cx, cy, r, color):
    s.path(f"M {cx} {cy-r*0.85} L {cx} {cy+r*0.25}", stroke=color, sw=1.7)
    s.path(f"M {cx-r*0.5} {cy-r*0.15} L {cx} {cy+r*0.4} L {cx+r*0.5} {cy-r*0.15}",
           stroke=color, sw=1.7)
    s.path(f"M {cx-r*0.75} {cy+r*0.6} L {cx+r*0.75} {cy+r*0.6}", stroke=color, sw=1.7)


def icon_check(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.55} {cy} L {cx-r*0.12} {cy+r*0.45} L {cx+r*0.62} {cy-r*0.45}",
           stroke=color, sw=1.9)


def icon_cloud(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.75} {cy+r*0.35} A {r*0.45} {r*0.45} 0 0 1 {cx-r*0.35} {cy-r*0.3} "
           f"A {r*0.55} {r*0.55} 0 0 1 {cx+r*0.7} {cy-r*0.15} "
           f"A {r*0.42} {r*0.42} 0 0 1 {cx+r*0.6} {cy+r*0.35} Z",
           stroke=color, sw=1.5)


def icon_phone(s, cx, cy, r, color):
    s.rect(cx - r * 0.5, cy - r * 0.85, r, r * 1.7, stroke=color, sw=1.5, rx=2)
    s.line(cx - r * 0.12, cy + r * 0.62, cx + r * 0.12, cy + r * 0.62, color, 1.3)


def icon_clock(s, cx, cy, r, color):
    s.circle(cx, cy, r * 0.72, stroke=color, sw=1.6)
    s.path(f"M {cx} {cy-r*0.4} L {cx} {cy} L {cx+r*0.35} {cy+r*0.15}",
           stroke=color, sw=1.5)


def icon_folder(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.85} {cy+r*0.6} L {cx-r*0.85} {cy-r*0.5} "
           f"L {cx-r*0.15} {cy-r*0.5} L {cx+r*0.05} {cy-r*0.2} "
           f"L {cx+r*0.85} {cy-r*0.2} L {cx+r*0.85} {cy+r*0.6} Z",
           stroke=color, sw=1.5)


def icon_album(s, cx, cy, r, color):
    s.circle(cx, cy, r * 0.78, stroke=color, sw=1.5)
    s.circle(cx, cy, r * 0.22, fill=color)


def icon_mic_person(s, cx, cy, r, color):
    s.rect(cx - r * 0.28, cy - r * 0.85, r * 0.56, r * 0.95, stroke=color, sw=1.5,
           rx=r * 0.28)
    s.path(f"M {cx-r*0.55} {cy-r*0.05} A {r*0.55} {r*0.55} 0 0 0 {cx+r*0.55} {cy-r*0.05}",
           stroke=color, sw=1.4)
    s.line(cx, cy + r * 0.5, cx, cy + r * 0.85, color, 1.4)


def icon_video(s, cx, cy, r, color):
    s.rect(cx - r * 0.85, cy - r * 0.6, r * 1.7, r * 1.2, stroke=color, sw=1.5, rx=2)
    s.path(f"M {cx-r*0.2} {cy-r*0.2} L {cx+r*0.45} {cy} L {cx-r*0.2} {cy+r*0.2} Z",
           fill=color)


def icon_edit(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.7} {cy+r*0.65} L {cx-r*0.55} {cy+r*0.2} "
           f"L {cx+r*0.45} {cy-r*0.8} L {cx+r*0.8} {cy-r*0.45} "
           f"L {cx-r*0.2} {cy+r*0.55} Z", stroke=color, sw=1.5)


def icon_trash(s, cx, cy, r, color):
    s.line(cx - r * 0.75, cy - r * 0.45, cx + r * 0.75, cy - r * 0.45, color, 1.5)
    s.path(f"M {cx-r*0.55} {cy-r*0.45} L {cx-r*0.42} {cy+r*0.7} "
           f"L {cx+r*0.42} {cy+r*0.7} L {cx+r*0.55} {cy-r*0.45}", stroke=color, sw=1.5)
    s.path(f"M {cx-r*0.28} {cy-r*0.45} L {cx-r*0.28} {cy-r*0.72} "
           f"L {cx+r*0.28} {cy-r*0.72} L {cx+r*0.28} {cy-r*0.45}", stroke=color, sw=1.5)


def icon_add(s, cx, cy, r, color):
    s.line(cx - r * 0.7, cy, cx + r * 0.7, cy, color, 1.9)
    s.line(cx, cy - r * 0.7, cx, cy + r * 0.7, color, 1.9)


def icon_chevron_right(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.3} {cy-r*0.55} L {cx+r*0.3} {cy} L {cx-r*0.3} {cy+r*0.55}",
           stroke=color, sw=1.8)


def icon_bedtime(s, cx, cy, r, color):
    s.path(f"M {cx+r*0.55} {cy-r*0.05} A {r*0.8} {r*0.8} 0 1 1 {cx-r*0.5} {cy-r*0.6} "
           f"A {r*0.75} {r*0.75} 0 0 0 {cx+r*0.55} {cy-r*0.05} Z",
           stroke=color, sw=1.5)


def icon_sync(s, cx, cy, r, color):
    s.path(f"M {cx+r*0.7} {cy-r*0.25} A {r*0.72} {r*0.72} 0 0 0 {cx-r*0.6} {cy-r*0.35}",
           stroke=color, sw=1.6)
    s.path(f"M {cx-r*0.7} {cy+r*0.25} A {r*0.72} {r*0.72} 0 0 0 {cx+r*0.6} {cy+r*0.35}",
           stroke=color, sw=1.6)
    s.path(f"M {cx+r*0.45} {cy-r*0.75} L {cx+r*0.75} {cy-r*0.25} "
           f"L {cx+r*0.2} {cy-r*0.15}", stroke=color, sw=1.6)
    s.path(f"M {cx-r*0.45} {cy+r*0.75} L {cx-r*0.75} {cy+r*0.25} "
           f"L {cx-r*0.2} {cy+r*0.15}", stroke=color, sw=1.6)


def icon_moon(s, cx, cy, r, color):
    s.path(f"M {cx+r*0.5} {cy-r*0.15} A {r*0.75} {r*0.75} 0 1 1 {cx-r*0.5} {cy-r*0.6} "
           f"A {r*0.7} {r*0.7} 0 0 0 {cx+r*0.5} {cy-r*0.15} Z",
           stroke=color, sw=1.6)


def icon_refresh(s, cx, cy, r, color):
    """Mũi tên làm mới: cung tròn 3/4 + đầu mũi tên."""
    import math
    # cung tròn từ 40° đến 340° (ngược chiều kim đồng hồ)
    pts = []
    a0, a1 = math.radians(-50), math.radians(230)
    for i in range(25):
        a = a0 + (a1 - a0) * i / 24
        pts.append((cx + math.cos(a) * r * 0.72, cy + math.sin(a) * r * 0.72))
    s.polyline(pts, color, sw=1.6)
    # đầu mũi tên
    tip = (cx + math.cos(a0) * r * 0.72, cy + math.sin(a0) * r * 0.72)
    s.path(f"M {tip[0]-r*0.42} {tip[1]-r*0.26} L {tip[0]} {tip[1]} "
           f"L {tip[0]+r*0.14} {tip[1]+r*0.46}", stroke=color, sw=1.6)


def icon_account(s, cx, cy, r, color):
    s.circle(cx, cy - r * 0.25, r * 0.36, stroke=color, sw=1.6)
    s.path(f"M {cx-r*0.72} {cy+r*0.75} Q {cx-r*0.72} {cy+r*0.12} {cx} {cy+r*0.12} "
           f"Q {cx+r*0.72} {cy+r*0.12} {cx+r*0.72} {cy+r*0.75}",
           stroke=color, sw=1.6)


def icon_eye(s, cx, cy, r, color):
    s.path(f"M {cx-r*0.9} {cy} Q {cx} {cy-r*0.8} {cx+r*0.9} {cy} "
           f"Q {cx} {cy+r*0.8} {cx-r*0.9} {cy} Z", stroke=color, sw=1.5)
    s.circle(cx, cy, r * 0.26, stroke=color, sw=1.5)


def icon_google(s, cx, cy, r, color):
    s.text(cx, cy + r * 0.5, "G", size=r * 2.0, fill=color, weight="bold",
           anchor="middle")


def icon_warning(s, cx, cy, r, color):
    s.path(f"M {cx} {cy-r*0.85} L {cx+r*0.95} {cy+r*0.75} "
           f"L {cx-r*0.95} {cy+r*0.75} Z", stroke=color, sw=1.6)
    s.line(cx, cy - r * 0.25, cx, cy + r * 0.28, color, 1.6)
    s.circle(cx, cy + r * 0.52, r * 0.09, fill=color)


def icon_grip(s, cx, cy, r, color):
    for dx in (-0.3, 0.3):
        for dy in (-0.45, 0, 0.45):
            s.circle(cx + r * dx, cy + r * dy, r * 0.13, fill=color)


def icon_close(s, cx, cy, r, color=C_TXT_MUTE):
    s.line(cx - r * 0.7, cy - r * 0.7, cx + r * 0.7, cy + r * 0.7, color, 1.6)
    s.line(cx + r * 0.7, cy - r * 0.7, cx - r * 0.7, cy + r * 0.7, color, 1.6)


def icon_at(s, cx, cy, r, color):
    s.circle(cx, cy, r * 0.8, stroke=color, sw=1.4)
    s.circle(cx, cy, r * 0.3, stroke=color, sw=1.4)
    s.line(cx + r * 0.8, cy, cx + r * 0.8, cy + r * 0.45, color, 1.4)


def icon_lock(s, cx, cy, r, color):
    s.rect(cx - r * 0.7, cy - r * 0.15, r * 1.4, r * 1.05, stroke=color, sw=1.4,
           rx=1.5)
    s.path(f"M {cx-r*0.42} {cy-r*0.15} L {cx-r*0.42} {cy-r*0.55} "
           f"A {r*0.42} {r*0.42} 0 0 1 {cx+r*0.42} {cy-r*0.55} "
           f"L {cx+r*0.42} {cy-r*0.15}", stroke=color, sw=1.4)


def icon_camera(s, cx, cy, r, color):
    """Máy ảnh: thân hộp + ống kính tròn + nút chụp."""
    s.rect(cx - r * 0.95, cy - r * 0.55, r * 1.9, r * 1.4, stroke=color, sw=1.4,
           rx=2)
    s.path(f"M {cx-r*0.45} {cy-r*0.55} L {cx-r*0.2} {cy-r*0.95} "
           f"L {cx+r*0.25} {cy-r*0.95} L {cx+r*0.5} {cy-r*0.55}",
           stroke=color, sw=1.4)
    s.circle(cx, cy + r * 0.15, r * 0.45, stroke=color, sw=1.4)


# ----------------------------------------------------------------------------
# Lớp dựng nghiệm phục dùng chung
# ----------------------------------------------------------------------------
def frame(s, title, subtitle, height, grad="hdr"):
    """Khung màn hình: nền + viền + tiêu đề bên trong.

    Lớp nền header vẽ trước, các lớp sau (status bar, chữ) vẽ đè lên trên.
    """
    s.rect(0, 0, W, height, fill=f"url(#{grad})")
    s.rect(0.5, 0.5, W - 1, height - 1, stroke=C_LINE, sw=1, rx=0)
    s.rect(0, 0, W, 46, fill="#160F2E")
    s.line(0, 46, W, 46, C_LINE, 1)
    s.text(PAD, 21, title, 13, C_TXT, "bold")
    s.text(PAD, 37, subtitle, 9.5, C_TXT_MUTE)


def status_bar(s, y=6):
    """Cầu trạng thái thiết bị: giờ, sóng, pin."""
    col = C_TXT_DIM
    s.text(W - PAD, y + 9, "9:41", 9, col, "bold", anchor="end")
    for i in range(4):
        h = 3 + i * 2
        s.rect(W - 62 + i * 4, y + 13 - h, 2.5, h, fill=col, rx=0.5)
    s.rect(W - 40, y + 6, 16, 8, stroke=col, sw=1, rx=1.5)
    s.rect(W - 38, y + 8, 10, 4, fill=col)


def gradient_art(s, x, y, size, radius=14, icon=icon_music):
    """GradientArt — khối bo góc gradient tím–hồng chứa icon."""
    s.rect(x, y, size, size, fill="url(#brand)", rx=radius)
    icon(s, x + size / 2, y + size / 2, size * 0.26, "FFFFFF")


def source_pill(s, x, y, online=True, downloaded=False, scale=1.0,
                on_dark=True):
    """SourcePill — nhãn nguồn Máy / Online kèm tick xanh.

    Trên nền gradient (ảnh bìa) dùng nền đen mờ để chữ trắng nổi rõ;
    trên card tối dùng nền trắng mờ.
    """
    pill_w = 46 * scale
    h = 14 * scale
    if on_dark:
        s.rect(x, y, pill_w, h, fill="#0B0718", opacity=0.55, rx=h / 2)
        txt_col = C_TXT
        ic_col = C_TXT
    else:
        s.rect(x, y, pill_w, h, fill="#FFFFFF", opacity=0.09, rx=h / 2)
        txt_col = C_TXT_DIM
        ic_col = C_TXT_DIM
    if online:
        icon_cloud(s, x + 9 * scale, y + h / 2, 4.4 * scale, ic_col)
    else:
        icon_phone(s, x + 9 * scale, y + h / 2, 4.0 * scale, ic_col)
    s.text(x + 16 * scale, y + h * 0.72, "Online" if online else "Máy",
           8 * scale, txt_col)
    if downloaded:
        s.circle(x + pill_w + 8 * scale, y + h / 2, 6 * scale, fill=C_GREEN,
                 opacity=0.22)
        icon_check(s, x + pill_w + 8 * scale, y + h / 2, 4 * scale, C_GREEN)
    return pill_w


def song_tile(s, x, y, w, h, index, title, artist, album, online=True,
              downloaded=False, heart=False):
    """SongTile — dòng bài hát theo ui_kit.dart."""
    s.rect(x, y, w, h, fill=C_CARD, stroke=C_LINE, sw=1, rx=20)
    gradient_art(s, x + 10, y + (h - 50) / 2, 50, 14)
    s.rect(x + 14, y + (h - 50) / 2 + 34, 18, 13, fill="#0B0718", rx=6)
    s.text(x + 23, y + (h - 50) / 2 + 44, str(index), 8, C_TXT, "bold",
           anchor="middle")
    s.text(x + 70, y + 22, title, 11, C_TXT, "bold")
    s.text(x + 70, y + 38, f"{artist} • {album}", 9, C_TXT_DIM)
    source_pill(s, x + 70, y + 46, online=online, downloaded=downloaded)
    icon_heart(s, x + w - 46, y + h / 2, 7, C_PINK if heart else C_TXT_MUTE,
               filled=heart)
    icon_more(s, x + w - 20, y + h / 2, 7, C_TXT_MUTE)


def menu_card(s, x, y, w, h, title, subtitle, icon=icon_cloud, icolor=C_LILAC):
    """MenuCard — dòng menu dạng card."""
    s.rect(x, y, w, h, fill=C_CARD, stroke=C_LINE, sw=1, rx=20)
    s.rect(x + 12, y + (h - 44) / 2, 44, 44, fill=C_SEED, opacity=0.14, rx=13)
    icon(s, x + 34, y + h / 2, 9, icolor)
    s.text(x + 68, y + h / 2 - 3, title, 11, C_TXT, "bold")
    s.text(x + 68, y + h / 2 + 12, subtitle, 9, C_TXT_DIM)
    icon_chevron_right(s, x + w - 22, y + h / 2, 7, C_TXT_MUTE)


def section_header(s, x, y, w, title, subtitle=None, action=None):
    """SectionHeader — tiêu đề khối kèm phụ đề và nút “Xem tất cả”."""
    s.text(x, y + 12, title, 13, C_TXT, "bold")
    if subtitle:
        s.text(x, y + 28, subtitle, 9, C_TXT_DIM)
    if action:
        s.text(x + w, y + 12, action + "  ›", 10, C_LILAC, anchor="end")


def empty_state(s, cx, cy, icon, title, subtitle, action=None):
    """EmptyState — trạng thái rỗng thống nhất."""
    s.rect(cx - 38, cy - 78, 76, 76, fill="#FFFFFF", opacity=0.07, rx=24)
    icon(s, cx, cy - 40, 17, C_TXT_MUTE)
    s.text(cx, cy + 14, title, 12, C_TXT, "bold", anchor="middle")
    for i, ln in enumerate(subtitle.split("\n")):
        s.text(cx, cy + 32 + i * 14, ln, 9, C_TXT_DIM, anchor="middle")
    if action:
        s.rect(cx - 62, cy + 54, 124, 26, fill=C_SEED, opacity=0.18, rx=13)
        s.text(cx, cy + 71, action, 10, C_LILAC, "bold", anchor="middle")


def nav_bar(s, y, selected=0, height=64):
    """NavigationBar 4 mục: Khám phá / Thư viện / Playlist / Cá nhân."""
    s.rect(0, y, W, height, fill="#140F28")
    s.line(0, y, W, y, C_LINE, 1)
    items = [("Khám phá", icon_home), ("Thư viện", icon_library),
             ("Playlist", icon_queue), ("Cá nhân", icon_person)]
    seg = W / 4
    for i, (label, ic) in enumerate(items):
        cx = seg * i + seg / 2
        col = C_TXT if i == selected else C_TXT_MUTE
        if i == selected:
            s.rect(cx - 30, y + 6, 60, 30, fill=C_SEED, opacity=0.35, rx=16)
        ic(s, cx, y + 21, 8.5, col)
        s.text(cx, y + 50, label, 9, col, "bold" if i == selected else "normal",
               anchor="middle")


def mini_player(s, y):
    """MiniPlayer — card nổi ngay trên NavigationBar."""
    x = 12
    h = 66
    w = W - 24
    s.rect(x, y, w, h, fill=C_CARD, stroke=C_LINE, sw=1, rx=20)
    gradient_art(s, x + 10, y + 9, 48, 14)
    s.text(x + 68, y + 26, "Nắng Trong Mắt", 11, C_TXT, "bold")
    s.text(x + 68, y + 42, "Sơn Tùng M-TP", 9, C_TXT_DIM)
    source_pill(s, x + w - 138, y + 31, online=True)
    s.circle(x + w - 60, y + 33, 15, fill="url(#brand)")
    icon_play(s, x + w - 60, y + 33, 7, "FFFFFF")
    icon_skip_next(s, x + w - 28, y + 33, 7, C_TXT_DIM)
    s.rect(x, y + h - 3, w * 0.38, 3, fill="url(#brand)", rx=1.5)
    s.rect(x + w * 0.38, y + h - 3, w * 0.62, 3, fill="#FFFFFF", opacity=0.08)


def chip(s, x, y, label, selected=False, w=None, h=28):
    """ChoiceChip — nhãn tròn."""
    ww = w if w else len(label) * 5.4 + 22
    s.rect(x, y, ww, h, fill=C_SEED if selected else "#FFFFFF",
           opacity=1 if selected else 0.07, rx=h / 2,
           stroke=C_SEED if selected else C_LINE, sw=1)
    s.text(x + ww / 2, y + h / 2 + 3.5, label, 9.5,
           "FFFFFF" if selected else C_TXT_DIM,
           "bold" if selected else "normal", anchor="middle")
    return ww


def field(s, x, y, w, h, hint, icon=None, suffix=None):
    """TextField viền bo góc 16."""
    s.rect(x, y, w, h, fill=C_CARD, stroke=C_LINE, sw=1, rx=16)
    if icon:
        icon(s, x + 20, y + h / 2, 7, C_TXT_MUTE)
    s.text(x + (38 if icon else 14), y + h / 2 + 4, hint, 10, C_TXT_MUTE)
    if suffix:
        suffix(x + w - 20, y + h / 2)


def btn(s, x, y, w, h, label, kind="filled", icon=None):
    """Nút: filled / tonal / outlined."""
    if kind == "filled":
        s.rect(x, y, w, h, fill="url(#brand)", rx=h / 2)
        tc = "FFFFFF"
    elif kind == "tonal":
        s.rect(x, y, w, h, fill=C_SEED, opacity=0.18, rx=h / 2)
        tc = C_LILAC
    else:
        s.rect(x, y, w, h, stroke=C_LINE, sw=1.2, rx=h / 2)
        tc = C_TXT_DIM
    if icon:
        # icon nam ben trai, chu canh giua phan con lai
        tw = len(label) * 5.8
        ir = 7
        gap = 7
        total = tw + gap + ir * 2
        ix = x + (w - total) / 2 + ir
        icon(s, ix, y + h / 2, ir, tc)
        s.text(ix + ir + gap, y + h / 2 + 4, label, 11, tc, "bold")
    else:
        s.text(x + w / 2, y + h / 2 + 4, label, 11, tc, "bold", anchor="middle")


def slider(s, x, y, w, value=0.42, h=4):
    """Slider thanh tiến trình / âm lượng."""
    s.rect(x, y, w, h, fill="#FFFFFF", opacity=0.13, rx=h / 2)
    s.rect(x, y, w * value, h, fill=C_LILAC, rx=h / 2)
    s.circle(x + w * value, y + h / 2, 7, fill=C_LILAC)


def tab_bar(s, y, labels, selected=0, h=48):
    """TabBar cuộn ngang."""
    s.rect(0, y, W, h, fill="#120D26")
    s.line(0, y + h - 1, W, y + h - 1, C_LINE, 1)
    x = PAD
    for i, lb in enumerate(labels):
        wd = len(lb) * 6.2 + 16
        if i == selected:
            s.line(x, y + h - 1, x + wd, y + h - 1, C_TXT, 2.4)
        s.text(x + wd / 2, y + h / 2 + 4, lb, 10.5,
               C_TXT if i == selected else C_TXT_MUTE,
               "bold" if i == selected else "normal", anchor="middle")
        x += wd + 14


def note(s, x, y, text_):
    """Ghi chú chú thích trong hình."""
    s.text(x, y, text_, 8, C_TXT_MUTE, style='font-style="italic"')


# ----------------------------------------------------------------------------
# MÀN HÌNH 1 — HomeScreen / tab Khám phá
# ----------------------------------------------------------------------------
def screen_home_explore():
    H = 1010
    s = Svg(W, H)
    frame(s, "HomeScreen", "main.dart → _homeTab()  ·  NavigationBar index 0", H)
    status_bar(s)
    gradient_art(s, PAD, 58, 48, 16)
    s.text(PAD + 60, 76, "WAVEBOX", 10, C_LILAC, "bold", spacing=2)
    s.text(PAD + 60, 96, "Chào buổi tối, nghe gì nào?", 14, C_TXT, "bold")
    icon_account(s, W - 96, 82, 8, C_TXT)
    icon_moon(s, W - 66, 82, 8, C_TXT)
    icon_refresh(s, W - 36, 82, 8, C_TXT)
    field(s, PAD, 118, W - 2 * PAD, 46, "Bài hát, nghệ sĩ, album...",
          icon=icon_search,
          suffix=lambda cx, cy: icon_mic(s, cx, cy, 7, C_TXT_MUTE))
    note(s, PAD, 176, "Ô tìm kiếm disabled + IgnorePointer → push SearchScreen")
    x = PAD
    for lb, sel in [("Tất cả", True), ("Pop", False), ("Ballad", False),
                    ("Indie", False), ("EDM", False), ("Rock", False),
                    ("Lo-Fi", False), ("Video MP4", False)]:
        wd = chip(s, x, 188, lb, sel)
        x += wd + 7
        if x > W - 70:
            break
    section_header(s, PAD, 232, W - 2 * PAD, "Thịnh hành",
                   "Bảng xếp hạng và gợi ý dành cho bạn", "Xem tất cả")
    cw, ch = 156, 216
    cx = PAD
    for i, (t, a) in enumerate([("Nắng Trong Mắt", "Sơn Tùng M-TP"),
                                ("Hai Cô Chính Nhất", "Sơn Tùng M-TP"),
                                ("Đừng Để Ai Của Mình", "Đen Vũ")]):
        s.rect(cx, 276, cw, ch, fill=C_CARD, stroke=C_LINE, sw=1, rx=20)
        s.rect(cx + 12, 288, cw - 24, 92, fill="url(#brand)", rx=14)
        icon_music(s, cx + cw / 2, 334, 20, "FFFFFF")
        s.rect(cx + 20, 296, 26, 15, fill="#0B0718", opacity=0.6, rx=7)
        s.text(cx + 33, 307, f"#{i+1}", 8.5, C_TXT, "bold", anchor="middle")
        s.circle(cx + cw - 24, 366, 12, fill="#0B0718", opacity=0.6)
        icon_heart(s, cx + cw - 24, 366, 6, C_TXT)
        s.text(cx + 12, 398, t, 10, C_TXT, "bold")
        s.text(cx + 12, 413, a, 8.5, C_TXT_DIM)
        source_pill(s, cx + 12, 422, online=True, downloaded=(i == 1), scale=0.9)
        cx += cw + 12
    note(s, PAD, 504, "Thẻ ngang 156×216 px · huy hiệu thứ hạng · nút thả tim · nhãn nguồn")
    section_header(s, PAD, 528, W - 2 * PAD, "Mới phát hành", "Khám phá theo chủ đề")
    gw = (W - 2 * PAD - 12) / 2
    for i in range(4):
        gx = PAD + (i % 2) * (gw + 12)
        gy = 566 + (i // 2) * 208
        s.rect(gx, gy, gw, 196, fill=C_CARD, stroke=C_LINE, sw=1, rx=20)
        s.rect(gx + 12, gy + 12, gw - 24, 92, fill="url(#brand)", rx=14)
        icon_music(s, gx + gw / 2, gy + 58, 20, "FFFFFF")
        s.text(gx + 12, gy + 122, f"Bài hát mới {i+1}", 10, C_TXT, "bold")
        s.text(gx + 12, gy + 137, "Nghệ sĩ • Album", 8.5, C_TXT_DIM)
        source_pill(s, gx + 12, gy + 146, online=True, scale=0.9)
    note(s, PAD, 786, "Lưới 2 cột · ô cao 196 px · tối đa 6 bài")
    # bottomNavigationBar: MiniPlayer + NavigationBar
    mini_player(s, 806)
    nav_bar(s, 942, selected=0)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 2 — HomeScreen / tab Thư viện
# ----------------------------------------------------------------------------
def screen_home_library():
    H = 940
    s = Svg(W, H)
    frame(s, "HomeScreen", "main.dart → _libraryTab()  ·  NavigationBar index 1", H)
    status_bar(s)
    tab_bar(s, 48, ["Bài hát máy", "Đã tải", "Nghệ sĩ", "Album"], selected=0)
    note(s, PAD, 108, "4 tab ngang · nguồn: songs_cache + bảng downloads")
    song_tile(s, PAD, 118, W - 2 * PAD, 74, 1, "Nắng Trong Mắt",
              "Sơn Tùng M-TP", "Hồng Trần", online=False, heart=True)
    song_tile(s, PAD, 198, W - 2 * PAD, 74, 2, "Hai Cô Chính Nhất",
              "Sơn Tùng M-TP", "Hồng Trần", online=False)
    song_tile(s, PAD, 278, W - 2 * PAD, 74, 3, "Đừng Để Ai Của Mình",
              "Đen Vũ", "Đen Vũ", online=False)
    song_tile(s, PAD, 358, W - 2 * PAD, 74, 4, "Có Đôi Khi Nghe Quen",
              "Trịnh Công Sơn", "Những Ngày Mưa", online=False)
    s.rect(W - 132, 452, 116, 34, fill=C_SEED, rx=17)
    icon_folder(s, W - 108, 469, 7, "FFFFFF")
    s.text(W - 90, 473, "Chọn file", 10, "FFFFFF", "bold")
    note(s, PAD, 466, "FAB mở rộng — file_picker: mp3 / flac / wav / m4a / ogg")
    section_header(s, PAD, 502, W - 2 * PAD, "Tab “Nghệ sĩ” / “Album”",
                   "Gom nhóm theo artist / album, dùng MenuCard")
    menu_card(s, PAD, 540, W - 2 * PAD, 64, "Sơn Tùng M-TP", "12 bài",
              icon=icon_mic_person)
    menu_card(s, PAD, 610, W - 2 * PAD, 64, "Đen Vũ", "8 bài",
              icon=icon_mic_person)
    menu_card(s, PAD, 680, W - 2 * PAD, 64, "Hồng Trần", "6 bài", icon=icon_album)
    menu_card(s, PAD, 750, W - 2 * PAD, 64, "Những Ngày Mưa", "4 bài",
              icon=icon_album)
    # bottomNavigationBar: MiniPlayer + NavigationBar
    mini_player(s, 796)
    nav_bar(s, 876, selected=1)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 3 — HomeScreen / tab Cá nhân
# ----------------------------------------------------------------------------
def screen_home_me():
    H = 940
    s = Svg(W, H)
    frame(s, "HomeScreen", "main.dart → _meTab()  ·  NavigationBar index 3", H)
    status_bar(s)
    s.rect(PAD, 56, W - 2 * PAD, 84, fill="url(#brand)", rx=24)
    s.circle(PAD + 42, 98, 26, fill="#FFFFFF", opacity=0.2)
    s.text(PAD + 42, 107, "M", 22, "FFFFFF", "bold", anchor="middle")
    s.text(PAD + 80, 88, "Minh Anh", 14, "FFFFFF", "bold")
    s.text(PAD + 80, 106, "minhanh@example.com • Đang online", 9, "#FFFFFF",
           opacity=0.8)
    bw = (W - 2 * PAD - 8) / 2
    btn(s, PAD, 152, bw, 36, "Sửa hồ sơ", "outlined", icon=icon_edit)
    btn(s, PAD + bw + 8, 152, bw, 36, "Đăng xuất", "outlined", icon=icon_back)
    menu_card(s, PAD, 200, W - 2 * PAD, 64, "Đồng bộ ngay",
              "Đẩy playlist, yêu thích và lịch sử đang chờ", icon=icon_sync)
    menu_card(s, PAD, 270, W - 2 * PAD, 64, "Khôi phục từ đám mây",
              "Tải lại dữ liệu khi đổi máy", icon=icon_download)
    menu_card(s, PAD, 340, W - 2 * PAD, 64, "Playlist của tôi",
              "Tạo, sửa và sắp xếp playlist", icon=icon_queue)
    s.rect(PAD, 410, W - 2 * PAD, 60, fill=C_CARD, stroke=C_LINE, sw=1, rx=20)
    s.rect(PAD + 12, 418, 44, 44, fill=C_SEED, opacity=0.14, rx=13)
    icon_clock(s, PAD + 34, 440, 9, C_LILAC)
    s.text(PAD + 68, 436, "Nghe gần đây", 11, C_TXT, "bold")
    s.text(PAD + 68, 452, "10 bài", 9, C_TXT_DIM)
    icon_trash(s, W - 34, 440, 8, C_TXT_MUTE)
    for i, (t, a) in enumerate([("Nắng Trong Mắt", "Sơn Tùng M-TP"),
                                ("Hai Cô Chính Nhất", "Sơn Tùng M-TP")]):
        ly = 470 + i * 46
        s.rect(PAD, ly, W - 2 * PAD, 42, fill=C_CARD, stroke=C_LINE, sw=1, rx=12)
        s.text(PAD + 14, ly + 25, t, 10, C_TXT, "bold")
        s.text(PAD + 14, ly + 37, a, 8.5, C_TXT_DIM)
        icon_trash(s, W - 34, ly + 21, 6, C_TXT_MUTE)
    note(s, PAD, 574, "Vuốt phải để xoá từng mục · thùng rác xoá toàn bộ lịch sử")
    menu_card(s, PAD, 590, W - 2 * PAD, 64, "Bài hát yêu thích", "24 bài",
              icon=icon_heart, icolor=C_PINK)
    menu_card(s, PAD, 660, W - 2 * PAD, 64, "Nhạc đã tải", "6 bản tải offline",
              icon=icon_download, icolor=C_GREEN)
    # bottomNavigationBar: MiniPlayer + NavigationBar
    mini_player(s, 796)
    nav_bar(s, 876, selected=3)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 4 — PlayerScreen
# ----------------------------------------------------------------------------
def screen_player():
    s = Svg(W, 880)
    frame(s, "PlayerScreen", "screens/player_screen.dart  ·  nền playerGradient",
          880, grad="plyr")
    status_bar(s)
    icon_down(s, PAD + 12, 68, 9, C_TXT)
    s.text(W / 2, 62, "ĐANG PHÁT", 9, C_TXT_DIM, "bold", anchor="middle", spacing=2.5)
    s.text(W / 2, 78, "Wavebox Player", 12, C_TXT, "bold", anchor="middle")
    icon_volume_off(s, W - PAD - 12, 68, 9, C_TXT)
    s.rect(PAD, 94, W - 2 * PAD, 250, fill="url(#brand)", rx=28)
    icon_music(s, W / 2, 219, 55, "FFFFFF")
    source_pill(s, PAD + 14, 108, online=True, downloaded=True, on_dark=True)
    s.rect(W - PAD - 74, 108, 60, 18, fill="#0B0718", opacity=0.55, rx=9)
    s.text(W - PAD - 44, 121, "MP3", 8.5, C_TXT, "bold", anchor="middle")
    note(s, PAD, 364, "Ảnh bìa 300 px bo góc 28 · Hero art_{id} · nhãn nguồn + định dạng")
    s.text(W / 2, 392, "Nắng Trong Mắt", 20, C_TXT, "bold", anchor="middle")
    s.text(W / 2, 412, "Sơn Tùng M-TP • Hồng Trần", 11, C_TXT_DIM, anchor="middle")
    s.text(W / 2, 428, "3.7 MB", 9, C_TXT_MUTE, anchor="middle")
    s.rect(PAD, 440, W - 2 * PAD, 26, fill=C_RED, opacity=0.12, rx=12)
    icon_warning(s, PAD + 16, 453, 5, C_RED)
    s.text(PAD + 30, 457, "Khung cảnh báo đỏ khi file hỏng / tự chuyển bài sau 600 ms",
           8, C_RED)
    slider(s, PAD, 480, W - 2 * PAD, 0.36)
    s.text(PAD, 500, "01:24", 9, C_TXT, "bold")
    s.text(W - PAD, 500, "03:42", 9, C_TXT, "bold", anchor="end")
    s.rect(PAD, 512, W - 2 * PAD, 40, fill=C_CARD, stroke=C_LINE, sw=1, rx=16)
    icon_volume(s, PAD + 20, 532, 7, C_TXT_DIM)
    slider(s, PAD + 36, 530, W - 2 * PAD - 60, 0.7)
    icon_volume(s, W - PAD - 18, 532, 7, C_TXT_DIM)
    cy = 586
    icon_shuffle(s, PAD + 26, cy, 10, C_LILAC)
    icon_skip_prev(s, PAD + 96, cy, 13, C_TXT)
    s.circle(W / 2, cy, 27, fill="url(#brand)")
    icon_play(s, W / 2, cy, 11, "FFFFFF")
    icon_skip_next(s, W - 96, cy, 13, C_TXT)
    icon_repeat(s, W - 26, cy, 10, C_TXT_DIM)
    s.text(W / 2, cy + 44, "Shuffle · Trước · Phát · Sau · Repeat", 8, C_TXT_MUTE,
           anchor="middle")
    btn(s, W / 2 - 62, 648, 124, 34, "Hẹn giờ ngủ", "outlined", icon=icon_bedtime)
    s.text(W / 2, 698, "Tự dừng lúc 23:30", 9, C_TXT_DIM, anchor="middle")
    s.text(PAD, 726, "Danh sách chờ  •  12 bài", 12, C_TXT, "bold")
    for i, (t, a, cur) in enumerate([("Nắng Trong Mắt", "Sơn Tùng M-TP", True),
                                     ("Hai Cô Chính Nhất", "Sơn Tùng M-TP", False),
                                     ("Đừng Để Ai Của Mình", "Đen Vũ", False)]):
        ly = 740 + i * 40
        if cur:
            s.rect(PAD, ly, W - 2 * PAD, 36, fill="url(#brand)", rx=16)
            tc, sc = "FFFFFF", "#FFFFFF"
        else:
            s.rect(PAD, ly, W - 2 * PAD, 36, fill=C_CARD, stroke=C_LINE, sw=1, rx=16)
            tc, sc = C_TXT, C_TXT_DIM
        s.text(PAD + 14, ly + 23, str(i + 1), 10, tc, "bold")
        s.text(PAD + 30, ly + 16, t, 9.5, tc, "bold")
        s.text(PAD + 30, ly + 28, a, 8, sc)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 5 — SearchScreen
# ----------------------------------------------------------------------------
def screen_search():
    s = Svg(W, 780)
    frame(s, "SearchScreen", "screens/search_screen.dart  ·  4 tab kết quả", 780)
    status_bar(s)
    s.text(PAD, 66, "Tìm kiếm", 15, C_TXT, "bold")
    tab_bar(s, 78, ["Bài hát", "Nghệ sĩ", "Album", "Đã lưu"], selected=0)
    field(s, PAD, 140, W - 2 * PAD, 46, "Tên bài hát, nghệ sĩ, album...",
          icon=icon_search, suffix=lambda cx, cy: icon_close(s, cx, cy, 6))
    note(s, PAD, 200, "autofocus · nút xoá hiện khi có nội dung")
    x = PAD
    for lb, sel in [("Tất cả thể loại", True), ("Pop", False), ("Ballad", False),
                    ("Indie", False), ("EDM", False), ("Rock", False)]:
        wd = chip(s, x, 210, lb, sel)
        x += wd + 7
        if x > W - 80:
            break
    song_tile(s, PAD, 254, W - 2 * PAD, 74, 1, "Nắng Trong Mắt",
              "Sơn Tùng M-TP", "Hồng Trần", online=False, heart=True)
    song_tile(s, PAD, 334, W - 2 * PAD, 74, 2, "Hai Cô Chính Nhất",
              "Sơn Tùng M-TP", "Hồng Trần", online=False)
    song_tile(s, PAD, 414, W - 2 * PAD, 74, 3, "Đừng Để Ai Của Mình",
              "Đen Vũ", "Đen Vũ", online=False)
    note(s, PAD, 510, "So khớp không phân biệt hoa thường trên title / artist / album")
    s.rect(PAD, 524, W - 2 * PAD, 232, fill=C_CARD, stroke=C_LINE, sw=1, rx=20,
           dash="4 3")
    empty_state(s, W / 2, 640, icon_music, "Không tìm thấy kết quả",
                "Thử từ khóa khác hoặc bỏ lọc thể loại.", action="Xóa lọc")
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 6 — PlaylistsScreen
# ----------------------------------------------------------------------------
def screen_playlists():
    s = Svg(W, 720)
    frame(s, "PlaylistsScreen", "screens/playlists_screen.dart", 720)
    status_bar(s)
    s.text(PAD, 68, "Playlist của tôi (3)", 15, C_TXT, "bold")
    for i, (nm, dt, synced) in enumerate([("Nhạc chill buổi tối", "15/01/2026", True),
                                          ("Chạy bộ", "02/02/2026", False),
                                          ("Bolero yêu thích", "20/02/2026", True)]):
        y = 92 + i * 82
        s.rect(PAD, y, W - 2 * PAD, 72, fill=C_CARD, stroke=C_LINE, sw=1, rx=20)
        gradient_art(s, PAD + 10, y + 10, 52, 15, icon=icon_queue)
        s.text(PAD + 74, y + 30, nm, 11, C_TXT, "bold")
        sub = dt + ("" if synced else "  •  Chờ đồng bộ")
        s.text(PAD + 74, y + 47, sub, 9, C_TXT_DIM)
        icon_edit(s, W - 52, y + 36, 7, C_TXT_MUTE)
        icon_trash(s, W - 26, y + 36, 7, C_TXT_MUTE)
    note(s, PAD, 348, "Card bo góc 20 px · GradientArt 52×52 · nhãn “Chờ đồng bộ” khi isSynced = 0")
    s.rect(W - 142, 372, 126, 36, fill=C_SEED, rx=18)
    icon_add(s, W - 118, 390, 7, "FFFFFF")
    s.text(W - 100, 394, "Playlist mới", 10, "FFFFFF", "bold")
    s.rect(PAD, 424, W - 2 * PAD, 268, fill=C_CARD, stroke=C_LINE, sw=1, rx=20,
           dash="4 3")
    empty_state(s, W / 2, 552, icon_queue, "Chưa có playlist nào",
                "Tạo playlist đầu tiên để gom nhạc\ntheo tâm trạng.",
                action="Tạo playlist")
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 7 — PlaylistDetailScreen
# ----------------------------------------------------------------------------
def screen_playlist_detail():
    s = Svg(W, 780)
    frame(s, "PlaylistDetailScreen", "playlists_screen.dart", 780)
    status_bar(s)
    s.text(PAD, 68, "Nhạc chill buổi tối", 15, C_TXT, "bold")
    icon_back(s, W - PAD - 12, 68, 7, C_TXT)
    s.rect(PAD, 88, W - 2 * PAD, 84, fill="url(#brand)", rx=24)
    s.rect(PAD + 16, 106, 54, 54, fill="#FFFFFF", opacity=0.2, rx=16)
    icon_queue(s, PAD + 43, 133, 13, "FFFFFF")
    s.text(PAD + 84, 122, "Nhạc chill buổi tối", 14, "FFFFFF", "bold")
    s.text(PAD + 84, 142, "24 bài hát", 10, "#FFFFFF", opacity=0.85)
    icon_play(s, W - PAD - 32, 130, 12, "FFFFFF")
    for i, (t, a) in enumerate([("Nắng Trong Mắt", "Sơn Tùng M-TP"),
                                ("Hai Cô Chính Nhất", "Sơn Tùng M-TP"),
                                ("Đừng Để Ai Của Mình", "Đen Vũ")]):
        y = 188 + i * 66
        s.rect(PAD, y, W - 2 * PAD, 60, fill=C_CARD, stroke=C_LINE, sw=1, rx=20)
        s.text(PAD + 16, y + 36, str(i + 1), 11, C_TXT, "bold")
        s.text(PAD + 38, y + 26, t, 10.5, C_TXT, "bold")
        s.text(PAD + 38, y + 42, a, 8.5, C_TXT_DIM)
        icon_grip(s, W - 26, y + 30, 7, C_TXT_MUTE)
    note(s, PAD, 396, "Vuốt phải để xoá (Dismissible nền đỏ) · bài đã thêm hiện tick xanh")
    s.rect(0, 412, W, 368, fill="#1C1535", rx=28)
    s.rect(W / 2 - 20, 420, 40, 4, fill=C_LINE, rx=2)
    s.text(PAD, 448, "Thêm bài vào playlist", 13, C_TXT, "bold")
    note(s, PAD, 466, "DraggableScrollableSheet chiếm 85% chiều cao")
    for i, (t, a, added) in enumerate([("Nắng Trong Mắt", "Sơn Tùng M-TP", True),
                                       ("Hai Cô Chính Nhất", "Sơn Tùng M-TP", True),
                                       ("Đừng Để Ai Của Mình", "Đen Vũ", False),
                                       ("Có Đôi Khi Nghe Quen", "Trịnh Công Sơn", False),
                                       ("Em Là Sóng", "Trịnh Công Sơn", False)]):
        y = 484 + i * 54
        gradient_art(s, PAD, y, 44, 12)
        s.text(PAD + 56, y + 19, t, 10, C_TXT, "bold")
        s.text(PAD + 56, y + 33, a, 8.5, C_TXT_DIM)
        if added:
            s.circle(W - 32, y + 22, 9, fill=C_GREEN, opacity=0.2)
            icon_check(s, W - 32, y + 22, 6, C_GREEN)
        else:
            s.circle(W - 32, y + 22, 9, stroke=C_TXT_MUTE, sw=1.4)
            icon_add(s, W - 32, y + 22, 5, C_TXT_MUTE)
    s.rect(W - 118, 748, 102, 34, fill=C_SEED, rx=17)
    icon_add(s, W - 96, 765, 7, "FFFFFF")
    s.text(W - 80, 769, "Thêm bài", 10, "FFFFFF", "bold")
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 8 — LoginScreen
# ----------------------------------------------------------------------------
def screen_login():
    s = Svg(W, 780)
    frame(s, "LoginScreen", "features/auth/view/login_screen.dart  ·  maxWidth 440 px",
          780, grad="plyr")
    status_bar(s)
    icon_back(s, PAD + 12, 68, 8, C_TXT)
    s.text(W - PAD, 72, "Chưa có tài khoản? Đăng ký", 10, C_LILAC, anchor="end")
    s.rect(W / 2 - 38, 96, 76, 76, fill="url(#brand)", rx=24)
    icon_music(s, W / 2, 134, 20, "FFFFFF")
    s.text(W / 2, 200, "Chào mừng trở lại", 22, C_TXT, "bold", anchor="middle")
    s.text(W / 2, 220, "Đăng nhập để mở khóa nội dung online và đồng bộ dữ liệu",
           9.5, C_TXT_DIM, anchor="middle")
    s.rect(PAD, 238, W - 2 * PAD, 258, fill=C_CARD, stroke=C_LINE, sw=1, rx=24)
    field(s, PAD + 18, 256, W - 2 * PAD - 36, 46, "Email", icon=icon_at)
    field(s, PAD + 18, 314, W - 2 * PAD - 36, 46, "Mật khẩu", icon=icon_lock,
          suffix=lambda cx, cy: icon_eye(s, cx, cy, 6, C_TXT_MUTE))
    s.rect(PAD + 18, 372, W - 2 * PAD - 36, 38, fill=C_RED, opacity=0.12, rx=12)
    icon_warning(s, PAD + 32, 391, 5, C_RED)
    s.text(PAD + 44, 394, "Khối thông báo lỗi — nền đỏ nhạt + icon cảnh báo",
           8, C_RED)
    s.rect(PAD + 18, 422, W - 2 * PAD - 36, 40, fill="url(#brand)", rx=20)
    s.text(W / 2, 447, "Đăng nhập", 12, "FFFFFF", "bold", anchor="middle")
    s.rect(PAD + 18, 470, W - 2 * PAD - 36, 40, stroke=C_LINE, sw=1.2, rx=20)
    icon_google(s, W / 2 - 48, 490, 8, C_TXT)
    s.text(W / 2 - 30, 494, "Tiếp tục với Google", 11, C_TXT_DIM)
    s.text(W / 2, 530, "Chưa chạy backend vẫn dùng được nhạc offline trên máy.",
           9, C_TXT_MUTE, anchor="middle")
    s.rect(PAD, 548, W - 2 * PAD, 150, fill=C_CARD, stroke=C_LINE, sw=1, rx=20,
           dash="4 3")
    s.text(PAD + 16, 572, "Trạng thái khi gọi API", 11, C_TXT, "bold")
    s.rect(PAD + 16, 584, (W - 2 * PAD - 32) / 2 - 4, 34, fill="#FFFFFF",
           opacity=0.08, rx=17)
    s.text(PAD + 16 + ((W - 2 * PAD - 32) / 2 - 4) / 2, 605, "Đang xử lý...",
           9.5, C_TXT_MUTE, anchor="middle")
    s.text(PAD + 16, 638, "• Nút chính bị vô hiệu hoá khi vm.loading = true",
           9, C_TXT_DIM)
    s.text(PAD + 16, 656, "• Chế độ đăng ký thêm trường “Tên hiển thị”",
           9, C_TXT_DIM)
    s.text(PAD + 16, 674, "• Bấm Google: app gửi idToken, Backend phát hành JWT",
           9, C_TXT_DIM)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 15 — LoginScreen ở chế độ ĐĂNG KÝ
# ----------------------------------------------------------------------------
def screen_register():
    s = Svg(W, 860)
    frame(s, "RegisterScreen",
          "login_screen.dart  ·  isRegisterMode = true  ·  maxWidth 440 px",
          860, grad="plyr")
    status_bar(s)
    icon_back(s, PAD + 12, 68, 8, C_TXT)
    s.text(W - PAD, 72, "Đã có tài khoản? Đăng nhập", 10, C_LILAC, anchor="end")
    s.rect(W / 2 - 38, 96, 76, 76, fill="url(#brand)", rx=24)
    icon_music(s, W / 2, 134, 20, "FFFFFF")
    s.text(W / 2, 200, "Tạo tài khoản", 22, C_TXT, "bold", anchor="middle")
    s.text(W / 2, 220, "Đăng ký để đồng bộ playlist, yêu thích và lịch sử",
           9.5, C_TXT_DIM, anchor="middle")
    s.text(W / 2, 234, "trên mọi thiết bị", 9.5, C_TXT_DIM, anchor="middle")
    s.rect(PAD, 252, W - 2 * PAD, 316, fill=C_CARD, stroke=C_LINE, sw=1, rx=24)
    field(s, PAD + 18, 270, W - 2 * PAD - 36, 46, "Tên hiển thị",
          icon=icon_account)
    field(s, PAD + 18, 328, W - 2 * PAD - 36, 46, "Email", icon=icon_at)
    field(s, PAD + 18, 386, W - 2 * PAD - 36, 46, "Mật khẩu", icon=icon_lock,
          suffix=lambda cx, cy: icon_eye(s, cx, cy, 6, C_TXT_MUTE))
    s.rect(PAD + 18, 444, W - 2 * PAD - 36, 38, fill=C_RED, opacity=0.12, rx=12)
    icon_warning(s, PAD + 32, 463, 5, C_RED)
    s.text(PAD + 44, 466, "Email đã tồn tại hoặc mật khẩu dưới 6 ký tự", 8, C_RED)
    s.rect(PAD + 18, 494, W - 2 * PAD - 36, 40, fill="url(#brand)", rx=20)
    s.text(W / 2, 519, "Đăng ký", 12, "FFFFFF", "bold", anchor="middle")
    s.rect(PAD + 18, 542, W - 2 * PAD - 36, 40, stroke=C_LINE, sw=1.2, rx=20)
    icon_google(s, W / 2 - 48, 562, 8, C_TXT)
    s.text(W / 2 - 30, 566, "Tiếp tục với Google", 11, C_TXT_DIM)
    s.text(W / 2, 602, "Chưa chạy backend vẫn dùng được nhạc offline trên máy.",
           9, C_TXT_MUTE, anchor="middle")
    s.rect(PAD, 620, W - 2 * PAD, 156, fill=C_CARD, stroke=C_LINE, sw=1, rx=20,
           dash="4 3")
    s.text(PAD + 16, 644, "Trạng thái khi gọi API", 11, C_TXT, "bold")
    s.rect(PAD + 16, 656, (W - 2 * PAD - 32) / 2 - 4, 34, fill="#FFFFFF",
           opacity=0.08, rx=17)
    s.text(PAD + 16 + ((W - 2 * PAD - 32) / 2 - 4) / 2, 677, "Đang xử lý...",
           9.5, C_TXT_MUTE, anchor="middle")
    s.text(PAD + 16, 710, "• toggleMode() đổi qua lại giữa đăng nhập / đăng ký",
           9, C_TXT_DIM)
    s.text(PAD + 16, 728, "• Trường “Tên hiển thị” chỉ xuất hiện ở chế độ đăng ký",
           9, C_TXT_DIM)
    s.text(PAD + 16, 746, "• Không có Google: gửi idToken, Backend phát hành JWT",
           9, C_TXT_DIM)
    s.text(PAD + 16, 764, "• Thành công thì Navigator.pop() quay lại HomeScreen",
           9, C_TXT_DIM)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 9 — SongDetailScreen
# ----------------------------------------------------------------------------
def screen_song_detail():
    s = Svg(W, 820)
    frame(s, "SongDetailScreen", "services/download_service.dart", 820)
    status_bar(s)
    s.text(PAD, 68, "Chi tiết bài hát", 15, C_TXT, "bold")
    icon_heart(s, W - PAD - 12, 68, 8, C_PINK, filled=True)
    s.rect(PAD, 84, W - 2 * PAD, 190, fill="url(#brand)", rx=24)
    icon_music(s, W / 2, 179, 36, "FFFFFF")
    source_pill(s, PAD + 14, 230, online=True, on_dark=True)
    s.rect(W - PAD - 70, 100, 56, 18, fill="#0B0718", opacity=0.55, rx=9)
    s.text(W - PAD - 42, 113, "MP3", 8.5, C_TXT, "bold", anchor="middle")
    s.text(PAD, 300, "Nắng Trong Mắt", 19, C_TXT, "bold")
    s.text(PAD, 320, "Sơn Tùng M-TP • Hồng Trần", 11, C_TXT_DIM)
    s.rect(PAD, 334, W - 2 * PAD, 190, fill=C_CARD, stroke=C_LINE, sw=1, rx=20)
    s.text(PAD + 16, 358, "Thông tin", 11.5, C_TXT, "bold")
    rows = [("Nguồn", "Trực tuyến — streaming"),
            ("Nghệ sĩ", "Sơn Tùng M-TP"),
            ("Album", "Hồng Trần - Những Ngày Mưa"),
            ("Thời lượng", "03:42"),
            ("Dung lượng", "3.7 MB"),
            ("Trạng thái", "Chưa tải về máy")]
    for i, (lb, vl) in enumerate(rows):
        y = 382 + i * 23
        s.text(PAD + 16, y, lb, 9.5, C_TXT_DIM)
        s.text(PAD + 118, y, vl, 9.5, C_TXT, "bold")
    s.rect(PAD, 532, W - 2 * PAD, 118, fill=C_CARD, stroke=C_LINE, sw=1, rx=20)
    s.text(PAD + 16, 556, "Tệp trên thiết bị", 11.5, C_TXT, "bold")
    note(s, PAD + 16, 576, "Chỉ hiện với nhạc ngoại tuyến")
    for i, (lb, vl) in enumerate([("Đường dẫn", "/storage/emulated/0/Music/…"),
                                  ("Định dạng", "MP3"),
                                  ("Dung lượng", "3.7 MB")]):
        y = 598 + i * 18
        s.text(PAD + 16, y, lb, 9, C_TXT_DIM)
        s.text(PAD + 118, y, vl, 9, C_TXT)
    s.rect(PAD, 664, W - 2 * PAD, 42, fill="url(#brand)", rx=21)
    icon_download(s, W / 2 - 62, 685, 8, "FFFFFF")
    s.text(W / 2 + 6, 689, "Tải về máy", 11.5, "FFFFFF", "bold", anchor="middle")
    s.rect(PAD, 718, W - 2 * PAD, 42, fill=C_CARD, stroke=C_LINE, sw=1, rx=21)
    icon_trash(s, W / 2 - 62, 739, 8, C_TXT_DIM)
    s.text(W / 2 + 6, 743, "Xóa bản tải  (khi đã tải)", 11.5, C_TXT_DIM, "bold",
           anchor="middle")
    note(s, PAD, 782, "Nhãn nút đổi theo trạng thái tải · kèm thông báo giải phóng bộ nhớ")
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 10 — CatalogDetail (Album / Nghệ sĩ)
# ----------------------------------------------------------------------------
def screen_catalog_detail():
    s = Svg(W, 760)
    frame(s, "AlbumDetailScreen / ArtistDetailScreen",
          "screens/catalog_detail.dart", 760)
    status_bar(s)
    s.text(PAD, 68, "Hồng Trần - Những Ngày Mưa", 13, C_TXT, "bold")
    s.rect(PAD, 84, W - 2 * PAD, 84, fill="url(#brand)", rx=24)
    s.rect(PAD + 16, 102, 54, 54, fill="#FFFFFF", opacity=0.2, rx=16)
    icon_album(s, PAD + 43, 129, 13, "FFFFFF")
    s.text(PAD + 84, 118, "Hồng Trần - Những Ngày Mưa", 13, "FFFFFF", "bold")
    s.text(PAD + 84, 138, "Sơn Tùng M-TP  •  8 bài", 10, "#FFFFFF", opacity=0.85)
    icon_play(s, W - PAD - 32, 126, 12, "FFFFFF")
    for i, (t, a) in enumerate([("Nắng Trong Mắt", "Sơn Tùng M-TP"),
                                ("Hai Cô Chính Nhất", "Sơn Tùng M-TP"),
                                ("Chuyện Của Mùa Đông", "Sơn Tùng M-TP")]):
        song_tile(s, PAD, 182 + i * 80, W - 2 * PAD, 74, i + 1, t, a,
                  "Hồng Trần", online=False)
    note(s, PAD, 428, "ArtistDetailScreen: GradientHeaderCard riêng + khối “Tác phẩm tiêu biểu”")
    s.rect(PAD, 444, W - 2 * PAD, 84, fill="url(#brand)", rx=24)
    s.circle(PAD + 45, 486, 30, fill="#FFFFFF", opacity=0.2)
    icon_mic_person(s, PAD + 45, 486, 14, "FFFFFF")
    s.text(PAD + 88, 476, "Sơn Tùng M-TP", 14, "FFFFFF", "bold")
    s.rect(PAD + 88, 488, 120, 18, fill="#FFFFFF", opacity=0.2, rx=9)
    s.text(PAD + 148, 501, "2 album  •  12 bài", 9, "FFFFFF", "bold", anchor="middle")
    icon_play(s, W - PAD - 32, 486, 12, "FFFFFF")
    note(s, PAD, 548, "Nút phát album / tuyển tập · danh sách bài dùng SongTile")
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 11 — FavoritesScreen
# ----------------------------------------------------------------------------
def screen_favorites():
    s = Svg(W, 720)
    frame(s, "FavoritesScreen", "screens/favorites_screen.dart", 720)
    status_bar(s)
    s.text(PAD, 68, "Bài hát yêu thích", 15, C_TXT, "bold")
    s.text(PAD, 88, "24 bài", 9, C_TXT_DIM)
    song_tile(s, PAD, 104, W - 2 * PAD, 74, 1, "Nắng Trong Mắt",
              "Sơn Tùng M-TP", "Hồng Trần", online=False, heart=True)
    song_tile(s, PAD, 184, W - 2 * PAD, 74, 2, "Hai Cô Chính Nhất",
              "Sơn Tùng M-TP", "Hồng Trần", online=False, heart=True)
    song_tile(s, PAD, 264, W - 2 * PAD, 74, 3, "Đừng Để Ai Của Mình",
              "Đen Vũ", "Đen Vũ", online=False, heart=True)
    note(s, PAD, 358, "Vuốt phải để bỏ thích — nền đỏ + icon heart vỡ")
    s.rect(PAD, 372, W - 2 * PAD, 150, fill=C_CARD, stroke=C_LINE, sw=1, rx=20,
           dash="4 3")
    empty_state(s, W / 2, 448, icon_heart, "Chưa có bài yêu thích",
                "Chạm biểu tượng trái tim để thêm\nbài hát vào danh sách này.")
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 12 — VideoScreen
# ----------------------------------------------------------------------------
def screen_video():
    s = Svg(W, 700)
    frame(s, "VideoScreen", "screens/video_screen.dart  ·  mở từ chip “Video MP4”", 700)
    status_bar(s)
    s.text(PAD, 68, "Video MP4", 15, C_TXT, "bold")
    s.rect(PAD, 88, W - 2 * PAD, 300, fill="#05030E", stroke=C_LINE, sw=1, rx=20)
    icon_video(s, W / 2, 220, 26, C_TXT_MUTE)
    s.text(W / 2, 288, "Chọn file MP4 từ máy hoặc mở video mẫu online",
           9.5, C_TXT_MUTE, anchor="middle")
    slider(s, PAD, 404, W - 2 * PAD, 0.22)
    s.text(PAD, 424, "00:42", 9, C_TXT, "bold")
    s.text(W - PAD, 424, "03:08", 9, C_TXT, "bold", anchor="end")
    icon_skip_prev(s, W / 2 - 86, 470, 12, C_TXT)
    s.circle(W / 2, 470, 26, fill="url(#brand)")
    icon_play(s, W / 2, 470, 11, "FFFFFF")
    icon_skip_next(s, W / 2 + 86, 470, 12, C_TXT)
    s.text(W / 2, 514, "Nút phát / dừng + thanh tiến trình", 8, C_TXT_MUTE,
           anchor="middle")
    btn(s, PAD, 540, W - 2 * PAD, 40, "Chọn video MP4 từ máy", "outlined",
        icon=icon_folder)
    note(s, PAD, 604, "Dùng video_player · không đi qua thanh điều hướng")
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 13 — Design system
# ----------------------------------------------------------------------------
def screen_design_system():
    s = Svg(W, 820)
    frame(s, "Design System", "core/theme/app_theme.dart  ·  widgets/ui_kit.dart", 820)
    status_bar(s)
    s.text(PAD, 66, "Bảng màu", 13, C_TXT, "bold")
    swatches = [(C_SEED, "#7C3AED", "Màu thương hiệu"),
                (C_PINK, "#EC4899", "Gradient đích"),
                (C_BG, "#0E0A1F", "Nền ứng dụng (tối)"),
                (C_CARD, "#1C1535", "Mặt thẻ (tối)"),
                ("#F6F3FF", "#F6F3FF", "Nền ứng dụng (sáng)"),
                ("#FFFFFF", "#FFFFFF", "Mặt thẻ (sáng)")]
    for i, (col, hexv, name) in enumerate(swatches):
        x = PAD + (i % 3) * 140
        y = 80 + (i // 3) * 74
        s.rect(x, y, 52, 40, fill=col, stroke=C_LINE, sw=1, rx=10)
        s.text(x, y + 54, hexv, 8.5, C_TXT, "bold")
        s.text(x, y + 66, name, 8, C_TXT_MUTE)
    s.text(PAD, 234, "Bo góc & khoảng cách lưới", 13, C_TXT, "bold")
    for i, (r, lab) in enumerate([(12, "rSm 12"), (16, "rMd 16"),
                                  (20, "rLg 20"), (24, "rXl 24")]):
        x = PAD + i * 104
        s.rect(x, 248, 64, 44, fill=C_CARD, stroke=C_LILAC, sw=1, rx=r)
        s.text(x + 32, 308, lab, 8.5, C_TXT_DIM, anchor="middle")
    s.text(PAD, 330, "Khoảng cách: 8 – 12 – 16 – 20 – 24 px   ·   Chip bo tròn 999",
           9, C_TXT_DIM)
    s.text(PAD, 364, "Bộ component dùng chung", 13, C_TXT, "bold")
    comps = [("GradientArt", "Ảnh bìa gradient tím–hồng"),
             ("SourcePill", "Nhãn nguồn Máy / Online"),
             ("SectionHeader", "Tiêu đề khối + Xem tất cả"),
             ("EmptyState", "Icon + tiêu đề + hành động"),
             ("SongTile", "Dòng bài hát có nhãn nguồn"),
             ("GradientHeaderCard", "Thẻ đầu trang gradient"),
             ("MenuCard", "Dòng menu dạng card"),
             ("DetailRow", "Hàng nhãn – giá trị")]
    for i, (nm, ds) in enumerate(comps):
        x = PAD + (i % 2) * 208
        y = 378 + (i // 2) * 46
        s.rect(x, y, 196, 38, fill=C_CARD, stroke=C_LINE, sw=1, rx=12)
        s.rect(x + 8, y + 7, 24, 24, fill="url(#brand)", rx=7)
        s.text(x + 42, y + 17, nm, 9.5, C_TXT, "bold")
        s.text(x + 42, y + 30, ds, 8, C_TXT_DIM)
    s.text(PAD, 580, "Quy tắc trạng thái & phản hồi", 13, C_TXT, "bold")
    states = [("Đang tải", "CircularProgressIndicator", C_LILAC),
              ("Thành công", "SnackBar floating, bo góc 14", C_GREEN),
              ("Đang xử lý", "Nút vô hiệu hoá, nhãn “Đang xử lý...”", C_AMBER),
              ("Lỗi phát nhạc", "Khung cảnh báo đỏ + tự chuyển bài", C_RED),
              ("Mất mạng", "“Đang offline”, ghi vào hàng đợi đồng bộ", C_TXT_DIM)]
    for i, (nm, ds, col) in enumerate(states):
        y = 596 + i * 36
        s.rect(PAD, y, W - 2 * PAD, 30, fill=C_CARD, stroke=C_LINE, sw=1, rx=10)
        s.rect(PAD, y, 4, 30, fill=col, rx=2)
        s.text(PAD + 14, y + 19, nm, 9.5, C_TXT, "bold")
        s.text(PAD + 130, y + 19, ds, 9, C_TXT_DIM)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 14 — Chụp ảnh bìa playlist (PlaylistCoverScreen)
# ----------------------------------------------------------------------------
def screen_playlist_cover():
    s = Svg(W, 800)
    frame(s, "PlaylistCoverScreen",
          "screens/playlists_screen.dart  ·  lưu vào playlists.coverUrl", 800)
    status_bar(s)
    s.text(PAD, 68, "Ảnh bìa playlist", 15, C_TXT, "bold")
    icon_close(s, W - PAD - 12, 68, 8, C_TXT)
    # khung xem trước
    s.rect(PAD, 86, W - 2 * PAD, 236, fill="#05030E", stroke=C_LINE, sw=1, rx=20)
    s.rect(PAD + 10, 96, W - 2 * PAD - 20, 216, stroke=C_LINE, sw=1, dash="4 3")
    s.text(W / 2, 168, "Khung ảnh 1:1", 11, C_TXT_MUTE, anchor="middle")
    s.text(W / 2, 186, "ảnh sẽ được cắt và bo góc 16", 9, C_TXT_MUTE,
           anchor="middle")
    # vùng nguồn ảnh
    s.rect(PAD, 336, W - 2 * PAD, 118, fill=C_CARD, stroke=C_LINE, sw=1, rx=20)
    s.text(PAD + 16, 362, "Nguồn ảnh", 11.5, C_TXT, "bold")
    opts = [("Chụp từ thư viện", icon_album, True),
            ("Tự động từ 4 bài đầu", icon_music, False),
            ("Dùng màu thương hiệu", icon_folder, False)]
    for i, (lb, ic, sel) in enumerate(opts):
        y = 374 + i * 26
        if sel:
            s.rect(PAD + 12, y, W - 2 * PAD - 24, 24, fill=C_SEED, opacity=0.16,
                   rx=8)
        s.circle(PAD + 26, y + 12, 6, stroke=C_TXT_MUTE, sw=1.2)
        if sel:
            s.circle(PAD + 26, y + 12, 3, fill=C_LILAC)
        ic(s, PAD + 44, y + 12, 6, C_TXT_DIM if not sel else C_LILAC)
        s.text(PAD + 58, y + 16, lb, 9.5, C_TXT if sel else C_TXT_DIM,
               "bold" if sel else "normal")
    note(s, PAD, 468, "Khi không có coverUrl, ứng dụng ghép tự động từ artwork 4 bài đầu")
    # bộ chỉnh sửa
    s.rect(PAD, 482, W - 2 * PAD, 132, fill=C_CARD, stroke=C_LINE, sw=1, rx=20)
    s.text(PAD + 16, 508, "Chỉnh sửa", 11.5, C_TXT, "bold")
    edits = [("Cắt ảnh", icon_edit), ("Xoay", icon_refresh),
             ("Áp dụng bộ lọc", icon_album), ("Lưu ảnh", icon_download)]
    for i, (lb, ic) in enumerate(edits):
        x = PAD + 16 + i * 99
        s.rect(x, 520, 87, 52, fill="#FFFFFF", opacity=0.06, rx=12)
        ic(s, x + 43.5, 542, 8, C_TXT_DIM)
        s.text(x + 43.5, 564, lb, 8, C_TXT_MUTE, anchor="middle")
    # thanh tiến trình + nút
    slider(s, PAD, 630, W - 2 * PAD, 0.45)
    s.text(PAD, 652, "Độ phóng 45%", 9, C_TXT_DIM)
    btn(s, PAD, 674, W - 2 * PAD, 42, "Chụp và lưu ảnh bìa", "filled",
        icon=icon_camera)
    note(s, PAD, 736, "Lưu coverUrl cục bộ trước → ghi vào hàng đợi pending_sync")
    s.rect(PAD, 748, W - 2 * PAD, 38, fill=C_CARD, stroke=C_LINE, sw=1, rx=12)
    icon_sync(s, PAD + 22, 767, 7, C_TXT_MUTE)
    s.text(PAD + 40, 771, "Đồng bộ ảnh bìa lên cloud (PUT /api/playlists/{id})",
           8.5, C_TXT_MUTE)
    return s


# ----------------------------------------------------------------------------
# MÀN HÌNH 16 — ConnectionSettingsScreen
# ----------------------------------------------------------------------------
def icon_wifi(s, cx, cy, r, color):
    """Sóng Wi-Fi: ba cung tròn + chấm trung tâm."""
    for i in range(3):
        rr = r * (0.45 + i * 0.32)
        s.path(f"M {cx-rr} {cy+rr*0.45} A {rr} {rr} 0 0 1 {cx+rr} {cy+rr*0.45}",
               stroke=color, sw=1.3, fill="none")
    s.circle(cx, cy + r * 0.5, r * 0.18, fill=color)


def icon_usb(s, cx, cy, r, color):
    """Đầu cắm USB: hình tròn rỗng + nhánh chéo."""
    s.circle(cx, cy, r * 0.85, stroke=color, sw=1.3)
    s.line(cx, cy - r * 0.85, cx, cy + r * 0.85, color, 1.3)
    s.line(cx - r * 0.7, cy + r * 0.3, cx + r * 0.7, cy - r * 0.3, color, 1.3)


def screen_connection_settings():
    s = Svg(W, 880)
    frame(s, "ConnectionSettingsScreen",
          "screens/connection_settings_screen.dart  ·  chọn LAN / USB",
          880, grad="hdr")
    status_bar(s)
    s.text(PAD, 68, "Kết nối máy host", 15, C_TXT, "bold")
    icon_refresh(s, W - PAD - 12, 68, 8, C_TXT_DIM)

    # Khung giải thích
    s.rect(PAD, 84, W - 2 * PAD, 58, fill=C_CARD, stroke=C_LINE, sw=1, rx=16)
    s.text(PAD + 14, 104, "LAN Tailscale, LAN cùng Wi-Fi và cáp USB là ba", 9,
           C_TXT_DIM)
    s.text(PAD + 14, 118, "đường tới cùng một máy host. Qua cáp USB cần", 9,
           C_TXT_DIM)
    s.text(PAD + 14, 132, "adb reverse tcp:8080 tcp:8080", 9, C_TXT_DIM)

    # Trạng thái quét
    s.circle(PAD + 14, 160, 4, fill=C_AMBER)
    s.text(PAD + 26, 164, "Đang quét mạng nội bộ và dò máy host...",
           9, C_TXT_MUTE)

    # Nhóm LAN TAILSCALE
    s.text(PAD, 192, "LAN TAILSCALE", 9, C_TXT_MUTE, "bold")
    s.rect(PAD, 200, W - 2 * PAD, 62, fill=C_CARD, stroke=C_LINE, sw=1, rx=16)
    s.rect(PAD + 14, 214, 38, 38, fill=C_SEED, opacity=0.16, rx=12)
    icon_lock(s, PAD + 33, 233, 8, C_LILAC)
    s.text(PAD + 64, 224, "Tailscale", 10.5, C_TXT, "bold")
    s.text(PAD + 64, 240, "100.85.226.49", 9, C_TXT_DIM)
    s.circle(PAD + 64, 252, 3, fill=C_GREEN)
    s.text(PAD + 72, 255, "Sẵn sàng", 8, C_GREEN)
    icon_check(s, W - PAD - 74, 233, 7, C_TXT_MUTE)
    s.circle(W - PAD - 26, 233, 7, stroke=C_SEED, sw=1.4)
    s.circle(W - PAD - 26, 233, 3, fill=C_LILAC)

    # Nhóm LAN CÙNG WI-FI
    s.text(PAD, 284, "LAN CÙNG WI-FI", 9, C_TXT_MUTE, "bold")
    s.rect(PAD, 292, W - 2 * PAD, 62, fill=C_CARD, stroke=C_LINE, sw=1, rx=16)
    s.rect(PAD + 14, 306, 38, 38, fill=C_SEED, opacity=0.16, rx=12)
    icon_wifi(s, PAD + 33, 325, 8, C_LILAC)
    s.text(PAD + 64, 316, "Wi-Fi", 10.5, C_TXT, "bold")
    s.text(PAD + 64, 332, "192.171.8.35", 9, C_TXT_DIM)
    s.circle(PAD + 64, 344, 3, fill=C_GREEN)
    s.text(PAD + 72, 347, "Sẵn sàng", 8, C_GREEN)
    icon_check(s, W - PAD - 74, 325, 7, C_TXT_MUTE)
    s.circle(W - PAD - 26, 325, 7, stroke=C_LINE, sw=1.4)

    # Nhóm QUA CÁP USB
    s.text(PAD, 376, "QUA CÁP USB", 9, C_TXT_MUTE, "bold")
    s.rect(PAD, 384, W - 2 * PAD, 62, fill=C_CARD, stroke=C_LINE, sw=1, rx=16)
    s.rect(PAD + 14, 398, 38, 38, fill=C_SEED, opacity=0.16, rx=12)
    icon_usb(s, PAD + 33, 417, 8, C_LILAC)
    s.text(PAD + 64, 408, "USB (adb reverse)", 10.5, C_TXT, "bold")
    s.text(PAD + 64, 424, "127.0.0.1:8080", 9, C_TXT_DIM)
    s.circle(PAD + 64, 436, 3, stroke=C_TXT_MUTE, sw=1)
    s.text(PAD + 72, 439, "Chưa kiểm tra", 8, C_TXT_MUTE)
    icon_check(s, W - PAD - 74, 417, 7, C_TXT_MUTE)
    s.circle(W - PAD - 26, 417, 7, stroke=C_LINE, sw=1.4)

    # Nhóm EMULATOR + CLOUD
    s.text(PAD, 468, "EMULATOR", 9, C_TXT_MUTE, "bold")
    half = (W - 2 * PAD - 8) / 2
    s.rect(PAD, 476, half, 54, fill=C_CARD, stroke=C_LINE, sw=1, rx=16)
    icon_phone(s, PAD + 26, 503, 7, C_TXT_DIM)
    s.text(PAD + 42, 498, "Emulator", 9.5, C_TXT)
    s.text(PAD + 42, 512, "10.0.2.2:8080", 8, C_TXT_MUTE)
    s.rect(PAD + half + 8, 476, half, 54, fill=C_CARD, stroke=C_LINE, sw=1, rx=16)
    icon_cloud(s, PAD + half + 34, 503, 7, C_TXT_DIM)
    s.text(PAD + half + 50, 498, "Cloud", 9.5, C_TXT)
    s.text(PAD + half + 50, 512, "onrender.com", 8, C_TXT_MUTE)

    # Nhập địa chỉ thủ công
    s.text(PAD, 552, "NHẬP ĐỊA CHỈ THỦ CÔNG", 9, C_TXT_MUTE, "bold")
    s.rect(PAD, 560, W - 2 * PAD, 118, fill=C_CARD, stroke=C_LINE, sw=1, rx=16)
    field(s, PAD + 14, 572, W - 2 * PAD - 28, 40, "http://192.171.8.35:8080")
    btn(s, PAD + 14, 620, half, 40, "Thử kết nối", "ghost", icon=icon_wifi)
    btn(s, PAD + 14 + half + 14, 620, half - 14, 40, "Chọn", "filled")

    # Ghi chú kỹ thuật
    s.rect(PAD, 690, W - 2 * PAD, 118, fill=C_CARD, stroke=C_LINE, sw=1, rx=16,
           dash="4 3")
    s.text(PAD + 16, 714, "Luồng điều khiển", 10.5, C_TXT, "bold")
    s.text(PAD + 16, 734, "• Quét /24 của Wi-Fi hiện tại → tìm máy host",
           8.5, C_TXT_DIM)
    s.text(PAD + 16, 750, "• GET /api/network/interfaces → IP thật của host",
           8.5, C_TXT_DIM)
    s.text(PAD + 16, 766, "• Đổi địa chỉ → lưu server_url + connection_mode",
           8.5, C_TXT_DIM)
    s.text(PAD + 16, 782, "• Token hết hạn → đăng nhập lại", 8.5, C_TXT_DIM)

    # Nút dùng chế độ
    btn(s, PAD, 822, W - 2 * PAD, 42, "Dùng chế độ này", "filled", icon=icon_check)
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
# BỘ RENDER SVG -> PNG (chỉ hỗ trợ tập con dùng trong file này)
# ----------------------------------------------------------------------------
class SvgRenderer:
    """Render tệp SVG nhỏ gọn của chính file này thành PNG bằng Pillow.

    Hỗ trợ: rect (rx), circle, line, polyline/polygon, path (M/L/Q/A/Z),
    text, linearGradient (fill=url(#id)).
    """

    def __init__(self, width, height, scale=1):
        self.w = width
        self.h = height
        self.scale = scale
        self.img = Image.new("RGBA", (width * scale, height * scale), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img, "RGBA")
        self.gradients = {}
        # Layer rieng cho cac hinh co opacity. Pillow ve truc tiep len RGBA se
        # lam mau alpha bi ghi de bang mau dac nen khong nhin thay do mo;
        # ve vao layer rieng roi alpha_composite se giu duoc do mo.
        self._alpha_layer = None

    # --- phương tiện màu ---
    @staticmethod
    def _hex(c, default=(255, 255, 255, 255)):
        if not c or c == "none":
            return None
        if c.startswith("#"):
            h = c[1:]
            if len(h) == 3:
                h = "".join(ch * 2 for ch in h)
            return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)
        return default

    def _grad_image(self, gid, w, h, vertical=False):
        """Tạo ảnh gradient 2 màu kích thước w×h."""
        stops = self.gradients.get(gid)
        if not stops:
            return None
        c1 = stops[0][1]
        c2 = stops[-1][1]
        grad = Image.new("RGBA", (max(1, w), max(1, h)))
        gd = ImageDraw.Draw(grad)
        if vertical:
            for i in range(max(1, h)):
                f = i / max(1, h - 1)
                col = tuple(int(c1[k] + (c2[k] - c1[k]) * f) for k in range(4))
                gd.line([(0, i), (w, i)], fill=col)
        else:
            for i in range(max(1, w)):
                f = i / max(1, w - 1)
                col = tuple(int(c1[k] + (c2[k] - c1[k]) * f) for k in range(4))
                gd.line([(i, 0), (i, h)], fill=col)
        return grad

    def fill_brush(self, fill, bbox):
        """Trả về màu fill hoặc ảnh gradient cho bbox (toạ độ pixel)."""
        if not fill or fill == "none":
            return None
        m = re.match(r"url\(#([^)]+)\)", fill)
        if m:
            gid = m.group(1)
            x0, y0, x1, y1 = bbox
            w = max(1, int(round(x1 - x0)))
            h = max(1, int(round(y1 - y0)))
            # gradient "hdr"/"plyr" dọc, "brand" chéo -> dùng chéo 45 độ
            return self._grad_diag(gid, w, h)
        return self._hex(fill)

    def _grad_diag(self, gid, w, h):
        """Gradient chéo 45° theo hướng trên-trái → dưới-phải."""
        stops = self.gradients.get(gid)
        if not stops:
            return (124, 58, 237, 255)
        c1 = stops[0][1]
        c2 = stops[-1][1]
        # tạo gradient tuyến tính theo phương chéo bằng cách vẽ vào bitmap
        # rồi xoay/diễn giải bằng ma trận tọa độ
        gw = w + h
        grad = Image.new("RGBA", (gw, gw))
        gd = ImageDraw.Draw(grad)
        for i in range(gw):
            f = i / max(1, gw - 1)
            col = tuple(int(c1[k] + (c2[k] - c1[k]) * f) for k in range(4))
            gd.line([(i, 0), (i, gw)], fill=col)
        # gradient chéo: điểm (0,0) -> màu đầu, (w,h) -> màu cuối
        out = Image.new("RGBA", (w, h))
        px = grad.load()
        op = out.load()
        for y in range(h):
            for x in range(w):
                t = (x + y) / max(1, (w - 1) + (h - 1))
                ix = min(gw - 1, int(t * (gw - 1)))
                op[x, y] = px[ix, ix]
        return out

    # --- phương thức vẽ ---
    def _p(self, v):
        return v * self.scale

    def _paint(self, box, fill):
        """Tô một vùng bằng ảnh gradient."""
        x0, y0, x1, y1 = [int(round(v)) for v in box]
        w = max(1, x1 - x0)
        h = max(1, y1 - y0)
        mask = Image.new("L", (w, h), 0)
        ImageDraw.Draw(mask).rectangle([0, 0, w - 1, h - 1], fill=255)
        self.img.paste(fill, (x0, y0), mask)

    def _alpha(self, color, opacity):
        if opacity is not None and opacity < 1:
            return color[:3] + (int(255 * opacity),)
        return color

    def _alpha_ctx(self):
        """Tra ve (draw, layer) de ve hinh co opacity tren layer rieng."""
        if self._alpha_layer is None:
            self._alpha_layer = Image.new(
                "RGBA", (self.w * self.scale, self.h * self.scale), (0, 0, 0, 0))
        return ImageDraw.Draw(self._alpha_layer, "RGBA"), self._alpha_layer

    def _flush_alpha(self):
        if self._alpha_layer is not None:
            self.img.alpha_composite(self._alpha_layer)
            self._alpha_layer = None

    def draw_rect(self, x, y, w, h, fill, stroke, sw, rx, opacity, dash):
        f = self.fill_brush(fill, (self._p(x), self._p(y),
                                   self._p(x + w), self._p(y + h)))
        if f is not None:
            if isinstance(f, Image.Image):
                self._paint((self._p(x), self._p(y), self._p(x + w),
                             self._p(y + h)), f)
            elif opacity is not None and opacity < 1:
                ad, _ = self._alpha_ctx()
                ad.rounded_rectangle(
                    [self._p(x), self._p(y), self._p(x + w), self._p(y + h)],
                    radius=self._p(rx), fill=self._alpha(f, opacity))
            else:
                self.d.rounded_rectangle(
                    [self._p(x), self._p(y), self._p(x + w), self._p(y + h)],
                    radius=self._p(rx), fill=f)
        if stroke and stroke != "none":
            sc = self._hex(stroke)
            if sc:
                self.d.rounded_rectangle(
                    [self._p(x), self._p(y), self._p(x + w), self._p(y + h)],
                    radius=self._p(rx), outline=self._alpha(sc, opacity),
                    width=max(1, int(self._p(sw))))

    def draw_circle(self, cx, cy, r, fill, stroke, sw, opacity):
        f = self.fill_brush(fill, (self._p(cx - r), self._p(cy - r),
                                   self._p(cx + r), self._p(cy + r)))
        box = [self._p(cx - r), self._p(cy - r), self._p(cx + r), self._p(cy + r)]
        if f is not None:
            if isinstance(f, Image.Image):
                self._paint((box[0], box[1], box[2], box[3]), f)
            elif opacity is not None and opacity < 1:
                ad, _ = self._alpha_ctx()
                ad.ellipse(box, fill=self._alpha(f, opacity))
            else:
                self.d.ellipse(box, fill=f)
        if stroke and stroke != "none":
            sc = self._hex(stroke)
            if sc:
                self.d.ellipse(box, outline=self._alpha(sc, opacity),
                               width=max(1, int(self._p(sw))))

    def draw_line(self, x1, y1, x2, y2, stroke, sw, dash, opacity):
        sc = self._hex(stroke)
        if not sc:
            return
        sc = self._alpha(sc, opacity)
        w = max(1, int(self._p(sw)))
        if dash:
            dx, dy = x2 - x1, y2 - y1
            L = math.hypot(dx, dy) or 1
            ux, uy = dx / L, dy / L
            parts = dash.split()
            dash_l = float(parts[0])
            gap_l = float(parts[1]) if len(parts) > 1 else dash_l
            pos = 0.0
            while pos < L:
                seg = min(dash_l, L - pos)
                self.d.line([self._p(x1 + ux * pos), self._p(y1 + uy * pos),
                             self._p(x1 + ux * (pos + seg)),
                             self._p(y1 + uy * (pos + seg))], fill=sc, width=w)
                pos += dash_l + gap_l
        else:
            self.d.line([self._p(x1), self._p(y1), self._p(x2), self._p(y2)],
                        fill=sc, width=w)

    def draw_poly(self, pts, stroke, fill, sw, closed):
        ppts = [(self._p(x), self._p(y)) for x, y in pts]
        if fill and fill != "none":
            f = self.fill_brush(fill, (min(p[0] for p in ppts),
                                       min(p[1] for p in ppts),
                                       max(p[0] for p in ppts),
                                       max(p[1] for p in ppts)))
            if isinstance(f, Image.Image):
                self._paint((min(p[0] for p in ppts), min(p[1] for p in ppts),
                             max(p[0] for p in ppts), max(p[1] for p in ppts)), f)
            else:
                self.d.polygon(ppts, fill=f)
        if stroke and stroke != "none":
            sc = self._hex(stroke)
            if sc:
                self.d.line(ppts + ([ppts[0]] if closed else []), fill=sc,
                            width=max(1, int(self._p(sw))), joint="curve")

    def draw_text(self, x, y, s, size, fill, weight, anchor, spacing, opacity,
                  style):
        f = self.fill_brush(fill, (0, 0, 0, 0))
        if f is None:
            return
        f = self._alpha(f, opacity)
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
        """Hỗ trợ path với lệnh M/L/Q/A/Z (đủ cho icon trong file này).

        Mỗi lệnh M bắt đầu một subpath mới; subpath không có Z được vẽ hở,
        subpath có Z được vẽ kín.
        """
        subpaths = self._parse_path(d)
        for pts, closed in subpaths:
            if len(pts) >= 2:
                self.draw_poly(pts, stroke, "none", sw, closed)
        if fill and fill != "none":
            # chỉ tô các subpath đóng kín
            for pts, closed in subpaths:
                if closed and len(pts) >= 3:
                    self.draw_poly(pts, "none", fill, sw, True)

    def _parse_path(self, d):
        """Chia path thành các subpath: (danh sách điểm, đóng kín hay không)."""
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
                pts = self._quad_pts(cur, nums[0], nums[1], nums[2], nums[3])
                cur_pts.extend(pts)
                cur = (nums[2], nums[3])
            elif cmd == "A" and len(nums) >= 7:
                pts = self._arc_points(cur, nums[0], nums[1], nums[2], nums[3],
                                       nums[4], nums[5], nums[6])
                cur_pts.extend(pts)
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
        """Các điểm trên cung ellipse (phân đoạn nhỏ đủ cho icon)."""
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

    def _arc(self, p0, rx, ry, rot, laf, sf, x, y, stroke, sw):
        self.draw_poly(self._arc_points(p0, rx, ry, rot, laf, sf, x, y),
                       stroke, "none", sw, False)


# ----------------------------------------------------------------------------
# Parse SVG -> vẽ PNG
# ----------------------------------------------------------------------------
ATTR_RE = re.compile(r'([a-zA-Z_:][-a-zA-Z0-9_:.]*)\s*=\s*"([^"]*)"')
TAG_RE = re.compile(r"<(rect|circle|line|polyline|polygon|path|text)\b([^>]*?)(?:/>|>(.*?)</\1>)",
                    re.S)


def render_svg_to_png(svg_path, png_path, scale=1):
    with open(svg_path, "r", encoding="utf-8") as f:
        data = f.read()
    W_ = int(re.search(r'width="(\d+)"', data).group(1))
    H_ = int(re.search(r'height="(\d+)"', data).group(1))
    r = SvgRenderer(W_, H_, scale)

    for gm in re.finditer(r'<linearGradient([^>]*)>(.*?)</linearGradient>', data, re.S):
        attrs = dict(ATTR_RE.findall(gm.group(1)))
        gid = attrs.get("id")
        stops = []
        for sm in re.finditer(r'<stop([^>]*)/>', gm.group(2)):
            sa = dict(ATTR_RE.findall(sm.group(1)))
            off = float(sa.get("offset", "0").replace("%", "")) / 100.0
            stops.append((off, r._hex(sa.get("stop-color", "#FFFFFF"))))
        if gid:
            r.gradients[gid] = stops

    for m in TAG_RE.finditer(data):
        tag = m.group(1)
        attrs = dict(ATTR_RE.findall(m.group(2)))
        body = m.group(3) or ""
        op = float(attrs["opacity"]) if "opacity" in attrs else None
        if tag == "rect":
            x = float(attrs.get("x", 0))
            y = float(attrs.get("y", 0))
            ww = float(attrs.get("width", 0))
            hh = float(attrs.get("height", 0))
            dash = attrs.get("stroke-dasharray", "").replace(",", " ") or None
            r.draw_rect(x, y, ww, hh, attrs.get("fill", "none"),
                        attrs.get("stroke", "none"),
                        float(attrs.get("stroke-width", 1)),
                        float(attrs.get("rx", 0)), op, dash)
        elif tag == "circle":
            r.draw_circle(float(attrs.get("cx", 0)), float(attrs.get("cy", 0)),
                          float(attrs.get("r", 0)), attrs.get("fill", "none"),
                          attrs.get("stroke", "none"),
                          float(attrs.get("stroke-width", 1)), op)
        elif tag == "line":
            r.draw_line(float(attrs.get("x1", 0)), float(attrs.get("y1", 0)),
                        float(attrs.get("x2", 0)), float(attrs.get("y2", 0)),
                        attrs.get("stroke", "none"),
                        float(attrs.get("stroke-width", 1)),
                        attrs.get("stroke-dasharray", "").replace(",", " ") or None,
                        op)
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
            # duong dan (d) nam trong attributes vi duong self-closing <path ... />
            d = attrs.get("d", "") or body.strip()
            r.draw_path(d, attrs.get("stroke", "none"),
                        attrs.get("fill", "none"),
                        float(attrs.get("stroke-width", 1)))
        elif tag == "text":
            txt = (body or "").strip()
            txt = (txt.replace("&amp;", "&").replace("&lt;", "<")
                      .replace("&gt;", ">").replace("&quot;", '"'))
            r.draw_text(float(attrs.get("x", 0)), float(attrs.get("y", 0)), txt,
                        float(attrs.get("font-size", 12)),
                        attrs.get("fill", "#000"),
                        attrs.get("font-weight", "normal"),
                        attrs.get("text-anchor", "start"),
                        float(attrs.get("letter-spacing", 0) or 0), op,
                        attrs.get("style", ""))
    r._flush_alpha()
    ok = save_png(r.img, png_path)
    return r.img.size if ok else None


# ----------------------------------------------------------------------------
def save_png(img, path, retries=5, delay=0.4):
    """Lưu PNG, thử lại nếu tệp đang bị khoá bởi chương trình xem trước ảnh.

    Windows giữ khoá tệp khi ảnh đang mở trong trình xem ảnh của IDE, nên việc
    ghi đè có thể tạm thời thất bại với lỗi Errno 22.
    """
    last = None
    for i in range(retries):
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
    print(f"\nĐã sinh {len(made)} màn hình vào {OUT_DIR}")
    if failed:
        print(f"!! {len(failed)} màn hình thiếu bản 2x: {', '.join(failed)}")
        print("   Đóng ảnh đang mở trong trình xem ảnh rồi chạy lại.")


if __name__ == "__main__":
    main()
