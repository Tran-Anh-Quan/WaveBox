import sys, struct
f = sys.argv[1]
d = open(f,"rb").read()
# stsd @417 size 88 ; version/flags 4 + entrycount 4 = 8 -> entry at 425
off=425
size=struct.unpack(">I", d[off:off+4])[0]
fmt=d[off+4:off+8].decode("latin1")
print("entry size",size,"format",repr(fmt))
print(d[off+8:off+8+64].hex())
# mp4a fields: 6 reserved, 2 data_ref_index, 8 reserved(2x4), 2 channelcount, 2 samplesize, 2 pre_defined, 2 reserved, 4 samplerate
p=off+8
print("channels", struct.unpack(">H", d[p+16:p+18])[0], "samplesize", struct.unpack(">H", d[p+18:p+20])[0])
print("samplerate", struct.unpack(">I", d[p+24:p+28])[0]/65536.0)
print("codec fourcc:", fmt)
print("children bytes:", d[off+36:off+size].hex())
