import sys, struct
f=sys.argv[1]
d=open(f,"rb").read()
stsd=417
print("stsd bytes:", d[stsd:stsd+16].hex())
e=stsd+8
size=struct.unpack(">I", d[e:e+4])[0]
fmt=d[e+4:e+8]
print("entry size",size,"fmt",fmt)
p=e+8
print("reserved6",d[e+8:e+14].hex())
print("dref",struct.unpack(">H",d[e+14:e+16])[0])
print("ver",struct.unpack(">H",d[e+16:e+18])[0],"rev",struct.unpack(">H",d[e+18:e+20])[0],"vendor",struct.unpack(">I",d[e+20:e+24])[0])
print("channels",struct.unpack(">H",d[e+24:e+26])[0])
print("samplesize",struct.unpack(">H",d[e+26:e+28])[0])
print("compId",struct.unpack(">H",d[e+28:e+30])[0],"pktSize",struct.unpack(">H",d[e+30:e+32])[0])
print("samplerate",struct.unpack(">I",d[e+32:e+36])[0]/65536.0)
print("child boxes:", d[e+36:e+size].hex())
# parse alac box inside
sub=d[e+36:e+size]
off=0
while off+8<=len(sub):
    s=struct.unpack(">I",sub[off:off+4])[0]; t=sub[off+4:off+8].decode("latin1")
    print("  box",t,"size",s)
    if t=="alac":
        b=sub[off+8:off+8+s]
        print("   version/flags", b[0:4].hex())
        # ALACSpecificConfig
        print("   frameLength",struct.unpack(">I",b[4:8])[0])
        print("   compatibleVersion",b[8])
        print("   bitDepth",b[9],"pb",b[10],"mb",b[11],"kb",b[12])
        print("   numChannels",b[13])
        print("   maxRun",struct.unpack(">H",b[14:16])[0])
        print("   maxFrameBytes",struct.unpack(">I",b[16:20])[0])
        print("   avgBitRate",struct.unpack(">I",b[20:24])[0])
        print("   sampleRate",struct.unpack(">I",b[24:28])[0])
    off+=s
