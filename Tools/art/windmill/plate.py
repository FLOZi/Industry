"""Ground plate of the windmill: 144 x 224 elmos (9 x 14 squares), 10 px an elmo. Top of the picture is the back (-z)."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import paint; from paint import *; import ctypes,struct; from scipy.interpolate import CubicSpline
paint.rng=rng=np.random.default_rng(1770); K=10.; HX,HZ=72,152; W,H_=int(2*HX*K),2240; Z,X=np.mgrid[0:H_,0:W].astype(np.float32); X=(X+.5)/K-HX; Z=(Z+.5)/K-HZ   # z -152..72 from the post: 14 squares round a middle 40 behind it
def n(s):
    f=max(int(s*K/6),1); a=noise(H_//f+2,W//f+2,s*K/f); return cv2.resize(a,(W,H_),interpolation=cv2.INTER_CUBIC) if f>1 else a[:H_,:W]
px=lambda p:np.round((np.asarray(p)+[HX,HZ])*K*8).astype(np.int32)
path=lambda pts,m=260:CubicSpline(np.linspace(0,1,len(pts)),np.array(pts,float))(np.linspace(0,1,m))
def dist(P): m=np.full((H_,W),255,np.uint8); cv2.polylines(m,[px(P)],False,0,1,cv2.LINE_8,3); return cv2.distanceTransform(m,cv2.DIST_L2,5)/K
def side(P): T=np.gradient(P,axis=0); T/=np.linalg.norm(T,axis=1)[:,None]; return T,np.stack([-T[:,1],T[:,0]],-1)
B=lambda a,s:cv2.GaussianBlur(a,(0,0),s*K)
R=np.hypot(X-.16,Z); inn=R<27.6; safe=smooth(-R,-19.5,-16)                                     # the floor stops 8.5 short of the wall
fr0=n(6)
h=.55*n(5)+.30*n(1.6)+.16*n(.5)+.10*n(.2)
wheel=np.zeros((H_,W),np.float32); ridge=np.zeros_like(wheel)
cart=[((37,-4),(43,14),(46,32),(43,50),(38,66)),((40,-10),(41,8),(49,26),(50,44),(47,62))]           # from the door round to the front
for j,p in enumerate(cart):
    P=path(p); T,Q=side(P); k=(1,.6)[j]*smooth(np.linspace(1,0,len(P)),0,.35)
    for s in(-3.6,3.6):
        d=dist(P+Q*(s+.25*np.sin(np.linspace(0,8+j,len(P)))[:,None])); fade=k.max()*(1-smooth(Z+3*fr0,34,66)); wheel=np.maximum(wheel,(1-smooth(d,.55,1.25))*fade); ridge=np.maximum(ridge,np.exp(-((d-1.75)/.5)**2)*fade)
h=h-1.5*wheel*(1+.15*n(1.2))+.45*ridge*(1+.4*n(.8))
arc=lambda r,a0,a1:np.array([(np.sin(a)*r,-np.cos(a)*r) for a in np.linspace(a0,a1,240)])
ways=[(path(((31,-3),(35,-18),(30,-38),(14,-56),(3,-70))),70,1.),(path(((3,-68),(9,-82),(5,-100))),40,.8),(arc(107,-.62,.62),130,.9),(arc(104,-.55,.6),115,.7),(arc(68,-.6,.6),90,.7)]
for P0,m,k in ways:
    P=P0[np.linspace(0,len(P0)-1,m).astype(int)]; T,Q=side(P)
    for rep in range(3):
        for i in range(rep,m-1,2):
            c=P[i]+Q[i]*((.9 if (i//2)%2 else -.9)+rng.normal(0,1.5))+rng.normal(0,.5,2); a=np.degrees(np.arctan2(T[i][1],T[i][0]))+rng.normal(0,14)
            for off,ax in((0,(1.05,.42)),(-1.35,(.5,.38))):
                q=c+off*np.array([np.cos(np.radians(a)),np.sin(np.radians(a))]); u,v=((q+[HX,HZ])*K).astype(int); r_=30
                if u<r_ or v<r_ or u>W-r_ or v>H_-r_: continue
                w=np.zeros((60,60),np.float32); cv2.ellipse(w,(30,30),tuple(int(t*K) for t in ax),a,0,360,1,-1,cv2.LINE_AA); h[v-30:v+30,u-30:u+30]-=.55*k*cv2.GaussianBlur(w,(0,0),1.6)
low=B(h,1.2); col=np.empty((H_,W,3),np.float32); col[:]=(110,95,72); col*=(1+.075*n(9)+.05*n(2.2)+.05*n(.35)+.035*n(.13))[...,None]
wet=np.clip(-low*.5-.12+.16*n(7),0,1)[...,None]; col*=1-.36*wet; dry=np.clip(low*.45-.32+.25*n(8),0,1)[...,None]*.5; col=col*(1-dry)+np.array((150,133,104))*(1+.05*n(.3))[...,None]*dry
chalk=np.clip(1.05-(R-28)/13+.30*n(3)+.25*n(.9),0,1)*.52; chalk=chalk[...,None]; col=col*(1-chalk)+np.array((158,148,122))*(1+.07*n(.5)+.06*n(.2))[...,None]*chalk              # crumbled limestone
# stones: chips off the wall, and hard core before the door
st=np.zeros((H_,W),np.float32); sc=np.zeros((H_,W,3),np.float32)
for _ in range(3600):
    g=rng.random()
    if g<.42: a=rng.uniform(0,2*np.pi); r=28.5+abs(rng.normal(0,6)); p=np.array([np.sin(a)*r,np.cos(a)*r])
    elif g<.8: p=np.array([rng.normal(38,5.5),rng.normal(1,9)])
    else: p=np.array([rng.uniform(-60,60),rng.uniform(-112,60)])
    r_=rng.uniform(.13,.40)*(1.6 if g<.8 and rng.random()<.2 else 1); q=tuple(int(v) for v in(p+[HX,HZ])*K); ax=(max(int(r_*K),1),max(int(r_*K*rng.uniform(.6,.95)),1)); a=rng.uniform(0,180); c=np.array((164,153,127))*rng.uniform(.72,1.1)+rng.normal(0,4,3); cv2.ellipse(st,q,ax,a,0,360,1,-1,cv2.LINE_AA); cv2.ellipse(sc,q,ax,a,0,360,tuple(float(v) for v in c),-1)
sm=st*np.clip(.72+.35*n(2),.2,1); col=col*(1-sm[...,None])+np.where(sc>0,sc,col)*sm[...,None]; h=h+.7*cv2.GaussianBlur(st,(0,0),1.5)
# flour on the ground at the door, and spilled corn
fl=np.clip(np.exp(-(((X-34.5)/6)**2+((Z-.5)/6.5)**2))*1.15+.26*n(1.6)+.14*n(.5)-.36,0,1)[...,None]*.6; col=col*(1-fl)+np.array((206,199,180))*(1+.03*n(.2))[...,None]*fl
def litter(cx,cz,sx,sz,num,L,wd,cols):
    for _ in range(num):
        p=np.array([rng.normal(cx,sx),rng.normal(cz,sz)]); a=rng.uniform(0,np.pi); d=np.array([np.cos(a),np.sin(a)])*rng.uniform(*L)/2; c=np.array(cols[rng.integers(len(cols))])*rng.uniform(.8,1.1); w=max(int(rng.uniform(*wd)*K),1); A_,B_=[tuple(int(v) for v in(q+[HX,HZ])*K) for q in(p-d,p+d)]; cv2.line(col,(A_[0]+1,A_[1]+2),(B_[0]+1,B_[1]+2),(64,52,38),w,cv2.LINE_AA); cv2.line(col,A_,B_,tuple(float(v) for v in c),w,cv2.LINE_AA)
litter(39,6,6,8,900,(.12,.35),(.1,.18),[(198,160,92),(180,142,80),(208,174,110)]); litter(41,12,7,12,240,(.8,2.3),(.09,.12),[(186,166,108),(168,148,96),(150,132,88)]); litter(1,-69,4,4,60,(.7,2),(.09,.12),[(178,158,104),(150,132,88)])
h=h.astype(np.float32); Hs=cv2.GaussianBlur(h,(0,0),1.3); gx,gy=cv2.Sobel(Hs,cv2.CV_32F,1,0),cv2.Sobel(Hs,cv2.CV_32F,0,1); col*=np.clip(1+.38*(gy*.8+gx*.45),.5,1.5)[...,None]; col*=np.clip(1+.15*(h-B(h,.9)),.72,1.2)[...,None]
# where the tiles drip, and the shade of the mill itself (without the sails, which turn)
col*=(1-.16*np.exp(-((R-30.2-.35*n(2))/.8)**2))[...,None]
d=open(GAME_OBJ+'post_mill.s3o','rb').read(); T=[]
def go(o,off):
    q=struct.unpack('<10i3f',d[o:o+52]); off=off+np.array(q[10:])-(np.array([0,0,40.]) if d[q[0]:d.index(b'\0',q[0])] in(b'1',b'2',b'buck') else 0); nm=d[q[0]:d.index(b'\0',q[0])].decode()
    if q[3] and nm!='5': v=np.frombuffer(d,'<f4',q[3]*8,q[4]).reshape(-1,8)[:,:3]+off; T.append(v[np.frombuffer(d,'<i4',q[7],q[8])].reshape(-1,3,3))
    for k in range(q[1]): go(struct.unpack('<i',d[q[2]+4*k:q[2]+4*k+4])[0],off)
go(struct.unpack('<i',d[36:40])[0],np.zeros(3)); T=np.concatenate(T); T=np.ascontiguousarray(np.stack([T[...,0],-T[...,2],T[...,1]],-1)/8,np.float32)
gx,gz=np.meshgrid(np.arange(-HX+.5,HX),np.arange(-HZ+.5,72)); P=np.ascontiguousarray(np.stack([gx.ravel(),-gz.ravel(),0*gx.ravel()+.04],-1)/8,np.float32); N=np.tile(np.float32([0,0,1]),(len(P),1)); from occlusion import occl; o_=occl(T,P,N,300,0)
ao=o_.reshape(gx.shape); rr=np.hypot(gx,gz); ao[rr<29]=ao[(rr>29)&(rr<30.5)].mean(); ao=cv2.resize(cv2.GaussianBlur(ao,(0,0),1.3),(W,H_),interpolation=cv2.INTER_CUBIC); ao/=np.percentile(ao,90); col*=(1-.62*(1-np.clip(ao,0,1)))[...,None]; col*=(1-.24*np.exp(-np.clip(R-27,0,None)/2.2))[...,None]
fl_=np.array((66,55,43))*(1+.09*n(3)+.06*n(.6)+.05*n(.2))[...,None]*np.clip(1+.3*gy.mean()*0+.12*(h-B(h,.9)),.8,1.2)[...,None]; col=col*(1-safe[...,None])+fl_*safe[...,None]
# where people go it is bare; elsewhere the grass comes back
fr=2.4*n(5)+1.7*n(1.5)+.9*n(.4); D=R-28; D=np.minimum(D-13,99); 
bare=[smooth(-(D+fr),-7,2)]
def tread(d,w,soft,k,wob=1.): bare.append(k*smooth(-(d-w+wob*fr),-soft,soft*.4))
tread(np.hypot((X-41)/1.0,(Z-4)/1.5),13,9,1.)
for p,k in zip(cart,(1.,.9)): tread(dist(path(p)),5,6,k*(1-smooth(Z+1.3*fr,30,68)),.95)
tread(dist(ways[0][0]),3.6,5,.97,.7); tread(dist(ways[1][0]),3.2,6,.84,.7); tread(np.hypot(X/1.35,Z+68),7,6,.95,.8)
ang=np.arctan2(X,-Z); rg=np.hypot(X,Z); ring=.80*(1-smooth(abs(ang)+.03*fr,.40,.70)); tread(abs(rg-106),3.8,6.5,1.,.6); bare[-1]*=ring
tread(abs(rg-61),5.5,6,.8,.8); bare[-1]*=1-smooth(abs(ang)+.03*fr,.45,.75)          # the foot of the steps, wherever they are
a=np.maximum.reduce(bare); tuft=.8*n(1.1)+.7*n(.35)+.4*n(4); foot=np.exp(-((R-29.3)/1.4)**2)*(abs(np.arctan2(Z,X))>.42)
gm=np.clip((tuft-1.25+1.35*foot+1.7*(1-smooth(a,.45,.98)))*1.1,0,.92)*(R>27.6); g_=gm[...,None]; col=col*(1-g_)+np.array((92,102,54))*(1+.20*n(.16)+.12*n(1.5))[...,None]*g_
edge=np.minimum(HX-abs(X),np.minimum(Z+HZ,72-Z)); a=np.clip(a*1.04,0,1)*smooth(edge+.4*n(1),.6,4); a=np.where(R<28.5,1,a)
out=np.dstack([col.clip(0,255),a*255]); out[a<.004,:3]=(100,94,64); out[[0,-1],:,3]=0; out[:,[0,-1],3]=0
Image.fromarray(out.round().astype(np.uint8),'RGBA').save(ART_TEX+'post_mill_plate.png'); import os; print(out.shape,os.path.getsize(ART_TEX+'post_mill_plate.png')/1e6,out[a>.8][:,:3].mean(0))
