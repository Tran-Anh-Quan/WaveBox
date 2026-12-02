import sys, struct
f=sys.argv[1]
d=open(f,"rb").read()
stsd=417
cnt=struct.unpack(">I", d[stsd+8:stsd+12])[0]
e=stsd+12
size=struct.unpack(">I", d[e:e+4])[0]
fmt=d[e+4:e+8].decode("latin1")
print("count",cnt,"entry size",size,"format",repr(fmt))
p=e+8
print("dref",struct.unpack(">H",d[p+6:p+8])[0])
print("ver",struct.unpack(">H",d[p+8:p+10])[0],"rev",struct.unpack(">H",d[p+10:p+12])[0],"vendor",struct.unpack(">I",d[p+12:p+16])[0])
print("channels",struct.unpack(">H",d[p+16:p+18])[0])
print("samplesize",struct.unpack(">H",d[p+18:p+20])[0])
print("compId",struct.unpack(">H",d[p+20:p+22])[0],"pktSize",struct.unpack(">H",d[p+22:p+24])[0])
print("samplerate",struct.unpack(">I",d[p+24:p+28])[0]/65536.0)
sub=d[e+36:e+size]
off=0
while off+8<=len(sub):
    s=struct.unpack(">I",sub[off:off+4])[0]; t=sub[off+4:off+8].decode("latin1")
    print("  child box",t,"size",s)
    if t=="alac":
        b=sub[off+8:off+8+s]
        print("   bitDepth",b[9],"numChannels",b[13],"frameLength",struct.unpack(">I",b[4:8])[0],"avgBitRate",struct.unpack(">I",b[20:24])[0],"sampleRate",struct.unpack(">I",b[24:28])[0])
    off+=s
