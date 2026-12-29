"""Ground round a mile marker: 3 x 3 squares (48 elmos). Top of the picture is the back."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import paint; from paint import *
paint.rng=rng=np.random.default_rng(1836); N=768; K=N/48.; Z,X=np.mgrid[0:N,0:N].astype(np.float32); X=(X+.5)/K-24; Z=(Z+.5)/K-24; n=lambda s:noise(N,N,s*K)
t=.5*n(3)+.5*n(.9)+.4*n(.25); col=np.array((104,90,70.))*(1+.12*t)[...,None]; H=.5*n(2.2)+.3*n(.7)+.12*n(.2)
st=np.zeros((N,N),np.float32); sc=np.zeros((N,N,3),np.float32)
for _ in range(900):
    p=rng.normal((0,5.5),(8,4.6)); r_=rng.uniform(.14,.55); q=tuple(int(v) for v in(p+24)*K); ax=(max(int(r_*K),1),max(int(r_*K*rng.uniform(.6,.95)),1)); a=rng.uniform(0,180); c=np.array((146,136,116))*rng.uniform(.72,1.12)+rng.normal(0,4,3); cv2.ellipse(st,q,ax,a,0,360,1,-1,cv2.LINE_AA); cv2.ellipse(sc,q,ax,a,0,360,tuple(float(v) for v in c),-1)
col=np.where((st>.4)[...,None],sc,col); H+=1.1*cv2.GaussianBlur(st,(0,0),2)
g=cv2.GaussianBlur(H.astype(np.float32),(0,0),1.4); col*=np.clip(1+.55*(cv2.Sobel(g,cv2.CV_32F,0,1)*.8+cv2.Sobel(g,cv2.CV_32F,1,0)*.45),.5,1.5)[...,None]
post=np.hypot(np.maximum(abs(X)-3.75,0),np.maximum(np.maximum(-2.8-Z,Z-1.6),0)); col*=(1-.5*np.exp(-post/1.3))[...,None]
def blade(cx,cz,L_,a,c,w):
    p=np.array([[0,0],[L_*.5,L_*.06],[L_,L_*rng.uniform(-.25,.25)]]); r=np.array([[np.cos(a),-np.sin(a)],[np.sin(a),np.cos(a)]]); q=((p@r.T+[cx,cz]+24)*K*8).astype(np.int32); cv2.polylines(col,[q],False,tuple(float(v) for v in c),w,cv2.LINE_AA,3); cv2.polylines(ga,[q],False,1.,w,cv2.LINE_AA,3)
ga=np.zeros((N,N),np.float32); col=np.ascontiguousarray(col.astype(np.float32))
for _ in range(2600):                                    # long grass the scythe misses, round the foot, thickest behind
    a=rng.uniform(0,2*np.pi); s=abs(rng.normal(0,1.7)); x=np.cos(a); z=np.sin(a); 
    if z>0 and rng.random()<.72: continue
    k=1/max(abs(x)/3.9,abs(z)/(2.9 if z<0 else 2.0)); cx,cz=x*(k+s),z*(k+s); c=np.array([(104,116,58),(88,102,48),(126,128,72),(150,142,92),(74,90,42)][rng.integers(5)])*rng.uniform(.8,1.12); blade(cx,cz,rng.uniform(1.,3.0),a+rng.normal(0,.7),c,int(rng.choice([1,2,2,3])))
d=np.hypot(X/13.,(Z-3.2)/(9.5))+.11*n(3)+.07*n(1)+.03*n(.3); a=1-smooth(d,.62,1.05); tuft=np.clip((.8*n(.8)+.5*n(.25)-1.15+.9*smooth(d,.35,.95))*1.2,0,1)*(st<.3); col=col*(1-tuft[...,None]*.85)+np.array((92,104,52.))*(1+.2*n(.12))[...,None]*tuft[...,None]*.85
a=np.maximum(a*.94,cv2.GaussianBlur(ga,(0,0),.7)*.95); a*=smooth(np.minimum(24-abs(X),24-abs(Z)),.4,2.5); o=np.dstack([col.clip(0,255),a*255]); o[a<.004,:3]=(98,96,62); Image.fromarray(o.round().astype(np.uint8),'RGBA').save(ART_TEX+'milestone_plate.png')
