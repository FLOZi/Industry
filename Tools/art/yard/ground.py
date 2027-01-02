"""Ground of the builder's yard: 144 x 144 elmos, drawn at 1728: 12 pixels an elmo. Top of the picture is the back (-z)."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import paint; from paint import *
paint.rng=rng=np.random.default_rng(1852); N=1728; K=N/144.; Z,X=np.mgrid[0:N,0:N].astype(np.float32); X=(X+.5)/K-72; Z=(Z+.5)/K-72
def n(s):                                    # noise of s elmos; the broad ones are drawn small
    f=max(int(s*K/6),1); a=noise(N//f+2,N//f+2,s*K/f); return cv2.resize(a,(N,N),interpolation=cv2.INTER_CUBIC) if f>1 else a[:N,:N]
box=lambda x0,x1,z0,z1:np.hypot(np.maximum(np.maximum(x0-X,X-x1),0),np.maximum(np.maximum(z0-Z,Z-z1),0))
H=.55*n(5)+.30*n(1.6)+.16*n(.5)+.10*n(.2)                      # the lie of the mud
def path(pts,m=260):
    p=np.array(pts,float); t=np.linspace(0,1,m); from scipy.interpolate import CubicSpline
    return CubicSpline(np.linspace(0,1,len(p)),p)(t)
def stroke(P,w,soft):                        # 0..1, by distance from a path
    m=np.full((N,N),255,np.uint8); cv2.polylines(m,[np.round((P+72)*K*8).astype(np.int32)],False,0,1,cv2.LINE_8,3); d=cv2.distanceTransform(m,cv2.DIST_L2,5)/K; return 1-smooth(d,w,w+soft),d
wheel=np.zeros((N,N),np.float32); ridge=np.zeros_like(wheel)
for j,pts in enumerate((((23,71),(20.5,58),(20,48),(22,30),(27,8),(29,-14),(27,-30)),((17,71),(19,57),(19.5,47),(15,28),(9,6),(4,-10),(-2,-17)),((29,71),(22,60),(21,46),(24,26),(20,10),(10,-4)))):
    P=path(pts); T=np.gradient(P,axis=0); T/=np.linalg.norm(T,axis=1)[:,None]; Q=np.stack([-T[:,1],T[:,0]],-1); k=(1,.85,.55)[j]
    for s in(-3.6,3.6):
        a,d=stroke(P+Q*(s+.25*np.sin(np.linspace(0,9+j,len(P)))[:,None]),.55,.7); wheel=np.maximum(wheel,a*k); ridge=np.maximum(ridge,np.exp(-((d-1.75)/.5)**2)*k)
H=H-2.3*wheel*(1+.15*n(1.2))+.9*ridge*(1+.4*n(.8))
# boots, along the ways people walk
for pts in(((18,46),(6,30),(-8,38),(-22,37)),((-22,38),(2,36),(8,18),(6,-4),(-8,-23)),((8,16),(20,4),(30,-14),(31,-34)),((19,44),(16,22),(8,8))):
    P=path(pts,60); T=np.gradient(P,axis=0); T/=np.linalg.norm(T,axis=1)[:,None]; Q=np.stack([-T[:,1],T[:,0]],-1)
    for rep in range(3):
        for i in range(rep,58,2):
            c=P[i]+Q[i]*((.9 if (i//2)%2 else -.9)+rng.normal(0,1.6))+rng.normal(0,.5,2); a=np.degrees(np.arctan2(T[i][1],T[i][0]))+rng.normal(0,14)
            for off,ax in((.0,(1.05,.42)),(-1.35,(.5,.38))):
                q=c+off*np.array([np.cos(np.radians(a)),np.sin(np.radians(a))]); pt=tuple(int(v) for v in(q+72)*K); r_=30; y0,x0=max(pt[1]-r_,0),max(pt[0]-r_,0); w=np.zeros((2*r_,2*r_),np.float32); cv2.ellipse(w,(pt[0]-x0,pt[1]-y0),tuple(int(v*K) for v in ax),a,0,360,1,-1,cv2.LINE_AA); w=cv2.GaussianBlur(w,(0,0),1.6); s_=H[y0:y0+2*r_,x0:x0+2*r_]; s_-=.62*w[:s_.shape[0],:s_.shape[1]]
B=lambda a,s:cv2.GaussianBlur(a,(0,0),s*K)
low=B(H,1.2)
col=np.empty((N,N,3),np.float32); col[:]=(106,90,69); col*=(1+.075*n(9)+.05*n(2.2)+.05*n(.35)+.035*n(.13))[...,None]
wet=np.clip(-low*.55-.10+.18*n(7),0,1)[...,None]; col*=1-.42*wet
dry=np.clip(low*.45-.35+.25*n(8),0,1)[...,None]*.5; col=col*(1-dry)+np.array((148,127,98))*(1+.05*n(.3))[...,None]*dry
# stones trodden in, most of them in the gateway
st=np.zeros((N,N),np.float32); sc=np.zeros((N,N,3),np.float32)
for _ in range(2600):
    g=rng.random()<.5; p=np.array([rng.normal(20,7),rng.normal(51,7)]) if g else rng.uniform(-56,56,2); r_=rng.uniform(.14,.42)*(1.7 if g and rng.random()<.35 else 1); q=tuple(int(v) for v in(p+72)*K); ax=(max(int(r_*K),1),max(int(r_*K*rng.uniform(.6,.95)),1)); a=rng.uniform(0,180); c=np.array((138,127,106))*rng.uniform(.66,1.02)+rng.normal(0,4,3)
    cv2.ellipse(st,q,ax,a,0,360,1,-1,cv2.LINE_AA); cv2.ellipse(sc,q,ax,a,0,360,tuple(float(v) for v in c),-1)
sm=st*np.clip(.75+.35*n(2),.2,1); col=col*(1-sm[...,None])+np.where(sc>0,sc,col)*sm[...,None]; H=H+.75*cv2.GaussianBlur(st,(0,0),1.5)
def litter(cx,cz,sx,sz,num,L,W,cols,lim=None):
    for _ in range(num):
        p=np.array([rng.normal(cx,sx),rng.normal(cz,sz)]); a=rng.uniform(0,np.pi); d=np.array([np.cos(a),np.sin(a)])*rng.uniform(*L)/2; c=np.array(cols[rng.integers(len(cols))])*rng.uniform(.8,1.1); w=max(int(rng.uniform(*W)*K),1); A_,B_=[tuple(int(v) for v in(q+72)*K) for q in(p-d,p+d)]
        cv2.line(col,(A_[0]+2,A_[1]+2),(B_[0]+2,B_[1]+2),(58,46,34),w,cv2.LINE_AA); cv2.line(col,A_,B_,tuple(float(v) for v in c),w,cv2.LINE_AA)
saw=np.clip(np.exp(-(((X-16.5)/5.5)**2+((Z-18.5)/4.2)**2))*1.25+.22*n(1.5)-.2,0,1)[...,None]*.72; col=col*(1-saw)+np.array((196,166,118))*(1+.09*n(.16)+.05*n(.6))[...,None]*saw       # sawdust
brick=np.clip(np.exp(-(np.maximum(box(33,46,-42,8)-1,0)/5.5)**2)*.46+.18*n(3)-.16,0,.38)[...,None]; col=col*(1-brick)+np.array((132,88,68))*(1+.08*n(.25))[...,None]*brick                     # brick dust
litter(16,20,6,5,170,(.5,1.8),(.10,.2),[(202,170,120),(180,146,100),(166,140,104)]); litter(-14,-34,18,9,330,(.6,3),(.1,.22),[(178,148,104),(150,128,100),(132,118,98)]); litter(8,-32,6,11,220,(.4,1.6),(.12,.3),[(96,80,64),(120,98,74),(168,138,98)]); litter(34,-16,7,17,260,(.3,.9),(.2,.4),[(150,78,56),(124,64,48),(168,98,70)]); litter(-24,40,12,3.6,260,(.9,2.6),(.09,.12),[(186,166,108),(168,148,96),(150,132,88)])
Hs=cv2.GaussianBlur(H,(0,0),1.3); gx,gy=cv2.Sobel(Hs,cv2.CV_32F,1,0),cv2.Sobel(Hs,cv2.CV_32F,0,1); col*=np.clip(1+.40*(gy*.8+gx*.45),.5,1.55)[...,None]; col*=np.clip(1+.16*(H-B(H,.9)),.7,1.2)[...,None]
# standing water in the deepest of it: flat, and the colour of the sky
fill=B(H,.7); pud=smooth(-fill+.35*n(6)-.10*n(1.2),1.74,2.02)*(box(12,44,-20,66)<1); p_=pud[...,None]*.66; edge=np.clip(cv2.GaussianBlur(pud,(0,0),6)-pud,0,1)[...,None]; col*=1-.40*edge
sky=np.array((96,94,84))*(1+.10*n(9)+.02*n(2))[...,None]; col=col*(1-p_)+sky*p_
# shade: in the shed, along its walls and the fence
shed=box(-45,-11,-19,31); inn=shed<=0; col=np.where(inn[...,None],col*.5,col*(1-.42*np.exp(-shed/2.6))[...,None]); lt=box(-10,4.5,-9,27); col*=(1-.20*np.exp(-(lt/2.2)**2)*(~inn))[...,None]
fence=np.minimum(abs(np.maximum(abs(X),abs(Z))-50),99); gate=(Z>45)&(X>9)&(X<31); fs=np.where(gate,0,np.exp(-(fence/1.3)**2)); col*=(1-.30*fs)[...,None]
# grass: creeping in from outside and along the foot of the fence, where nobody treads
tuft=.8*n(1.1)+.7*n(.35)+.4*n(4); rad=np.maximum(abs(X),abs(Z)); foot=np.where(gate,0,np.exp(-(fence/2.8)**2)); road=1-smooth(abs(X-20),7,13); road*=(Z>40)
gm=np.clip((tuft-1.25+1.5*foot+np.clip(rad-50,0,30)*.13-2.4*road)*1.1,0,.92)*(~inn); g_=gm[...,None]; blade=(1+.20*n(.16)+.12*n(1.5))[...,None]; col=col*(1-g_)+np.array((98,99,56))*blade*g_
# gone, in tatters, before the edge; the road runs on a little further
fr=2.4*n(5)+1.7*n(1.5)+.9*n(.4); a=1-smooth(rad+fr,52,62); a=np.maximum(a,(1-smooth(abs(X-20)+fr*.9,8,14))*(1-smooth(Z+.8*fr,62,70))*(Z>30)); a*=smooth(72-rad+.4*n(1),.6,3.5)
out=np.dstack([col.clip(0,255),a*255]); out[a<.004,:3]=(100,94,64); out[0,:,3]=out[-1,:,3]=0; out[:,0,3]=out[:,-1,3]=0
Image.fromarray(out.round().astype(np.uint8),'RGBA').save(ART_TEX+'yard_ground.png')
