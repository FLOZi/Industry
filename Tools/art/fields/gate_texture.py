import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, cv2
rng=np.random.default_rng(11); N=512; H=416   # sides: rows 0..415, wrapping in u
def noise(su,sv,h=H,w=N):  # gaussian-filtered noise, periodic in both, unit variance
    f=np.fft.rfft2(rng.normal(size=(h,w))); fy=np.fft.fftfreq(h)[:,None]; fx=np.fft.rfftfreq(w)[None]
    n=np.fft.irfft2(f*np.exp(-2*np.pi**2*((fx*su)**2+(fy*sv)**2)),s=(h,w)); return (n-n.mean())/n.std()
V,U=np.mgrid[0:H,0:N].astype(np.float32)
du=lambda c:(U-c+N/2)%N-N/2
warp=noise(40,90)*5+noise(14,70)*1.6
knots=[(105,190,15),(330,95,12),(420,265,17)]   # u, v, radius
for ku,kv,r in knots:
    d=du(ku); g=np.exp(-((V-kv)/(r*2.6))**2)
    warp+=-np.sign(d)*r*g*np.exp(-np.abs(d)/(r*2.2))*1.15
def samp(a): return cv2.remap(np.concatenate([a]*3,1).astype(np.float32),((U+warp)%N+N).astype(np.float32),V,cv2.INTER_LINEAR)
broad,mid,fine=samp(noise(16,160)),samp(noise(4,120)),samp(noise(1.1,60))
tone=.50+.10*broad+.10*mid+.075*fine+.03*noise(.7,1.2)
# weathering cracks: thin, long, tapering
crack=np.zeros((H,N),np.float32); wu=(U+warp)
for cu,top,bot,w,dep in [(40,0,150,3.2,1),(92,220,400,2.2,.8),(150,0,95,2.4,.9),(205,60,330,2.4,.85),(262,0,210,3,1),(300,240,410,2,.7),(372,10,170,2.4,.9),(398,180,400,2.2,.8),(470,0,260,3,1),(500,150,380,1.8,.7)]+[(rng.uniform(0,N),(t:=rng.uniform(0,300)),t+rng.uniform(40,120),1.2,.5) for _ in range(26)]:
    s=np.clip((V-top)/(bot-top),0,1); ww=w*np.where((V<top)|(V>bot),0,np.clip(np.sin(np.pi*np.clip(s*.85+(.15 if top>0 else .4),0,1)),0,1)**.6)
    d=np.abs((wu-cu+N/2)%N-N/2); crack=np.maximum(crack,dep*np.clip(1.4-d/np.maximum(ww,1e-3),0,1)*(ww>.15))
ramp_x=np.array([0,.22,.4,.55,.72,1]); ramp=np.array([[62,44,34],[104,80,60],[138,113,92],[163,141,115],[187,171,148],[218,204,184]],float)
def col(t): return np.stack([np.interp(np.clip(t,0,1),ramp_x,ramp[:,k]) for k in range(3)],-1)
im=col(tone)
for ku,kv,r in knots:
    rr=np.hypot(du(ku),(V-kv)/1.35); ring=.5+.5*np.sin(rr*1.15+noise(6,6)*.7)
    m=np.clip((r-rr)/4,0,1)[...,None]; im=im*(1-m)+col(.12+.30*ring+.12*(rr/r))*m
im*= (1-.78*crack)[...,None]
lit=np.roll(crack,-3,1); im+= (np.clip(lit-crack,0,1)*16)[...,None]            # lit lip of each crack
im*=(1+.10*np.clip(noise(60,110),-1.5,1.5))[...,None]
edge=np.min([np.abs(du(c)) for c in np.arange(8)*0+np.array([0,64,128,192,256,320,384,448])],0) 
# top 13 elmos -> bottom -4: y of each row
y=13.2-(V/H)*17.2
im*=np.clip(.52+.48*(y+.6)/3.4,.42,1)[...,None]                                    # dark at the ground
g=np.clip(1-(y-.2)/3.2,0,1)*np.clip(.55+.5*noise(18,14),0,1); g=np.minimum(g,.75)[...,None]
im=im*(1-g*.55)+np.array([74,82,42])*g*.55                                         # algae
top=np.clip((y-11.6)/1.4,0,1)[...,None]; im=im*(1+.14*top)
# rust weeping from the bolt (front face centre u=128 -> see model)
BU,BV=118,int((13.2-9.7)/17.2*H); d=du(BU+np.sin(V/17)*1.5); run=np.where(V>BV-6,np.exp(-(V-BV)/52.),0)*np.exp(-(d/(9-np.clip((V-BV)/16,0,5)))**2)
halo=np.exp(-((du(BU)/13)**2+((V-BV)/13)**2)); r=np.clip(run*.8+halo*.75,0,.85)[...,None]; pass
out=np.zeros((N,N,3)); out[:H]=im; out[H:]=im[-1:]*.8
# end grain 88x88 at (0,424)
S=88; yy,xx=np.mgrid[0:S,0:S]-S/2+.5; rr=np.hypot(xx+9,yy-6); a=np.arctan2(yy-6,xx+9)
t=.46+.07*np.sin(rr*.95+noise(9,9,S,S)*.9)+.07*noise(1,1,S,S)+.07*noise(7,7,S,S); e=col(t)
for ang,l in [(.4,44),(2.1,40),(3.6,34),(5.1,46)]:
    dd=np.abs(np.sin(a-ang))*rr; e*=(1-.75*np.clip(1.7-dd/np.maximum(1.6*(1-rr/l),.05),0,1)*(np.cos(a-ang)>0)*(rr<l))[...,None]
out[424:512,0:S]=e*1.03
b=np.array([92,50,33])*(1+.18*noise(3,3,64,64)[...,None]+.12*noise(1,1,64,64)[...,None]); out[432:496,104:168]=b
grey=out.mean(2,keepdims=True)
k=np.full((N,N,1),.34); k[424:512,96:176]=0; k[80:260,96:142]=.12
k=cv2.GaussianBlur(k.astype(np.float32),(0,0),7)[...,None]; k[424:512,96:176]=0
out=out*(1-k)+grey*np.array([1.02,1.,.95])*k   # weathered: greyer than fresh timber, but not the rust
out=out.clip(0,255).astype(np.uint8)
from PIL import Image
# alpha is team colour in an s3o's first texture: 0 = none
# lower half: planks, grain running along u. 12 strips of 42 rows, each the skin of one plank:
# face (15 rows), top edge (6), other face (15), bottom edge (6)
rng=np.random.default_rng(29); K=12; S=42; h=K*S
def pn(su,sv): return noise(su,sv,h,N)
V2,U2=np.mgrid[0:h,0:N].astype(np.float32); wp=pn(70,30)*2.2+pn(30,10)*.8
def sm(a): return cv2.remap(np.concatenate([a]*3,0).astype(np.float32),U2,((V2+wp)%h+h).astype(np.float32),cv2.INTER_LINEAR)
t=.52+.07*sm(pn(150,9))+.10*sm(pn(110,3))+.085*sm(pn(55,1.0))+.03*noise(1.2,.7,h,N)
t+=np.repeat(rng.normal(0,.05,K),S)[:,None]
ck=np.zeros((h,N),np.float32)
for k in range(K):
    for _ in range(5):
        a=rng.uniform(-30,N-60); l=rng.uniform(50,190); c=k*S+rng.choice([rng.uniform(3,12),rng.uniform(24,33)])
        s=np.clip((U2-a)/l,0,1); w=1.25*np.clip(np.sin(np.pi*s),0,1)**.6*((U2>a)&(U2<a+l)); d=np.abs(V2+wp*.5-c); ck=np.maximum(ck,.75*np.clip(1.4-d/np.maximum(w,1e-3),0,1)*(w>.15))
p=col(t)*(1-ck)[...,None]
row=(V2%S); 
for e in (0,15,21,36,42): p*=(1-.30*np.exp(-((row-e)/1.0)**2))[...,None]        # worn, darker arrises
endd=np.minimum(U2,N-1-U2); p*=(1-.38*np.exp(-endd/9))[...,None]                  # shade where rails meet the uprights
for k in range(K):                                                                  # nail heads near the ends
    for u in (15,N-16):
        for v in (7.5,28.5): 
            d=np.hypot(U2-u,V2-(k*S+v)); p*=(1-.72*np.clip(2.1-d,0,1))[...,None]; p+= (np.exp(-((U2-u)/10)**2-((V2-(k*S+v)-1)/2.2)**2)[...,None])*np.array([10,-6,-12])
g=p.mean(2,keepdims=True); p=p*.66+g*np.array([1.02,1.,.95])*.34
# rusty iron for the hinges, darker than the bolt
iron=out[432:496,104:168]*.72+np.array([10,11,12]); out2=np.zeros((1024,N,3)); out2[:512]=out; out2[432:496,104:168]=iron
out2[512:512+h]=p.clip(0,255); out2[512+h:]=p[-1:]
out2=out2.clip(0,255).astype(np.uint8)
Image.fromarray(np.dstack([out2,np.zeros((1024,N),np.uint8)]),'RGBA').save(ART_TEX+'field_gate.png')
t2=np.zeros((256,128,4),np.uint8); t2[...,3]=255; t2[...,1]=4; t2[108:124,26:42,1]=30; Image.fromarray(t2,'RGBA').save(ART_TEX+'field_gate2.png')
