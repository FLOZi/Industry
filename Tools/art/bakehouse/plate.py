"""Ground plate for the communal bakehouse: 112 x 96 elmos (7 x 6), 12 px an elmo, painted at 2x. A version of
cottage/plate.py: top of the image is the back (-z), and the floor stops 8 elmos short of the walls."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, cv2
from PIL import Image
rng=np.random.default_rng(1837); OUT=12; K=24; W_,H_=112*K,96*K; FX,FZ=28.,11.     # half the floor (walls: 48, 20)
Z,X=np.mgrid[0:H_,0:W_].astype(np.float32); X=(X+.5)/K-56; Z=(Z+.5)/K-48
def n(s):     # noise, features about s elmos
    q=max(1,int(s*K/5)); h,w=H_//q+2,W_//q+2; a=cv2.GaussianBlur(rng.normal(size=(h,w)).astype(np.float32),(0,0),max(s*K/q,.01)); a=(a-a.mean())/a.std()
    return cv2.resize(a,(W_,H_),interpolation=cv2.INTER_CUBIC) if q>1 else a[:H_,:W_]
def smooth(x,a,b): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
box=lambda hx,z0,z1:np.hypot(np.maximum(abs(X)-hx,0),np.maximum(np.maximum(z0-Z,Z-z1),0))
house=box(39.6,-21.5,21.5); path=np.hypot(np.maximum(abs(X+3.2)-9,0),np.maximum(20-Z,0)); hoist=np.hypot((X+44)/1.,Z/1.3); ash=np.hypot(X-25,(Z+27)*1.25)
def light(h,k): # lit from the top left
    return np.clip(1+k*K*(.8*cv2.Sobel(h,cv2.CV_32F,0,1)+.45*cv2.Sobel(h,cv2.CV_32F,1,0))/8,.45,1.6)
# ---- earth: clods, crumbs, trodden patches
clod=n(1.1); crumb=n(.32); fine=n(.1)
col=np.array([98,85,66.],np.float32)*(1+.07*n(3)+.05*clod+.05*crumb+.05*fine)[...,None]
warm=n(5)[...,None]; col*=1+warm*np.array([.018,.0,-.02],np.float32)
col*=light(.5*clod+.32*crumb+.10*fine,.055)[...,None]
# ---- flags
stone=np.zeros((H_,W_,3),np.float32); Hs=np.zeros((H_,W_),np.float32); M=np.zeros((H_,W_),np.float32)
GRAIN=(.06*n(.10)+.05*n(.5)+.045*n(1.7)); PIT=n(.22); LAYER=cv2.resize(n(.5)[:H_//3],(W_,H_))
PAL=np.array([(150,138,113),(138,128,106),(157,145,119),(128,120,101),(146,130,103)],float)
def wob(m,s): a=rng.normal(size=m); f=np.fft.rfft(a)*np.exp(-(np.arange(m//2+1)/s)**2); a=np.fft.irfft(f,m); return a/(a.std()+1e-9)
def slab(x0,z0,x1,z1):
    # an uneven quadrilateral with worn corners and a chipped edge, all in elmos
    j=lambda s=.22:rng.normal(0,s); c=np.array([(x0+j(),z0+j()),(x1+j(),z0+j()),(x1+j(),z1+j()),(x0+j(),z1+j())]); pts=[]
    for i in range(4):
        a,b,d=c[i-1],c[i],c[(i+1)%4]; r=rng.uniform(.2,.6); u=(a-b)/np.linalg.norm(a-b)*r; v=(d-b)/np.linalg.norm(d-b)*r
        for t in np.linspace(0,1,7): pts.append(b+u*(1-t)**2+v*t**2)
    pts=np.array(pts+pts[:1]); s=np.r_[0,np.cumsum(np.hypot(*np.diff(pts,axis=0).T))]; q=np.linspace(0,s[-1],240,endpoint=False); P=np.stack([np.interp(q,s,pts[:,k]) for k in(0,1)],1)
    m=P.mean(0); d=P-m; d/=np.linalg.norm(d,axis=1)[:,None]; P=P+d*(.045*wob(240,12)+.02*wob(240,50))[:,None]
    for _ in range(rng.integers(0,3)): k=rng.integers(240); w=np.arange(240)-k; w=np.minimum(abs(w),240-abs(w)); P-=d*(rng.uniform(.2,.5)*np.exp(-(w/4.)**2))[:,None]   # chips
    P=(P+[56,48])*K; X0,Z0=np.maximum(np.floor(P.min(0)-3).astype(int),0); X1,Z1=np.minimum(np.ceil(P.max(0)+4).astype(int),[W_,H_])
    if X1-X0<4 or Z1-Z0<4: return
    a=np.zeros((Z1-Z0,X1-X0),np.uint8); cv2.fillPoly(a,[np.round((P-[X0,Z0])*16).astype(np.int32)],255,cv2.LINE_AA,4)
    dt=cv2.distanceTransform(cv2.copyMakeBorder((a>127).astype(np.uint8),1,1,1,1,cv2.BORDER_CONSTANT),cv2.DIST_L2,5)[1:-1,1:-1]/K
    S=(slice(Z0,Z1),slice(X0,X1)); ox,oz=rng.integers(0,W_-(X1-X0)),rng.integers(0,H_-(Z1-Z0)); G=(slice(oz,oz+Z1-Z0),slice(ox,ox+X1-X0))
    h=1-np.exp(-dt/.17); u=(X[S]-m[0])*rng.normal(0,.03)+(Z[S]-m[1])*rng.normal(0,.03); lay=smooth(LAYER[G],-.2,.35)*.10+smooth(LAYER[G],.9,1.2)*.08; pit=-.22*smooth(PIT[G],1.9,2.7)
    h=h+u+lay+pit
    c=PAL[rng.integers(5)]*rng.uniform(.9,1.06)+rng.normal(0,.9,3); t=c*(1+GRAIN[G])[...,None]*(1-.12*smooth(PIT[G],1.9,2.7))[...,None]
    if rng.random()<.12:   # a crack
        L_=np.hypot(x1-x0,z1-z0); an=rng.uniform(.6,2.5); s=np.linspace(-L_,L_,60); q=np.stack([m[0]+rng.normal(0,.8)+np.cos(an)*s-np.sin(an)*.35*wob(60,9),m[1]+np.sin(an)*s+np.cos(an)*.35*wob(60,9)],1); ck=np.zeros_like(a); cv2.polylines(ck,[np.round(((q+[56,48])*K-[X0,Z0])*16).astype(np.int32)],False,255,3,cv2.LINE_AA,4); ck=ck/255.; h-=.35*ck; t*=(1-.38*ck)[...,None]
    al=a[...,None]/255.; stone[S]=stone[S]*(1-al)+t*al; Hs[S]=Hs[S]*(1-al[...,0])+(h+.35)*al[...,0]; M[S]=np.maximum(M[S],al[...,0])
def flags(x0,x1,z0,z1,keep=lambda x,z:1.,d=(5,7.5),l=(5.5,11),g=.16):
    z=z0
    while z<z1-1:
        dz=min(rng.uniform(*d),z1-z); dz=z1-z if z1-z-dz<2.8 else dz; x=x0+rng.uniform(-1.2,.8)*(x1<30)
        while x<x1-1.5:
            dx=rng.uniform(*l); dx=x1-x if x1-x-dx<3.5 else dx
            if rng.random()<keep(x+dx/2,z+dz/2): slab(x+g,z+g,x+dx-g,z+dz-g)
            x+=dx
        z+=dz
flags(-FX,FX,-FZ,FZ,d=(5,7))                                                       # the floor
flags(-10,4,14,21.6,l=(5,8))                                                        # threshold, under the step, in case the plate sits forward
flags(-15,30,21.6,31,lambda x,z:1. if abs(x+3)<11 else .82)                           # before the door
flags(-12,5.5,31,47.5,l=(5.5,8.5))                                                # and the way to it
stone*=light(cv2.GaussianBlur(Hs,(0,0),1.2)+.03*PIT,.30)[...,None]
# soil washed over the lowest and least trodden of them
soil=smooth(n(2.2)+.5*crumb+.25*fine,1.15,1.7)*.75+smooth(np.hypot(X/1.3,Z-27),15,34)*.35*(house>0)*smooth(crumb+fine,-.5,1); m=M*(1-np.clip(soil,0,.85))
occ=cv2.GaussianBlur(M,(0,0),.55*K); col*=(1-.42*occ*(1-M))[...,None]              # joints are dark
drop=np.roll(cv2.GaussianBlur(M,(0,0),.12*K),(int(.16*K),int(.10*K)),(0,1)); col*=(1-.28*drop*(1-M))[...,None]
col=col*(1-m[...,None])+stone*m[...,None]
# ---- pebbles, each a lit lump with a shadow
def pebble(x,z,r,c):
    p=((x+56)*K,(z+48)*K); ax=(max(r*K*rng.uniform(.8,1.25),1.),max(r*K*rng.uniform(.6,.95),1.)); an=rng.uniform(0,180); R=int(max(ax)*1.8+4); X0,Z0=int(p[0])-R,int(p[1])-R
    if X0<0 or Z0<0 or X0+2*R>W_ or Z0+2*R>H_: return
    k=lambda dx,dz,s:cv2.ellipse(np.zeros((2*R,2*R),np.uint8),(int((p[0]-X0+dx)*16),int((p[1]-Z0+dz)*16)),(int(ax[0]*s*16),int(ax[1]*s*16)),an,0,360,255,-1,cv2.LINE_AA,4)/255.
    S=(slice(Z0,Z0+2*R),slice(X0,X0+2*R)); o=.25*r*K; sh=cv2.GaussianBlur(k(o,1.5*o,1.05),(0,0),max(.25*r*K,.6)); b=cv2.GaussianBlur(k(0,0,1),(0,0),max(.35*r*K,.6)); a=k(0,0,1)[...,None]
    l=np.clip(1+(.8*cv2.Sobel(b,cv2.CV_64F,0,1)+.45*cv2.Sobel(b,cv2.CV_64F,1,0))*r*K*.13,.6,1.4)
    col[S]=col[S]*(1-.45*sh)[...,None]; col[S]=col[S]*(1-a)+(c*l[...,None])*a
dist0=lambda x,z:np.hypot(max(abs(x)-39.6,0),max(abs(z)-21.5,0))
for _ in range(5200):
    x,z=rng.uniform(-55,55),rng.uniform(-47,47); d=dist0(x,z); inside=d==0; i=(int((z+48)*K),int((x+56)*K))
    if rng.random()>(.5 if inside else np.exp(-((d-3.5)/5)**2)) or M[i]>.3: continue
    r=min(.09*rng.pareto(2.2)+.09,.62); pebble(x,z,r,np.array([(146,135,112),(128,118,99),(158,148,126),(112,103,90)][rng.integers(4)])*rng.uniform(.88,1.1))
# ---- walls shade the ground; kept broad and the same under them, so that it still suits when the plate is a little off
wall=np.minimum(np.minimum(abs(abs(X)-48),200),200); inn=np.minimum(39.6-abs(X),21.5-abs(Z)); hs=house<=0
ao=np.where(hs,.66+.24*smooth(inn,8,16),.66+.34*(1-np.exp(-house/5.5))); ao=cv2.GaussianBlur(ao.astype(np.float32),(0,0),1.5*K); col*=(ao*1.02)[...,None]
col*=(1-.10*np.exp(-((house-3-.5*n(3))/1.6)**2)*(abs(X)<39.6))[...,None]             # damp from the eaves
# ---- ashes raked out behind the oven, bits of bark by the wood, and flour trodden in under the hoist
k_=np.clip(1-smooth(ash+1.2*n(1.6)+.5*n(.4),1.5,8.5),0,1)*.8*(house>0); col=col*(1-k_[...,None])+np.array([104,101,96])*(1+.16*crumb+.10*fine)[...,None]*k_[...,None]*(ao+.1)[...,None]
k_=smooth(n(.35)+.5*n(.14)-.18*np.hypot((X+23)/1.6,Z+27),.55,1.0)*.8*(house>0); col=col*(1-k_[...,None])+np.array([128,96,62])*(1+.2*fine)[...,None]*k_[...,None]
k_=np.clip(1-hoist/9+.25*clod,0,1)*.28*(house>0); col=col*(1-k_[...,None])+np.array([176,168,150])*k_[...,None]
# ---- cover: solid by the walls, ragged, gone before the border
fr=2.4*n(4)+1.5*n(1.2)+.8*n(.4)+.45*n(.14); dist=np.minimum(np.minimum(house,path+4.5),np.minimum(hoist-3,ash))
a=.96*smooth(-(dist+fr),-15.5,-7.5); a=np.maximum(a,m*smooth(-(path+.4*fr),-12,-6)*(Z>20)); a=np.maximum(a,smooth(-(house+.3*fr),-4.5,-1.))
edge=np.minimum(np.minimum(X+56,56-X),np.minimum(Z+48,48-Z)); a*=smooth(edge+.7*n(1),.8,4.5)
# ---- grass: tufts of single blades, thick where the earth gives out, sparse by the walls and in the joints
blades=np.zeros((H_,W_,3),np.uint8); ba=np.zeros((H_,W_),np.uint8); T=n(2.4); joint=cv2.dilate((M>.5).astype(np.uint8),np.ones((9,9),np.uint8))>0; joint&=(M<.2)
def tuft(x,z,k,s):
    b=np.array([90,103,48.])*rng.uniform(.82,1.12)+rng.normal(0,3,3)
    for _ in range(k):
        an=rng.uniform(0,2*np.pi); l=s*rng.uniform(.5,1.2); p=np.array([x,z])+rng.normal(0,s*.35,2); e=p+l*np.array([np.cos(an),np.sin(an)*.9-.25]); mid=(p+e)/2+rng.normal(0,.12*l,2)
        q=np.round((np.array([p,mid,e])+[56,48])*K*16).astype(np.int32); c=b*rng.uniform(.62,1.35)+(rng.random()<.12)*np.array([38,24,14]); w=rng.integers(2,5)
        cv2.polylines(blades,[q],False,tuple(int(v) for v in np.clip(c,0,255)),int(w),cv2.LINE_AA,4); cv2.polylines(ba,[q],False,255,int(w),cv2.LINE_AA,4)
for _ in range(9000):
    x,z=rng.uniform(-54,54),rng.uniform(-46,46.5); i=(int((z+48)*K),int((x+56)*K)); d=dist0(x,z)
    if d<=0: continue
    A_=a[i]; pr=.75*np.exp(-((A_-.45)/.3)**2)*(edge[i]>2.5)*(A_>.05)+(.25 if T[i]>.9 else .015)
    if M[i]>.3: pr=0
    elif joint[i] and z>21: pr=.55
    if rng.random()<pr: tuft(x,z,rng.integers(5,14),rng.uniform(.5,1.15))
bs=np.roll(cv2.GaussianBlur(ba,(0,0),2.5),(4,3),(0,1))/255.; col*=(1-.33*bs*(1-ba/255.))[...,None]
g=(ba/255.)[...,None]; pre=cv2.GaussianBlur(ba,(0,0),.01+0.5)
col=col*(1-g)+blades.astype(np.float32)/np.maximum(g,.15)*g*np.minimum(1,np.maximum(g,.15)/np.maximum(g,.15)); a=np.maximum(a,g[...,0]*.95*smooth(edge,.6,2.5))
im=np.dstack([col*a[...,None],a]).astype(np.float32); im=cv2.resize(im,(112*OUT,96*OUT),interpolation=cv2.INTER_AREA)       # colour weighted by cover
al=im[...,3]; c=im[...,:3]/np.maximum(al,1e-3)[...,None]; w=(al>.02).astype(np.float32)
f=cv2.GaussianBlur(c*w[...,None],(0,0),12)/np.maximum(cv2.GaussianBlur(w,(0,0),12),1e-4)[...,None]; far=(cv2.GaussianBlur(w,(0,0),12)<1e-3)[...,None]; f=np.where(far,(92,84,62),f); c=np.where(w[...,None]>0,c,f)  # what clear pixels bleed
al[0]=al[-1]=0; al[:,0]=al[:,-1]=0
Image.fromarray(np.dstack([c,al*255]).round().clip(0,255).astype(np.uint8),'RGBA').save(ART_TEX+'communal_bakehouse_plate.png')
