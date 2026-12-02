"""Sinh mot file MP3/AAC gia lap de test upload (co ID3 tags that)."""
import struct, sys, os

OUT = sys.argv[1] if len(sys.argv) > 1 else r"d:\WaveBox\_wb_test_song.mp3"

# --- Tao ID3v2.3 header voi TIT2/TPE1/TALB/TCON ---
def frame(fid, text):
    payload = b"\x00" + text.encode("utf-8") + b"\x00"
    return fid + struct.pack(">I", len(payload)) + b"\x00\x00" + payload

frames = (
    frame(b"TIT2", "Bai Test WaveBox")
    + frame(b"TPE1", "Ca Si Test")
    + frame(b"TALB", "Album Test")
    + frame(b"TCON", "Nhac Test")
)
padding = b"\x00" * 64
id3 = b"ID3" + bytes([3, 0, 0]) + bytes([0])
id3 += struct.pack(">I", len(frames) + len(padding))
id3 += frames + padding

# --- Du lieu audio: mot chuoi khung MP3 gia lap (giup co nguoi nghe/kiem thu) ---
# Khung MPEG1 Layer3, 128kbps, 44.1kHz -> kich thuoc khung 417 byte.
frame_size = 417
silence = b"\x00" * (frame_size - 4)
header = b"\xff\xfb\x90\x00"
audio = header + silence * 120

with open(OUT, "wb") as f:
    f.write(id3)
    f.write(audio)

print(f"{OUT}  {os.path.getsize(OUT)} bytes")
