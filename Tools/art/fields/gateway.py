import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np
from PIL import Image
rng=np.random.default_rng(21); H,W=160,256
def noise(su,sv):
    P=320; f=np.fft.rfft2(rng.normal(size=(P,W))); fy=np.fft.fftfreq(P)[:,None]; fx=np.fft.rfftfreq(W)[None]
    n=np.fft.irfft2(f*np.exp(-2*np.pi**2*((fx*su)**2+(fy*sv)**2)),s=(P,W)); return ((n-n.mean())/n.std())[:H]

y,x=np.mgrid[0:H,0:W]; X=(x+.5)/W*2-1; V=(y+.5)/H; D=V*62-10   # elmos: 100 wide, from 10 outside the gate to 52 inside
furrow=np.asarray(Image.open(GAME_TEX+'furrow.png').convert('RGB')).astype(float).mean((0,1))
t=.45*noise(14,10)+.4*noise(3,3)+.35*noise(1,1)
rgb=furrow*np.array([1.16,1.17,1.15])*(1+.11*t)[...,None]
wob=.022*noise(200,14); wob=wob-wob[26:70].mean()
for c in (-.13,.13):   # wheel ruts through the gateway, dying away inside
    r=np.exp(-((X-c-wob)/.028)**2)*np.clip((34+6*noise(9,9)-D)/22,0,1)*.24; rgb*=(1-r)[...,None]
st=noise(1.2,1.2); k=np.clip((st-2.3)*1.6,0,.8)[...,None]; rgb=rgb*(1-k)+np.array([140,128,104])*k
inn=np.clip((D+0)/52,0,1); r=(np.abs(X)**2.6+inn**2.6)**(1/2.6)+.04*noise(16,14)+.035*noise(4,4)+.02*noise(1.2,1.2)
a=np.clip((.93-r)/.30,0,1); a=a*a*(3-2*a)
a*=np.clip((D+9+1.5*noise(8,4)+noise(1.3,1.3))/8,0,1)
a*=.96; a[0]=a[-1]=0; a[:,0]=a[:,-1]=0
Image.fromarray(np.dstack([rgb.clip(0,255),a*255]).round().astype(np.uint8),'RGBA').save(ART_TEX+'gateway.png')
