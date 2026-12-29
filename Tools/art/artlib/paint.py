"""Stone, slates, dressed stone, windows and doors, for the models' textures. Sizes are in metres; everything is
drawn at S times PPM pixels a metre and reduced when it is put on the atlas. To use it with another seed, set paint.rng."""
import numpy as np, cv2
from PIL import Image
rng=np.random.default_rng(1842); A=1024; PPM=56; S=2
def noise(h,w,s,sy=None):
    n=rng.normal(size=(h,w)).astype(np.float32); n=cv2.GaussianBlur(n,(0,0),s,sigmaY=sy or s,borderType=cv2.BORDER_REFLECT); return (n-n.mean())/n.std()
def smooth(x,a,b): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def relief(col,H,k,blur=.8):
    H=cv2.GaussianBlur(H.astype(np.float32),(0,0),blur); gx,gy=cv2.Sobel(H,cv2.CV_32F,1,0),cv2.Sobel(H,cv2.CV_32F,0,1)
    return col*np.clip(1+k*(gy*.8+gx*.45),.45,1.6)[...,None]
GRIT=[(158,141,112),(146,130,104),(168,149,117),(136,122,100),(150,133,102),(126,114,95),(161,138,103),(112,103,89)]
def stone_colour(j=7): 
    c=np.array(GRIT[rng.choice(len(GRIT),p=[.2,.18,.13,.14,.14,.09,.08,.04])],float); return c*rng.uniform(.92,1.08)+rng.normal(0,j/3,3)
def draw(col,H,x0,y0,x1,y1,c,jit,rough=1):
    # one stone: a rounded, slightly crooked block
    j=lambda:rng.uniform(-jit,jit); p=np.array([(x0+j(),y0+j()),((x0+x1)/2,y0+j()),(x1+j(),y0+j()),(x1+j(),(y0+y1)/2),(x1+j(),y1+j()),((x0+x1)/2,y1+j()),(x0+j(),y1+j()),(x0+j(),(y0+y1)/2)])
    X0,Y0,X1,Y1=max(int(x0)-4,0),max(int(y0)-4,0),min(int(x1)+5,col.shape[1]),min(int(y1)+5,col.shape[0])
    if X1<=X0 or Y1<=Y0: return
    m=np.zeros((Y1-Y0,X1-X0),np.uint8); cv2.fillPoly(m,[np.round((p-[X0,Y0])*16).astype(np.int32)],255,cv2.LINE_AA,4)
    d=cv2.distanceTransform(cv2.copyMakeBorder((m>127).astype(np.uint8),1,1,1,1,cv2.BORDER_CONSTANT),cv2.DIST_L2,3)[1:-1,1:-1]
    a=(m/255.)[...,None]; col[Y0:Y1,X0:X1]=col[Y0:Y1,X0:X1]*(1-a)+np.asarray(c)*a; H[Y0:Y1,X0:X1]=np.maximum(H[Y0:Y1,X0:X1]*(1-a[...,0]),np.minimum(d,5*rough)/5*a[...,0]+a[...,0]*rng.uniform(0,.12))
def grain(col,k=.05):
    h,w=col.shape[:2]; return col*(1+k*noise(h,w,.8)+k*.9*noise(h,w,3)+k*.8*noise(h,w,14))[...,None]
def wall(w,h,openings=(),quoins=(True,True),top=None,tone=1.):
    """w x h metres; openings (x0,x1,z0,z1) in the wall's own x from the left; z up."""
    P=PPM*S; W_,H_=int(round(w*P)),int(round(h*P)); col=np.full((H_,W_,3),(104,95,79),np.float32); H=np.zeros((H_,W_),np.float32); y=H_+2.
    while y>-2:
        ch=rng.uniform(.13,.235)*P; x=-rng.uniform(0,.3)*P
        while x<W_:
            sw=rng.uniform(.18,.50)*P*(ch/P/.18)**.5; g=1.3*S*.5
            if ch>.19*P and rng.random()<.2: # two thin ones in a deep course
                mid=y-ch*rng.uniform(.4,.6); draw(col,H,x+g,mid+g,x+sw-g,y-g,stone_colour(),1.6); draw(col,H,x+g,y-ch+g,x+sw-g,mid-g,stone_colour(),1.6)
            else: draw(col,H,x+g,y-ch+g,x+sw-g,y-g,stone_colour(),1.6)
            x+=sw
        y-=ch
    def dressed(x0,z0,x1,z1):
        c=np.array((166,150,122))*rng.uniform(.93,1.05)+rng.normal(0,2,3); X0,X1,Y0,Y1=x0*P,x1*P,H_-z1*P,H_-z0*P
        cv2.rectangle(col,(int(X0-1),int(Y0-1)),(int(X1+1),int(Y1+1)),(104,95,79),-1); H[max(int(Y0),0):int(Y1)+1,max(int(X0),0):int(X1)+1]=0; draw(col,H,X0+1,Y0+1,X1-1,Y1-1,c,.5,.8)
    for side,on in enumerate(quoins):
        z=0; k=0
        while on and z<h:
            q=rng.uniform(.27,.33); l=.52 if k%2==0 else .30; dressed(*( (0,z,l,min(z+q,h)) if side==0 else (w-l,z,w,min(z+q,h)) )); z+=q; k+=1
    for x0,x1,z0,z1 in openings:
        z=z0; k=0
        while z<z1-.02:
            q=min(rng.uniform(.28,.42),z1-z); 
            if z1-z-q<.12: q=z1-z
            for s in(0,1): l=.24 if (k+s)%2 else .14; dressed(*( (x0-l,z,x0,z+q) if s==0 else (x1,z,x1+l,z+q)))
            z+=q; k+=1
        dressed(x0-.22,z1,x1+.22,min(z1+.2,h))
    col=relief(grain(col),H,.13); Y=(H_-np.arange(H_)[:,None]-.5)/P; X=(np.arange(W_)[None]+.5)/P
    # damp and moss at the foot, soot and streaks from above and under the sills
    n=noise(H_,W_,18*S,9*S); f=1-.20*(1-smooth(Y+.07*n,0,.5)); col*=f[...,None]; m=(.34*(1-smooth(Y+.10*n,.02,.34)))[...,None]; col=col*(1-m)+np.array((88,96,58))*col.mean(2,keepdims=True)/92*m
    st=noise(H_,W_,2.2*S,60*S); col*=(1-.06*np.clip(st,0,2)*smooth(Y,.3,h))[...,None]
    for x0,x1,z0,z1 in openings:
        if z0<.5: continue
        for xe in(x0-.1,x1+.1):
            s=np.exp(-((X-xe-.02*noise(H_,W_,30)[:, :1])/.05)**2)*(Y<z0-.2)*smooth(Y,z0-.9,z0-.25)*.2; col*=(1-s)[...,None]
    return col*tone*(1+.035*noise(H_,W_,40*S))[...,None]
def roof(w,h):
    """stone slates, big at the eaves and small at the ridge"""
    P=PPM*S; W_,H_=int(round(w*P)),int(round(h*P)); col=np.full((H_,W_,3),(60,56,50),np.float32); H=np.zeros((H_,W_),np.float32)
    ys=[H_+0.]; 
    while ys[-1]>0: ys.append(ys[-1]-P*np.interp(ys[-1]/H_,[0,1],[.17,.33])*rng.uniform(.95,1.05))
    pal=np.array([(124,115,100),(112,105,94),(134,122,102),(104,99,91),(120,108,90),(141,130,110),(97,90,80)],float)
    for y1 in ys[-2::-1]:   # from the top down, each course over the one above... and its foot in front
        i=ys.index(y1); y0=ys[i+1]; ch=y1-y0; x=-rng.uniform(0,.3)*P
        while x<W_:
            sw=ch*rng.uniform(.7,1.55); c=pal[rng.integers(len(pal))]*rng.uniform(.9,1.08)+rng.normal(0,2.5,3); f=y1+rng.uniform(-.045,.03)*P*.8
            draw(col,H,x+.8,y0+1,x+sw-.8,f,c,1.4,1.); x+=sw
        a=max(int(y0),0); b=min(int(y1)+4,H_)
    col=relief(grain(col,.06),H,.12)
    sh=np.ones(H_,np.float32)          # each course is shaded by the one above it
    for y in ys: d=np.arange(H_)-y; sh*=1-.42*np.exp(-np.clip(d,0,None)/(2.4*S))*(d>=0)*1.
    col*=sh[:,None,None]; Y=np.arange(H_)[:,None]/H_; n=noise(H_,W_,16*S); f=noise(H_,W_,2.4*S)
    li=np.clip((.55*n+.75*f-1.15)*1.2,0,.55)[...,None]; col=col*(1-li)+np.array((150,146,112))*li          # lichen
    mo=np.clip((noise(H_,W_,12*S)+.6*noise(H_,W_,3*S)-1.25+.9*smooth(Y,.75,1))*.9,0,.6)[...,None]; col=col*(1-mo)+np.array((92,100,52))*(.75+.25*col.mean(2,keepdims=True)/100)*mo
    st=noise(H_,W_,3*S,50*S); return col*(1-.07*np.clip(st,-1,2))[...,None]*(1+.05*noise(H_,W_,45*S))[...,None]
def dressed_strip(w,h,dark=1.,joint=True):
    P=PPM*S; W_,H_=int(w*P),int(h*P); col=np.empty((H_,W_,3),np.float32); col[:]=(160,146,120); H=np.ones((H_,W_),np.float32)
    x=0.
    while joint and x<W_: 
        L_=rng.uniform(.6,.95)*P; c=rng.uniform(.93,1.06); a,b=int(x),int(min(x+L_,W_)); col[:,a:b]*=c; col[:,max(b-2,0):b]*=.62; x+=L_
    col=grain(col,.055); m=np.clip((noise(H_,W_,9)+.6*noise(H_,W_,2.5)-1.5)*.6,0,.4)[...,None]; return (col*(1-m)+np.array((124,122,86))*m)*dark
def put(img,a,x,y,w,h):
    a=cv2.resize(np.clip(a,0,255).astype(np.float32),(w,h),interpolation=cv2.INTER_AREA); p=4
    b=cv2.copyMakeBorder(a,p,p,p,p,cv2.BORDER_REPLICATE); X0,Y0=max(x-p,0),max(y-p,0); X1,Y1=min(x+w+p,A),min(y+h+p,A); img[Y0:Y1,X0:X1]=b[Y0-y+p:Y1-y+p,X0-x+p:X1-x+p]
def window(w,h,seed):
    r=np.random.default_rng(seed); s=4; W_,H_=w*s,h*s; Y,X=np.mgrid[0:H_,0:W_]; g=np.empty((H_,W_,3),np.float32)
    t=(Y/H_)[...,None]; g[:]=np.array((44,52,58))*(1-t)+np.array((26,29,32))*t
    g+=(np.exp(-(((X+Y*.55)/W_-.62)/.13)**2)*16)[...,None]*np.array((.85,.95,1.))       # a gleam
    cw=.17+.03*np.sin(Y/H_*5+seed); u=np.minimum(X/W_,1-X/W_); cu=(u<cw)[...,None]; fold=(1+.13*np.sin(X/W_*95+seed))[...,None]; g=np.where(cu,np.array((132,124,108) if seed%2 else (122,98,84))*fold*(.62+.12*t),g)   # curtains
    paint=np.array((206,201,186.)); f=int(.045*W_); b=int(.022*W_)
    def bar(x0,y0,x1,y1):
        g[max(y0+3,0):y1+5,max(x0+2,0):x1+4]*=.62; g[y0:y1,x0:x1]=paint; g[y0:y0+2,x0:x1]=paint*1.12; g[max(y1-2,0):y1,x0:x1]=paint*.74; g[y0:y1,x0:x0+2]=paint*1.06; g[y0:y1,max(x1-2,0):x1]=paint*.8
    bar(W_//2-b,0,W_//2+b,H_); bar(0,H_//2-int(1.5*b),W_,H_//2+int(1.5*b)); bar(0,0,W_,f); bar(0,H_-int(1.3*f),W_,H_); bar(0,0,f,H_); bar(W_-f,0,W_,H_)
    g*=(1-.45*np.exp(-Y/(H_*.07)))[...,None]*(1-.25*np.exp(-X/(W_*.05)))[...,None]; return g*(1+.02*r.normal(size=(H_,W_)))[...,None]
def door(w,h):
    s=4; W_,H_=w*s,h*s; Y,X=np.mgrid[0:H_,0:W_]; g=np.empty((H_,W_,3),np.float32); fr=int(.075*W_); base=np.array((58,80,66.)); n=6; pw=(W_-2*fr)/n
    k=np.clip(((X-fr)/pw).astype(int),0,n-1); tone=np.array([1.,.93,1.05,.97,1.03,.92])[k]; g[:]=base; g*=tone[...,None]; e=np.abs(((X-fr)/pw)%1-.5); g*=(1-.55*smooth(e,.455,.49))[...,None]
    g*=(1+.07*cv2.GaussianBlur(rng.normal(size=(H_,W_)).astype(np.float32),(0,0),1.2,sigmaY=26)*8)[...,None].clip(.8,1.2)
    wear=np.clip((Y/H_-.86)*4,0,.5)[...,None]; g=g*(1-wear)+np.array((84,80,66))*wear
    iron=np.array((38,37,36.))
    for y in(.17,.80): a=int(y*H_); b=a+int(.028*H_); g[b:b+4,fr:int(W_*.80)]*=.7; g[a:b,fr:int(W_*.80)]=iron; g[a:a+2,fr:int(W_*.80)]=iron*1.8
    cv2.circle(g,(int(W_*.84),int(H_*.52)),int(.022*W_),(150,120,62),-1,cv2.LINE_AA); cv2.rectangle(g,(int(W_*.40),int(H_*.44)),(int(W_*.60),int(H_*.462)),(142,114,60),-1)
    p=np.array((196,190,174.)); g[:fr]=p*.8; g[:,:fr]=p*.95; g[:,-fr:]=p*.85; g[fr:fr+4,fr:-fr]*=.5; g[fr:,fr:fr+3]*=.6; g*=(1-.4*np.exp(-Y/(H_*.05)))[...,None]; return g
