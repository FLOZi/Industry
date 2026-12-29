"""Adds a marker peg, as a piece of its own, to the post and gate models, and the cloth for its rag to their textures.
Run it straight after post_model.py, post_texture.py, gate_model.py and gate_texture.py: it changes what they wrote.
Then it makes the normals."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import struct, numpy as np
from PIL import Image
exec(open(ART_DIR+'fields/gate_model.py').read().split("W=1.6")[0])
R=ART_OUT
def cloth(name):
    p=f'{R}UnitTextures/{name}.png'; a=np.asarray(Image.open(p)).copy(); rng=np.random.default_rng(2)
    for x0,c in ((190,(214,206,186)),(246,(168,52,38))):
        n=rng.normal(0,1,(48,48)); weave=(np.add.outer(np.arange(48)%2,np.arange(48)%2)-1)*5; fold=np.sin(np.arange(48)/48*9+1)*13
        for k in range(3): a[440:488,x0:x0+48,k]=np.clip(c[k]+n*4+weave+fold[None],0,255)
        a[440:488,x0:x0+48,3]=0
    Image.fromarray(a).save(p)
def peg(vs,ragx):   # vs: height of the texture
    m=Mesh(); h=.42; top=7.2; U=lambda i,t:(.02+i*.05+t*.04); v=lambda y:(20+(top-y)*24)/vs
    c=[(-h,h),(h,h),(h,-h),(-h,-h)]
    for i in range(4):
        (ax,az),(bx,bz)=c[i],c[(i+1)%4]; o=((ax+bx)/2,0,(az+bz)/2)
        m.poly([(ax,-2.5,az),(bx,-2.5,bz),(bx,top,bz),(ax,top,az)],[(U(i,0),v(-2.5)),(U(i,1),v(-2.5)),(U(i,1),v(top)),(U(i,0),v(top))],o)
        m.poly([(ax,top,az),(bx,top,bz),(0,top+.45,0)],[(U(i,0),v(top)),(U(i,1),v(top)),(U(i,.5),v(top+.45))],(o[0],1,o[2]))
    # the rag: tied near the top and hanging out to one side, seen from both
    q=[(.3,6.9,.1),(3.3,6.3,.5),(3.0,4.1,.2),(.3,4.7,-.1)]; t=[(0,0),(1,0),(1,1),(0,1)]
    uv=[((ragx+3+a*42)/512,(443+b*42)/vs) for a,b in t]
    for tri in ((0,1,2),(0,2,3)):
        for s in (1,-1): m.poly([q[i] for i in tri],[uv[i] for i in tri],(0,0,s))
    return m
def read(d):
    s=lambda o:d[o:d.index(b'\0',o)]; h=struct.unpack('<i5f4i',d[12:52])
    def pc(o):
        q=struct.unpack('<10i3f',d[o:o+52]); return [s(q[0]),d[q[4]:q[4]+32*q[3]],d[q[8]:q[8]+4*q[7]],q[10:],[pc(struct.unpack('<i',d[q[2]+4*k:q[2]+4*k+4])[0]) for k in range(q[1])]]
    return h[1:6],pc(h[6]),s(h[8]),s(h[9])
def write(f,H,root,t1,t2):
    b=bytearray(52)
    def put(x): o=len(b); b.extend(x); return o
    def pc(p):
        o=put(bytes(52)); n=put(p[0]+b'\0'); b.extend(bytes(-len(b)%4)); v=put(p[1]); i=put(p[2]); k=[pc(c) for c in p[4]]; ch=put(struct.pack(f'<{len(k)}i',*k)) if k else 0
        b[o:o+52]=struct.pack('<10i3f',n,len(k),ch,len(p[1])//32,v,0,0,len(p[2])//4,i,0,*p[3]); return o
    r=pc(root); a=put(t1+b'\0'); c=put(t2+b'\0'); b[:52]=struct.pack('<12si5f4i',b'Spring unit\0',0,*H,r,0,a,c); open(f,'wb').write(b)
for name,vs,rag in (('field_post',512,190),('field_gate',1024,246)):
    cloth(name); H,root,t1,t2=read(open(ART_OBJ+name+'.s3o','rb').read()); m=peg(vs,rag); V=np.array(m.V,'<f4'); I=np.array(m.I,'<i4')
    root[4].append([b'peg',V.tobytes(),I.tobytes(),(0.,0.,0.),[]]); out=R+f'Objects3d/Building/{name}.s3o'; write(out,H,root,t1,t2)
    H2,r2,a,b=read(open(out,'rb').read()); assert (H2,a,b)==(H,t1,t2) and r2==root; print(name,[c[0] for c in r2[4]],m.tris())

import material
for n in('field_gate','field_post'): material.make(n,[(0,0,*Image.open(ART_TEX+n+'.png').size,.8,228,0)])
