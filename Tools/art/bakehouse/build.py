"""The communal bakehouse: model and textures. python3 bakehouse/build.py"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import paint; from paint import *
_n=(noise,smooth,relief,draw,grain,wall,roof,dressed_strip,put); from model import *; noise,smooth,relief,draw,grain,wall,roof,dressed_strip,put=_n
from occlusion import occl; from PIL import ImageFont,ImageDraw
paint.rng=rng=np.random.default_rng(1853); N='communal_bakehouse'
img=np.empty((A,A,3),np.float32); img[:]=(112,102,84); glass=np.zeros((A,A),bool); m8=lambda ops,o:[((a+o)/8,(b+o)/8,c/8,d/8) for a,b,c,d,_ in ops]
put(img,wall(540/56,147/56,m8(FO,HX+.2),(False,False)),*UV['front']); put(img,wall(540/56,147/56,m8(BO,HX+.2),(False,False),tone=.97),*UV['back'])
put(img,wall(290/56,294/56,m8(GL,HZ+.3),(False,False)),*UV['gabL'])
g=wall(290/56,294/56,m8(GR,HZ+.3),(False,False),tone=.98); h,w=g.shape[:2]; k=w/41.4                          # and a date stone
a,b,c,d=int((20.7-4.2)*k),int((20.7+4.2)*k),int(h-33.2*k),int(h-28.6*k); s=grain(np.tile(np.float32([172,157,128]),(d-c,b-a,1)),.05); s[:3]*=1.15; s[-4:]*=.7; g[c-3:d+4,a-3:b+4]*=.6; g[c:d,a:b]=s; put(img,g,*UV['gabR'])
for c in('roofF','roofB'): put(img,roof(10,216/56),*UV[c])
# brick: buff and brown, as the old one's; sooty towards the top
BR=[(156,128,92),(146,116,82),(164,138,100),(136,104,76),(148,112,84),(128,98,74),(158,122,88),(142,118,90),(120,94,74)]
def brick(w,h,s=3,k=1.):
    W_,H_=w*s,h*s; e=PX*s; c=np.empty((H_,W_,3),np.float32); c[:]=(120,110,92); Hh=np.zeros((H_,W_),np.float32); y=H_; j=0; bh=.80*e
    while y>0:
        l=(2.25 if j%2 else 1.12)*e; x=-rng.uniform(.3,.7)*l if j%2 else -.5*l                                       # English bond
        while x<W_: draw(c,Hh,x+1.6,y-bh+1.6,x+l-1.6,y-1.4,np.array(BR[rng.integers(9)])*rng.uniform(.86,1.1)*k,.9,.7); x+=l
        y-=bh; j+=1
    return relief(grain(c,.055),Hh,.06)
for i in range(4):
    x,y,w,h=UV['ch%d'%i]; c=brick(w,h); H_,W_=c.shape[:2]; Y=(H_-np.arange(H_))[:,None]/H_; n=noise(H_,W_,14,60); so=np.clip(smooth(Y+.05*n,.55,1.02)*.55+.10*np.clip(n,0,2)*Y,0,.7)[...,None]; c=c*(1-so)+np.array((46,42,40))*so
    wh=np.clip(noise(H_,W_,18)-1.0,0,1)[...,None]*.30; c=c*(1-wh)+np.array((176,166,142))*wh; put(img,c,x,y,w,h)
x,y,w,h=UV['brick']; put(img,brick(w,h,k=.92)*(.82+.1*noise(h*3,w*3,30))[...,None],x,y,w,h)
# corner pilasters: big squared blocks
x,y,w,h=UV['quoin']; s=4; c=np.empty((h*s,w*s,3),np.float32); c[:]=(96,87,72); Hh=np.zeros((h*s,w*s),np.float32); yy_=h*s; j=0
while yy_>0:
    q=rng.uniform(2.2,2.9)*PX*s; f=.62 if j%2 else .40; sp=w*s*(f+rng.uniform(-.03,.03)) if j%3!=2 else w*s
    for a,b in((0,sp),(sp,w*s)):
        if b-a>8: draw(c,Hh,a+2,yy_-q+2,b-2,yy_-2,np.array((166,150,122))*rng.uniform(.86,1.06)+rng.normal(0,3,3),1.6,1.)
    yy_-=q; j+=1
c=relief(grain(c,.055),Hh,.12); Y=(h*s-np.arange(h*s))[:,None]/(PX*s); mo=.45*(1-smooth(Y+.6*noise(h*s,w*s,30),.3,3.4))[...,None]; put(img,c*(1-mo)+np.array((92,98,62))*mo,x,y,w,h)
put(img,dressed_strip(6,60/56),*UV['dressed']); put(img,dressed_strip(216/56,60/56,.62),*UV['shade'])
r=wall(6,68/56,quoins=(False,False)); put(img,r,*UV['rubble'])
def planks(w,h,s,n,pal,vert,k=1.):
    W_,H_=(w*s,h*s) if vert else (h*s,w*s); c=np.empty((H_,W_,3),np.float32); X=np.arange(W_)/W_*n; i=X.astype(int); t=np.array([np.array(pal[rng.integers(len(pal))])*rng.uniform(.86,1.1) for _ in range(n)]); c[:]=t[i][None]*k; e=np.minimum(X%1,1-X%1)*W_/n; c*=(1-.62*np.exp(-e/1.7))[None,:,None]
    c*=(1+.10*noise(H_,W_,1.3,60)+.06*noise(H_,W_,6,40))[...,None]; return c if vert else np.transpose(c,(1,0,2))
WD=[(112,96,78),(126,108,86),(100,86,72),(134,116,92)]; put(img,planks(216,60,4,4,WD,False),*UV['plank'])
# the doors: a pair, dark oak gone grey, with iron straps and a pale kicking board
x,y,w,h=UV['door']; s=4; W_,H_=w*s,h*s; DK=[(82,62,48),(92,70,54),(72,55,44),(88,72,58),(98,78,60)]; c=planks(w,h,s,12,DK,True); Yy,Xx=np.mgrid[0:H_,0:W_]; gy=np.clip(noise(H_,W_,5,60)*.5+.1+.5*(Yy/H_),0,1)[...,None]*.35; c=c*(1-gy)+np.array((126,114,98))*gy
f=int(.05*W_); wd=np.array((132,120,102)); c[:, W_//2-3:W_//2+4]=(20,17,15); c[:,W_//2+4:W_//2+22]*=1.12; c[:,W_//2+22:W_//2+26]*=.6
for q in(0,1):
    a,b=(f,W_//2-3) if q==0 else (W_//2+5,W_-f)
    for v in(.17,.78): t=int(v*H_); u0,u1=(a,b-60) if q==0 else (a+60,b); c[t+int(.022*H_):t+int(.022*H_)+6,u0:u1]*=.6; c[t:t+int(.022*H_),u0:u1]=(36,34,33); c[t:t+2,u0:u1]=(74,70,66); [cv2.circle(c,(p,t+8),4,(66,62,58),-1,cv2.LINE_AA) for p in range(u0+20,u1,56)]
    t=int(.90*H_); c[t:,a:b]=np.array((138,126,108))*(1+.08*noise(H_-t,b-a,60,1.5))[...,None]; c[t:t+3,a:b]*=1.15; c[t-5:t,a:b]*=.6
cv2.circle(c,(W_//2+44,int(.52*H_)),13,(40,38,36),5,cv2.LINE_AA); cv2.rectangle(c,(W_//2-70,int(.50*H_)),(W_//2+30,int(.50*H_)+12),(42,40,38),-1)
c[:f]=wd*.85; c[:,:f]=wd; c[:,-f:]=wd*.88; c[f:f+10,f:-f]*=.45; c[f:,f:f+7]*=.6; c*=(1-.35*np.exp(-Yy/(H_*.05)))[...,None]*(1-.25*smooth(Yy/H_,.93,1.))[...,None]; put(img,c,x,y,w,h)
def casement(ch,lights,cols,rows,seed):
    x,y,w,h=UV[ch]; r=np.random.default_rng(seed); s=4; W_,H_=w*s,h*s; Y,X=np.mgrid[0:H_,0:W_]; t=(Y/H_)[...,None]; g=np.array((40,45,48))*(1-t)+np.array((27,26,25))*t; g=np.broadcast_to(g,(H_,W_,3)).astype(np.float32).copy()
    P=np.array((168,158,138.)); F=int(5.5*s); f2=int(3.4*s); b=int(1.25*s); lw=(W_-2*F)/lights; gl=np.ones((H_,W_),bool)
    # each pane catches the light a little differently
    for i in range(lights):
        for a in range(cols):
            for q in range(rows): x0,x1=int(F+lw*(i+a/cols)),int(F+lw*(i+(a+1)/cols)); y0,y1=int(F+(H_-2*F)*q/rows),int(F+(H_-2*F)*(q+1)/rows); g[y0:y1,x0:x1]=g[y0:y1,x0:x1]*r.uniform(.75,1.2)+np.array((10,13,16))*max(r.normal(.2,.6),0)
    def bar(x0,y0,x1,y1,k=1.):
        g[max(y0+3,0):y1+5,max(x0+2,0):x1+4]*=.6; g[y0:y1,x0:x1]=P*k; g[y0:y0+2,x0:x1]=P*1.13*k; g[max(y1-2,0):y1,x0:x1]=P*.72*k; g[y0:y1,max(x1-2,0):x1]=P*.8*k; gl[y0:y1,x0:x1]=False
    for i in range(lights):
        L0,L1=int(F+lw*i),int(F+lw*(i+1))
        for a in range(1,cols): q=int(L0+(L1-L0)*a/cols); bar(q-b,F,q+b,H_-F)
        for q in range(1,rows): v=int(F+(H_-2*F)*q/rows); bar(L0,v-b,L1,v+b)
        bar(L0,F,L0+f2,H_-F); bar(L1-f2,F,L1,H_-F); bar(L0,F,L1,F+f2); bar(L0,H_-F-f2,L1,H_-F)
    for i in range(lights+1): q=int(F+lw*i); bar(max(q-F//2,0),0,min(q+F//2,W_),H_,.93)
    bar(0,0,W_,F,.93); bar(0,H_-F,W_,H_,.93); bar(0,0,F,H_,.93); bar(W_-F,0,W_,H_,.93)
    g*=(1-.45*np.exp(-Y/(H_*.06)))[...,None]*(1+.03*r.normal(size=(H_,W_)))[...,None]; put(img,g,x,y,w,h); glass[y:y+h,x:x+w]=cv2.resize(gl.astype(np.uint8),(w,h),interpolation=cv2.INTER_AREA)>0
casement('winA',3,2,3,3); casement('winB',2,2,3,5); casement('dorm',2,2,2,8)
x,y,w,h=UV['hatch']; c=planks(w,h,4,6,DK,True); c[:12]=wd*.8; c[-12:]=wd*.7; c[:,:12]=wd; c[:,-12:]=wd*.85
for v in(.2,.72): a=int(v*h*4); c[a+9:a+13,12:-80]*=.6; c[a:a+9,12:-80]=(38,36,34)
put(img,c,x,y,w,h)
# split logs, end on
x,y,w,h=UV['logs']; s=4; W_,H_=w*s,h*s; c=np.empty((H_,W_,3),np.float32); c[:]=(30,25,21); pts=[]
for _ in range(9000):
    p=rng.uniform((0,0),(W_,H_)); q=rng.uniform(17,34)
    if all(np.hypot(*(p-o))>.72*(q+z) for o,z in pts): pts.append((p,q))
for p,q in pts:
    col=np.array([(178,142,98),(160,124,84),(190,156,112),(146,114,82),(134,108,84)][rng.integers(5)])*rng.uniform(.82,1.08); n=7; an=np.sort(rng.uniform(0,2*np.pi,n)) if rng.random()<.0 else np.arange(n)*2*np.pi/n+rng.uniform(0,1); rad=q*rng.uniform(.82,1.08,n)
    if rng.random()<.6: cut=rng.uniform(0,6.28); rad=np.where(np.cos(an-cut)>.2,rad*.45/np.maximum(np.cos(an-cut),.45),rad)
    P=np.stack([p[0]+np.cos(an)*rad,p[1]+np.sin(an)*rad],-1); cv2.fillPoly(c,[(P*16).astype(np.int32)],(66,52,40),cv2.LINE_AA,4); P2=p+(P-p)*.84; cv2.fillPoly(c,[(P2*16).astype(np.int32)],tuple(float(v) for v in col),cv2.LINE_AA,4); cv2.ellipse(c,tuple(int(v) for v in p),(int(q*.4),int(q*.36)),0,0,360,tuple(float(v)*.84 for v in col),2,cv2.LINE_AA)
put(img,grain(c,.06),x,y,w,h)
for ch,col in(('iron',(48,48,47)),('dark',(24,22,21)),('pot',(120,80,60)),('copper',(196,176,128))): x,y,w,h=UV[ch]; c=np.empty((h*3,w*3,3),np.float32); c[:]=col; put(img,grain(c,.07),x,y,w,h)
# ---- shade, worked out from the shape, for the faces that have a place to themselves
allT=np.concatenate([np.array([t[0] for t in v]) for v in out.values()]); c3=lambda a:np.ascontiguousarray(np.stack([a[...,0],-a[...,2],a[...,1]],-1)/8,np.float32)
g_=np.array([[[-300,0,-300],[-300,0,300],[300,0,300]],[[-300,0,-300],[300,0,300],[300,0,-300]]],float); TT=c3(np.concatenate([allT,g_]))
def occ(P,n): P=c3(P); Nn=np.ascontiguousarray(np.tile(np.float32([n[0],-n[2],n[1]]),(len(P),1))); return occl(TT,P,Nn,260,1)
Sx=np.hypot(HZ+OV,(HZ+OV)*S); st=4
def bake(ch,f,n,k=.62):
    x,y,w,h=UV[ch]; gx,gy=np.meshgrid(np.arange(st/2,w,st),np.arange(st/2,h,st)); n=np.array(n,float); n/=np.linalg.norm(n); P=np.stack([f(a/PX,(h-b)/PX) for a,b in zip(gx.ravel(),gy.ravel())])+n*.06; q=occ(P,n).reshape(gx.shape); q=np.clip(cv2.GaussianBlur(q,(0,0),1.)/np.percentile(q,88),0,1.04); q=cv2.resize(q,(w,h),interpolation=cv2.INTER_CUBIC); img[y:y+h,x:x+w]*=(1-k*(1-np.clip(q,0,1)))[...,None]
bake('front',lambda u,v:V(u-HX-.2,v,HZ),(0,0,1)); bake('back',lambda u,v:V(HX+.2-u,v,-HZ),(0,0,-1)); bake('gabR',lambda u,v:V(HX,v,HZ+.3-u),(1,0,0)); bake('gabL',lambda u,v:V(-HX,v,u-HZ-.3),(-1,0,0))
for ch,s in(('roofF',1),('roofB',-1)): bake(ch,lambda u,v,s=s:V(s*(u/80*76.8-HX),RI+TH-S*(HZ+OV)*(1-v/30.86),s*(HZ+OV)*(1-v/30.86)),(0,1,s*S))
# ---- the figures of the date: ten tiles of the same stone, cut with a chisel
DX,DY,DW,DH=568,958,30,60; x,y,w,h=UV['gabR']; u0,v0=int(x+(20.7-3.8)*PX),int(y+h-32.8*PX); stone=img[v0:v0+int(3.8*PX),u0:u0+int(7.6*PX)].reshape(-1,3).mean(0)
F_=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf',46*4); top=F_.getbbox('0',anchor='ls')
for k in range(10):
    c=np.empty((DH*4,DW*4,3),np.float32); c[:]=stone; c=grain(c,.035); im=Image.new('L',(DW*8,DH*4)); ImageDraw.Draw(im).text((DW*4,DH*2-(top[1]+top[3])/2),str(k),font=F_,fill=255,anchor='ms'); t=cv2.resize(np.asarray(im)[:,DW*2:DW*6],(DW*4,DH*4)).astype(np.float32)/255; g=np.asarray(im).astype(np.float32)/255; bb=np.where(g.max(0)>.5)[0]; wd_=bb[-1]-bb[0]+1; k_=min(1,DW*4*.86/wd_); n_=int(round(DW*8*k_)); g=cv2.resize(g,(n_,DH*4),interpolation=cv2.INTER_AREA); m0=n_//2-DW*2; t=g[:,m0:m0+DW*4] if m0>=0 else np.pad(g,((0,0),(-m0,DW*4-n_+m0)))
    c=relief(c*(1-.58*t[...,None]),-t*2.2,.13,1.2); put(img,c,DX+k*38,DY,DW,DH)
Image.fromarray(np.dstack([img.clip(0,255),np.zeros((A,A))]).round().astype(np.uint8),'RGBA').save(ART_TEX+N+'.png'); t2=np.zeros((A,A,4),np.uint8); t2[...,3]=255; t2[...,1]=np.where(glass,110,5); Image.fromarray(t2,'RGBA').save(ART_TEX+N+'2.png')
import material
K={c:(1.6 if c[:2]!='ch' and c!='brick' else .9,232,0,'soft') for c in('front','back','gabL','gabR','rubble','quoin','brick','ch0','ch1','ch2','ch3')}; K.update({c:(1.6,218,0,'soft') for c in('roofF','roofB')}); K.update(door=(.8,215,0),hatch=(.8,215,0),winA=(.6,190,0),winB=(.6,190,0),dorm=(.6,190,0),dressed=(.8,230,0),shade=(.8,230,0),plank=(.8,226,0),logs=(1.1,232,0),iron=(.4,150,90),dark=(.3,235,0),copper=(.3,90,120),pot=(.5,220,0))
material.make(N,[(*UV[c],*v) for c,v in K.items()]+[(DX+k*38,DY,DW,DH,1.0,232,0,'soft') for k in range(10)])
def geo(L_):
    V_,I,sn=[],[],{}
    for p,uv,n in L_:
        for k in range(3):
            key=(*np.round(p[k],3),*np.round(n[k],3),*np.round(np.asarray(uv[k])/A,5))
            if key not in sn: sn[key]=len(V_); V_.append(key)
            I.append(sn[key])
    return np.array(V_,'<f4').reshape(-1,8),np.array(I,'<i4')
b=bytearray(52); put_=lambda x:(len(b),b.extend(x))[0]
def node(name,g,kids,off=(0.,0.,0.)):
    V_,I=g; o=put_(bytes(52)); n=put_(name.encode()+b'\0'); b.extend(bytes(-len(b)%4)); v=put_(V_.tobytes()) if len(V_) else 0; i=put_(I.tobytes()) if len(I) else 0; ks=[node(*k) for k in kids]; c=put_(struct.pack(f'<{len(ks)}i',*ks)) if ks else 0
    b[o:o+52]=struct.pack('<10i3f',n,len(ks),c,len(V_),v,0,0,len(I),i,0,*off); return o
gs={str(k):geo(out[k]) for k in sorted(out)}
years=[]
for p,ds in enumerate(((1,),(8,9),range(10),range(10))):
    for q in ds:
        a_=-3.8+1.9*p; P=[V(HX+.05,y_,-u) for u,y_ in((a_,29.),(a_+1.9,29.),(a_+1.9,32.8),(a_,32.8))]; T=[(DX+q*38+i*DW,DY+DH-j*DH) for i,j in((0,0),(1,0),(1,1),(0,1))]; n=[(1.,0,0)]*3
        years.append(('year%d_%d'%(p+1,q),geo([([P[i] for i in f],[T[i] for i in f],n) for f in((0,1,2),(0,2,3))]),[]))
r=node('base',geo([]),[(k,g,[]) for k,g in gs.items()]+years+[('smoke',geo([]),[],(CX,Y1+4.4,CZ))]); a_=put_(N.encode()+b'.png\0'); c_=put_(N.encode()+b'2.png\0')
b[:52]=struct.pack('<12si5f4i',b'Spring unit\0',0,60.,88.,0.,30.,0.,r,0,a_,c_); open(ART_OBJ+N+'.s3o','wb').write(b); print(len(b),sum(len(g[1])//3 for g in gs.values()),sum(len(g[0]) for g in gs.values()))
