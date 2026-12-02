#!/usr/bin/env python3
"""Chuyển codec ALAC (Apple Lossless) trong container MP4 sang AAC.

Vì sao cần:
    File .m4a trong thư viện thực tế là ALAC trong container MP4. Thiết bị
    Android không có decoder `audio/alac` (đã kiểm tra trên chính máy: danh sách
    codec chỉ có audio/mp4a-latm, audio/mpeg, audio/flac, audio/vorbis...). Vì
    vậy Media3 (ExoPlayer) nhận diện đúng codec nhưng không tìm thấy decoder,
    và fallback sang decoder MP3 -> phát ra im lặng mà không báo lỗi.

Cách sửa:
    Transcode sang AAC (audio/mp4a-latm) vẫn giữ container MP4, nên phần mở
    rộng tệp vẫn là .m4a và mọi client hiện tại không phải đổi gì.

Cách dùng:
    python tool/transcode_alac.py <thư mục hoặc tệp> [...]
    python tool/transcode_alac.py --dry-run <thư mục>
"""

import argparse
import os
import shutil
import subprocess
import sys
import tempfile

# imageio-ffmpeg cung cấp một binary ffmpeg đi kèm, không phụ thuộc ffmpeg cài
# trên máy. Ưu tiên biến môi trường WAVEBOX_FFMPEG nếu người dùng đã có ffmpeg.
DEFAULT_FFMPEG_CANDIDATES = [
    os.environ.get("WAVEBOX_FFMPEG"),
    "ffmpeg",
]


def find_ffmpeg() -> str:
    """Trả về đường dẫn tới binary ffmpeg dùng được."""
    for candidate in DEFAULT_FFMPEG_CANDIDATES:
        if not candidate:
            continue
        resolved = shutil.which(candidate) if os.sep not in candidate else (
            candidate if os.path.isfile(candidate) else None)
        if resolved:
            return resolved
    # Cuối cùng thử imageio_ffmpeg (bị cài kèm Python).
    try:
        import imageio_ffmpeg  # type: ignore

        path = imageio_ffmpeg.get_ffmpeg_exe()
        if path and os.path.isfile(path):
            return path
    except Exception:
        pass
    raise SystemExit(
        "Không tìm thấy ffmpeg. Cài imageio-ffmpeg (pip install imageio-ffmpeg) "
        "hoặc đặt WAVEBOX_FFMPEG trỏ tới binary ffmpeg."
    )


def probe_codec(ffmpeg: str, path: str) -> str:
    """Trả về tên codec audio của tệp (ví dụ 'alac', 'aac', 'mp3')."""
    proc = subprocess.run(
        [ffmpeg, "-hide_banner", "-i", path],
        capture_output=True,
        text=True,
        errors="replace",
    )
    for line in (proc.stderr or "").splitlines():
        if "Audio:" in line:
            after = line.split("Audio:", 1)[1]
            token = after.strip().split(" ")[0].split("(")[0].strip()
            return token.lower()
    return ""


def transcode_to_aac(ffmpeg: str, src: str, dst: str) -> None:
    """Transcode ALAC -> AAC, giữ container MP4 và metadata."""
    cmd = [
        ffmpeg, "-hide_banner", "-y",
        "-i", src,
        "-vn",                       # bỏ track video nếu có
        "-c:a", "aac",
        "-b:a", "192k",
        "-movflags", "+faststart",    # đặt moov atom lên đầu: phát nhanh qua HTTP
        "-map_metadata", "0",
        dst,
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, errors="replace")
    if proc.returncode != 0:
        tail = "\n".join((proc.stderr or "").splitlines()[-15:])
        raise RuntimeError(f"ffmpeg transcode thất bại:\n{tail}")


def iter_targets(paths):
    """Trả về danh sách tệp .m4a từ các đường dẫn được truyền vào."""
    for raw in paths:
        if os.path.isdir(raw):
            for root, _dirs, files in os.walk(raw):
                for name in sorted(files):
                    if name.lower().endswith(".m4a"):
                        yield os.path.join(root, name)
        elif os.path.isfile(raw) and raw.lower().endswith(".m4a"):
            yield raw


def main() -> int:
    parser = argparse.ArgumentParser(description="Transcode ALAC .m4a -> AAC .m4a")
    parser.add_argument("paths", nargs="+", help="thư mục hoặc tệp .m4a")
    parser.add_argument("--dry-run", action="store_true", help="chỉ báo cáo, không ghi tệp")
    args = parser.parse_args()

    ffmpeg = find_ffmpeg()
    print(f"ffmpeg: {ffmpeg}")

    targets = list(iter_targets(args.paths))
    if not targets:
        print("Không tìm thấy tệp .m4a nào.")
        return 0

    converted = skipped = failed = 0
    for path in targets:
        codec = probe_codec(ffmpeg, path)
        if codec not in ("alac", "alac (alac / 0x63616c61)"):
            skipped += 1
            print(f"[skip] {os.path.basename(path)}: codec={codec or 'không rõ'}")
            continue
        size_mb = os.path.getsize(path) / (1024 * 1024)
        if args.dry_run:
            print(f"[dry ] {os.path.basename(path)}: ALAC {size_mb:.1f} MB -> sẽ chuyển sang AAC")
            continue
        try:
            with tempfile.NamedTemporaryFile(
                suffix=".m4a", delete=False, dir=os.path.dirname(path)
            ) as tmp:
                tmp_path = tmp.name
            try:
                transcode_to_aac(ffmpeg, path, tmp_path)
                # Giữ nguyên tên gốc để các bản ghi DB/stream_url cũ vẫn trỏ đúng.
                os.replace(tmp_path, path)
            finally:
                if os.path.exists(tmp_path):
                    os.unlink(tmp_path)
            new_mb = os.path.getsize(path) / (1024 * 1024)
            print(
                f"[ok  ] {os.path.basename(path)}: ALAC {size_mb:.1f} MB -> AAC {new_mb:.1f} MB"
            )
            converted += 1
        except Exception as exc:  # noqa: BLE001 - báo lỗi từng tệp, không dừng cả lô
            failed += 1
            print(f"[fail] {os.path.basename(path)}: {exc}")

    print(f"\nTổng: chuyển {converted}, bỏ qua {skipped}, lỗi {failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
