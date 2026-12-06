import sys,zlib
def vlq(d,i):
    data=0;shift=1
    while True:
        x=d[i];i+=1
        data+=(x&0x7f)*shift
        if x&0x80: return data,i
        shift<<=7; data+=shift
def apply(src,p):
    assert p[:4]==b'BPS1'
    i=4
    ss,i=vlq(p,i); ts,i=vlq(p,i); ms,i=vlq(p,i); i+=ms
    assert len(src)==ss
    out=bytearray(ts); o=0; sr=0; tr=0
    end=len(p)-12
    while i<end:
        d,i=vlq(p,i); cmd=d&3; ln=(d>>2)+1
        if cmd==0: out[o:o+ln]=src[o:o+ln]; o+=ln
        elif cmd==1: out[o:o+ln]=p[i:i+ln]; i+=ln; o+=ln
        else:
            v,i=vlq(p,i); off=(-1 if v&1 else 1)*(v>>1)
            if cmd==2:
                sr+=off
                for k in range(ln): out[o]=src[sr]; o+=1; sr+=1
            else:
                tr+=off
                for k in range(ln): out[o]=out[tr]; o+=1; tr+=1
    sc,tc,pc=[int.from_bytes(p[end+4*k:end+4*k+4],'little') for k in range(3)]
    assert zlib.crc32(src)==sc and zlib.crc32(out)==tc and zlib.crc32(p[:-4])==pc
    return bytes(out)
if __name__=='__main__':
    s=open(sys.argv[1],'rb').read();p=open(sys.argv[2],'rb').read()
    open(sys.argv[3],'wb').write(apply(s,p))
