import sys, struct

def boxes(data, start, end, depth, path=""):
    off = start
    while off + 8 <= end:
        size = struct.unpack(">I", data[off:off+4])[0]
        typ = data[off+4:off+8].decode("latin1")
        hdr = 8
        if size == 1:
            size = struct.unpack(">Q", data[off+8:off+16])[0]
            hdr = 16
        elif size == 0:
            size = end - off
        print("  "*depth + f"{typ} size={size} @{off}")
        if typ in ("moov","trak","mdia","minf","stbl","udta","edts"):
            boxes(data, off+hdr, off+size, depth+1)
        if typ == "stsd":
            boxes(data, off+hdr, off+size, depth+1)
        if typ in ("mp4a","alac",".mp3"):
            p = off+hdr
            # AudioSampleEntry: 6 reserved + 2 dref + 8 reserved + 2 ch + 2 bits + 4 + 4 rate
            print("  "*(depth+1) + f"  entry={typ} payload_hdr={data[off+hdr:off+hdr+40].hex()}")
        off += size

f = sys.argv[1]
data = open(f,"rb").read()
boxes(data, 0, len(data), 0)
