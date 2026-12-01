#!/usr/bin/env python3
"""Variable-store history of an RPI_EFI.fd read back from PI5BOOT (FILE_NVRAM=FALSE: NV store at 0x1d0000).
usage: nvlog.py RPI_EFI.fd [...]
Prints every record in write order incl. deleted ones. MTC (monotonic counter high word) is rewritten
once per boot and the store is copied back to the SD file only when UEFI finds the FAT volume
(BDS ConnectAll, after the logo) or at ReadyToBoot: MTC +1 per boot that got that far; a boot that
leaves MTC unchanged died before that point. ConOut/ConIn device paths are decoded
(VenHw c5deae31-... = DisplayDxe GOP, VenHw d3987d4b-... = serial)."""
import sys,struct,uuid
NV=0x1d0000
def recs(d):
    o=NV+0x48+0x1c; end=NV+0xe000; out=[]
    while o+60<=end:
        sid,state,_,attr,mc=struct.unpack_from("<HBBIQ",d,o)
        if sid!=0x55AA: break
        ts=struct.unpack_from("<HBBBBBBIhBB",d,o+16)
        pk,ns,ds=struct.unpack_from("<III",d,o+32)
        name=d[o+60:o+60+ns].decode("utf-16-le","replace").rstrip("\0")
        data=d[o+60+ns:o+60+ns+ds]
        out.append((o-NV,state,name,data))
        o=(o+60+ns+ds+3)&~3
    return out,o-NV
def dp(b):
    o=0;out=[]
    while o+4<=len(b):
        t,s,l=b[o],b[o+1],struct.unpack_from("<H",b,o+2)[0]
        body=b[o+4:o+l]
        if t==0x7f: out.append("END" if s==0xff else "|"); 
        elif t==1 and s==4: out.append("VenHw(%s%s)"%(uuid.UUID(bytes_le=bytes(body[:16])),(","+body[16:].hex()) if len(body)>16 else ""))
        elif t==3 and s==10: out.append("VenMsg(%s)"%uuid.UUID(bytes_le=bytes(body[:16])))
        elif t==3 and s==14: out.append("Uart(%s)"%body.hex())
        elif t==1 and s==1: out.append("Pci(%s)"%body.hex())
        elif t==2 and s==1: out.append("Acpi(%s)"%body.hex())
        elif t==3 and s==15: out.append("USBClass(%s)"%body.hex())
        else: out.append("t%d/%d(%s)"%(t,s,body.hex()))
        if l<4: break
        o+=l
    return " ".join(out)

if __name__ == "__main__":
    for p in sys.argv[1:]:
        d=open(p,"rb").read(); r,endo=recs(d)
        print("==",p,"records",len(r),"end 0x%x"%endo)
        seq=[]
        for off,st,n,data in r:
            tag={0x3f:"live",0x3e:"live",0x3d:"del",0x3c:"del"}.get(st,"st%02x"%st)
            seq.append("%s=%d(%s)"%(n,struct.unpack_from("<I",data)[0],tag) if n=="MTC" else "%s(%s)"%(n,tag))
        print("  "+" ".join(seq))
        for off,st,n,data in r:
            if n in("ConOut","ConIn","ErrOut"): print("  %-7s %s %s"%(n,"live" if st in(0x3f,0x3e) else "del ",dp(data)))
