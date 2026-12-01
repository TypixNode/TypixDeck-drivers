import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fvdump
def secs(p):
    d,m=fvdump.load(p); r={}
    for name,ft,ui,sz,ss in m:
        for t,s in ss:
            if t in("pe32","te"): r[ui or name]=s
    return d,r
a,b=sys.argv[1],sys.argv[2]
da,A=secs(a); db,B=secs(b)
def ranges(x,y):
    out=[];i=0;n=min(len(x),len(y))
    while i<n:
        if x[i]!=y[i]:
            j=i
            while j<n and (x[j]!=y[j] or (j+1<n and x[j+1]!=y[j+1])): j+=1
            out.append((i,j)); i=j
        i+=1
    return out
print("TF-A:", [(hex(i),da[i:j+1],db[i:j+1]) for i,j in ranges(da[:0x20000],db[:0x20000])])
for k in A:
    if k in B and A[k]!=B[k]:
        r=ranges(A[k],B[k]); tot=sum(j-i for i,j in r)
        print(k,"len",len(A[k]),len(B[k]),"ranges",len(r),"bytes",tot)
        if len(r)<=6:
            for i,j in r: print("   ",hex(i),A[k][max(0,i-8):j+8],"\n    ->",B[k][max(0,i-8):j+8])
