# -*- coding: utf-8 -*-
"""
Sinh tài liệu Word cho mục 4.2.5 (Thiết kế giao diện và điều hướng) và
4.2.6 (Thiết kế API và giao tiếp dữ liệu) của dự án WaveBox.

Chạy:  python tools/generate_design_doc.py
Xuat:  docs/4.2.5-4.2.6_Thiet_ke_Giao_dien_API.docx
"""

import os
from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.section import WD_SECTION
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

# ----------------------------------------------------------------------------
# He thong mau sac / font
# ----------------------------------------------------------------------------
BRAND = RGBColor(0x7C, 0x3A, 0xED)      # tím WaveBox
BRAND_DARK = RGBColor(0x5B, 0x21, 0xB6)
ACCENT = RGBColor(0xEC, 0x48, 0x99)     # hồng
TEXT = RGBColor(0x1E, 0x1B, 0x2E)
MUTED = RGBColor(0x5F, 0x5A, 0x73)

FONT_LATIN = "Times New Roman"
FONT_VN = "Times New Roman"

# Kich thuoc chu chuan cho toan tai lieu
BODY_SIZE = 13
TABLE_SIZE = 12
TABLE_HEAD_SIZE = 12

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "docs")
OUT_FILE = os.path.join(OUT_DIR, "4.2.5-4.2.6_Thiet_ke_Giao_dien_API.docx")
# Neu file dich dang mo trong Word, ghi ra file tam de tranh loi khoa tep
FALLBACK_FILE = os.path.join(OUT_DIR, "4.2.5-4.2.6_Thiet_ke_Giao_dien_API_v2.docx")


# ----------------------------------------------------------------------------
# Tien ich
# ----------------------------------------------------------------------------
def set_repeat_header(row):
    trPr = row._tr.get_or_add_trPr()
    el = OxmlElement("w:tblHeader")
    el.set(qn("w:val"), "true")
    trPr.append(el)


def style_run(run, size=BODY_SIZE, bold=False, italic=False, color=None, font=None):
    run.font.size = Pt(size)
    run.bold = bold
    run.italic = italic
    name = font or FONT_LATIN
    run.font.name = name
    if color is not None:
        run.font.color.rgb = color
    rPr = run._element.get_or_add_rPr()
    rFonts = rPr.find(qn("w:rFonts"))
    if rFonts is None:
        rFonts = OxmlElement("w:rFonts")
        rPr.append(rFonts)
    rFonts.set(qn("w:ascii"), name)
    rFonts.set(qn("w:hAnsi"), name)
    rFonts.set(qn("w:eastAsia"), FONT_VN)
    rFonts.set(qn("w:cs"), name)
    return run


def para(doc, text="", size=BODY_SIZE, bold=False, italic=False, color=None,
         align=None, space_before=0, space_after=6, line=1.5,
         indent_left=0, indent_first=0, font=None):
    p = doc.add_paragraph()
    pf = p.paragraph_format
    pf.space_before = Pt(space_before)
    pf.space_after = Pt(space_after)
    pf.line_spacing = line
    if indent_left:
        pf.left_indent = Cm(indent_left)
    if indent_first:
        pf.first_line_indent = Cm(indent_first)
    if align is not None:
        p.alignment = align
    if text:
        style_run(p.add_run(text), size=size, bold=bold, italic=italic,
                  color=color, font=font)
    return p


def heading(doc, text, level=1, numbered=False):
    """Tieu de Word (Heading 1/2/3).

    Chi muc cap 1 va cap 2 (4.2.5 / a. / b.) duoc danh so; cac muc cap 3
    la deu muc nho nen khong danh so.
    """
    h = doc.add_heading(level=level)
    sizes = {1: 15, 2: 13, 3: 13}
    p = h.paragraph_format
    p.space_before = Pt(16 if level == 1 else 12)
    p.space_after = Pt(8 if level == 1 else 6)
    p.line_spacing = 1.35
    run = h.add_run(text)
    style_run(run, size=sizes.get(level, BODY_SIZE), bold=True, color=TEXT)
    return h


def bullet(doc, text, size=BODY_SIZE, level=0, bold_prefix=None, line=1.4):
    p = doc.add_paragraph(style="List Bullet")
    pf = p.paragraph_format
    pf.left_indent = Cm(0.75 + 0.6 * level)
    pf.first_line_indent = Cm(-0.4)
    pf.space_after = Pt(3)
    pf.line_spacing = line
    if bold_prefix:
        style_run(p.add_run(bold_prefix), size=size, bold=True, color=TEXT)
    style_run(p.add_run(text), size=size, color=TEXT)
    return p


def numbered(doc, text, size=BODY_SIZE, bold_prefix=None):
    p = doc.add_paragraph(style="List Number")
    pf = p.paragraph_format
    pf.left_indent = Cm(0.75)
    pf.first_line_indent = Cm(-0.4)
    pf.space_after = Pt(3)
    pf.line_spacing = 1.4
    if bold_prefix:
        style_run(p.add_run(bold_prefix), size=size, bold=True, color=TEXT)
    style_run(p.add_run(text), size=size, color=TEXT)
    return p


def code_block(doc, code, caption=None, size=12):
    """Khoi code: van ban Times New Roman 12, vien ke bang Table Grid."""
    if caption:
        cp = para(doc, caption, size=BODY_SIZE, bold=True, italic=True,
                  color=TEXT, space_before=4, space_after=2, line=1.2)
        cp.alignment = WD_ALIGN_PARAGRAPH.LEFT
    tbl = doc.add_table(rows=1, cols=1)
    tbl.style = "Table Grid"
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    cell = tbl.cell(0, 0)
    cell.text = ""
    for i, line in enumerate(code.split("\n")):
        p = cell.paragraphs[0] if i == 0 else cell.add_paragraph()
        pf = p.paragraph_format
        pf.space_before = Pt(0)
        pf.space_after = Pt(0)
        pf.line_spacing = 1.15
        style_run(p.add_run(line if line else " "), size=size,
                  font=FONT_LATIN, color=TEXT)
    doc.add_paragraph().paragraph_format.space_after = Pt(2)
    return tbl


def table(doc, headers, rows, widths=None, font_size=None,
          head_size=None, caption=None, align_center_cols=None):
    """Bang du lieu theo kieu 'Table Grid' cua Word.

    - Vien ke: dung bo cuc 'Table Grid' mac dinh cua Word.
    - Chu: Times New Roman, mau den.
    """
    if font_size is None:
        font_size = TABLE_SIZE
    if head_size is None:
        head_size = TABLE_HEAD_SIZE
    if caption:
        cp = para(doc, caption, size=BODY_SIZE, bold=True, italic=True,
                  color=TEXT, space_before=6, space_after=3, line=1.2)
    tbl = doc.add_table(rows=1, cols=len(headers))
    tbl.style = "Table Grid"
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    tbl.autofit = False

    hdr = tbl.rows[0]
    set_repeat_header(hdr)
    for i, htxt in enumerate(headers):
        c = hdr.cells[i]
        c.text = ""
        p = c.paragraphs[0]
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(3)
        p.paragraph_format.space_after = Pt(3)
        p.paragraph_format.line_spacing = 1.15
        style_run(p.add_run(htxt), size=head_size, bold=True, color=TEXT)

    for r_idx, row in enumerate(rows):
        cells = tbl.add_row().cells
        for i, val in enumerate(row):
            c = cells[i]
            c.text = ""
            p = c.paragraphs[0]
            p.paragraph_format.space_before = Pt(2)
            p.paragraph_format.space_after = Pt(2)
            p.paragraph_format.line_spacing = 1.15
            if align_center_cols and i in align_center_cols:
                p.alignment = WD_ALIGN_PARAGRAPH.CENTER
            text = "" if val is None else str(val)
            # ho tro nhieu dong trong mot o
            parts = text.split("\n")
            for j, part in enumerate(parts):
                if j > 0:
                    p = c.add_paragraph()
                    p.paragraph_format.space_before = Pt(0)
                    p.paragraph_format.space_after = Pt(2)
                    p.paragraph_format.line_spacing = 1.15
                    if align_center_cols and i in align_center_cols:
                        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
                mono = part.startswith("`") and part.endswith("`") and len(part) > 1
                if mono:
                    style_run(p.add_run(part[1:-1]), size=font_size - 0.5,
                              font="Consolas", color=TEXT)
                else:
                    style_run(p.add_run(part), size=font_size, color=TEXT)

    if widths:
        for r in tbl.rows:
            for i, w in enumerate(widths):
                r.cells[i].width = Cm(w)
    doc.add_paragraph().paragraph_format.space_after = Pt(2)
    return tbl


def ascii_box(doc, lines, caption=None, size=11):
    """Khung so do dieu huong.

    Dung font monospace (Consolas) de cac duong vien ASCII canh nhau dung;
    day la hinh ve, khong phai van ban noi dung.
    """
    if caption:
        para(doc, caption, size=BODY_SIZE, bold=True, italic=True, color=TEXT,
             space_before=4, space_after=2, line=1.2)
    tbl = doc.add_table(rows=1, cols=1)
    tbl.style = "Table Grid"
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    cell = tbl.cell(0, 0)
    cell.text = ""
    for i, ln in enumerate(lines):
        p = cell.paragraphs[0] if i == 0 else cell.add_paragraph()
        pf = p.paragraph_format
        pf.space_before = Pt(0)
        pf.space_after = Pt(0)
        pf.line_spacing = 1.0
        style_run(p.add_run(ln if ln else " "), size=size,
                  font="Consolas", color=TEXT)
    doc.add_paragraph().paragraph_format.space_after = Pt(2)
    return tbl


def setup_document(doc):
    st = doc.styles["Normal"]
    st.font.name = FONT_LATIN
    st.font.size = Pt(BODY_SIZE)
    rpr = st.element.get_or_add_rPr()
    rf = rpr.find(qn("w:rFonts"))
    if rf is None:
        rf = OxmlElement("w:rFonts")
        rpr.append(rf)
    rf.set(qn("w:ascii"), FONT_LATIN)
    rf.set(qn("w:hAnsi"), FONT_LATIN)
    rf.set(qn("w:eastAsia"), FONT_VN)
    rf.set(qn("w:cs"), FONT_LATIN)
    st.paragraph_format.line_spacing = 1.5
    st.paragraph_format.space_after = Pt(6)

    # Dam bao cac style List Bullet / List Number cung Times New Roman 13
    for name in ("List Bullet", "List Number"):
        try:
            ls = doc.styles[name]
        except KeyError:
            continue
        ls.font.name = FONT_LATIN
        ls.font.size = Pt(BODY_SIZE)
        lrpr = ls.element.get_or_add_rPr()
        lrf = lrpr.find(qn("w:rFonts"))
        if lrf is None:
            lrf = OxmlElement("w:rFonts")
            lrpr.append(lrf)
        lrf.set(qn("w:ascii"), FONT_LATIN)
        lrf.set(qn("w:hAnsi"), FONT_LATIN)
        lrf.set(qn("w:eastAsia"), FONT_VN)

    for s in doc.sections:
        s.page_width = Cm(21.0)
        s.page_height = Cm(29.7)
        s.left_margin = Cm(2.4)
        s.right_margin = Cm(2.0)
        s.top_margin = Cm(2.2)
        s.bottom_margin = Cm(2.0)
        # Khong gan so trang o chan trang
        s.footer.is_linked_to_previous = False
        for fp in s.footer.paragraphs:
            for r in list(fp.runs):
                r._element.getparent().remove(r._element)


# ----------------------------------------------------------------------------
# Chèn hình wireframe giao diện vào tài liệu
# ----------------------------------------------------------------------------
WIREFRAME_DIR = os.path.join(ROOT, "docs", "wireframes")

# (tên file, tiêu đề, mô tả ngắn)
WIREFRAMES = [
    ("01_home_explore", "HomeScreen — Tab Khám phá (index 0)",
     "Thanh đầu (logo, lời chào theo giờ, ba nút hành động), ô tìm kiếm bị "
     "vô hiệu hoá, dải chip thể loại, khối “Thịnh hành” dạng danh sách ngang "
     "và lưới 2 cột “Mới phát hành”. Dưới cùng là bottomNavigationBar gồm "
     "MiniPlayer (card nổi có nút phát / bài kế tiếp và thanh tiến trình) và "
     "NavigationBar 4 mục, đang chọn “Khám phá”."),
    ("02_home_library", "HomeScreen — Tab Thư viện (index 1)",
     "TabBar 4 tab (Bài hát máy / Đã tải / Nghệ sĩ / Album), danh sách SongTile "
     "kèm nút xoá bản tải, FAB mở rộng “Chọn file” và các MenuCard nhóm theo "
     "nghệ sĩ / album. MiniPlayer và NavigationBar nằm ở đáy, đang chọn "
     "“Thư viện”."),
    ("03_home_me", "HomeScreen — Tab Cá nhân (index 3)",
     "GradientHeaderCard hiển thị hồ sơ và trạng thái mạng, cặp nút “Sửa hồ sơ” / "
     "“Đăng xuất”, các MenuCard chức năng (đồng bộ, khôi phục, playlist), khối "
     "“Nghe gần đây” và hai thẻ đếm yêu thích / nhạc đã tải. MiniPlayer và "
     "NavigationBar ở đáy, đang chọn “Cá nhân”."),
    ("04_player", "PlayerScreen — Trình phát toàn màn hình",
     "Nền gradient playerGradient, ảnh bìa 300 px bo góc 28 kèm Hero, thông tin "
     "bài hát, thanh tiến trình, thẻ âm lượng, cụm điều khiển Shuffle / Repeat, "
     "hẹn giờ ngủ và danh sách chờ."),
    ("05_search", "SearchScreen — Tìm kiếm",
     "AppBar kèm TabBar 4 tab kết quả, ô nhập liệu autofocus, dải chip lọc thể "
     "loại, danh sách kết quả và trạng thái EmptyState kèm nút “Xóa lọc”."),
    ("06_playlists", "PlaylistsScreen — Danh sách playlist",
     "AppBar hiển thị số lượng playlist, mỗi playlist là một card bo góc 20 px "
     "với GradientArt 52×52, nhãn “Chờ đồng bộ”, hai nút đổi tên / xoá, FAB "
     "“Playlist mới” và trạng thái rỗng."),
    ("07_playlist_detail", "PlaylistDetailScreen — Chi tiết playlist",
     "GradientHeaderCard kèm nút phát cả playlist, danh sách bài vuốt phải để "
     "xoá, FAB “Thêm bài” mở bottom sheet DraggableScrollableSheet chiếm 85% "
     "chiều cao với dấu tick xanh cho bài đã thêm."),
    ("08_login", "LoginScreen — Đăng nhập / đăng ký",
     "Bố cục căn giữa giới hạn 440 px, logo GradientArt 76×76, hai trường Email / "
     "Mật khẩu, khối thông báo lỗi nền đỏ nhạt, nút chính và nút Google, kèm "
     "trạng thái “Đang xử lý...”."),
    ("09_song_detail", "SongDetailScreen — Chi tiết bài hát",
     "Ảnh bìa gradient 190 px kèm nhãn nguồn và định dạng file, khối “Thông "
     "tin” gồm các DetailRow, khối “Tệp trên thiết bị” và nút hành động đổi nhãn "
     "theo trạng thái tải."),
    ("10_catalog_detail", "AlbumDetailScreen / ArtistDetailScreen",
     "Hai biến thể chi tiết dùng chung GradientHeaderCard, nút phát album / tuyển "
     "tập và danh sách bài hát dựng bằng SongTile."),
    ("11_favorites", "FavoritesScreen — Bài hát yêu thích",
     "Danh sách SongTile với trạng thái đã thích, vuốt phải để bỏ thích (nền đỏ) "
     "và trạng thái rỗng thống nhất."),
    ("12_video", "VideoScreen — Phát video MP4",
     "Khung video, thanh tiến trình, cụm nút phát / dừng và nút chọn file MP4 từ "
     "máy. Màn hình này không đi qua thanh điều hướng."),
    ("13_design_system", "Design system — Màu, bo góc, component, trạng thái",
     "Tổng hợp bảng màu lấy từ app_theme.dart, thang bo góc 12/16/20/24, bộ "
     "component dùng chung trong ui_kit.dart và các quy tắc trạng thái / phản hồi "
     "người dùng."),
    ("14_playlist_cover", "PlaylistCoverScreen — Chụp ảnh bìa playlist",
     "Màn hình chụp và lưu ảnh bìa cho playlist: khung xem trước vuông 1:1, ba "
     "nguồn ảnh (chụp từ thư viện / tự động ghép từ artwork 4 bài đầu / dùng màu "
     "thương hiệu), bộ chỉnh sửa cắt – xoay – bộ lọc – lưu, thanh độ phóng và "
     "nút “Chụp và lưu ảnh bìa”. Giá trị được ghi vào trường coverUrl của bảng "
     "playlists và đẩy lên cloud bằng PUT /api/playlists/{playlistId}."),
    ("15_register", "RegisterScreen — Đăng ký tài khoản",
     "Cùng một LoginScreen nhưng ở chế độ đăng ký (isRegisterMode = true): nút "
     "chuyển chế độ đổi thành “Đã có tài khoản? Đăng nhập”, tiêu đề “Tạo tài "
     "khoản”, xuất hiện thêm trường “Tên hiển thị” trước Email và Mật khẩu, nút "
     "chính đổi nhãn thành “Đăng ký”. Khối thông báo lỗi nền đỏ nhạt hiển thị "
     "khi email đã tồn tại hoặc mật khẩu dưới 6 ký tự; sau khi đăng ký thành "
     "công ứng dụng quay lại HomeScreen."),
    ("16_connection_settings", "ConnectionSettingsScreen — Chế độ kết nối máy host",
     "Màn hình chọn đường đi từ điện thoại tới máy host: LAN Tailscale, LAN cùng "
     "Wi-Fi, qua cáp USB (adb reverse), emulator và cloud. Mỗi đích là một card "
     "kèm trạng thái probe (Sẵn sàng / Không phản hồi / Chưa kiểm tra), nút "
     "“Thử kết nối” và radio chọn; cuối màn hình là ô nhập địa chỉ thủ công và "
     "nút “Dùng chế độ này”."),
]


def image_block(doc, stem, title, caption_text, width_cm=8.6):
    """Chèn một cặp hình wireframe (1x + 2x) kèm chú thích."""
    png = os.path.join(WIREFRAME_DIR, stem + "@2x.png")
    if not os.path.exists(png):
        print(f"  !! Thieu hinh: {png}")
        return
    para(doc, title, size=BODY_SIZE, bold=True, italic=True, color=TEXT,
         space_before=8, space_after=3, line=1.2)
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_after = Pt(3)
    p.add_run().add_picture(png, width=Cm(width_cm))
    para(doc, caption_text, size=11, color=MUTED, align=WD_ALIGN_PARAGRAPH.JUSTIFY,
         space_before=0, space_after=10, line=1.35)


def build_wireframe_gallery(doc):
    """Mục 4.2.5.c — Wireframe giao diện các màn hình chính."""
    heading(doc, "c. Wireframe giao diện các màn hình chính", level=2)

    para(doc,
         "Các hình dưới đây là wireframe (khung giao diện) của từng màn hình, "
         "vẽ theo đúng cấu trúc widget trong mã nguồn Flutter: cùng bộ khoảng "
         "cách, bo góc, thang màu và vị trí thành phần với giao diện thực tế. "
         "Mỗi hình gồm bản vector (SVG, trong thư mục docs/wireframes) để chỉnh "
         "sửa và bản raster 2 lần độ phân giải dùng cho in ấn.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    for stem, title, caption in WIREFRAMES:
        image_block(doc, stem, title, caption)


# ----------------------------------------------------------------------------
# Wireframe TỐI GIẢN (đơn sắc) — biến thể trình bày
# ----------------------------------------------------------------------------
WIREFRAME_MINI_DIR = os.path.join(ROOT, "docs", "wireframes", "mini")


def image_block_mini(doc, stem, title, caption_text, width_cm=8.6):
    """Chèn một hình wireframe tối giản (bản 2x) kèm chú thích."""
    png = os.path.join(WIREFRAME_MINI_DIR, stem + "@2x.png")
    if not os.path.exists(png):
        print(f"  !! Thieu hinh: {png}")
        return
    para(doc, title, size=BODY_SIZE, bold=True, italic=True, color=TEXT,
         space_before=8, space_after=3, line=1.2)
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_after = Pt(3)
    p.add_run().add_picture(png, width=Cm(width_cm))
    para(doc, caption_text, size=11, color=MUTED,
         align=WD_ALIGN_PARAGRAPH.JUSTIFY, space_before=0, space_after=10,
         line=1.35)


def build_wireframe_gallery_mini(doc):
    """Mục 4.2.5.d — Wireframe tối giản (đơn sắc) của các màn hình chính."""
    heading(doc, "d. Wireframe tối giản (đơn sắc) của các màn hình chính",
            level=2)

    para(doc,
         "Bộ wireframe tối giản dưới đây thể hiện lại cùng bộ màn hình theo phong "
         "cách trình bày đơn sắc: nền trắng, đường viền xám mảnh, khối ảnh vẽ "
         "bằng hình chữ nhật có đường chéo chữ X, khối chữ thay bằng các đường "
         "kẻ ngang và biểu tượng rút gọn. Cách trình bày này giúp dễ đọc cấu "
         "trúc bố cục, đối chiếu với mã nguồn và dùng làm bản vẽ tay trước khi "
         "chuyển thành giao diện đầy màu. Mỗi màn hình có bản vector (SVG) và "
         "bản raster 1 lần / 2 lần độ phân giải trong thư mục "
         "docs/wireframes/mini.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    for stem, title, caption in WIREFRAMES:
        image_block_mini(doc, stem, title, caption)


# ----------------------------------------------------------------------------
# 4.2.5 — THIET KE GIAO DIEN VA DIEU HUONG
# ----------------------------------------------------------------------------
def build_section_425(doc):
    heading(doc, "4.2.5. Thiết kế giao diện và điều hướng", level=1)

    para(doc,
         "Phần này trình bày thiết kế giao diện người dùng (UI) và cơ chế điều hướng "
         "giữa các màn hình của ứng dụng WaveBox. Toàn bộ giao diện được xây dựng "
         "bằng Flutter Widget trên nền Material 3, tổ chức theo kiến trúc MVVM "
         "(Model – ViewModel – View) kết hợp cấu trúc tổ chức theo tính năng "
         "(Feature-based). Mỗi màn hình chỉ đảm nhiệm hiển thị và điều phối tương tác, "
         "không gọi trực tiếp HTTP hay truy vấn cơ sở dữ liệu.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    # ---------------- 4.2.5.a So do dieu huong ----------------
    heading(doc, "a. Sơ đồ điều hướng màn hình", level=2)

    para(doc,
         "Ứng dụng sử dụng mô hình điều hướng phân cấp kết hợp thanh điều hướng dưới "
         "(Bottom Navigation Bar). Màn hình khởi động là HomeScreen, đóng vai trò "
         "trung tâm; các màn hình con được mở bằng Navigator.push với MaterialPageRoute "
         "và trả kết quả ngược lại qua Navigator.pop khi cần làm mới dữ liệu.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    heading(doc, "Sơ đồ cây điều hướng", level=3)

    ascii_box(doc, [
        "  [Khởi động ứng dụng]",
        "          |",
        "          v",
        "  +-----------------------------------------------------+",
        "  |              HomeScreen  (main.dart)                |",
        "  |   Container -> SafeArea -> IndexedStack             |",
        "  |   Thanh dưới: MiniPlayer + NavigationBar (4 tab)    |",
        "  +-----------------------------------------------------+",
        "     |            |             |              |",
        "     | tab 0      | tab 1       | tab 2        | tab 4",
        "     v            v             v              v",
        "  +---------+ +---------+ +------------+ +---------+",
        "  | KHAM    | |THƯ VIỆN | | PLAYLIST  | | CÁ NHÂN |",
        "  | PHÁ     | |(4 tab)  | |(push)     | |         |",
        "  +---------+ +---------+ +------------+ +---------+",
        "     |          |    |      |                |",
        "     |          |    |      |                +--> LoginScreen",
        "     |          |    |      |                      (đăng nhập /",
        "     |          |    |      |                       đăng ký /",
        "     |          |    |      |                       Google)",
        "     |          |    |      |",
        "     |          |    |      +--> PlaylistDetailScreen",
        "     |          |    |             (thêm / gỡ bài)",
        "     |          |    |",
        "     |          |    +--> SongDetailScreen",
        "     |          |          (tải về / xóa bản tải)",
        "     |          |",
        "     |          +--> ArtistDetailScreen",
        "     |          |    AlbumDetailScreen",
        "     |          |    FavoritesScreen",
        "     |          |    VideoScreen",
        "     |",
        "     +--> SearchScreen  (4 tab: Bài hát / Nghệ sĩ /",
        "     |                   Album / Đã lưu)",
        "     |",
        "     +--> PlayerScreen  (mở từ MiniPlayer hoặc khi",
        "         phát một bài) -- có danh sách chờ (queue)",
        "",
        "  ============================================================",
        "  Luồng phụ (không đi qua thanh điều hướng):",
        "    Media Notification (just_audio_background / audio_service)",
        "      --> điều khiển Phát / Tạm dừng / Bài trước / Bài sau",
        "      --> mở lại PlayerScreen từ MediaSession",
        "  ============================================================",
    ], caption="Sơ đồ điều hướng màn hình của ứng dụng WaveBox")

    heading(doc, "Bảng ánh xạ màn hình – Use Case – Tệp nguồn", level=3)

    table(doc,
          ["Màn hình", "Vai trò / chức năng chính", "Điều hướng đến từ", "Tệp nguồn"],
          [
              ["HomeScreen",
               "Màn hình gốc. 4 tab: Khám phá, Thư viện, Playlist, Cá nhân. "
               "Chứa header (lời chào theo giờ), ô tìm kiếm, chip thể loại, "
               "danh sách Thịnh hành, lưới Mới phát hành, MiniPlayer.",
               "Khởi động ứng dụng",
               "screens/home_screen.dart"],
              ["Khám phá (tab)",
               "Header + ô tìm kiếm + chip thể loại + danh sách ngang Thịnh hành + "
               "lưới 2 cột Mới phát hành. Tải catalog online theo giới hạn 6 giây.",
               "NavigationBar index 0",
               "home_screen.dart → _homeTab()"],
              ["Thư viện (tab)",
               "TabBar 4 tab: Bài hát máy, Đã tải, Nghệ sĩ, Album. "
               "Có FAB “Chọn file” để thêm nhạc thủ công.",
               "NavigationBar index 1",
               "home_screen.dart → _libraryTab()"],
              ["Cá nhân (tab)",
               "Thẻ hồ sơ người dùng, Sửa hồ sơ / Đăng xuất, Đồng bộ ngay, "
               "Khôi phục từ đám mây, Playlist của tôi, Nghe gần đây (10 gần nhất), "
               "Bài hát yêu thích, Nhạc đã tải.",
               "NavigationBar index 3",
               "home_screen.dart → _meTab()"],
              ["PlayerScreen",
               "Màn hình phát đầy đủ: ảnh bìa, SeekBar, âm lượng, Shuffle / Repeat, "
               "Sleep Timer, danh sách chờ. Hiển thị lỗi phát nếu file hỏng.",
               "MiniPlayer, mọi SongTile, header Album/Nghệ sĩ",
               "screens/player_screen.dart"],
              ["SearchScreen",
               "Tìm kiếm real-time. 4 tab kết quả: Bài hát, Nghệ sĩ, Album, Đã lưu "
               "(tra cứu SQLite songs_cache). Lọc theo thể loại.",
               "Ô tìm kiếm trên HomeScreen",
               "screens/search_screen.dart"],
              ["PlaylistsScreen",
               "Danh sách playlist. Tạo / đổi tên / xóa. Hiển thị nhãn "
               "“Chờ đồng bộ” khi isSynced = 0.",
               "NavigationBar index 2, menu Cá nhân",
               "screens/playlists_screen.dart"],
              ["PlaylistDetailScreen",
               "Chi tiết playlist: nút phát cả playlist, bottom sheet thêm bài, "
               "vuốt để xóa bài khỏi playlist.",
               "Chạm 1 playlist trong PlaylistsScreen",
               "playlists_screen.dart"],
              ["PlaylistCoverScreen",
               "Chụp và lưu ảnh bìa cho playlist: chọn nguồn ảnh, cắt / xoay / "
               "lọc, lưu vào trường coverUrl và đồng bộ lên cloud.",
               "Nút ảnh bìa trong PlaylistDetailScreen",
               "screens/playlists_screen.dart"],
              ["SongDetailScreen",
               "Chi tiết bài hát: nguồn, nghệ sĩ, album, thời lượng, dung lượng, "
               "trạng thái tải; nút Tải về máy / Xóa bản tải; thông tin tệp trên máy.",
               "Nút “Chi tiết” trên SongTile",
               "services/download_service.dart"],
              ["FavoritesScreen",
               "Danh sách bài yêu thích. Vuốt phải để bỏ thích.",
               "Menu “Bài hát yêu thích” ở tab Cá nhân",
               "screens/favorites_screen.dart"],
              ["ArtistDetailScreen",
               "Chi tiết nghệ sĩ: số album, số bài, nút phát tuyển tập, "
               "danh sách tác phẩm tiêu biểu.",
               "Chọn 1 nghệ sĩ ở tab Thư viện",
               "screens/catalog_detail.dart"],
              ["AlbumDetailScreen",
               "Chi tiết album: số bài, nút phát album, danh sách bài hát.",
               "Chọn 1 album ở tab Thư viện",
               "screens/catalog_detail.dart"],
              ["VideoScreen",
               "Phát video MP4 bằng video_player: chọn file từ máy hoặc mở video mẫu "
               "online. Có thanh tiến trình và nút phát/dừng.",
               "Chip “Video MP4” trên tab Khám phá",
               "screens/video_screen.dart"],
              ["LoginScreen",
               "Đăng nhập / đăng ký bằng email – mật khẩu, hoặc đăng nhập Google "
               "Sign-In (gửi idToken cho Backend xác minh).",
               "Nút tài khoản ở header, nút “Đăng nhập / Đăng ký” ở tab Cá nhân",
               "features/auth/view/login_screen.dart"],
          ],
          widths=[3.6, 6.6, 4.2, 3.4])

    heading(doc, "Cơ chế điều hướng và quản lý trạng thái", level=3)

    bullet(doc, "Màn hình gốc dùng IndexedStack giữ 4 tab trong cùng một cây widget. "
                "Thay đổi tab chỉ cập nhật chỉ số _nav, không dựng lại danh sách bài hát "
                "nên chuyển tab tức thời và giữ nguyên vị trí cuộn.",
           bold_prefix="Tab ngang: ")
    bullet(doc, "MiniPlayer nằm ngay trên NavigationBar, hiển thị khi có bài đang phát. "
                "Chạm vào MiniPlayer mở PlayerScreen. Khi rời PlayerScreen, widget "
                "PlayerController vẫn sống trong Provider nên nhạc tiếp tục phát nền.",
           bold_prefix="MiniPlayer: ")
    bullet(doc, "Nút Playlist trong thanh điều hướng không đổi tab mà push "
                "PlaylistsScreen, sau khi đóng quay lại HomeScreen gọi _refresh() để "
                "cập nhật lại trạng thái yêu thích và danh sách.",
           bold_prefix="Điều hướng bằng push: ")
    bullet(doc, "Sau khi tải về hoặc xóa bản tải, SongDetailScreen trả về chuỗi "
                "'downloaded' / 'deleted' qua Navigator.pop; HomeScreen kiểm tra kết quả "
                "để quét lại thư viện.",
           bold_prefix="Kết quả trả về: ")
    bullet(doc, "Thông báo Media trên thanh thông báo hệ thống (Foreground Service) cho "
                "phép điều khiển phát/tạm dừng/chuyển bài khi ứng dụng không mở; bấm vào "
                "thông báo sẽ mở lại PlayerScreen.",
           bold_prefix="Điều hướng từ ngoài ứng dụng: ")

    # ---------------- 4.2.5.b Cac giao dien chinh ----------------
    heading(doc, "b. Thiết kế các giao diện chính", level=2)

    para(doc,
         "Hệ thống giao diện WaveBox tuân theo một design system thống nhất khai báo "
         "trong core/theme/app_theme.dart, kết hợp bộ component dùng chung trong "
         "widgets/ui_kit.dart. Mọi màn hình kế thừa cùng một bộ quy tắc màu sắc, bo góc, "
         "khoảng cách và trạng thái tương tác.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    heading(doc, "Ngôn ngữ thiết kế (Design System)", level=3)

    table(doc,
          ["Yếu tố", "Đặc tả", "Áp dụng tại"],
          [
              ["Màu thương hiệu", "#7C3AED (tím) – gradient sang #EC4899 (hồng)",
               "AppTheme.seed, AppTheme.brandGradient, nút điều khiển chính"],
              ["Nền ứng dụng (tối)", "#0E0A1F", "Scaffold background, dải nền header/player"],
              ["Nền ứng dụng (sáng)", "#F6F3FF", "Scaffold background chế độ sáng"],
              ["Mặt thẻ (card)", "#1C1535 (tối) / #FFFFFF (sáng)",
               "AppTheme.softCard, thẻ bài hát, thẻ menu, thẻ chi tiết"],
              ["Bo góc", "12 / 16 / 20 / 24 px (rSm, rMd, rLg, rXl)",
               "Card, hộp thoại, bottom sheet, chip bo tròn 999"],
              ["Khoảng cách lưới", "8 – 12 – 16 – 20 – 24 px",
               "Padding lề màn hình, khoảng cách giữa các khối"],
              ["Chữ", "Tiêu đề w800 17–22 px; phụ đề 12–14 px; nhãn 11–13 px",
               "TextStyle trong ui_kit.dart và từng màn hình"],
              ["Chủ đề", "Material 3 (useMaterial3: true) + ColorScheme.fromSeed",
               "Toàn bộ ThemeData, hỗ trợ tự động sáng/tối"],
              ["Hiệu ứng", "InkRipple, BoxShadow mờ 18–22 px, GradientArt",
               "Lực chọn bài hát, nút nổi, artwork bìa nhạc"],
          ],
          widths=[3.6, 7.4, 6.8])

    heading(doc, "Bộ component dùng chung (widgets/ui_kit.dart)", level=3)

    table(doc,
          ["Component", "Chức năng", "Dùng ở màn hình"],
          [
              ["GradientArt", "Khối bo góc gradient tím–hồng chứa icon, dùng làm ảnh bìa "
                              "khi chưa có ảnh thật", "SongTile, thẻ playlist, header nghệ sĩ"],
              ["SourcePill", "Nhãn nhỏ tròn hiển thị nguồn: “Máy” / “Online”, kèm dấu "
                             "tick xanh khi đã tải về máy", "SongTile, thẻ bài hát, PlayerScreen"],
              ["SectionHeader", "Tiêu đề khối kèm phụ đề và nút “Xem tất cả”",
               "Tab Khám phá (Thịnh hành, Mới phát hành)"],
              ["EmptyState", "Trạng thái rỗng thống nhất: icon trong khối bo góc, tiêu đề, "
                             "mô tả và nút hành động tùy chọn",
               "Tất cả màn hình khi không có dữ liệu"],
              ["SongTile", "Dòng bài hát: số thứ tự, tên, nghệ sĩ • album, nhãn nguồn, "
                           "nút thích / chi tiết / xóa", "Thư viện, Tìm kiếm, Yêu thích, Playlist, Album"],
              ["GradientHeaderCard", "Thẻ đầu trang gradient dùng chung cho các màn hình "
                                     "chi tiết", "Chi tiết album, chi tiết nghệ sĩ, chi tiết playlist, Cá nhân"],
              ["MenuCard", "Dòng menu dạng card: icon trong ô bo góc, tiêu đề, mô tả, "
                           "mũi tên cuộn", "Tab Cá nhân"],
              ["DetailRow", "Hàng nhãn – giá trị dùng cho khối “Thông tin”",
               "SongDetailScreen"],
          ],
          widths=[3.8, 7.2, 6.8])

    heading(doc, "Giao diện HomeScreen – màn hình trung tâm", level=3)

    para(doc,
         "HomeScreen là màn hình gốc của ứng dụng. Nền sử dụng gradient dọc "
         "AppTheme.headerGradient ở chế độ tối và gradient tím nhạt (#EDE9FE → #F6F3FF) "
         "ở chế độ sáng. Phần thân đặt trong SafeArea và hiển thị qua IndexedStack "
         "theo chỉ số _nav.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    heading(doc, "Thanh đầu (header)", level=3)
    bullet(doc, "Logo GradientArt 48×48 kèm chữ “WAVEBOX” giãn cách 2px màu #A78BFA.")
    bullet(doc, "Lời chào thay đổi theo giờ: “Chào buổi sáng / trưa / chiều / tối”.")
    bullet(doc, "Ba nút hành động: tài khoản (mở LoginScreen), đổi giao diện sáng/tối, "
                "quét lại thư viện (gọi _refresh() để đồng bộ MediaStore).")

    heading(doc, "Thanh tìm kiếm và chip thể loại", level=3)
    bullet(doc, "Ô tìm kiếm dạng TextField bị vô hiệu hóa (enabled: false) với "
                "IgnorePointer; chạm vào sẽ push SearchScreen. Có icon kính lúp ở đầu "
                "và icon micro ở cuối.")
    bullet(doc, "Dải chip cuộn ngang gồm “Tất cả”, 6 thể loại mặc định "
                "(Pop, Ballad, Indie, EDM, Rock, Lo-Fi) lấy từ bảng genres trong SQLite, "
                "và chip “Video MP4” mở VideoScreen.")
    bullet(doc, "Chọn thể loại lọc trực tiếp danh sách hiển thị qua biến _genreFilter.")

    heading(doc, "Tab Khám phá", level=3)
    bullet(doc, "Khối “Thịnh hành”: danh sách ngang 6 thẻ bài hát (156×216 px) với "
                "ảnh gradient, huy hiệu thứ hạng, nút thả tim và nhãn nguồn.")
    bullet(doc, "Khối “Mới phát hành”: lưới 2 cột, ô cao 196 px, hiển thị tối đa 6 bài.")

    heading(doc, "Tab Thư viện", level=3)
    bullet(doc, "TabBar cuộn ngang gồm 4 tab: Bài hát máy, Đã tải, Nghệ sĩ, Album.")
    bullet(doc, "Tab “Bài hát máy” và “Đã tải” hiển thị danh sách SongTile kèm nút xóa "
                "bản tải; nguồn dữ liệu lấy từ songs_cache và bảng downloads.")
    bullet(doc, "Tab “Nghệ sĩ” và “Album” gom nhóm bài hát theo trường artist / album, "
                "hiển thị bằng MenuCard kèm số lượng bài; chạm để mở màn hình chi tiết.")
    bullet(doc, "FAB mở rộng “Chọn file” (chỉ hiện ở tab Thư viện) dùng file_picker "
                "để thêm mp3 / flac / wav / m4a / ogg thủ công.")

    heading(doc, "Tab Cá nhân", level=3)
    bullet(doc, "GradientHeaderCard hiển thị tên hiển thị, email và trạng thái "
                "“Đang online / Đang offline” lấy từ ConnectivityService.")
    bullet(doc, "Khi chưa đăng nhập: nút “Đăng nhập / Đăng ký”. Khi đã đăng nhập: "
                "cặp nút “Sửa hồ sơ” và “Đăng xuất”.")
    bullet(doc, "Các MenuCard chức năng: Đồng bộ ngay (gọi SyncService.syncNow()), "
                "Khôi phục từ đám mây (restoreFromCloud()), Playlist của tôi.")
    bullet(doc, "ExpansionTile “Nghe gần đây” hiển thị 10 bài gần nhất; vuốt phải để xóa "
                "từng mục; nút thùng rác xóa toàn bộ lịch sử.")
    bullet(doc, "MenuCard “Bài hát yêu thích” và “Nhạc đã tải” hiển thị số lượng "
                "theo thời gian thực.")

    heading(doc, "Giao diện PlayerScreen – trình phát", level=3)

    para(doc,
         "PlayerScreen là màn hình phát toàn màn hình, nền gradient playerGradient "
         "(#3B1D8F → #0E0A1F). Nội dung cuộn dọc trong SingleChildScrollView, "
         "tự làm mới mỗi 30 giây để cập nhật đồng hồ hẹn giờ.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    table(doc,
          ["Khu vực", "Nội dung hiển thị", "Tương tác"],
          [
              ["Thanh trên", "Nút thu gọn, tiêu đề “ĐANG PHÁT / Wavebox Player”, nút tắt/bật tiếng",
               "Nút tắt tiếng gọi PlayerController.toggleMute()"],
              ["Ảnh bìa", "Khối 300 px bo góc 28, có lớp phủ CircularProgressIndicator khi đang tải, "
                          "nhãn nguồn và nhãn định dạng (MP3/FLAC/… hoặc STREAM/LOCAL)",
               "Hiệu ứng Hero chuyển từ thẻ bài hát sang màn hình phát"],
              ["Thông tin bài", "Tiêu đề 22 px, dòng “nghệ sĩ • album”, dung lượng (MB)",
               "Không trực tiếp"],
              ["Thông báo lỗi", "Khung đỏ nhạt hiển thị thông báo khi file hỏng hoặc thiếu",
               "Tự chuyển bài tiếp theo sau 600 ms"],
              ["Thanh tiến trình", "Slider trình diễn, thời gian hiện tại / tổng thời lượng "
                                  "(định dạng mm:ss bằng hàm fmt)",
               "Kéo để tua, gọi PlayerController.seek()"],
              ["Âm lượng", "Slider âm lượng trong card bo góc, kẹp icon loa nhỏ / lớn",
               "Gọi setVolume()"],
              ["Cụm điều khiển", "Shuffle, Bài trước, Phát/Tạm dừng (nút gradient tròn), "
                                 "Bài sau, Repeat (biểu tượng repeat_one khi chế độ lặp một)",
               "Nút Shuffle/Repeat đổi màu khi đang bật"],
              ["Hẹn giờ ngủ", "Nút “Hẹn giờ ngủ” / “Còn N phút”, nút “Hủy hẹn giờ”, "
                              "dòng “Tự dừng lúc HH:mm”",
               "Hộp thoại chọn nhanh 15/30/45/60 phút hoặc nhập tùy chỉnh"],
              ["Danh sách chờ", "Danh sách các bài trong hàng đợi kèm số thứ tự; bài đang phát "
                               "được tô nền gradient",
               "Chạm 1 bài để nhảy thẳng tới bài đó"],
          ],
          widths=[3.0, 7.4, 7.4])

    heading(doc, "Giao diện SearchScreen – tìm kiếm", level=3)
    bullet(doc, "AppBar có TabBar cuộn ngang 4 tab kết quả: Bài hát, Nghệ sĩ, Album, Đã lưu.")
    bullet(doc, "Ô nhập liệu tự động lấy tiêu điện (autofocus), nút xóa hiện khi có "
                "nội dung; từ khóa được so khớp không phân biệt hoa thường trên "
                "title / artist / album.")
    bullet(doc, "Dải chip lọc thể loại nằm ngay dưới ô nhập, có chip “Tất cả thể loại”.")
    bullet(doc, "Tab “Đã lưu” tra cứu trực tiếp bảng songs_cache bằng câu truy vấn "
                "LIKE kết hợp điều kiện genreId, sắp xếp theo playCount giảm dần "
                "và tối đa 200 kết quả – cho phép tìm kiếm offline.")
    bullet(doc, "Khi không có kết quả: EmptyState kèm nút “Xóa lọc” để bỏ điều kiện thể loại.")

    heading(doc, "Giao diện quản lý Playlist", level=3)
    bullet(doc, "PlaylistsScreen: AppBar hiển thị số lượng playlist; FAB mở rộng "
                "“Playlist mới” mở hộp thoại nhập tên.")
    bullet(doc, "Mỗi playlist là một card bo góc 20 px: ảnh GradientArt 52×52, tên, "
                "ngày tạo và nhãn “Chờ đồng bộ” nếu chưa đồng bộ lên cloud; "
                "hai nút đổi tên và xóa ở cuối dòng.")
    bullet(doc, "PlaylistDetailScreen: GradientHeaderCard kèm nút phát cả playlist, "
                "FAB “Thêm bài” mở bottom sheet DraggableScrollableSheet (chiếm 85% "
                "chiều cao) liệt kê toàn bộ thư viện, bài đã thêm hiện dấu tick xanh.")
    bullet(doc, "Trong danh sách bài của playlist, vuốt phải để xóa (Dismissible với nền đỏ).")
    bullet(doc, "PlaylistCoverScreen: khung xem trước vuông 1:1 cho ảnh bìa; ba nguồn "
                "ảnh là chụp từ thư viện, tự động ghép từ artwork 4 bài hát đầu tiên "
                "hoặc dùng màu thương hiệu. Bộ chỉnh sửa gồm cắt, xoay, áp dụng bộ lọc "
                "và lưu ảnh, kèm thanh độ phóng. Ảnh sau khi lưu được ghi vào trường "
                "coverUrl của bảng playlists và đẩy lên cloud bằng "
                "PUT /api/playlists/{playlistId}.")

    heading(doc, "Giao diện xác thực (LoginScreen)", level=3)
    bullet(doc, "Bố cục căn giữa, chiều rộng tối đa 440 px để hiển thị tốt trên cả "
                "máy tính bảng lẫn điện thoại.")
    bullet(doc, "Logo GradientArt 76×76, tiêu đề “Chào mừng trở lại” hoặc “Tạo tài khoản” "
                "tùy chế độ, kèm mô tả ngắn về lợi ích đồng bộ.")
    bullet(doc, "Form gồm các trường Tên hiển thị (chỉ ở chế độ đăng ký), Email, Mật khẩu "
                "có nút ẩn/hiện. Nút chuyển đổi chế độ đặt ở góc trên bên phải.")
    bullet(doc, "Khối thông báo lỗi hiển thị nền đỏ nhạt với icon cảnh báo; "
                "nút chính bị vô hiệu hóa và đổi chữ “Đang xử lý...” khi đang gọi API.")
    bullet(doc, "Hai nút hành động: FilledButton (đăng nhập/đăng ký) và OutlinedButton.icon "
                "“Tiếp tục với Google”.")
    bullet(doc, "Ghi chú cuối màn hình: “Chưa chạy backend vẫn dùng được nhạc offline "
                "trên máy” – thể hiện nguyên tắc offline-first.")

    heading(doc, "Giao diện đăng ký tài khoản (chế độ đăng ký của LoginScreen)",
            level=3)
    bullet(doc, "Dùng chung một widget LoginScreen, chuyển qua lại bằng hàm "
                "toggleMode() của AuthViewModel; không có màn hình riêng.")
    bullet(doc, "Ở chế độ đăng ký: nút góc trên bên phải đổi thành “Đã có tài khoản? "
                "Đăng nhập”, tiêu đề đổi thành “Tạo tài khoản” và câu mô tả đổi sang "
                "“Đăng ký để đồng bộ playlist, yêu thích và lịch sử trên mọi thiết bị”.")
    bullet(doc, "Form có ba trường theo thứ tự: Tên hiển thị (icon người), Email "
                "(icon thư) và Mật khẩu (icon ổ khoá, có nút ẩn/hiện). Trường “Tên "
                "hiển thị” chỉ được dựng khi isRegisterMode = true.")
    bullet(doc, "Nút chính đổi nhãn thành “Đăng ký”; sau khi đăng ký thành công gọi "
                "POST /api/auth/register với body gồm email, password, displayName "
                "rồi Navigator.pop() quay lại HomeScreen.")
    bullet(doc, "Khối thông báo lỗi hiển thị nền đỏ nhạt khi email đã tồn tại hoặc "
                "mật khẩu ngắn hơn 6 ký tự; nút “Tiếp tục với Google” vẫn dùng chung "
                "luồng đăng nhập Google và không cần trường Tên hiển thị.")

    heading(doc, "Giao diện chế độ kết nối máy host (ConnectionSettingsScreen)",
            level=3)
    bullet(doc, "Màn hình được mở từ tab “Cá nhân” → “Chế độ kết nối máy host”; "
                "thay cho hộp thoại nhập địa chỉ server trước đây.")
    bullet(doc, "Ba chế độ chính tới cùng một máy host: LAN Tailscale (IP dải "
                "100.64.0.0/10 — dùng được ở mọi nơi), LAN cùng Wi-Fi (IP của "
                "adapter vật lý) và qua cáp USB (adb reverse tcp:8080 tcp:8080 "
                "rồi trỏ 127.0.0.1).")
    bullet(doc, "App tự dò máy host theo ba bước: quét /24 của Wi-Fi hiện tại "
                "(tìm host trả về /api/health), thử các địa chỉ cố định (127.0.0.1 "
                "qua USB, 10.0.2.2 cho emulator, cloud Render), rồi hỏi "
                "GET /api/network/interfaces để biết IP thật của host gồm cả "
                "IP Tailscale.")
    bullet(doc, "Mỗi đích hiển thị trạng thái probe bằng màu: xanh “Sẵn sàng” "
                "(phản hồi 200), đỏ “Không phản hồi”, xám “Chưa kiểm tra”. "
                "Nút “Thử kết nối” cho phép kiểm tra lại từng địa chỉ.")
    bullet(doc, "Nhóm đích được chia theo ConnectionKind: tailscale, lan, usb, "
                "emulator, cloud và manual (nhập tay).")
    bullet(doc, "Khi chọn xong, URL và loại chế độ được lưu vào SharedPreferences "
                "(server_url, connection_mode). Đổi sang server khác sẽ gọi "
                "GET /api/auth/me để kiểm tra token còn hợp lệ; token bị từ chối "
                "thì mới buộc đăng nhập lại (đổi IP LAN sang IP Tailscale của "
                "cùng server vẫn giữ được phiên).")
    bullet(doc, "GUI quản trị trên máy host (host_admin) có bộ chọn chế độ "
                "tương ứng: các chip “LAN Tailscale”, “LAN cùng Wi-Fi” và "
                "“Qua cáp USB” điền sẵn vào ô API Base; script start_host.ps1 "
                "hỗ trợ tham số -Usb để chạy sẵn adb reverse.")
    bullet(doc, "Backend bổ sung endpoint công khai GET /api/network/interfaces "
                "trả về danh sách IPv4 của host kèm phân loại tailscale / lan / "
                "other. Endpoint cho phép gọi trước khi đăng nhập vì đó là lúc "
                "người dùng đang chọn chế độ kết nối.")

    heading(doc, "Giao diện chi tiết bài hát (SongDetailScreen)", level=3)
    bullet(doc, "Ảnh bìa gradient 190 px kèm nhãn nguồn (Máy / Online) và nhãn định dạng "
                "file ở góc trên bên phải.")
    bullet(doc, "Khối “Thông tin” gồm các DetailRow: Nguồn, Nghệ sĩ, Album, Thời lượng, "
                "Dung lượng và Trạng thái tải.")
    bullet(doc, "Khối “Tệp trên thiết bị” hiển thị đường dẫn, định dạng và dung lượng "
                "thực tế, chỉ hiện với nhạc ngoại tuyến.")
    bullet(doc, "Nút hành động chính đổi nhãn theo trạng thái: “Tải về máy” (bài online) "
                "hoặc “Xóa bản tải” (bài đã tải), kèm thông báo giải phóng bộ nhớ.")

    heading(doc, "Quy tắc trạng thái và phản hồi người dùng", level=3)

    table(doc,
          ["Tình huống", "Phản hồi giao diện"],
          [
              ["Không có bài hát nào", "EmptyState với icon, tiêu đề và hướng dẫn cụ thể"],
              ["Đang tải dữ liệu lúc khởi động", "CircularProgressIndicator giữa màn hình"],
              ["Thao tác thành công", "SnackBar dạng floating (bo góc 14) kèm nội dung ngắn"],
              ["Đang xử lý thao tác dài", "Nút bị vô hiệu hóa, đổi nhãn “Đang xử lý...” / “Đang tải...”"],
              ["Lỗi phát nhạc", "Khung cảnh báo đỏ trên PlayerScreen + tự chuyển bài tiếp theo"],
              ["Mất kết nối mạng", "Tab Cá nhân hiển thị “Đang offline”; thao tác ghi vẫn "
                                  "thành công và được đẩy vào hàng đợi đồng bộ"],
              ["Xác nhận xóa", "AlertDialog nêu rõ đối tượng sẽ bị xóa và hậu quả, "
                              "kèm nút Hủy / Xóa"],
              ["Xóa bằng thao tác vuốt", "Nền đỏ kèm icon xóa/heart vỡ làm phản hồi thị giác"],
              ["Chế độ sáng / tối", "Chuyển ngay qua ThemeMode, giữ nguyên vị trí đang xem"],
          ],
          widths=[5.4, 12.4])

    heading(doc, "Khả năng tiếp cận và thích ứng", level=3)
    bullet(doc, "Mọi nút tương tác đều có tooltip tiếng Việt (Ví dụ: “Phát”, “Bài tiếp”, "
                "“Tải về máy”, “Quét lại thư viện”) để hỗ trợ trình đọc màn hình.")
    bullet(doc, "Văn bản dài trong ô bài hát và tiêu đề được cắt gọn bằng maxLines + "
                "TextOverflow.ellipsis thay vì làm vỡ bố cục.")
    bullet(doc, "Icon có nhãn ngữ nghĩa (biểu tượng tương phản cao) cho thao tác "
                "không thể dùng nhãn chữ.")
    bullet(doc, "Bố cục dựa trên CustomScrollView / Sliver nên tương thích với màn hình "
                "kích thước khác nhau; vùng an toàn được bọc bằng SafeArea.")
    bullet(doc, "Tổng giới hạn chiều ngang của LoginScreen là 440 px giúp form không bị "
                "giãn khó đọc trên màn hình rộng.")

    # ---------------- 4.2.5.c Wireframe ----------------
    build_wireframe_gallery(doc)

    # ---------------- 4.2.5.d Wireframe tối giản ----------------
    build_wireframe_gallery_mini(doc)


# ----------------------------------------------------------------------------
# 4.2.6 — THIET KE API VA GIAO TIEP DU LIEU
# ----------------------------------------------------------------------------
def build_section_426(doc):
    heading(doc, "4.2.6. Thiết kế API và giao tiếp dữ liệu", level=1)

    para(doc,
         "Phần này trình bày nguyên tắc thiết kế API, bảng đặc tả các endpoint và cấu "
         "trúc dữ liệu trao đổi JSON của ứng dụng WaveBox. Ứng dụng Flutter giao tiếp "
         "với Backend Java Spring Boot thông qua RESTful API trả về JSON, xác thực "
         "bằng JWT do Spring Security phát hành. Toàn bộ giao tiếp được gom gọn trong "
         "lớp ApiClient (core/network/api_client.dart).",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    # ---------------- 4.2.6.a Nguyen tac ----------------
    heading(doc, "a. Nguyên tắc thiết kế API", level=2)

    heading(doc, "Chuẩn RESTful và định danh tài nguyên", level=3)
    para(doc,
         "Mỗi endpoint chỉ thực hiện một tác vụ nghiệp vụ và trả về kết quả đầy đủ. "
         "Máy chủ không lưu phiên làm việc của người dùng; mọi yêu cầu đều tự chứa thông "
         "tin xác thực trong header. Điều này cho phép ứng dụng chạy trên nhiều thiết bị "
         "song song và mở rộng Backend theo chiều ngang.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)
    bullet(doc, "Danh từ số nhiều, dùng dấu gạch nối và chữ thường: /api/playlists, "
                "/api/songs, /api/favorites.")
    bullet(doc, "Đường dẫn con biểu thị quan hệ sở hữu: "
                "/api/playlists/{playlistId}/songs/{songId}.")
    bullet(doc, "Không đưa động từ hành động vào URI (không dùng /getSongs, /createPlaylist).")

    heading(doc, "Phân biệt phương thức theo ý nghĩa", level=3)
    bullet(doc, "GET – truy vấn, không làm thay đổi trạng thái; hỗ trợ tham số lọc, "
                "phân trang và sắp xếp.")
    bullet(doc, "POST – tạo mới tài nguyên con, hoặc gửi lệnh hành động không idempotent "
                "(đăng nhập, đồng bộ, ghi lịch sử).")
    bullet(doc, "PUT – cập nhật toàn bộ tài nguyên (đổi tên playlist, cập nhật hồ sơ).")
    bullet(doc, "DELETE – xóa tài nguyên; thao tác lặp lại vẫn cho kết quả tương đương "
                "(idempotent).")

    heading(doc, "Xác thực bằng JWT trên header Authorization", level=3)
    para(doc,
         "Sau khi đăng nhập thành công, Backend phát hành một JWT. Ứng dụng lưu token "
         "bằng SharedPreferences và tự động gắn vào mọi request kế tiếp qua header "
         "Authorization: Bearer <token>. Các endpoint không yêu cầu xác thực (đăng ký, "
         "đăng nhập, đăng nhập Google, lấy danh mục công khai) sẽ không có header này. "
         "Khi đăng xuất, token bị xóa khỏi SharedPreferences và header Authorization "
         "được gỡ khỏi ApiClient.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    heading(doc, "Định dạng thống nhất cho mọi phản hồi", level=3)
    para(doc,
         "Backend trả về JSON với mã trạng thái HTTP đúng ngữ nghĩa. Khi có lỗi, phản hồi "
         "luôn kèm trường message chứa thông điệp có thể hiển thị trực tiếp cho người dùng. "
         "Lớp ApiClient giải mã và ném ra Exception với nội dung message; AuthViewModel và "
         "SyncService bắt lỗi này để hiển thị hoặc đẩy vào hàng đợi đồng bộ.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    table(doc,
          ["Mã trạng thái", "Ý nghĩa", "Cách ứng dụng xử lý"],
          [
              ["200 OK", "Thao tác thành công, có dữ liệu trả về", "Giải mã JSON, cập nhật giao diện"],
              ["201 Created", "Tạo mới tài nguyên thành công", "Thêm bản ghi vào SQLite cục bộ"],
              ["204 No Content", "Thành công nhưng không có nội dung trả về",
               "ApiClient trả về null khi body rỗng"],
              ["400 Bad Request", "Dữ liệu đầu vào không hợp lệ", "Hiển thị message cho người dùng"],
              ["401 Unauthorized", "Thiếu token, token sai hoặc hết hạn",
               "Hiển thị thông báo yêu cầu đăng nhập lại"],
              ["403 Forbidden", "Đã xác thực nhưng không có quyền truy cập tài nguyên",
               "Thông báo không đủ quyền"],
              ["404 Not Found", "Không tìm thấy tài nguyên", "Thông báo dữ liệu không tồn tại"],
              ["409 Conflict", "Xung đột trạng thái (trùng email, trùng bài trong playlist)",
               "Hiển thị message do Backend cung cấp"],
              ["500 Internal Server Error", "Lỗi không mong muốn phía máy chủ",
               "Đưa thao tác vào hàng đợi đồng bộ để thử lại"],
              ["503 Service Unavailable", "Máy chủ tạm thời không phục vụ",
               "Tự động retry tối đa 5 lần"],
          ],
          widths=[4.6, 6.6, 6.6])

    heading(doc, "Thiết kế theo nguyên tắc Offline-first", level=3)
    para(doc,
         "Đây là nguyên tắc quan trọng nhất của hệ thống. Mọi thao tác ghi dữ liệu cá nhân "
         "(tạo/đổi tên/xóa playlist, thêm/gỡ bài, thả tim, ghi lịch sử, tải về máy) đều "
         "ghi vào SQLite cục bộ trước, sau đó đẩy một bản ghi vào bảng pending_sync để đồng "
         "bộ lên máy chủ. Nhờ vậy người dùng không bao giờ mất thao tác khi mất mạng.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    numbered(doc, "Ghi thay đổi vào SQLite cục bộ (nguồn sự thật khi offline).")
    numbered(doc, "Ghi 1 bản ghi vào bảng pending_sync với op, payload, status='pending', "
                  "retries=0.")
    numbered(doc, "Nếu đang có mạng, SyncService.syncNow() đọc tối đa 50 bản ghi "
                  "theo thứ tự createdAt tăng dần và đẩy lên API tương ứng với từng op.")
    numbered(doc, "Thành công → đổi status thành 'synced'. Thất bại → tăng retries; "
                  "khi retries đạt 5 thì chuyển status thành 'failed' và bỏ qua thao tác đó.")
    numbered(doc, "Timer chạy đồng bộ tự động mỗi 2 phút; người dùng có thể ép đồng bộ "
                  "ngay bằng nút “Đồng bộ ngay” ở tab Cá nhân.")

    heading(doc, "Phân trang, lọc và sắp xếp nhất quán", level=3)
    bullet(doc, "Danh sách nguồn cục bộ dùng các tham số phân trang chuẩn: page "
                "(bắt đầu từ 0), size (số phần tử mỗi trang), sort (trường sắp xếp) "
                "và order (asc | desc).")
    bullet(doc, "Danh sách nhạc trên máy được giới hạn 100 bản ghi mỗi lần tải để tránh "
                "treo giao diện khi thư viện rất lớn.")
    bullet(doc, "Tra cứu cục bộ trên bảng songs_cache có giới hạn 200 kết quả, sắp xếp "
                "theo playCount giảm dần rồi tới title tăng dần; có index trên các cột "
                "title, artist, album, genreId.")

    heading(doc, "Bảo mật và kiểm soát truy cập", level=3)
    bullet(doc, "Backend xác thực bằng Spring Security với bộ lọc JWT; ứng dụng chỉ giữ "
                "token, không lưu mật khẩu thô.")
    bullet(doc, "Mật khẩu được gửi qua kênh HTTPS ở môi trường thật; trong môi trường "
                "phát triển dùng HTTP nội bộ.")
    bullet(doc, "Đăng nhập Google không xử lý mật khẩu trong ứng dụng: app chỉ lấy idToken "
                "rồi gửi lên Backend để Backend xác minh rồi cấp JWT nội bộ.")
    bullet(doc, "Khi đăng xuất, token bị xóa khỏi SharedPreferences và header Authorization "
                "được gỡ khỏi ApiClient.")
    bullet(doc, "Tài nguyên cá nhân luôn gắn ownerId để Backend kiểm tra quyền sở hữu, "
                "ngăn một người dùng truy cập dữ liệu của người dùng khác.")

    heading(doc, "Xử lý lỗi và chịu lỗi", level=3)
    bullet(doc, "Lỗi mạng (SocketException, Connection refused) được AuthViewModel "
                "chuyển thành thông báo thân thiện chỉ đường dẫn Backend và giá trị baseUrl.")
    bullet(doc, "File nhạc hỏng hoặc thiếu metadata: PlayerController tự bỏ qua và chuyển "
                "bài tiếp theo sau 600 ms, đồng thời hiển thị cảnh báo trên PlayerScreen.")
    bullet(doc, "Không có nhạc trên máy: ứng dụng tự động nạp 3 bài mẫu trực tuyến "
                "(SoundHelix) để luôn có nội dung trình diễn.")

    heading(doc, "Kiểm thử và kiểm định API", level=3)
    bullet(doc, "Sử dụng Postman để kiểm thử từng endpoint kèm header Authorization.")
    bullet(doc, "Có bộ test tự động kiểm tra khởi tạo ứng dụng và mô hình Song "
                "(test/widget_test.dart), chạy bằng lệnh flutter test.")
    bullet(doc, "Chuẩn bị dữ liệu mẫu trên máy chủ (seed data) để tái lập các kịch bản "
                "đồng bộ đa thiết bị.")

    # ---------------- 4.2.6.b Bang dac ta API ----------------
    heading(doc, "b. Bảng đặc tả API", level=2)

    para(doc,
         "Bảng dưới đây liệt kê toàn bộ endpoint do ứng dụng WaveBox sử dụng. Backend "
         "được xây dựng bằng Java Spring Boot với tiền tố /api; cổng mặc định 8080. "
         "Địa chỉ baseUrl được cấu hình trong main.dart: dùng http://10.0.2.2:8080 khi "
         "chạy trên Android emulator, hoặc IP LAN của máy chủ khi chạy trên thiết bị thật. "
         "Trên thiết bị thật, người dùng chọn chế độ kết nối trong màn hình “Chế độ kết nối "
         "máy host” (LAN Tailscale / LAN cùng Wi-Fi / qua cáp USB / cloud); giá trị đã chọn "
         "được lưu vào SharedPreferences và khôi phục lại khi app khởi động.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    heading(doc, "Nhóm API xác thực và tài khoản", level=3)

    table(doc,
          ["Mã", "Phương thức", "Đường dẫn", "Xác thực", "Mô tả và tham số"],
          [
              ["API-AUTH-01", "POST", "/api/auth/register", "Không",
               "Đăng ký tài khoản mới. Body: email, password, displayName. "
               "Trả về token JWT cùng thông tin người dùng."],
              ["API-AUTH-02", "POST", "/api/auth/login", "Không",
               "Đăng nhập bằng email và mật khẩu. Body: email, password. "
               "Trả về token JWT và thông tin profile."],
              ["API-AUTH-03", "POST", "/api/auth/google", "Không",
               "Đăng nhập bằng Google Sign-In. Body: idToken. Backend xác minh token "
               "Google rồi phát hành JWT nội bộ."],
              ["API-AUTH-04", "PUT", "/api/auth/profile", "JWT",
               "Cập nhật hồ sơ người dùng. Body: displayName, photoUrl (tuỳ chọn). "
               "Được đồng bộ qua op UPDATE_PROFILE."],
              ["API-AUTH-05", "GET", "/api/auth/me", "JWT",
               "Lấy thông tin người dùng hiện tại từ token. Dùng để đồng bộ bảng users "
               "cục bộ và kiểm tra phiên đăng nhập còn hiệu lực."],
              ["API-AUTH-06", "POST", "/api/auth/logout", "JWT",
               "Đăng xuất. Backend vô hiệu hóa phiên/token; ứng dụng xóa token khỏi "
               "SharedPreferences."],
          ],
          widths=[2.8, 2.2, 4.2, 1.8, 6.8],
          align_center_cols=[0, 1, 3])

    heading(doc, "Nhóm API danh mục nhạc (catalog)", level=3)

    table(doc,
          ["Mã", "Phương thức", "Đường dẫn", "Xác thực", "Mô tả và tham số"],
          [
              ["API-SNG-01", "GET", "/api/songs", "Không",
               "Lấy danh sách bài hát trong catalog. Tham số: search, genre, artistId, "
               "albumId, page, size, sort, order. Trả về mảng JSON hoặc đối tượng có "
               "khoá content khi phân trang."],
              ["API-SNG-02", "GET", "/api/songs/{songId}", "Không",
               "Chi tiết một bài hát: tiêu đề, nghệ sĩ, album, thể loại, URL stream, "
               "thời lượng, dung lượng, số lượt phát."],
              ["API-SNG-03", "GET", "/api/artists", "Không",
               "Danh sách nghệ sĩ kèm ảnh đại diện và tiểu sử ngắn."],
              ["API-SNG-04", "GET", "/api/artists/{artistId}", "Không",
               "Chi tiết nghệ sĩ cùng danh sách album và tác phẩm tiêu biểu."],
              ["API-SNG-05", "GET", "/api/albums", "Không",
               "Danh sách album. Tham số lọc: artistId, releaseYear, page, size."],
              ["API-SNG-06", "GET", "/api/albums/{albumId}", "Không",
               "Chi tiết album kèm danh sách bài hát thuộc album."],
              ["API-SNG-07", "GET", "/api/genres", "Không",
               "Danh sách thể loại (Pop, Ballad, Indie, EDM, Rock, Lo-Fi). "
               "Ứng dụng nạp vào bảng genres cục bộ để lọc offline."],
              ["API-SNG-08", "GET", "/api/songs/trending", "Không",
               "Bài hát được phát nhiều nhất, sắp xếp theo playCount giảm dần. "
               "Nuôi khối “Thịnh hành” trên tab Khám phá."],
              ["API-SNG-09", "GET", "/api/songs/new-releases", "Không",
               "Bài hát mới phát hành, sắp xếp theo createdAt giảm dần. "
               "Nuôi lưới “Mới phát hành”."],
              ["API-SNG-10", "GET", "/api/search", "Không",
               "Tìm kiếm toàn văn trên server: q (từ khoá), type (song | artist | album)."],
          ],
          widths=[2.8, 2.2, 4.2, 1.8, 6.8],
          align_center_cols=[0, 1, 3])

    heading(doc, "Nhóm API Playlist, Yêu thích và Lịch sử", level=3)

    table(doc,
          ["Mã", "Phương thức", "Đường dẫn", "Xác thực", "Mô tả và tham số"],
          [
              ["API-PLY-01", "GET", "/api/playlists", "JWT",
               "Lấy danh sách playlist của người dùng đang đăng nhập, sắp xếp theo "
               "updatedAt giảm dần. Dùng cho khôi phục dữ liệu trên thiết bị mới."],
              ["API-PLY-02", "POST", "/api/playlists", "JWT",
               "Tạo playlist mới. Body: localId (khoá định danh cục bộ để đối soát), "
               "name. Trả về playlist đã tạo kèm uuid."],
              ["API-PLY-03", "GET", "/api/playlists/{playlistId}", "JWT",
               "Chi tiết một playlist kèm danh sách bài hát và ảnh bìa."],
              ["API-PLY-04", "PUT", "/api/playlists/{playlistId}", "JWT",
               "Cập nhật playlist (đổi tên, mô tả, ảnh bìa). Body: name. "
               "Tương ứng op RENAME_PLAYLIST."],
              ["API-PLY-05", "DELETE", "/api/playlists/{playlistId}", "JWT",
               "Xóa playlist và toàn bộ bài hát trong đó. Tương ứng op DELETE_PLAYLIST."],
              ["API-PLY-06", "POST", "/api/playlists/{playlistId}/songs", "JWT",
               "Thêm một bài hát vào playlist. Body: songId. "
               "Tương ứng op ADD_TO_PLAYLIST."],
              ["API-PLY-07", "DELETE", "/api/playlists/{playlistId}/songs/{songId}", "JWT",
               "Gỡ một bài hát khỏi playlist. Tương ứng op REMOVE_FROM_PLAYLIST."],
              ["API-FAV-01", "GET", "/api/favorites", "JWT",
               "Lấy danh sách bài hát yêu thích kèm snapshot tiêu đề, nghệ sĩ, album."],
              ["API-FAV-02", "POST", "/api/favorites", "JWT",
               "Thả tim hoặc bỏ thích. Body: songId, fav (1 = thích, 0 = bỏ thích). "
               "Tương ứng op TOGGLE_FAVORITE."],
              ["API-HIS-01", "GET", "/api/history", "JWT",
               "Lấy lịch sử nghe gần đây, giới hạn 100 bản ghi mới nhất."],
              ["API-HIS-02", "POST", "/api/history", "JWT",
               "Ghi lịch sử nghe hoặc xóa lịch sử. Body: op (PUSH_HISTORY | "
               "CLEAR_HISTORY), songId."],
          ],
          widths=[2.8, 2.2, 4.2, 1.8, 6.8],
          align_center_cols=[0, 1, 3])

    heading(doc, "Nhóm API mạng và chẩn đoán", level=3)

    table(doc,
          ["Mã", "Phương thức", "Đường dẫn", "Xác thực", "Mô tả và tham số"],
          [
              ["API-NET-01", "GET", "/api/network/interfaces", "Không",
               "Trả về danh sách IPv4 của máy host kèm phân loại (tailscale | lan | "
               "other), tên interface và cờ tailscale. Endpoint công khai vì app "
               "cần gọi được trước khi đăng nhập — đó là lúc người dùng đang chọn "
               "chế độ kết nối. Dùng cho màn hình ConnectionSettingsScreen và cho "
               "bộ chọn chế độ trong GUI quản trị."],
              ["API-NET-02", "GET", "/api/health", "Không",
               "Kiểm tra backend còn sống: status, framework, cloudStorage, "
               "totalUsers. Màn hình chế độ kết nối dùng endpoint này để dò máy "
               "host trong mạng nội bộ và kiểm tra từng địa chỉ."],
          ],
          widths=[2.8, 2.2, 4.2, 1.8, 6.8],
          align_center_cols=[0, 1, 3])

    heading(doc, "Nhóm API tải về và đồng bộ", level=3)

    table(doc,
          ["Mã", "Phương thức", "Đường dẫn", "Xác thực", "Mô tả và tham số"],
          [
              ["API-DWN-01", "GET", "/api/songs/{songId}/download", "JWT",
               "Trả về URL tải tệp nhạc (file thật hoặc URL có thời hạn) để ứng dụng "
               "ghi xuống bộ nhớ máy."],
              ["API-DWN-02", "POST", "/api/downloads", "JWT",
               "Ghi nhận thao tác tải về / xóa bản tải. Body: op (DOWNLOAD_SONG | "
               "DELETE_DOWNLOAD), songId."],
              ["API-SYN-01", "POST", "/api/sync", "JWT",
               "Endpoint đồng bộ tổng quát cho các op chưa có endpoint riêng. "
               "Body: op, payload. Xử lý theo lô, có thể trả về danh sách lỗi từng mục."],
              ["API-SYN-02", "GET", "/api/sync/changes?since={timestamp}", "JWT",
               "Lấy các thay đổi từ máy chủ kể từ một mốc thời gian, phục vụ đồng bộ "
               "giai thích (last-write-wins theo updatedAt)."],
              ["API-SYN-03", "GET", "/api/sync/status", "JWT",
               "Trạng thái đồng bộ của người dùng: lastSyncAt, số thao tác đang chờ, "
               "số thao tác lỗi."],
          ],
          widths=[2.8, 2.2, 4.2, 1.8, 6.8],
          align_center_cols=[0, 1, 3])

    para(doc,
         "Giá trị baseUrl được cấu hình trong main.dart: "
         "ApiClient(baseUrl: 'http://10.0.2.2:8080'). Địa chỉ 10.0.2.2 là địa chỉ đặc biệt "
         "của Android emulator trỏ về máy chủ. Khi chạy trên thiết bị thật phải đổi thành "
         "IP LAN của máy chủ, ví dụ http://192.168.1.10:8080.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    heading(doc, "Bảng ánh xạ op của hàng đợi đồng bộ sang endpoint", level=3)

    table(doc,
          ["Mã op trong pending_sync", "Phương thức", "Đường dẫn API", "Body gửi lên"],
          [
              ["CREATE_PLAYLIST", "POST", "/api/playlists", "{ localId, name }"],
              ["RENAME_PLAYLIST", "PUT", "/api/playlists/{playlistId}", "{ name }"],
              ["DELETE_PLAYLIST", "DELETE", "/api/playlists/{playlistId}", "—"],
              ["ADD_TO_PLAYLIST", "POST", "/api/playlists/{playlistId}/songs", "{ songId }"],
              ["REMOVE_FROM_PLAYLIST", "DELETE",
               "/api/playlists/{playlistId}/songs/{songId}", "—"],
              ["TOGGLE_FAVORITE", "POST", "/api/favorites", "{ songId, fav }"],
              ["PUSH_HISTORY", "POST", "/api/history", "{ op, songId }"],
              ["CLEAR_HISTORY", "POST", "/api/history", "{ op, songId }"],
              ["DOWNLOAD_SONG", "POST", "/api/downloads", "{ op, songId }"],
              ["DELETE_DOWNLOAD", "POST", "/api/downloads", "{ op, songId }"],
              ["UPDATE_PROFILE", "PUT", "/api/auth/profile", "{ displayName }"],
              ["(op chưa nhận diện)", "POST", "/api/sync", "{ op, payload }"],
          ],
          widths=[4.4, 2.2, 6.0, 5.2],
          align_center_cols=[1])

    # ---------------- 4.2.6.c Cau truc JSON ----------------
    heading(doc, "c. Cấu trúc dữ liệu trao đổi JSON", level=2)

    para(doc,
         "Phần này đặc tả cấu trúc JSON của các đối tượng dữ liệu chính được trao đổi "
         "giữa ứng dụng Flutter và Backend. Ứng dụng dùng package http kết hợp dart:convert "
         "để mã hoá và giải mã; mọi trường đều được ánh xạ trực tiếp với các lớp model "
         "trong thư mục models/ (Song, Playlist, Artist, Album, Genre, AppUser).",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    heading(doc, "Đối tượng Song – bài hát", level=3)

    code_block(doc,
               '{\n'
               '  "id": 1024,\n'
               '  "title": "Nắng Trong Mắt",\n'
               '  "artist": "Sơn Tùng M-TP",\n'
               '  "artistId": 42,\n'
               '  "album": "Hồng Trần - Những Ngày Mưa",\n'
               '  "albumId": 87,\n'
               '  "genreId": 1,\n'
               '  "streamUrl": "https://cdn.wavebox.app/audio/1024.mp3",\n'
               '  "coverUrl": "https://cdn.wavebox.app/covers/1024.jpg",\n'
               '  "durationMs": 245000,\n'
               '  "fileSize": 3905024,\n'
               '  "format": "mp3",\n'
               '  "playCount": 15230,\n'
               '  "isOnline": true,\n'
               '  "isDownloaded": false,\n'
               '  "updatedAt": 1735660800000\n'
               '}',
               caption="Cấu trúc JSON của đối tượng Song")

    table(doc,
          ["Trường", "Kiểu", "Bắt buộc", "Ý nghĩa và quy tắc"],
          [
              ["id", "số nguyên", "Có",
               "Định danh bài hát. Với nhạc trên máy là id của MediaStore; với nhạc online "
               "là khoá chính trong bảng songs."],
              ["title", "chuỗi", "Có", "Tên bài hát. Không để trống."],
              ["artist", "chuỗi", "Có",
               "Tên ca sĩ. Nếu backend trả về đối tượng artist lồng nhau, ứng dụng đọc "
               "artist.name."],
              ["artistId", "số nguyên", "Không", "Khoá ngoại tới bảng artists."],
              ["album", "chuỗi", "Có", "Tên album; đọc được từ album.title nếu lồng nhau."],
              ["albumId", "số nguyên", "Không", "Khoá ngoại tới bảng albums."],
              ["genreId", "số nguyên", "Không",
               "Khoá ngoại tới bảng genres; dùng để lọc theo thể loại (UC 2.4)."],
              ["streamUrl", "chuỗi", "Có (online)",
               "Đường dẫn stream. Có thể trả về dưới khoá url; ứng dụng chấp nhận cả hai "
               "tên khoá. Bắt buộc phải khác rỗng, nếu không bài hát bị loại khỏi danh sách."],
              ["coverUrl", "chuỗi", "Không", "URL ảnh bìa album/nghệ sĩ."],
              ["durationMs", "số nguyên", "Có", "Thời lượng tính bằng mili giây; mặc định 0."],
              ["fileSize", "số nguyên", "Không", "Dung lượng tệp tính bằng byte; mặc định 0."],
              ["format", "chuỗi", "Không",
               "Định dạng âm thanh: mp3, flac, wav, m4a, ogg. Mặc định mp3."],
              ["playCount", "số nguyên", "Không", "Số lượt phát; cơ sở xếp hạng Thịnh hành."],
              ["isOnline", "boolean", "Không",
               "true nếu là bài hát streaming, false nếu nằm trên máy. Mặc định false."],
              ["isDownloaded", "boolean", "Không", "true nếu đã có bản tải trên máy."],
              ["updatedAt", "số nguyên", "Không",
               "Dấu thời gian epoch mili giây; dùng để so sánh khi đồng bộ."],
          ],
          widths=[3.2, 2.6, 2.4, 9.6])

    heading(doc, "Đối tượng Playlist – danh sách phát", level=3)

    code_block(doc,
               '{\n'
               '  "id": 12,\n'
               '  "uuid": "b7f3c1a2-8d4e-4a6f-9c3b-5e1d2f7a4b8c",\n'
               '  "name": "Nhạc chill buổi tối",\n'
               '  "description": "Những bản nhạc nhẹ nhàng để thư giãn",\n'
               '  "coverUrl": "https://cdn.wavebox.app/covers/pl_12.jpg",\n'
               '  "ownerId": "1",\n'
               '  "songCount": 24,\n'
               '  "createdAt": "2026-01-15T08:30:00Z",\n'
               '  "updatedAt": "2026-02-20T14:05:00Z",\n'
               '  "isSynced": true\n'
               '}',
               caption="Cấu trúc JSON của đối tượng Playlist")

    table(doc,
          ["Trường", "Kiểu", "Bắt buộc", "Ý nghĩa và quy tắc"],
          [
              ["id", "số nguyên", "Có", "Khoá chính; ứng dụng dùng id cục bộ khi chưa đồng bộ."],
              ["uuid", "chuỗi", "Có",
               "Định danh duy nhất toàn cục, dùng làm khoá tài liệu trên Firestore "
               "và để đối soát giữa các thiết bị."],
              ["name", "chuỗi", "Có", "Tên playlist; không để trống."],
              ["description", "chuỗi", "Không", "Mô tả ngắn; mặc định chuỗi rỗng."],
              ["coverUrl", "chuỗi", "Không",
               "Ảnh bìa; nếu không có, ứng dụng ghép từ artwork 4 bài hát đầu tiên."],
              ["ownerId", "chuỗi", "Có",
               "Định danh chủ sở hữu (uid). Backend dùng trường này để kiểm tra quyền."],
              ["songCount", "số nguyên", "Không", "Số bài hát trong playlist; dùng cho hiển thị."],
              ["createdAt", "chuỗi ISO-8601", "Có", "Thời điểm tạo, định dạng chuẩn UTC."],
              ["updatedAt", "chuỗi ISO-8601", "Có",
               "Thời điểm cập nhật gần nhất. Trường này quyết định thắng/thua khi đồng bộ "
               "nhiều thiết bị theo cơ chế last-write-wins."],
              ["isSynced", "boolean", "Không",
               "false nghĩa là thao tác còn nằm trong hàng đợi đồng bộ; ứng dụng hiển thị "
               "nhãn “Chờ đồng bộ”."],
          ],
          widths=[3.2, 2.8, 2.4, 9.4])

    heading(doc, "Đối tượng User – tài khoản", level=3)

    code_block(doc,
               '{\n'
               '  "id": "1",\n'
               '  "email": "ban@example.com",\n'
               '  "displayName": "Minh Anh",\n'
               '  "photoUrl": "https://cdn.wavebox.app/avatars/1.jpg",\n'
               '  "provider": "email",\n'
               '  "lastSyncAt": 1735660800000\n'
               '}',
               caption="Cấu trúc JSON của đối tượng AppUser")

    table(doc,
          ["Trường", "Kiểu", "Bắt buộc", "Ý nghĩa và quy tắc"],
          [
              ["id", "chuỗi", "Có", "uid của người dùng; khoá chính trong bảng users cục bộ."],
              ["email", "chuỗi", "Có", "Địa chỉ email; duy nhất trên toàn hệ thống."],
              ["displayName", "chuỗi", "Không", "Tên hiển thị; có thể suy ra từ email khi đăng ký."],
              ["photoUrl", "chuỗi", "Không", "URL ảnh đại diện."],
              ["provider", "chuỗi", "Không", "Nguồn đăng nhập: email hoặc google."],
              ["lastSyncAt", "số nguyên", "Không",
               "Mốc đồng bộ gần nhất (epoch mili giây); dùng để biết có cần khôi phục lại "
               "dữ liệu hay không."],
          ],
          widths=[3.2, 2.8, 2.4, 9.4])

    heading(doc, "Đối tượng Catalog – nghệ sĩ, album, thể loại", level=3)

    code_block(doc,
               '{\n'
               '  "id": 42,\n'
               '  "name": "Sơn Tùng M-TP",\n'
               '  "coverUrl": "https://cdn.wavebox.app/artists/42.jpg",\n'
               '  "bio": "Ca sĩ nhạc pop trẻ Việt Nam..."\n'
               '}\n'
               '\n'
               '---\n'
               '\n'
               '{\n'
               '  "id": 87,\n'
               '  "title": "Hồng Trần - Những Ngày Mưa",\n'
               '  "artistId": 42,\n'
               '  "artistName": "Sơn Tùng M-TP",\n'
               '  "coverUrl": "https://cdn.wavebox.app/albums/87.jpg",\n'
               '  "releaseYear": 2021\n'
               '}\n'
               '\n'
               '---\n'
               '\n'
               '{\n'
               '  "id": 1,\n'
               '  "name": "Pop",\n'
               '  "coverUrl": "https://cdn.wavebox.app/genres/1.jpg"\n'
               '}',
               caption="Cấu trúc JSON của Artist, Album và Genre")

    heading(doc, "Cấu trúc phản hồi danh sách", level=3)

    para(doc,
         "Ứng dụng chấp nhận hai dạng phản hồi danh sách để tương thích với nhiều kiểu "
         "triển khai phía Backend: mảng JSON trực tiếp, hoặc đối tượng phân trang có "
         "khoá content. Cả hai đều được xử lý trong SongRepository.fetchOnlineSongs().",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    code_block(doc,
               '-- Dinh dang 1: mang truc tiep\n'
               '[\n'
               '  { "id": 1024, "title": "Nắng Trong Mắt", ... },\n'
               '  { "id": 1025, "title": "Có Đôi Khi", ... }\n'
               ']\n'
               '\n'
               '-- Dinh dang 2: co phan trang\n'
               '{\n'
               '  "content": [\n'
               '    { "id": 1024, "title": "Nắng Trong Mắt", ... }\n'
               '  ],\n'
               '  "page": 0,\n'
               '  "size": 20,\n'
               '  "totalElements": 248,\n'
               '  "totalPages": 13,\n'
               '  "last": false\n'
               '}',
               caption="Hai định dạng phản hồi danh sách được hỗ trợ")

    heading(doc, "Cấu trúc phản hồi lỗi", level=3)

    code_block(doc,
               '{\n'
               '  "status": 400,\n'
               '  "error": "Bad Request",\n'
               '  "message": "Email đã được sử dụng, vui lòng chọn email khác",\n'
               '  "path": "/api/auth/register",\n'
               '  "timestamp": "2026-02-20T14:05:00Z"\n'
               '}',
               caption="Cấu trúc phản hồi lỗi chuẩn của Backend")

    table(doc,
          ["Trường", "Kiểu", "Ý nghĩa"],
          [
              ["status", "số nguyên", "Mã trạng thái HTTP, lặp lại để tiện xử lý phía client."],
              ["error", "chuỗi", "Tên lỗi theo chuẩn HTTP, ví dụ Bad Request."],
              ["message", "chuỗi",
               "Thông điệp thân thiện bằng tiếng Việt. ApiClient đọc đúng trường này để "
               "ném ra Exception với nội dung hiển thị được; nếu thiếu thì dùng "
               "“HTTP <mã>”."],
              ["path", "chuỗi", "Đường dẫn endpoint phát sinh lỗi, hỗ trợ truy vết."],
              ["timestamp", "chuỗi ISO-8601", "Thời điểm ghi nhận lỗi."],
          ],
          widths=[3.4, 3.0, 11.4])

    heading(doc, "Cấu trúc bản ghi hàng đợi đồng bộ (pending_sync)", level=3)

    code_block(doc,
               '{\n'
               '  "id": 45,\n'
               '  "op": "ADD_TO_PLAYLIST",\n'
               '  "playlistId": 12,\n'
               '  "songId": 1024,\n'
               '  "fav": null,\n'
               '  "payload": null,\n'
               '  "status": "pending",\n'
               '  "retries": 0,\n'
               '  "createdAt": 1735660800000\n'
               '}',
               caption="Cấu trúc bản ghi trong bảng pending_sync của SQLite")

    table(doc,
          ["Trường", "Kiểu", "Ý nghĩa và quy tắc"],
          [
              ["id", "số nguyên", "Khoá chính tự tăng; dùng để cập nhật trạng thái bản ghi."],
              ["op", "chuỗi",
               "Loại thao tác; xác định endpoint và phương thức HTTP cần gọi. "
               "Danh sách op hợp lệ xem bảng ánh xạ ở mục 4.2.6.4."],
              ["playlistId", "số nguyên", "Id playlist liên quan; null với các op không gắn với playlist."],
              ["songId", "số nguyên", "Id bài hát liên quan."],
              ["fav", "số nguyên", "1 = thả tim, 0 = bỏ thích; chỉ dùng với op TOGGLE_FAVORITE."],
              ["payload", "chuỗi", "Dữ liệu phụ kiện, ví dụ tên playlist mới hoặc tên bài hát."],
              ["status", "chuỗi",
               "pending (đang chờ) | synced (đã đồng bộ) | failed (thất bại quá số lần thử)."],
              ["retries", "số nguyên",
               "Số lần đã thử lại; tối đa 5. Khi đạt giới hạn, bản ghi chuyển sang failed."],
              ["createdAt", "số nguyên", "Dấu thời gian tạo bản ghi; dùng để sắp xếp khi đẩy lên server."],
          ],
          widths=[3.2, 2.6, 12.0])

    heading(doc, "Quy ước ánh xạ trường JSON với cột SQLite", level=3)

    para(doc,
         "Để giữ tính nhất quán giữa dữ liệu nhận từ Backend và dữ liệu lưu cục bộ, "
         "ứng dụng dùng chung tên trường giữa JSON và các cột của bảng songs_cache, "
         "playlists, favorites và history. Bảng dưới đây liệt kê ánh xạ chính.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    table(doc,
          ["Trường JSON", "Cột SQLite", "Kiểu lưu trữ", "Ghi chú"],
          [
              ["id", "songId", "INTEGER", "Khoá chính; ở bảng favorites và history là khoá ngoại logic."],
              ["title", "songTitle", "TEXT", "Snapshot tiêu đề để hiển thị được khi file gốc đã xoá."],
              ["artist", "songArtist", "TEXT", "Snapshot tên nghệ sĩ."],
              ["album", "songAlbum", "TEXT", "Snapshot tên album."],
              ["streamUrl / data", "songData", "TEXT", "Snapshot đường dẫn stream hoặc tệp cục bộ."],
              ["durationMs", "songDuration", "INTEGER", "Thời lượng tính bằng mili giây."],
              ["coverUrl", "artUri", "TEXT", "URL ảnh bìa hoặc URI artwork cục bộ."],
              ["isOnline", "isOnline", "INTEGER 0/1", "Quy đổi boolean sang 0/1."],
              ["isDownloaded", "isDownloaded", "INTEGER 0/1", "Cờ đã tải về máy."],
              ["fileSize", "fileSize", "INTEGER", "Dung lượng tệp tính bằng byte."],
              ["format", "format", "TEXT", "Định dạng âm thanh."],
              ["playCount", "playCount", "INTEGER", "Số lượt phát, phục vụ xếp hạng."],
              ["updatedAt", "updatedAt", "INTEGER", "Epoch mili giây."],
              ["—", "ownerId", "TEXT", "uid chủ sở hữu, chỉ có ở dữ liệu cá nhân."],
              ["—", "likedAt / playedAt", "INTEGER", "Mốc thời gian thích / phát, phục vụ sắp xếp."],
              ["—", "isSynced", "INTEGER 0/1", "Cờ trạng thái đồng bộ cục bộ."],
          ],
          widths=[3.4, 3.6, 3.0, 7.8])

    heading(doc, "Quy trình đồng bộ một thao tác cá nhân", level=3)

    para(doc,
         "Tình huống: người dùng thả tim một bài hát khi đang offline, sau đó kết nối mạng.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)

    code_block(doc,
               '-- Buoc 1: ghi cuc bo (offline) --\n'
               'toggleFavorite(song, true)\n'
               '  -> INSERT INTO favorites (songId, songTitle, songArtist, songAlbum,\n'
               '                             songData, songDuration, likedAt, isSynced)\n'
               '  -> VALUES (1024, \'Nắng Trong Mắt\', ..., 245000, <now>, 0)\n'
               '\n'
               '-- Buoc 2: day vao hang doi --\n'
               'enqueueSync(\'TOGGLE_FAVORITE\', {songId: 1024, fav: 1, payload: \'Nắng Trong Mắt\'})\n'
               '  -> INSERT INTO pending_sync (op, songId, fav, payload, status, retries, createdAt)\n'
               '  -> VALUES (\'TOGGLE_FAVORITE\', 1024, 1, \'Nắng Trong Mắt\', \'pending\', 0, <now>)\n'
               '\n'
               '-- Buoc 3: co mang -> dong bo tu dong ( moi 2 phut) --\n'
               'GET /api/favorites  <-- Authorization: Bearer <jwt>\n'
               '\n'
               '-- Buoc 4: day thao tac cho server --\n'
               'POST /api/favorites\n'
               'Authorization: Bearer <jwt>\n'
               'Content-Type: application/json\n'
               '\n'
               '{ "songId": 1024, "fav": 1 }\n'
               '\n'
               '-- Buoc 5: thanh cong -> UPDATE pending_sync SET status = \'synced\' WHERE id = ?\n'
               '--         that bai -> UPDATE pending_sync SET retries = retries + 1\n'
               '--         vuot 5 lan -> UPDATE pending_sync SET status = \'failed\'',
               caption="Quy trình đồng bộ thao tác thả tim khi offline và khi có mạng")

    para(doc,
         "Nhờ thiết kế Offline-first, ứng dụng luôn phản hồi tức thì cho người dùng "
         "và trạng thái hiển thị trên giao diện không phụ thuộc vào việc có mạng hay "
         "không. Bản ghi hàng đợi lưu đủ thông tin để dựng lại lời gọi HTTP, nhờ vậy "
         "thao tác không bị mất kể cả khi người dùng tắt ứng dụng hoặc thay đổi thiết bị.",
         align=WD_ALIGN_PARAGRAPH.JUSTIFY)


# ----------------------------------------------------------------------------
# MAIN
# ----------------------------------------------------------------------------
def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    doc = Document()
    setup_document(doc)

    # Trang bia
    para(doc, "ĐỒ ÁN CÔNG NGHỆ PHẦN MỀM — NHÓM 17",
         size=13, bold=True, color=TEXT, align=WD_ALIGN_PARAGRAPH.CENTER,
         space_before=60, space_after=4)
    para(doc, "WAVEBOX", size=30, bold=True, color=TEXT,
         align=WD_ALIGN_PARAGRAPH.CENTER, space_after=4, line=1.1)
    para(doc, "Ứng dụng nghe nhạc Online + Offline (Flutter)",
         size=14, color=TEXT, align=WD_ALIGN_PARAGRAPH.CENTER,
         space_after=30, line=1.2)
    para(doc, "CHƯƠNG 4 — THIẾT KẾ HỆ THỐNG", size=13, bold=True, color=TEXT,
         align=WD_ALIGN_PARAGRAPH.CENTER, space_after=6)
    para(doc, "4.2.5. Thiết kế giao diện và điều hướng", size=12, bold=True,
         color=TEXT, align=WD_ALIGN_PARAGRAPH.CENTER, space_after=4)
    para(doc, "4.2.6. Thiết kế API và giao tiếp dữ liệu", size=12, bold=True,
         color=TEXT, align=WD_ALIGN_PARAGRAPH.CENTER, space_after=40)

    table(doc,
          ["Mục lục", "Nội dung"],
          [
              ["4.2.5", "Thiết kế giao diện và điều hướng"],
              ["a", "Sơ đồ điều hướng màn hình"],
              ["b", "Thiết kế các giao diện chính"],
              ["c", "Wireframe giao diện các màn hình chính"],
              ["d", "Wireframe tối giản (đơn sắc) của các màn hình chính"],
              ["4.2.6", "Thiết kế API và giao tiếp dữ liệu"],
              ["a", "Nguyên tắc thiết kế API"],
              ["b", "Bảng đặc tả API"],
              ["c", "Cấu trúc dữ liệu trao đổi JSON"],
          ],
          widths=[3.0, 14.8])

    doc.add_page_break()

    build_section_425(doc)
    doc.add_page_break()
    build_section_426(doc)

    targets = []
    try:
        doc.save(OUT_FILE)
        targets.append(OUT_FILE)
    except PermissionError:
        print("!! File goc dang mo trong Word, se ghi file thay the.")
    # Luon ghi them ban sao de ca hai ban deu co hinh wireframe
    try:
        doc.save(FALLBACK_FILE)
        targets.append(FALLBACK_FILE)
    except PermissionError:
        print("!! File thay the dang mo trong Word, bo qua.")
    for t in targets:
        print(f"Da tao file Word: {t}")
        print(f"Kich thuoc: {os.path.getsize(t):,} bytes")


if __name__ == "__main__":
    main()



