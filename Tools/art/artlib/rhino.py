"""Reads the render meshes out of a Rhino .3dm file, as far as these models need it. Set RHINO_FILE in the environment
before importing it. B is a list of (index, bounds, [(vertices, normals, faces)...]), in metres with z up."""
import os
import struct, uuid, collections
D=open(os.environ['RHINO_FILE'],'rb').read()
def chunks(o,end):
    while o+8<=end:
        t,v=struct.unpack_from('<Ii',D,o)
        if t&0x80000000: yield t,o+8,o+8,v; o+=8
        else:
            if v<0 or o+8+v>end: print('  bad chunk',hex(t),v,'at',o,'end',end); return
            yield t,o+8,o+8+v,v; o+=8+v
N={0x10000014:'SETTINGS',0x10000013:'OBJECT_TABLE',0x10000012:'LIGHT',0x10000011:'LAYER',0x10000010:'MATERIAL'}
def tree(a,b,d=0,maxd=6):
    # after a brep's version byte, walk chunks
    for t,x,y,v in chunks(a,b):
        s=''
        if t==0x2fffb: s=str(uuid.UUID(bytes_le=D[x:x+16]))
        print('  '*d,hex(t),x,y-x,s, D[x:x+24].hex(' ') if t==0x40008000 or t==0x2fffc else '')
objs=[]
for t,a,b,v in chunks(32,len(D)):
    if t==0x10000013:
        for t2,a2,b2,v2 in chunks(a,b):
            if t2!=0x20008070: continue
            cls=dat=attr=None
            for t3,a3,b3,v3 in chunks(a2,b2):
                if t3==0x27ffa:
                    for t4,a4,b4,v4 in chunks(a3,b3):
                        if t4==0x2fffb: cls=str(uuid.UUID(bytes_le=D[a4:a4+16]))
                        if t4==0x2fffc: dat=(a4,b4)
                if t3==0x2008072: attr=(a3,b3)
            objs.append((cls,dat,attr))
import zlib, numpy as np
def readbuf(o):
    n,crc=struct.unpack_from('<II',D,o); o+=8
    if n==0: return b'',o-4
    m=D[o]; o+=1
    if m==0: return D[o:o+n],o+n
    t,v=struct.unpack_from('<Ii',D,o); assert t==0x40008000,hex(t)
    out=zlib.decompressobj().decompress(D[o+8:o+8+v]); assert len(out)==n,(len(out),n); return out,o+8+v
def mesh(a,b):
    ver=D[a]; vc,fc=struct.unpack_from('<ii',D,a+1); o=a+9+32+32+16
    vb=struct.unpack_from('<6f',D,o); o+=24+24+16
    return ver,vc,fc,o,vb
def readmesh(a,b):
    ver,vc,fc,o,vb=mesh(a,b); o+=4
    if D[o]==1:
        o+=1; t,v=struct.unpack_from('<Ii',D,o); o+=8+v
    else: o+=1
    for _ in range(4):
        f=D[o]; o+=1; assert f==0,f
    s=struct.unpack_from('<i',D,o)[0]; o+=4
    F=np.frombuffer(D,{1:'u1',2:'<u2',4:'<i4'}[s],fc*4,o).reshape(-1,4).astype(int); o+=fc*4*s
    v,o=readbuf(o); n,o=readbuf(o)
    V=np.frombuffer(v,'<f4').reshape(-1,3); Nn=np.frombuffer(n,'<f4').reshape(-1,3)
    lo,hi=np.array(vb[3:]),np.array(vb[:3]); assert len(V)==vc and np.allclose(V.min(0),np.minimum(lo,hi),atol=1e-4),(V.min(0),vb)
    return V,Nn,F
def brep(a,b):
    o=a+1; parts=[]
    for _ in range(8):
        t,v=struct.unpack_from('<Ii',D,o); parts.append(struct.unpack_from('<i',D,o+9)[0]); o+=8+v
    bb=struct.unpack_from('<6d',D,o); o+=48; t,v=struct.unpack_from('<Ii',D,o); p=o+8; nf=parts[-1]; out=[]
    for f in range(nf):
        fl=D[p]; p+=1
        if not fl: out.append(None); continue
        t2,v2=struct.unpack_from('<Ii',D,p)
        for t4,a4,b4,_ in chunks(p+8,p+8+v2):
            if t4==0x2fffc: out.append(readmesh(a4,b4))
        p+=8+v2
    return bb,out
B=[]
for i,(c,(a,b),at) in enumerate(objs):
    if not c.startswith('f06f'): continue
    bb,ms=brep(a,b); B.append((i,bb,ms))
