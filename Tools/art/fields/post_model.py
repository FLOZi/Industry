import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import struct, numpy as np
W=1.6; C=.42                                    # half width, corner cut
base=np.array([[-W+C,W],[W-C,W],[W,W-C],[W,-W+C],[W-C,-W],[-W+C,-W],[-W,-W+C],[-W,W-C]]) # x,z from front left, clockwise seen from below
# u of each corner: faces centred at 128 (front), 0/512 back ... in proportion to length
seg=np.linalg.norm(np.roll(base,-1,0)-base,axis=1); per=seg.sum(); u0=np.r_[0,np.cumsum(seg)]/per
u0=u0-seg[0]/2/per+.25                          # front face centre at u=.25
rng=np.random.default_rng(3)
rings=[(-4.0,1.13,0,0),(0.7,1.05,.02,0),(5.2,.97,.10,-.05),(9.4,1.0,-.04,.05),(12.3,.93,-.12,.02)]
rimdy=np.array([.0,.35,.15,-.45,-.35,.05,.2,.05])  # an uneven, weathered top
P=[]
for k,(y,s,ox,oz) in enumerate(rings):
    r=base*s+[ox,oz]+(rng.normal(0,.055,(8,2)) if 0<k else 0); yy=np.full(8,y)+(rimdy if k==4 else 0)
    if k==4: r[2]*=.90; r[5]*=.93
    P.append(np.c_[r[:,0],yy,r[:,1]])
P=np.array(P); V=[];I=[]
def add(p,n,uv): V.append((*p,*n,*uv)); return len(V)-1
def nrm(a,b,c): return np.cross(b-a,c-a)
R=len(rings); N=np.zeros_like(P); F=[]
for k in range(R-1):
    for i in range(8):
        j=(i+1)%8; a,b,c,d=(k,i),(k,j),(k+1,j),(k+1,i)
        for t in ((a,b,c),(a,c,d)):
            n=nrm(*[P[q] for q in t]); F.append((t,i))
            # corner cuts are thin, so weighting by area leaves the broad faces looking flat
            for q in t: N[q]+=n
N/=np.linalg.norm(N,axis=2,keepdims=True)
vid={}
for k in range(R):
    for i in range(9):
        q=P[k,i%8]; vid[k,i]=add(q,N[k,i%8],(u0[i],np.clip((13.2-q[1])/17.2,.002,.998)*416/512))
for k in range(R-1):
    for i in range(8):
        I+=[vid[k,i],vid[k,i+1],vid[k+1,i+1],vid[k,i],vid[k+1,i+1],vid[k+1,i]]
# top: a low off-centre peak
peak=np.array([-.35,12.85,.2]); rim=P[-1]
cu=lambda p:((44+p[0]/1.75*40)/512,(424+44-p[2]/1.75*40)/512)
fn=[nrm(rim[i],rim[(i+1)%8],peak) for i in range(8)]
pi=add(peak,sum(fn)/np.linalg.norm(sum(fn)),cu(peak)); ri=[]
for i in range(8):
    n=fn[i]/np.linalg.norm(fn[i])+fn[i-1]/np.linalg.norm(fn[i-1]); ri.append(add(rim[i],n/np.linalg.norm(n),cu(rim[i])))
for i in range(8): I+=[ri[i],ri[(i+1)%8],pi]
# rusty bolt on the front, a hexagon standing a little proud
bc=np.array([-.22,9.7,1.52]); rad=.36
ang=np.arange(6)*np.pi/3+.2; o=np.c_[np.cos(ang),np.sin(ang),np.zeros(6)]
buv=lambda q:((136+q[0]*26)/512,(464-q[1]*26)/512)
back=[add(bc+o[i]*rad*1.12,o[i],buv(o[i])) for i in range(6)]
side=[add(bc+o[i]*rad+[0,0,.36],(o[i]*.8+[0,0,.6]),buv(o[i]*.8)) for i in range(6)]
for i in range(6): j=(i+1)%6; I+=[back[i],back[j],side[j],back[i],side[j],side[i]]
for i in range(1,5): I+=[side[0],side[i],side[i+1]]
V=np.array(V,np.float32); I=np.array(I); T=I.reshape(-1,3)
for t in T:   # every triangle must face the way its normals point, as in the existing models
    a,b,c=V[t,:3]; assert np.dot(np.cross(b-a,c-a),V[t,3:6].sum(0))>0,t
assert len(T)<=100
# write: header, one piece, vertices, indices, strings
hdr=52; pc=hdr+52; vo=pc; io=vo+32*len(V); so=io+4*len(I)
s=b'base\0'+b'field_post.png\0'+b'field_post2.png\0'
buf=struct.pack('<12si5f4i',b'Spring unit\0',0,8.0,13.0,0.0,6.5,0.0,hdr,0,so+5,so+20)
buf+=struct.pack('<10i3f',so,0,0,len(V),vo,0,0,len(I),io,0,0.,0.,0.)
buf+=V.astype('<f4').tobytes()+I.astype('<i4').tobytes()+s
open(ART_OBJ+'field_post.s3o','wb').write(buf); print('triangles',len(T),'vertices',len(V),'bytes',len(buf))
