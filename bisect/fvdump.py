#!/usr/bin/env python3
"""Dump the FFS modules of an RPi5 RPI_EFI.fd (TF-A | FVMAIN_COMPACT(LZMA->FVMAIN) | NV).
usage: fvdump.py A.fd [B.fd ...]  -> per-module sha of each section payload; with 2+ files prints a diff table."""
import sys, lzma, hashlib, struct, uuid
LZMA_GUID = uuid.UUID("EE4E5898-3914-4259-9D6E-DC7BD79403CF")
def g(b): return str(uuid.UUID(bytes_le=bytes(b)))
def ffs_size(b,o):
    s=b[o+20]|(b[o+21]<<8)|(b[o+22]<<16)
    attr=b[o+19]
    if attr & 0x01 and s==0xFFFFFF: return struct.unpack_from("<Q",b,o+24)[0],32
    return s,24
def sections(b,lo,hi,out,depth=0):
    o=lo
    while o+4<=hi:
        sz=b[o]|(b[o+1]<<8)|(b[o+2]<<16); typ=b[o+3]; hdr=4
        if sz==0xFFFFFF: sz=struct.unpack_from("<I",b,o+4)[0]; hdr=8
        if sz<4: break
        body=b[o+hdr:o+sz]
        if typ==0x02:  # GUID defined
            sg=uuid.UUID(bytes_le=bytes(body[0:16])); doff,attr=struct.unpack_from("<HH",body,16)
            data=b[o+doff:o+sz]
            if sg==LZMA_GUID:
                dec=lzma.decompress(data,format=lzma.FORMAT_ALONE)
                sections(dec,0,len(dec),out,depth+1)
            else: out.append(("guid:"+str(sg),data))
        elif typ==0x17:  # FV image
            fv(body,MODS); out.append(("fv",b""))
        elif typ==0x15:  # UI
            out.append(("ui",body))
        else:
            out.append(({0x10:"pe32",0x11:"pic",0x12:"te",0x13:"depex",0x14:"ver",0x19:"raw",0x1b:"pei_depex",0x18:"fwtype"}.get(typ,"t%02x"%typ),body))
        o=(o+sz+3)&~3
def fv(b,out_mods):
    assert b[40:44]==b"_FVH", "no FVH"
    flen=struct.unpack_from("<Q",b,32)[0]; hlen=struct.unpack_from("<H",b,48)[0]
    ext=struct.unpack_from("<H",b,52)[0]
    o=hlen
    if ext:
        esz=struct.unpack_from("<I",b,ext+16)[0]; o=(ext+esz+7)&~7
    while o+24<=min(flen,len(b)):
        if b[o:o+16]==b"\xff"*16: break
        name=g(b[o:o+16]); ftype=b[o+18]; sz,hdr=ffs_size(b,o)
        if sz<24 or sz==0xFFFFFF: break
        secs=[]
        if ftype not in (0xf0,0x01):  # pad, raw
            sections(b,o+hdr,o+sz,secs)
        else: secs.append(("rawfile",b[o+hdr:o+sz]))
        ui=[s for t,s in secs if t=="ui"]
        uiname=ui[0].decode("utf-16-le").rstrip("\0") if ui else ""
        out_mods.append((name,ftype,uiname,sz,secs))
        o=(o+sz+7)&~7
def load(p):
    d=open(p,"rb").read()
    global MODS
    MODS=[]
    fv(d[0x20000:0x1d0000],MODS)
    return d,MODS
def flat(mods):
    r={}
    for name,ft,ui,sz,secs in mods:
        if ft==0x0b or any(t=="fv" for t,_ in secs): pass
        key=(ui or name)
        if key in r: key=key+"#"+name[:8]
        r[key]=(name,ft,sz,{t:hashlib.sha256(s).hexdigest()[:10]+"/%d"%len(s) for t,s in secs if t not in("ui","ver","fv")})
    return r
if __name__=="__main__":
    imgs=[(p,flat(load(p)[1])) for p in sys.argv[1:]]
    keys=[]
    for _,m in imgs:
        for k in m:
            if k not in keys: keys.append(k)
    print("modules:", [len(m) for _,m in imgs])
    for k in keys:
        vals=[m.get(k) for _,m in imgs]
        sig=[None if v is None else (v[1],tuple(sorted(v[3].items()))) for v in vals]
        same=all(s==sig[0] for s in sig)
        if len(imgs)==1 or not same:
            print(("SAME " if same else "DIFF ")+k)
            for (p,_),v in zip(imgs,vals):
                print("    %-40s %s"%(p.split("/")[-1], "absent" if v is None else "size %d %s"%(v[2],v[3])))
