import sys
f=sys.argv[1]
d=open(f,"rb").read()
def dump(o,n,label):
    print(label, o)
    for i in range(o,min(o+n,len(d)),16):
        chunk=d[i:i+16]
        print(" %08x "%i + " ".join("%02X"%c for c in chunk) + "  " + "".join(chr(c) if 32<=c<127 else "." for c in chunk))
dump(405,140,"stsd region")
