import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np
from PIL import Image
rng=np.random.default_rng(21); H,W=128,256
def noise(su,sv):
    P=192; f=np.fft.rfft2(rng.normal(size=(P,W))); fy=np.fft.fftfreq(P)[:,None]; fx=np.fft.rfftfreq(W)[None]
    n=np.fft.irfft2(f*np.exp(-2*np.pi**2*((fx*su)**2+(fy*sv)**2)),s=(P,W)); return ((n-n.mean())/n.std())[:H]
v=np.linspace(0,1,H)[:,None]
furrow=np.asarray(Image.open(GAME_TEX+'furrow.png').convert('RGB')).astype(float).mean((0,1)); print('furrow mean',furrow)
t=.5*noise(9,9)+.45*noise(3,3)+.5*noise(.9,.9)
rgb=furrow*np.array([1.16,1.13,1.06])*(1+.15*t)[...,None]
stones=noise(1.3,1.3); s=np.clip((stones-2.0)*1.6,0,1)[...,None]; rgb=rgb*(1-s)+np.array([148,138,116])*s
tuft=np.clip((noise(6,6)+.7*noise(1.5,1.5)-1.75)*1.0,0,.65)[...,None]; rgb=rgb*(1-tuft)+np.array([88,96,46])*(1+.18*noise(.8,.8))[...,None]*tuft
fray=.16*noise(12,7)+.09*noise(3.5,4)+.06*noise(1.2,1.2)
inner=np.clip((1.0+fray-v)/.28,0,1); inner=inner*inner*(3-2*inner)
outer=np.clip((v-.035+.07*noise(9,6)+.04*noise(3,3)+.025*noise(1.2,1.2))/.17,0,1); outer=outer*outer*(3-2*outer)
a=.92*inner*outer*np.clip(1.02-.20*np.clip(noise(7,8)-.9,0,2),0,1); a[-1]=0; a[0]=0
from repeats import long
Image.fromarray(long(np.dstack([rgb.clip(0,255),a*255]).round().astype(np.uint8)),'RGBA').save(ART_TEX+'scrub.png')
