import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import struct, numpy as np
class Mesh:
    def __init__(s): s.V=[];s.I=[]
    def add(s,p,n,uv): s.V.append((*p,*n,*uv)); return len(s.V)-1
    def poly(s,pts,uvs,out):   # flat convex face, turned to face `out`
        pts=[np.array(p,float) for p in pts]; n=np.cross(pts[1]-pts[0],pts[2]-pts[0]); n/=np.linalg.norm(n)
        if np.dot(n,out)<0: pts=pts[::-1]; uvs=uvs[::-1]; n=-n
        ids=[s.add(p,n,uv) for p,uv in zip(pts,uvs)]
        for i in range(1,len(ids)-1): s.I+=[ids[0],ids[i],ids[i+1]]
    def tris(s): return len(s.I)//3
W=1.6;C=.42
B=np.array([[-W+C,W],[W-C,W],[W,W-C],[W,-W+C],[W-C,-W],[-W+C,-W],[-W,-W+C],[-W,W-C]])
seg=np.linalg.norm(np.roll(B,-1,0)-B,axis=1); u0=np.r_[0,np.cumsum(seg)]/seg.sum(); u0=u0-seg[0]/2/seg.sum()+.25
def post(m,cx,turn,seed):
    """the field post without its bolt; turn: quarter turns, so the two do not match"""
    rng=np.random.default_rng(seed); rings=[(-4.,1.1,0),(2.6,1.0,.0),(8.4,.99,.04),(12.3,.94,-.06)]; dy=np.array([0,.35,.15,-.45,-.35,.05,.2,.05]); P=[]
    for k,(y,s,oz) in enumerate(rings):
        r=B*s+[0,oz]+(rng.normal(0,.05,(8,2)) if k else 0)
        P.append(np.c_[r[:,0],np.full(8,y)+(dy if k==3 else 0),r[:,1]])
    P=np.array(P); a=turn*np.pi/2; R=np.array([[np.cos(a),0,np.sin(a)],[0,1,0],[-np.sin(a),0,np.cos(a)]]); P=P@R.T
    Nn=np.zeros_like(P); nr=lambda a,b,c:np.cross(b-a,c-a)
    for k in range(3):
        for i in range(8):
            j=(i+1)%8
            for t in (((k,i),(k,j),(k+1,j)),((k,i),(k+1,j),(k+1,i))):
                n=nr(*[P[q] for q in t])
                for q in t: Nn[q]+=n
    Nn/=np.linalg.norm(Nn,axis=2,keepdims=True); o=np.array([cx,0,0])
    v={(k,i):m.add(P[k,i%8]+o,Nn[k,i%8],(u0[i],np.clip((13.2-P[k,i%8][1])/17.2,.002,.998)*416/1024)) for k in range(4) for i in range(9)}
    for k in range(3):
        for i in range(8): m.I+=[v[k,i],v[k,i+1],v[k+1,i+1],v[k,i],v[k+1,i+1],v[k+1,i]]
    pk=np.array([-.35,12.85,.2])@R.T; rim=P[-1]; cu=lambda p:((44+p[0]/1.8*40)/512,(424+44-p[2]/1.8*40)/1024); f=[nr(rim[i],rim[(i+1)%8],pk) for i in range(8)]
    un=lambda x:x/np.linalg.norm(x); c=m.add(pk+o,un(sum(f)),cu(pk)); r=[m.add(rim[i]+o,un(un(f[i])+un(f[i-1])),cu(rim[i])) for i in range(8)]
    for i in range(8): m.I+=[r[i],r[(i+1)%8],c]
def pv(k,row): return (512+k*42+row)/1024
def plank(m,k,x0,x1,yc,hh,z0,z1,u=(0,1)):
    """runs in x; yc: height of its middle at (x0, x1). Ends are upright cuts, left open as
    something always covers them"""
    a,b=yc; U=lambda t:u[0]+(u[1]-u[0])*t
    q=lambda x,y,z:(x,y,z)
    m.poly([q(x0,a-hh,z1),q(x1,b-hh,z1),q(x1,b+hh,z1),q(x0,a+hh,z1)],[(U(0),pv(k,14.5)),(U(1),pv(k,14.5)),(U(1),pv(k,.5)),(U(0),pv(k,.5))],(0,0,1))
    m.poly([q(x0,a-hh,z0),q(x1,b-hh,z0),q(x1,b+hh,z0),q(x0,a+hh,z0)],[(U(0),pv(k,35.5)),(U(1),pv(k,35.5)),(U(1),pv(k,21.5)),(U(0),pv(k,21.5))],(0,0,-1))
    m.poly([q(x0,a+hh,z0),q(x1,b+hh,z0),q(x1,b+hh,z1),q(x0,a+hh,z1)],[(U(0),pv(k,15.5)),(U(1),pv(k,15.5)),(U(1),pv(k,20.5)),(U(0),pv(k,20.5))],(0,1,0))
    m.poly([q(x0,a-hh,z0),q(x1,b-hh,z0),q(x1,b-hh,z1),q(x0,a-hh,z1)],[(U(0),pv(k,36.5)),(U(1),pv(k,36.5)),(U(1),pv(k,41.5)),(U(0),pv(k,41.5))],(0,-1,0))
def upright(m,k,x0,x1,y0,y1,z,peak):
    U=lambda y:.03+(y-y0)/(y1+peak-y0)*.5; xm=(x0+x1)/2
    for s,r0,r1 in ((1,.5,14.5),(-1,21.5,35.5)):
        m.poly([(x0,y0,s*z),(x1,y0,s*z),(x1,y1,s*z),(xm,y1+peak,s*z),(x0,y1,s*z)],[(U(y0),pv(k,r0)),(U(y0),pv(k,r1)),(U(y1),pv(k,r1)),(U(y1+peak),pv(k,(r0+r1)/2)),(U(y1),pv(k,r0))],(0,0,s))
    for x,s in ((x0,-1),(x1,1)):
        m.poly([(x,y0,-z),(x,y0,z),(x,y1,z),(x,y1,-z)],[(U(y0)+.4,pv(k,.5)),(U(y0)+.4,pv(k,14.5)),(U(y1)+.4,pv(k,14.5)),(U(y1)+.4,pv(k,.5))],(s,0,0))
        m.poly([(x,y1,-z),(x,y1,z),(xm,y1+peak,z),(xm,y1+peak,-z)],[(.6,pv(k,21.5)),(.6,pv(k,35.5)),(.64,pv(k,35.5)),(.64,pv(k,21.5))],(s*.5,1,0))
    m.poly([(x0,y0,-z),(x1,y0,-z),(x1,y0,z),(x0,y0,z)],[(.7,pv(k,.5)),(.74,pv(k,.5)),(.74,pv(k,14.5)),(.7,pv(k,14.5))],(0,-1,0))
def iv(a,b): return ((108+(a*7)%56)/512,(436+(b*7)%56)/1024)
def iron(m,lo,hi,skip=()):
    lo,hi=np.array(lo,float),np.array(hi,float)
    for ax in range(3):
        for s in (-1,1):
            if (ax,s) in skip: continue
            o=[i for i in range(3) if i!=ax]; c=[]
            for a,b in ((0,0),(1,0),(1,1),(0,1)):
                p=np.zeros(3); p[ax]=(lo if s<0 else hi)[ax]; p[o[0]]=(lo,hi)[a][o[0]]; p[o[1]]=(lo,hi)[b][o[1]]; c.append(p)
            sp=[min((hi-lo)[i]*8,56) for i in o]; m.poly(c,[((108+a*sp[0])/512,(436+b*sp[1])/1024) for a,b in ((0,0),(1,0),(1,1),(0,1))],np.eye(3)[ax]*s)
PX=14.2; HX=-PX+W+.8                         # post centres; the hinge line
base=Mesh(); post(base,-PX,1,5); post(base,PX,2,8)
TOP,LOW=10.8,2.9
for y in (TOP,LOW):                          # pins, each on a bar out of the post
    iron(base,(HX-.2,y-.75,-.2),(HX+.2,y+.75,.2)); iron(base,(HX-.95,y-.62,-.16),(HX-.2,y-.3,.16),((0,-1),(0,1)))
gate=Mesh(); L=2*PX-2*W-.8-.45               # from the hinge line to the far edge
upright(gate,9,.4,1.65,.9,11.75,.55,.45); upright(gate,10,L-1.25,L,.9,11.75,.55,.45)
x0,x1=1.6,L-1.2; ys=[1.75,4.0,6.25,8.5,10.8]
for k,y in enumerate(ys): plank(gate,k,x0,x1,(y,y),.48,-.2,.2)
mid=(x0+x1)/2; hh=.55; top,bot=ys[-1]-.2,ys[0]+.2
plank(gate,5,x0,mid,(bot,top),hh,.2,.46); plank(gate,6,mid,x1,(top,bot),hh,.2,.46)      # front, up to the middle
plank(gate,7,x0,mid,(top,bot),hh,-.46,-.2); plank(gate,8,mid,x1,(bot,top),hh,-.46,-.2)  # back, down to it
# long strap on the top rail with an eye round the pin, a short one below, and a latch
z=.66; a,b=TOP-.3,TOP+.3; p=[(-.3,a,z),(6.2,a,z),(6.75,TOP,z),(6.2,b,z),(-.3,b,z)]
gate.poly(p,[((108+(q[0]+.3)*7.5)/512,(440+(q[1]-a)*14)/1024) for q in p],(0,0,1))
for i in range(5):
    q,r=np.array(p[i]),np.array(p[(i+1)%5]); e=r-q; o=np.array([e[1],-e[0],0]); d=np.array([0,0,z-.2 if i<3 else z-.2])
    if i==4: d=np.array([0,0,z+.3])
    gate.poly([q,r,r-d,q-d],[iv(0,0),iv(abs(e).max(),0),iv(abs(e).max(),.5),iv(0,.5)],o)
gate.poly([(-.3,a,-.3),(.45,a,-.3),(.45,b,-.3),(-.3,b,-.3)],[iv(0,0),iv(.7,0),iv(.7,.6),iv(0,.6)],(0,0,-1))
iron(gate,(-.3,LOW-.3,-.3),(.45,LOW+.3,.3),((0,1),)); iron(gate,(L-.1,8.3,-.18),(L+.5,8.65,.18),((0,-1),))
def piece_bytes(m):
    V=np.array(m.V,'<f4'); I=np.array(m.I,'<i4')
    for t in I.reshape(-1,3):
        a,b,c=V[t,:3]; n=np.cross(b-a,c-a); assert np.linalg.norm(n)>1e-6 and np.dot(n,V[t,3:6].sum(0))>0
    assert np.isfinite(V).all() and V[:,6:].min()>=0; return V,I
(Va,Ia),(Vb,Ib)=piece_bytes(base),piece_bytes(gate)
names=b'base\0gate\0field_gate.png\0field_gate2.png\0'
pa=52; pb=pa+52; ch=pb+52; va=ch+4; ia=va+Va.nbytes; vb=ia+Ia.nbytes; ib=vb+Vb.nbytes; so=ib+Ib.nbytes
buf=struct.pack('<12si5f4i',b'Spring unit\0',0,17.0,13.0,0.,6.5,0.,pa,0,so+10,so+25)
buf+=struct.pack('<10i3f',so,1,ch,len(Va),va,0,0,len(Ia),ia,0,0.,0.,0.)
buf+=struct.pack('<10i3f',so+5,0,0,len(Vb),vb,0,0,len(Ib),ib,0,HX,0.,0.)
buf+=struct.pack('<i',pb)+Va.tobytes()+Ia.tobytes()+Vb.tobytes()+Ib.tobytes()+names
open(ART_OBJ+'field_gate.s3o','wb').write(buf)
print('base',base.tris(),'gate',gate.tris(),'total',base.tris()+gate.tris(),'hinge x',HX,'L',L)
# clearance: how near the swinging gate comes to the posts, through a quarter turn each way
Pg=Vb[:,:3]; worst=9
wood=Pg[(np.abs(Pg[:,2])<.6)&(Pg[:,0]>=.39)]
ok=[]
for deg in range(-120,121):
    r=np.radians(deg); f=np.linspace(0,1,60)[:,None]*(L-.4)+.4
    pts=np.concatenate([np.c_[f[:,0],np.full(60,t)] for t in (-.55,.55)])
    x=pts[:,0]*np.cos(r)+pts[:,1]*np.sin(r)+HX; zz=-pts[:,0]*np.sin(r)+pts[:,1]*np.cos(r)
    if min(np.maximum(np.abs(x-c),np.abs(zz)).min() for c in (-PX,PX))-W*1.03>0: ok.append(deg)
print('clear of both posts from',min(ok),'to',max(ok),'every degree between' if len(ok)==max(ok)-min(ok)+1 else 'WITH GAPS')
