import sys, struct
f = sys.argv[1]
d = open(f,"rb").read()
off=433  # stsd content start(417)+4+4+... recompute below
stsd=417
cnt=struct.unpack(">I", d[stsd+8:stsd+12])[0]
print("entry count", cnt)
e=stsd+12
size=struct.unpack(">I", d[e:e+4])[0]
fmt=d[e+4:e+8].decode("latin1", "replace")
print("size",size,"format",repr(fmt))
p=e+8
print("hex:", d[e:e+size].hex())
print("reserved6", d[e+8:e+14].hex(), "dref", struct.unpack(">H",d[e+14:e+16])[0])
print("version", struct.unpack(">H", d[e+16:e+18])[0])
print("revision", struct.unpack(">H", d[e+18:e+20])[0])
print("vendor", struct.unpack(">I", d[e+20:e+24])[0])
print("channels", struct.unpack(">H", d[e+24:e+26])[0])
print("samplesize", struct.unpack(">H", d[e+26:e+28])[0])
print("compressionId", struct.unpack(">H", d[e+28:e+30])[0])
print("packetSize", struct.unpack(">H", d[e+30:e+32])[0])
print("samplerate", struct.unpack(">I", d[e+32:e+36])[0]/65536.0)
# esds
tail = d[e+36:e+size]
i = tail.find(b"esds")
print("esds idx", i, tail[i:i+40].hex() if i>=0 else "")
