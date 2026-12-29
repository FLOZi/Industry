import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np
from PIL import Image
rng=np.random.default_rng(21); H,W=256,256
def noise(su,sv):
    P=256; f=np.fft.rfft2(rng.normal(size=(P,W))); fy=np.fft.fftfreq(P)[:,None]; fx=np.fft.rfftfreq(W)[None]
    n=np.fft.irfft2(f*np.exp(-2*np.pi**2*((fx*su)**2+(fy*sv)**2)),s=(P,W)); return ((n-n.mean())/n.std())[:H]
v=np.linspace(0,1,H)[:,None]
furrow=np.asarray(Image.open(GAME_TEX+'furrow.png').convert('RGB')).astype(float).mean((0,1)); print('furrow mean',furrow)
t=.5*noise(9,9)+.45*noise(3,3)+.5*noise(.9,.9)
rgb=furrow*np.array([1.16,1.13,1.06])*(1+.15*t)[...,None]
stones=noise(1.3,1.3); s=np.clip((stones-2.0)*1.6,0,1)[...,None]; rgb=rgb*(1-s)+np.array([148,138,116])*s
tuft=np.clip((noise(6,6)+.7*noise(1.5,1.5)-1.75)*1.0,0,.65)[...,None]; rgb=rgb*(1-tuft)+np.array([88,96,46])*(1+.18*noise(.8,.8))[...,None]*tuft

y,x=np.mgrid[0:H,0:W]; X=(x+.5)/W*2-1; Y=(y+.5)/H*2-1; r=np.hypot(X,Y)
r=r+.09*noise(22,22)+.07*noise(7,7)+.05*noise(2.5,2.5)+.03*noise(1.2,1.2)
al=np.clip((.86-r)/.38,0,1); al=al*al*(3-2*al)*.94*np.clip((1-np.hypot(X,Y))/.08,0,1)
al[0]=al[-1]=0; al[:,0]=al[:,-1]=0
Image.fromarray(np.dstack([rgb.clip(0,255),al*255]).round().astype(np.uint8),'RGBA').save(ART_TEX+'scrub_patch.png')
