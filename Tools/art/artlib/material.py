"""Normal maps, and roughness and metalness (texture 2's blue and green), for the models' painted textures.
The height is taken from the paint: joints, gaps and grain are dark. Green is up in the picture (the shader has B = N x T)."""
import numpy as np, cv2
from PIL import Image
from paths import ART_TEX as U
G=lambda a,s:cv2.GaussianBlur(a,(0,0),s,borderType=cv2.BORDER_REFLECT)
def make(name,charts,default=(1.,230,0),glass=True):
    """charts: x,y,w,h, strength, roughness, metalness (0-255)"""
    a=np.asarray(Image.open(U+name+'.png').convert('RGBA')).astype(np.float32); H,W=a.shape[:2]; t2=np.asarray(Image.open(U+name+'2.png')).copy(); 
    if t2.shape[:2]!=(H,W): t2=cv2.resize(t2,(W,H),interpolation=cv2.INTER_NEAREST)
    gl=t2[...,1]>60 if glass else np.zeros((H,W),bool); L=np.log(a[...,:3]@np.float32([.3,.59,.11])+14).astype(np.float32); N=np.zeros((H,W,3),np.float32); N[...,2]=1; ru=np.full((H,W),default[1],np.float32); me=np.full((H,W),default[2],np.float32); used=np.zeros((H,W),bool)
    for x,y,w,h,k,r,m,*o in charts:
        o=o[0] if o else ''
        s=np.s_[y:min(y+h,H),x:min(x+w,W)]; l=L[s]
        if o=='sheet': l=np.repeat(l.mean(0,keepdims=True),l.shape[0],0)                    # corrugated: only its ridges
        if o=='roll': l=.75*cv2.GaussianBlur(l,(0,0),.9,sigmaY=7)+.25*G(l,1.1)               # tiles: their roll, and a little of their edges
        if o=='soft': l=G(l,1.6)                                                            # joints, and not the speckle
        b=G(l,.6)-G(l,7); b=np.clip(b/(np.percentile(abs(b),92)+.02),-1.6,1.1).astype(np.float32); c=G(b,.5); gx=cv2.Sobel(c,cv2.CV_32F,1,0,borderType=cv2.BORDER_REPLICATE)/8; gy=cv2.Sobel(c,cv2.CV_32F,0,1,borderType=cv2.BORDER_REPLICATE)/8
        g=gl[s]; n=np.dstack([-gx*k*1.25,gy*k*1.25,np.ones_like(gx)]); n[g]=(0,0,1); N[s]=n; used[s]=True
        v=np.clip(G(l,1)-G(l,12),-.5,.5); ru[s]=np.where(g,28,np.clip(r-24*v,40,250)); me[s]=np.where(g,0,m)
    N/=np.linalg.norm(N,axis=2,keepdims=True); Image.fromarray(np.dstack([(N*.5+.5)*255,np.full((H,W),255.)]).round().astype(np.uint8),'RGBA').save(U+name+'_normal.png',compress_level=9)
    t2[...,1]=me.round(); t2[...,2]=ru.round(); Image.fromarray(t2,'RGBA').save(U+name+'2.png',compress_level=9); print(name,N[used].min(0).round(2),N[used].std(0).round(3))
