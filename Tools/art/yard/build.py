"""The builder's yard: model and textures. python3 yard/build.py"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import paint; from paint import *
_n=(noise,smooth,relief,draw,grain); from ymodel import *; noise,smooth,relief,draw,grain=_n
paint.rng=rng=np.random.default_rng(1851); S=3; E=PX*S
img=np.empty((A,A,3),np.float32); img[:]=(88,78,66); mask=np.full((A,A),255,np.float32); refl=np.full((A,A),5,np.float32)
def blank(c): x,y,w,h=UV[c]; return w*S,h*S
def place(c,a): paint.put(img,a,*UV[c])
WOOD=[(134,123,106),(120,111,98),(146,133,112),(108,99,87),(128,112,92),(98,90,80),(140,128,110),(116,98,78)]
def grainy(w,h,vert,k=1.): a,b=(1.3,70) if vert else (70,1.3); return 1+k*(.10*noise(h,w,a,b)+.05*noise(h,w,a*4,b))
def boards(w,h,wmin=1.5,wmax=2.9,dark=1.,new=.05,vert=True):
    """boards of all sorts, side by side; gaps, splits, nails"""
    if not vert: return np.transpose(boards(h,w,wmin,wmax,dark,new,True),(1,0,2))
    c=np.empty((h,w,3),np.float32); c[:]=(34,30,27); x=0.
    while x<w:
        bw=rng.uniform(wmin,wmax)*E; a,b=int(x),int(min(x+bw,w)); r_=rng.random(); base=np.array((176,142,96) if r_<new else WOOD[rng.integers(8)])*rng.uniform(.86,1.1)*dark
        if b-a>3:
            c[:,a:b]=base; X=np.arange(b-a); e=np.minimum(X,b-a-1-X); c[:,a:b]*=(1-.42*np.exp(-e/2.2))[None,:,None]; c[:,a:a+3]*=1.14
            if rng.random()<.3: j=int(rng.uniform(.2,.8)*h); c[j-2:j+2,a:b]*=.4; c[j:,a:b]*=rng.uniform(.82,1.12)
            if rng.random()<.35: kx=int(rng.uniform(a+3,b-3)); y0=int(rng.uniform(0,h*.7)); c[y0:y0+int(rng.uniform(.1,.3)*h),kx:kx+2]*=.42
        c[:,max(b-1,0):b+int(rng.choice([1,2,3,6],p=[.4,.35,.2,.05]))]=(30,27,24); x+=bw+2
    return c*grainy(w,h,True)[...,None]
def moss(c,m,col=(92,102,56)): m=np.clip(m,0,1)[...,None]; return c*(1-m)+np.array(col)*(.55+.45*c.mean(2,keepdims=True)/110)*m
def knot(c,n):
    h,w=c.shape[:2]
    for _ in range(n): p=(int(rng.uniform(0,w)),int(rng.uniform(0,h))); cv2.ellipse(c,p,(int(rng.uniform(3,6)),int(rng.uniform(5,9))),0,0,360,tuple(float(v) for v in np.array((62,50,38))*rng.uniform(.8,1.2)),-1,cv2.LINE_AA)
def rail(c,y,t=1.0,x0=0,x1=None,col=(104,94,80)):
    h,w=c.shape[:2]; x1=x1 or w; a,b=int(h-(y+t)*E),int(h-y*E); s=np.array(col)*grainy(x1-x0,b-a,False)[...,None]; s[:4]*=1.2; s[-5:]*=.65; c[a:b,x0:x1]=s; c[b:b+7,x0:x1]*=.62
def nails(c,ys,step=2.1):
    h,w=c.shape[:2]
    for y in ys:
        for x in np.arange(.8*E,w,step*E): p=(int(x+rng.uniform(-6,6)),int(h-y*E+rng.uniform(-3,3))); cv2.circle(c,p,2,(48,38,32),-1); c[p[1]:p[1]+22,max(p[0]-1,0):p[0]+2]*=.86
def wallwood(ch,eave):
    w,h=blank(ch); c=boards(w,h); knot(c,int(w*h/E/E/30)); nails(c,(4.5,13.,20.5)); Y=(h-np.arange(h))[:,None]/E; n=noise(h,w,40,24)
    c*=(1-.36*(1-smooth(Y+1.2*n,1.6,6.5)))[...,None]; c=moss(c,.42*(1-smooth(Y+1.6*n,2.,6.)))        # wet feet
    return c,Y,n
# the two long walls
c,Y,n=wallwood('sideW',20)
def patchboards(c,x,y,w,h,vert,new=.6,dark=1.,ang=0):    # nailed over the top
    H,W=c.shape[:2]; p=boards(int(w*E),int(h*E),1.6,2.6,dark,new,vert); a,b=int(H-(y+h)*E),int(x*E); c[a+8:a+8+p.shape[0],b+6:b+6+p.shape[1]]*=.55; c[a:a+p.shape[0],b:b+p.shape[1]]=p; 
    for u in(.06,.94):
        for v in np.arange(.8,(h if not vert else w),1.9): q=(int(b+u*w*E),int(a+v*E)) if not vert else (int(b+v*E),int(a+u*h*E)); cv2.circle(c,q,2,(40,33,29),-1)
patchboards(c,8,8,9,5.5,False,.35); patchboards(c,33,3,6.5,9,False,.15,.85); rail(c,18.6,1.1)
sh=1-.5*np.exp(-np.clip(21.-Y,0,None)/1.6); c*=sh[...,None]; place('sideW',c)
c,Y,n=wallwood('sideE',19)
def window(c,x,y,w,h,boarded=False):
    H=c.shape[0]; a,b,a1,b1=int(H-(y+h)*E),int(x*E),int(H-y*E),int((x+w)*E); f=int(.55*E); c[a-f:a1+f,b-f:b1+f]=np.array((120,112,98))*grainy(b1-b+2*f,a1-a+2*f,False)[...,None]; c[a1+f:a1+f+8,b-f:b1+f]*=.5
    g=np.linspace(1.15,.75,a1-a)[:,None,None]*np.array((40,46,48)); c[a:a1,b:b1]=g
    for k in(1,2): q=b+(b1-b)*k//3; c[a:a1,q-4:q+4]=(128,120,106)
    q=(a+a1)//2; c[q-4:q+4,b:b1]=(128,120,106); cv2.fillPoly(c,[np.array([[b+6,a+6],[b+(b1-b)//3-6,a+8],[b+(b1-b)//4,a+(a1-a)//3],[b+8,a+(a1-a)//2-8]])],(18,19,19)); c[a:a+8,b:b1]*=.5
    if boarded:
        for s,v in((-.06,.25),(.09,.68)): p=np.array([[b-20,a+(a1-a)*v-14],[b1+20,a+(a1-a)*(v+s)-14],[b1+20,a+(a1-a)*(v+s)+16],[b-20,a+(a1-a)*v+16]]); cv2.fillPoly(c,[p.astype(np.int32)],(142,124,98),cv2.LINE_AA)
window(c,40.5,8.5,6,6.5,True); window(c,14,8,7,6.5)
dk=smooth(Y,12.5,15.5)*.0; c*=(1-.5*np.exp(-np.clip(20.-Y,0,None)/1.6))[...,None]
xx=np.arange(c.shape[1])[None]/E; under=((xx>4.4)&(xx<41.4)); c*=(1-.34*cv2.GaussianBlur(np.repeat(under.astype(np.float32),c.shape[0],0),(0,0),18)*(1-smooth(Y,16,18.5)))[...,None]; place('sideE',c)     # in the lean-to's shade
# gables: vertical boards below, lapped boards above
for ch in('gabF','gabB'):
    c,Y,n=wallwood(ch,20); H,W=c.shape[:2]; top=int(H-21.6*E); up=boards(W,top,1.7,2.3,.94,.03,False); lap=np.arange(top)%(2.*E)/(2.*E); up*=(.86+.2*lap)[:,None,None]; c[:top]=up; rail(c,20.8,1.2)
    if ch=='gabF':
        a,b=int(H-19.2*E),int(H-1*E); l,r_=int(9.6*E),int(27.6*E); c[a:b,l:r_]=(20,18,17); g=np.linspace(0,1,b-a)[:,None,None]; c[a:b,l:r_]=(1-g)*np.array((16,15,14))+g*np.array((40,35,30)); f=int(1.1*E)
        c[a-f:a,l-f:r_+f]=np.array((112,102,86))*grainy(r_-l+2*f,f,False)[...,None]; c[a:b,l-f:l]=np.array((104,95,80))*grainy(f,b-a,True)[...,None]; c[a:b,r_:r_+f]=np.array((100,90,76))*grainy(f,b-a,True)[...,None]
        # a board over the door, for a sign; and the loft hatch
        y0=int(H-24.2*E); s=boards(int(13*E),int(2.6*E),2.2,2.8,1.05,0,False)*.55+np.array((62,82,74))*.5; c[y0+5:y0+5+s.shape[0],int(12.3*E):int(12.3*E)+s.shape[1]]*=.5; c[y0:y0+s.shape[0],int(12*E):int(12*E)+s.shape[1]]=s
        window(c,16.4,26.2,3.6,3.4)
    else: patchboards(c,20,6,8,8,True,.3,.9); patchboards(c,6.5,12,10,3,False,.5)
    Xc=abs(np.arange(W)[None]/E-18.9)/18.6; roofy=20+(1-Xc)*13.; c*=(1-.5*np.exp(-np.clip(roofy-Y+2,0,None)/1.7))[...,None]; place(ch,c)
# the doors: ledged, old green paint coming off
w,h=blank('door'); c=boards(w,h,1.4,2.,1.,0); g=np.clip(noise(h,w,5,30)*.5+noise(h,w,14)*.4+.75,0,1)[...,None]*.8; c=c*(1-g)+np.array((66,86,74))*(c.mean(2,keepdims=True)/115)*g; c[:,w//2-3:w//2+3]=(22,20,19)
for y in(3,17.5): rail(c,y,1.5,col=(74,86,76))
for l in(0,w//2): cv2.line(c,(l+16,int(h-4.4*E)),(l+w//2-16,int(h-17.6*E)),(66,76,68),int(1.0*E),cv2.LINE_AA)
for y in(4,18.4):
    for l,s in((0,1),(w,-1)): cv2.line(c,(l,int(h-y*E)),(l+s*int(5.6*E),int(h-y*E)),(44,36,32),9)
Y=(h-np.arange(h))[:,None]/E; c*=(1-.35*(1-smooth(Y+noise(h,w,20),.5,4)))[...,None]; place('door',c)
# ---- pantiles: rows of them, some slipped, some gone
def pantiles(ch,seed):
    w,h=blank(ch); r=np.random.default_rng(seed); c=np.empty((h,w,3),np.float32); c[:]=(46,38,32); P=[(150,88,62),(136,78,56),(160,100,72),(122,70,54),(144,94,72),(108,68,56),(164,112,84),(128,92,76)]
    for y in np.arange(0,h,1.9*E): c[int(y):int(y)+12]=(92,76,58)
    rows=13; rh_=h/rows; tw=1.75*E; 
    for j in range(rows):
        for i in range(-1,int(w/tw)+1):
            q=r.random()
            if q<.016: continue
            slip=r.uniform(.25,.6)*rh_ if q<.045 else r.normal(0,2.2); x0=int(i*tw+r.normal(0,1.2)); y0=int(j*rh_-4+slip); hh=int(rh_*1.12); ww=int(tw)+1; X=np.arange(ww)/ww; prof=.74+.42*np.sin(np.pi*np.clip(X*1.45,0,1))-.36*np.exp(-((X-.86)/.09)**2); yy=np.arange(hh)/hh
            t=np.array(P[r.integers(8)])*r.uniform(.84,1.1)*prof[None,:,None]*(.80+.26*yy)[:,None,None]; a0,b0=max(y0,0),min(y0+hh,h); l0,l1=max(x0,0),min(x0+ww,w)
            if a0>=b0 or l0>=l1: continue
            c[a0:b0,l0:l1]=t[a0-y0:b0-y0,l0-x0:l1-x0]
            if b0<h: c[b0:b0+5,l0:l1]*=.45
    Yv=np.arange(h)[:,None]/h; c=grain(c,.06); f=np.clip(noise(h,w,22,40)*.4+noise(h,w,4)*.3-.45+.35*Yv,0,1)*.42; c=c*(1-f[...,None])+np.array((74,62,54))*f[...,None]
    c=moss(c,np.clip(noise(h,w,16)*.6+noise(h,w,4)*.5-1.05+.55*Yv,0,.62),(98,108,54)); li=np.clip(noise(h,w,3.2)+.4*noise(h,w,20)-1.75,0,.5)[...,None]; c=c*(1-li)+np.array((158,152,120))*li; c[:30]*=np.linspace(.6,1,30)[:,None,None]; place(ch,c)
    # the eaves: each tile ends where it likes
    x,y,W,H=UV[ch]; m=np.ones((H,W),np.float32)
    for i in range(int(W/(1.75*PX))+1): d=int(r.choice([0,1,2,3,5,9],p=[.22,.26,.22,.16,.1,.04])); a=int(i*1.75*PX); m[H-3-d:,a:int(a+1.75*PX)]=0; m[H-4-d:H-3-d,int(a+1.2*PX):int(a+1.75*PX)]=0
    mask[y:y+H,x:x+W]=m*255
pantiles('roof1',5); pantiles('roof2',9)
# ---- the fence, cut out: no two boards the same height, some gone, rails behind
w,h=blank('fence'); f=boards(w,h,1.2,2.4,.98,.05); knot(f,80); m=np.zeros((h,w),np.float32); back=np.empty_like(f); back[:]=(70,62,54); bm=np.zeros_like(m)
for y in(3.,8.2): a,b=int(h-(y+.95)*E),int(h-y*E); back[a:b]=np.array((96,86,72))*grainy(w,b-a,False)[...,None]; back[a:a+3]*=1.2; bm[a:b]=1
x=0.
while x<w:
    bw=rng.uniform(1.3,2.4)*E; a,b=int(x),int(min(x+bw,w)); q=rng.random(); top=rng.normal(9.9,.75) if q>.09 else rng.uniform(4.6,7.5)
    if rng.random()>.045:
        sl=rng.uniform(-.5,.5) if q>.09 else rng.uniform(-1.6,1.6); base=np.array((168,138,96) if rng.random()<.05 else WOOD[rng.integers(8)])*rng.uniform(.82,1.12); xs=np.arange(a,b)
        for X in xs: t=top+sl*((X-a)/max(b-a,1)-.5)+(rng.uniform(-.35,.35) if q<.09 else 0); m[int(h-min(t,11.6)*E):,X]=1
        f[:,a:b]=base*(1-.4*np.exp(-np.minimum(xs-a,b-1-xs)/2.2))[None,:,None]; m[:,max(b-1,0):b+1]=0
    x+=bw+rng.choice([2,4,8,16],p=[.45,.35,.15,.05])
f*=grainy(w,h,True)[...,None]; nails(f,(3.5,8.7),1.9); Y=(h-np.arange(h))[:,None]/E; f=moss(f*(1-.3*(1-smooth(Y+noise(h,w,24),1.2,4.6)))[...,None],.5*(1-smooth(Y+1.1*noise(h,w,20),1.,4.2)))
f=np.where(m[...,None]>.5,f,back); m=np.maximum(m,bm); place('fence',f); x,y,W,H=UV['fence']; mask[y-4:y+H+4,x:x+W+4]=0; mask[y:y+H,x:x+W]=cv2.resize(m,(W,H),interpolation=cv2.INTER_AREA)*255; mask[y+H:y+H+4,x:x+W]=mask[y+H-1,x:x+W]
# ---- tin, planks, stacks
w,h=blank('tin'); X=np.arange(w)/E; c=np.empty((h,w,3),np.float32); c[:]=(122,120,116); c*=(.76+.4*(.5+.5*np.cos(X/.78*2*np.pi)))[None,:,None]; ru=np.clip(noise(h,w,9,50)*.6+noise(h,w,30)*.6+.15,0,1)[...,None]*.85; c=c*(1-ru)+np.array((134,76,46))*(c.mean(2,keepdims=True)/108)*ru; dk=np.clip(noise(h,w,6,24)-1.1,0,1)[...,None]*.5; c=c*(1-dk)+np.array((70,44,34))*dk; place('tin',grain(c,.05))
w,h=blank('plank'); c=np.empty((h,w,3),np.float32); y=0; k=0
while y<h:
    b=min(y+int(2.35*E),h); c[y:b]=np.array(WOOD[k%8])*rng.uniform(.95,1.12); k+=1; y=b
c*=grainy(w,h,False,1.2)[...,None]; ck=np.clip(noise(h,w,70,.9)-1.6,0,1)[...,None]*.5; c*=1-ck; place('plank',c)
SAWN=[(188,152,104),(174,138,94),(198,166,120),(160,130,94),(182,150,112),(150,126,98),(192,156,102)]
w,h=blank('pside'); c=np.empty((h,w,3),np.float32); c[:]=(40,32,26); t=.62*E; y=h
j=0
while y>0:
    a=int(y-t); 
    if a<0: break
    x=0
    if j%5==4:                                   # sticks between the layers, to let the air through
        c[a:int(y)]=(34,28,23)
        for q in np.arange(2,w/E,8.): u=int((q+rng.uniform(-.5,.5))*E); c[a:int(y),u:u+20]=(150,120,84)
    else:
        while x<w:
            l=rng.uniform(18,44)*E; b=int(min(x+l,w)); s=np.array(SAWN[rng.integers(7)])*rng.uniform(.86,1.08); c[a+2:int(y),int(x):b]=s; c[a+2:a+4,int(x):b]*=1.12; c[int(y)-4:int(y),int(x):b]*=.7; c[a:int(y),max(b-3,0):b]*=.35; x+=l
    y-=t; j+=1
c*=grainy(w,h,False,.8)[...,None]; place('pside',c)
w,h=blank('pend'); c=np.empty((h,w,3),np.float32); c[:]=(38,30,25); y=h; j=0
while y-t>0:
    a=int(y-t); x=rng.uniform(-1,0)*E
    if j%5==4: c[a:int(y)]=(140,112,80)
    else:
        while x<w:
            l=rng.uniform(1.3,2.1)*E; u,b=int(max(x,0)),int(min(x+l,w)); s=np.array(SAWN[rng.integers(7)])*rng.uniform(.74,1.0); c[a+2:int(y)-1,u:max(b-3,u)]=s; x+=l
    y-=t; j+=1
place('pend',grain(c,.07))
BR=[(152,78,56),(138,68,50),(164,92,66),(126,62,48),(146,84,64),(112,58,48),(170,102,76),(134,80,66)]
w,h=blank('brick'); c=np.empty((h,w,3),np.float32); c[:]=(44,30,26); Hh=np.zeros((h,w),np.float32); ch_=.72*E; j=0; y=h
while y>0:
    head=j%3==2; l=(.98 if head else 1.98)*E; x=-rng.uniform(.2,.9)*l
    while x<w: draw(c,Hh,x+1.5+rng.normal(0,.7),y-ch_+1.4,x+l-1.5,y-1,np.array(BR[rng.integers(8)])*rng.uniform(.84,1.1),1.1,.7); x+=l
    y-=ch_; j+=1
c=relief(grain(c,.07),Hh,.09); wh=np.clip(noise(h,w,14)-1.1,0,1)[...,None]*.35; place('brick',c*(1-wh)+np.array((184,164,146))*wh)
w,h=blank('btop'); c=np.empty((h,w,3),np.float32); c[:]=(48,33,28); Hh=np.zeros((h,w),np.float32); y=0; j=0
while y<h:
    x=-rng.uniform(.2,.9)*2*E
    while x<w: draw(c,Hh,x+1.5,y+1.5,x+1.98*E-1.5,y+.98*E-1.5,np.array(BR[rng.integers(8)])*rng.uniform(.95,1.2),1.4,.7); x+=1.98*E
    y+=.98*E; j+=1
place('btop',relief(grain(c,.07),Hh,.08))
w,h=blank('bark'); c=np.empty((h,w,3),np.float32); c[:]=(96,80,64); c*=(1+.2*noise(h,w,34,2.4)+.1*noise(h,w,8,3))[...,None]; place('bark',moss(c,np.clip(noise(h,w,30,14)-.9,0,.4)))
w,h=blank('logend'); Yy,Xx=np.mgrid[0:h,0:w]; r=np.hypot(Xx-w*.48,Yy-h*.52)/(w/2); c=np.empty((h,w,3),np.float32); c[:]=(192,156,108); c*=(1+.10*np.sin(r*46+noise(h,w,16)))[...,None]; c[r>.88]=(80,66,52); place('logend',grain(c,.05))
w,h=blank('barrel'); c=boards(w,h,.9,1.2,.8,0); yy=np.arange(h)/h
for q in(.08,.33,.70,.93): a=int(q*h); c[a:a+12]=(52,48,46); c[a+12:a+16]*=.5
place('barrel',c)
w,h=blank('canvas'); c=np.empty((h,w,3),np.float32); c[:]=(118,112,92); c*=(1+.10*noise(h,w,14,40)+.08*noise(h,w,40,12))[...,None]; place('canvas',grain(c,.04))
w,h=blank('dark'); c=np.empty((h,w,3),np.float32); c[:]=(42,39,37); place('dark',grain(c,.1))
# undressed stone: rough blocks in courses that are anything but even, the same stone as the block that folk carry. (With dice of its own)
paint.rng=rs=np.random.default_rng(1852); GRIT=[(146,130,100),(132,118,94),(152,136,106),(120,108,88),(138,124,102),(128,110,84)]
for ch_,ry,rx in(('stone',(1.35,2.1),(1.8,3.6)),('stop',(1.5,2.1),(2.,3.4))):
    w,h=blank(ch_); c=np.empty((h,w,3),np.float32); c[:]=(40,35,30); Hh=np.zeros((h,w),np.float32); y=float(h)
    while y>0:
        t=rs.uniform(*ry)*E; x=-rs.uniform(0,2)*E
        while x<w: l=rs.uniform(*rx)*E; d_=rs.uniform(0,.22)*E; draw(c,Hh,x+2,y-t+2+d_,x+l-2,y-2,np.array(GRIT[rs.integers(6)])*rs.uniform(.8,1.1),5.,1.2); x+=l
        y-=t
    c=relief(c*(1+.09*noise(h,w,5)+.07*noise(h,w,20))[...,None],Hh+.5*noise(h,w,7),.06); place(ch_,moss(grain(c,.06),np.clip(noise(h,w,26)*.5-.35,0,.3)))
w,h=blank('rock'); c=np.empty((h,w,3),np.float32); c[:]=GRIT[0]; place('rock',grain(relief(c*(1+.10*noise(h,w,9)+.08*noise(h,w,30))[...,None],1.*noise(h,w,8)+.5*noise(h,w,3),.06),.07))
paint.rng=rng
# take the edge off the reds
for c_,k in(('roof1',.26),('roof2',.26),('brick',.24),('btop',.24),('tin',.30)):
    x,y,w,h=UV[c_]; q=img[y:y+h,x:x+w]; g=q.mean(2,keepdims=True)*np.array((1.05,.98,.9)); img[y:y+h,x:x+w]=(q*(1-k)+g*k)*.95
# ---- out
Image.fromarray(np.dstack([img.clip(0,255),0*mask]).round().astype(np.uint8),'RGBA').save(ART_TEX+'log_buildersyard.png'); Image.fromarray(np.dstack([0*mask,refl,0*mask,mask]).round().astype(np.uint8),'RGBA').save(ART_TEX+'log_buildersyard2.png')
def geo(L_):
    V,I,sn=[],[],{}
    for p,uv,n in L_:
        for k in range(3):
            key=(*np.round(p[k],3),*np.round(n[k],3),*np.round(np.asarray(uv[k])/A,5))
            if key not in sn: sn[key]=len(V); V.append(key)
            I.append(sn[key])
    return np.array(V,'<f4').reshape(-1,8),np.array(I,'<i4')
b=bytearray(52); put_=lambda x:(len(b),b.extend(x))[0]
def node(name,g,kids):
    V,I=g; o=put_(bytes(52)); n=put_(name.encode()+b'\0'); b.extend(bytes(-len(b)%4)); v=put_(V.tobytes()) if len(V) else 0; i=put_(I.tobytes()) if len(I) else 0; ks=[node(*k) for k in kids]; c=put_(struct.pack(f'<{len(ks)}i',*ks)) if ks else 0
    b[o:o+52]=struct.pack('<10i3f',n,len(ks),c,len(V),v,0,0,len(I),i,0,0.,0.,0.); return o
gs={str(k):geo(v) for k,v in out.items()}; r=node('base',geo([]),[(k,g,[]) for k,g in gs.items()]); a_=put_(b'log_buildersyard.png\0'); c_=put_(b'log_buildersyard2.png\0')
b[:52]=struct.pack('<12si5f4i',b'Spring unit\0',0,72.,40.,0.,16.,0.,r,0,a_,c_); open(ART_OBJ+'log_buildersyard.s3o','wb').write(b); print(len(b),sum(len(g[1])//3 for g in gs.values()),sum(len(g[0]) for g in gs.values()))

# ---- normals and roughness
import material; Y=UV
k=dict(sideE=(1.,228,0),sideW=(1.,228,0),door=(.8,205,0),gabF=(1.,228,0),gabB=(1.,228,0),roof1=(1.7,222,0,'roll'),roof2=(1.7,222,0,'roll'),fence=(1.,230,0),tin=(1.5,140,110,'sheet'),plank=(.7,226,0),pend=(1.,225,0),pside=(1.1,222,0),brick=(1.5,232,0,'soft'),btop=(1.5,232,0,'soft'),bark=(1.1,240,0),logend=(.6,225,0),barrel=(1.,205,0),canvas=(.12,245,0),dark=(.2,170,60),stone=(1.4,236,0,'soft'),stop=(1.4,236,0,'soft'),rock=(1.1,236,0))
material.make('log_buildersyard',[(*Y[c],*v) for c,v in k.items()])
