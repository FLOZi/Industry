"""The windmill: model and textures, from the Rhino file. python3 windmill/build.py"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import paint; from paint import *
_kept=(noise,smooth,relief,draw,grain,put,wall,Image,cv2)
import mill; from mill import *
noise,smooth,relief,draw,grain,put,wall,Image,cv2=_kept
paint.rng=rng=np.random.default_rng(1770); paint.GRIT[:]=[(178,163,130),(166,152,122),(190,174,139),(152,139,112),(172,158,132),(141,130,108),(184,163,122),(130,122,104)]
S=2
def blank(nm,ss=2): x,y,w,h=UV[nm]; return w*ss,h*ss
def boards(nm,wm,hm,pitch=.155,base=(60,59,58)):
    w,h=blank(nm); P=h/hm; col=np.empty((h,w,3),np.float32); col[:]=base; Y=np.arange(h,dtype=np.float32); z=h; k=0; f=noise(h,w,60,1.0)
    while z>0:
        d=pitch*P*rng.uniform(.93,1.07); a,b=int(max(z-d,0)),int(z)
        if b>a:
            t=((Y[a:b]-a)/max(b-a,1))[:,None]; c=rng.uniform(.86,1.13); L_=(.80+.34*t)*c; L_=np.repeat(L_,w,1); x=rng.uniform(.4,3.5)*P
            L_*=np.where(t>1-2.4/(b-a),1.25,1.)
            while x<w: j=int(x); L_[:,j:j+2]*=.45; L_[:,j+2:]*=rng.uniform(.9,1.1); x+=rng.uniform(1.6,4)*P
            col[a:b]*=L_[...,None]; col[a:a+3]*=.42
        z-=d; k+=1
    col*=(1+.07*f+.06*noise(h,w,1.2)+.07*noise(h,w,30,45))[...,None]
    we=np.clip(noise(h,w,50,3)*.6+noise(h,w,4,30)*.6-.9,0,1)[...,None]*.34; return col*(1-we)+np.array([112,107,98])*(col.mean(2,keepdims=True)/60)*we
def rect(c,x0,y0,x1,y1,v): c[int(round(y0)):int(round(y1)),int(round(x0)):int(round(x1))]=v
def glazed(c,x0,y0,x1,y1,nx,ny,bar,frame,b=3,fr=5):
    rect(c,x0-fr,y0-fr,x1+fr,y1+fr,np.array(frame)); rect(c,x0,y0,x1,y1,np.array((30,34,38)))
    for k in range(1,nx): q=x0+(x1-x0)*k/nx; rect(c,q-b/2,y0,q+b/2,y1,np.array(bar))
    for k in range(1,ny): q=y0+(y1-y0)*k/ny; rect(c,x0,q-b/2,x1,q+b/2,np.array(bar))
    c[int(y0):int(y0)+5,int(x0):int(x1)]*=.55
def planks(c,x0,y0,x1,y1,n,base):
    X0,Y0,X1,Y1=[int(round(v)) for v in(x0,y0,x1,y1)]; w,h=X1-X0,Y1-Y0; u=np.arange(w)/w*n; t=rng.uniform(.88,1.12,n)[np.clip(u.astype(int),0,n-1)]*(1-.5*(np.minimum(u%1,1-u%1)<.05)); g=noise(h,w,1.2,18)
    c[Y0:Y1,X0:X1]=np.array(base)*(t[None]*(1+.09*g))[...,None]
img=np.empty((A,A,3),np.float32); img[:]=(70,64,58); mask=np.full((A,A),255,np.float32); refl=np.full((A,A),6,np.float32)
def place(nm,a): put(img,a,*UV[nm])
# --- roundhouse: limestone rubble, a window front, back and to the west, a door to the east
c=wall(22,2.08,quoins=(False,False)); P=c.shape[0]/2.08; W=c.shape[1]; c=np.roll(c,W//3,1); top=c.shape[0]
for u in(.25,.5,1.): 
    cc=np.roll(c,W//2,1) if u==1. else c; x=(.5 if u==1. else u)*W; hw=.43*P
    rect(cc,x-hw-.12*P,top-1.86*P,x+hw+.12*P,top-1.67*P,np.array((92,84,72))); glazed(cc,x-hw+6,top-1.67*P+6,x+hw-6,top-.81*P-6,3,3,(74,70,62),(84,79,69),5,6)
    if u==1.: c=np.roll(cc,-(W//2),1)
x=.75*W; rect(c,x-.8*P,top-1.92*P,x+.8*P,top-1.71*P,np.array((92,84,72))); planks(c,x-.68*P,top-1.72*P,x+.68*P,top,8,(80,74,66)); rect(c,x-.68*P,top-1.72*P,x-.6*P,top,np.array((98,91,80))); rect(c,x+.6*P,top-1.72*P,x+.68*P,top,np.array((98,91,80)))
for z in(.35,1.35): rect(c,x-.55*P,top-z*P-4,x+.35*P,top-z*P+4,np.array((38,36,34)))
place('wall',c)
# --- its roof: plain tiles, fewer to a row towards the top
w,h=blank('cone',3); col=np.empty((h,w,3),np.float32); col[:]=(52,34,27); Hh=np.zeros((h,w),np.float32); rows=27; pal=[(146,86,60),(132,75,54),(156,97,68),(118,67,50),(104,62,50),(140,90,68),(88,56,48),(164,109,80)]
for r_ in range(rows):
    y0,y1=r_*h/rows,(r_+1)*h/rows; rad=1.6+(3.64-1.6)*(r_+.5)/rows; n_=int(2*np.pi*rad/.19); tw=w/n_
    for k in range(-1,n_+1):
        xx=(k+(r_%2)*.5)*tw; cc=np.array(pal[rng.choice(8,p=[.2,.19,.13,.15,.1,.1,.07,.06])])*rng.uniform(.86,1.1); draw(col,Hh,xx+.6,y0+1,xx+tw-.6,y1+rng.uniform(-.5,1.4),cc,.6,.7)
sh=np.ones(h,np.float32); 
for r_ in range(rows): d=np.arange(h)-r_*h/rows; sh*=1-.5*np.exp(-np.clip(d,0,None)/2.6)*(d>=0)
col=relief(grain(col,.07),Hh,.10)*sh[:,None,None]; Yv=np.arange(h)[:,None]/h
da=np.clip(noise(h,w,30,16)*.5+noise(h,w,5)*.45-.35+.5*(1-Yv),0,1)[...,None]*.42; col=col*(1-da)+np.array((66,52,46))*(.6+.4*col.mean(2,keepdims=True)/80)*da
li=np.clip((noise(h,w,3)+.5*noise(h,w,12)-1.7)*.9,0,.55)[...,None]; col=col*(1-li)+np.array((150,142,112))*li; place('cone',col)
# --- the buck: tarred weatherboard
place('sideL',boards('sideL',5.28,4.35)); c=boards('sideR',5.28,4.35); place('sideR',c)
for nm,xs in(('sideL',[(3.9,7.9,.34,.62)]),('sideR',[(1.0,7.9,.34,.62)])):
    x,y,w,h=UV[nm]; px=w/5.28; pz=h/4.35
    for x0,z0,ww,hh in xs:
        X0,Y0=int(x+x0*px),int(y+h-(z0+hh-4.96)*pz); W_,H_=int(ww*px),int(hh*pz); img[Y0-2:Y0+H_+2,X0-2:X0+W_+2]=(84,80,74); img[Y0:Y0+H_,X0:X0+W_]=(26,27,28); img[Y0:Y0+H_,X0+W_//2]=(70,67,62)
place('front',boards('front',3.5,4.39,base=(52,50,49))); place('head',boards('head',3.6,1.75,base=(50,49,48))); place('board',boards('board',4.2,2.0,base=(56,55,54)))
c=boards('back',3.8,6.63,base=(66,66,66)); P=c.shape[0]/6.63; cx=c.shape[1]/2; H=c.shape[0]; zy=lambda z:H-(z-4.96)*P
rect(c,cx-.80*P,zy(7.12),cx+.80*P,zy(5.0),np.array((44,43,43))); planks(c,cx-.72*P,zy(7.04),cx+.72*P,zy(5.02),10,(74,73,73)); rect(c,cx-2,zy(7.04),cx+2,zy(5.02),np.array((26,26,26)))
for s in(-1,1):
    for z in(5.4,6.65): rect(c,min(cx+s*.70*P,cx+s*.2*P),zy(z)-3,max(cx+s*.70*P,cx+s*.2*P),zy(z)+3,np.array((36,35,35)))
glazed(c,cx-.24*P,zy(10.45),cx+.24*P,zy(9.75),2,2,(206,204,196),(214,212,204),4,6); place('back',c)
# --- the buck's roof: corrugated iron in faded red
for nm,wm,hm in(('roofA',6.77,1.64),('roofB',6.77,1.7)):
    w,h=blank(nm,3); P=w/wm; X=np.arange(w)/P; rib=.5+.5*np.cos(X/.105*2*np.pi); c=np.empty((h,w,3),np.float32); c[:]=(152,82,70); c*=(.80+.34*rib)[None,:,None]; sheet=(X/.78).astype(int); c*=rng.uniform(.9,1.1,20)[sheet][None,:,None]; c[:,np.r_[True,np.diff(sheet)>0]]*=.6
    fade=np.clip(noise(h,w,40,30)*.5+noise(h,w,2.5,40)*.35+.1,0,1)[...,None]*.5; c=c*(1-fade)+np.array((184,128,116))*(c.mean(2,keepdims=True)/100)*fade
    ru=np.clip(noise(h,w,3,30)*.7+noise(h,w,20,12)*.6-1.15,0,1)[...,None]*.6; c=c*(1-ru)+np.array((104,58,40))*ru; y=int(h*.52); c[y:y+4]*=.62; c[:5]*=.7; c[-5:]*=.75; c*=(1+.04*noise(h,w,1))[...,None]; place(nm,c)
# --- silvered timber for the sails' frame, the steps and the tailpole
w,h=blank('timber'); g=noise(h,w,90,1.1)*.10+noise(h,w,40,3)*.08+noise(h,w,60,14)*.07; c=np.empty((h,w,3),np.float32); c[:]=(126,117,103); c*=(1+g)[...,None]; ck=np.clip(noise(h,w,70,.8)-1.7,0,1)[...,None]*.5; c*=1-ck; gm=np.clip(noise(h,w,30,8)-.9,0,1)[...,None]*.25; c=c*(1-gm)+np.array((104,108,84))*gm; place('timber',c)
g=np.empty((120,200,3),np.float32); g[:]=(34,31,29); place('dark',grain(g,.08))
# --- the sails' lattice, cut out by the second texture's alpha
x,y,w,h=UV['sail']; ss=4; m=np.zeros((h*ss,w*ss),np.float32); P=w*ss/8.14; Q=h*ss/2.17; n_=20
for k in range(n_+1): q=np.clip(k/n_*w*ss,.045*P,w*ss-.045*P); m[:,int(q-.045*P):int(q+.045*P)]=1
for v in(.03,.36,.69,.975): q=h*ss*(1-v); m[int(max(q-.042*Q,0)):int(q+.042*Q),:]=1
m[:int(.09*Q)]=1; a=cv2.resize(m,(w,h),interpolation=cv2.INTER_AREA); cov=a.mean(); void=np.clip((.535-cov)/(1-cov),0,.42); mask[y-4:y+h+4,x:x+w+4]=void*255; mask[y:y+h,x:x+w]=(void+(1-void)*a)*255; print('lattice cover',cov.round(2),'void',void.round(2))
t=cv2.resize(np.clip(noise(h,w,20,2)*.10+noise(h,w,2,20)*.05,-1,1),(w,h)); img[y-4:y+h+4,x:x+w+4]=(112,103,90); img[y:y+h,x:x+w]=np.array((112,103,90))*(1+t)[...,None]
# --- shading from the model itself
ao=np.ones((A,A),np.float32); st=4
def bake(nm,Pf,k=.6,ref=88):
    x,y,w,h=UV[nm]; gx,gy=np.meshgrid((np.arange(st/2,w,st))/w,1-(np.arange(st/2,h,st))/h); p,n=Pf(gx.ravel(),gy.ravel()); q=occl(still,p,n,240,1).reshape(gx.shape); q=cv2.GaussianBlur(q,(0,0),1.); q=np.clip(q/np.percentile(q,ref),0,1.04); ao[y:y+h,x:x+w]=1-k*(1-np.clip(cv2.resize(q,(w,h),interpolation=cv2.INTER_CUBIC),0,1))
one=np.ones_like
def cyl(u,v): a=(u-.5)*2*np.pi; n=np.stack([np.sin(a),-np.cos(a),0*a],-1); return np.stack([.02+3.53*np.sin(a),-3.53*np.cos(a),v*2.08],-1),n
def con(u,v): a=(u-.5)*2*np.pi; r=3.66+(1.62-3.66)*v; n=np.stack([np.sin(a)*.76,-np.cos(a)*.76,.65*one(a)],-1); return np.stack([.02+r*np.sin(a),-r*np.cos(a),2.1+v*2.37],-1)+n*.03,n
bake('wall',cyl); bake('cone',con,.68)
bake('sideL',lambda u,v:(np.stack([-1.76*one(u),1.57-u*5.28*-1*-1,4.96+v*4.35],-1),np.tile([-1.,0,0],(len(u),1))) if 0 else (np.stack([-1.76*one(u),3.71-u*5.28,4.96+v*4.35],-1),np.tile([-1.,0,0],(len(u),1))))
bake('sideR',lambda u,v:(np.stack([1.76*one(u),-1.57+u*5.28,4.96+v*4.35],-1),np.tile([1.,0,0],(len(u),1))))
bake('front',lambda u,v:(np.stack([-1.75+u*3.5,-1.74*one(u),4.96+v*4.39],-1),np.tile([0,-1.,0],(len(u),1))))
bake('back',lambda u,v:(np.stack([1.9-u*3.8,3.85*one(u),4.96+v*6.63],-1),np.tile([0,1.,0],(len(u),1))),.5)
img*=ao[...,None]
Image.fromarray(np.dstack([img.clip(0,255),0*mask]).round().astype(np.uint8),'RGBA').save(ART_TEX+'post_mill.png'); Image.fromarray(np.dstack([0*mask,refl,0*mask,mask]).round().astype(np.uint8),'RGBA').save(ART_TEX+'post_mill2.png')
# --- s3o
conv=lambda a:np.stack([a[...,0],a[...,2],-a[...,1]],-1)
def geo(L_):
    V,I,sn=[],[],{}
    for p,uv,n in L_:
        for k in range(3):
            key=(*np.round(conv(p[k])*M,3),*np.round(conv(n[k]),3),*np.round(uv[k]/A,5))
            if key not in sn: sn[key]=len(V); V.append(key)
            I.append(sn[key])
    return np.array(V,'<f4').reshape(-1,8),np.array(I,'<i4')
b=bytearray(52); put_=lambda x:(len(b),b.extend(x))[0]
def node(name,g,off,kids):
    V,I=g; o=put_(bytes(52)); n=put_(name+b'\0'); b.extend(bytes(-len(b)%4)); v=put_(V.tobytes()) if len(V) else 0; i=put_(I.tobytes()) if len(I) else 0; ks=[node(*k) for k in kids]; c=put_(struct.pack(f'<{len(ks)}i',*ks)) if ks else 0
    b[o:o+52]=struct.pack('<10i3f',n,len(ks),c,len(V),v,0,0,len(I),i,0,*off); return o
E0=geo([]); Z=(0.,0.,0.); ho=tuple(float(q) for q in conv(hub)*M)
gs={k:geo(v) for k,v in out.items() if k!='shaft'}; gs[5]=geo(out[5]+out['shaft'])
F=(0.,0.,40.)      # the post is 40 forward of the middle of the footprint: see Docs/ART.md
r=node(b'base',E0,Z,[(b'1',gs[1],F,[]),(b'2',gs[2],F,[]),(b'buck',E0,F,[(b'3',gs[3],Z,[]),(b'4',gs[4],Z,[]),(b'shaft',E0,ho,[(b'5',gs[5],Z,[])])])])
a_=put_(b'post_mill.png\0'); c_=put_(b'post_mill2.png\0'); b[:52]=struct.pack('<12si5f4i',b'Spring unit\0',0,72.,93.,0.,50.,0.,r,0,a_,c_); open(ART_OBJ+'post_mill.s3o','wb').write(b)
print({k:len(v[1])//3 for k,v in gs.items()},sum(len(v[1])//3 for v in gs.values()),'tris',sum(len(v[0]) for v in gs.values()),'verts',len(b),'hub',ho)

# ---- normals and roughness
import material
M={'wall':(0,0,1024,96,1.6,232,0,'soft'),'cone':(0,104,1024,144,1.2,222,0,'soft'),'sideL':(0,256,300,250,1.1,190,0),'sideR':(308,256,300,250,1.1,190,0),'front':(616,256,200,250,1.1,190,0),'back':(824,256,196,376,1.1,190,0),'sail':(0,514,464,124,.5,228,0),'roofA':(472,514,344,84,1.3,165,60,'sheet'),'roofB':(472,606,344,86,1.3,165,60,'sheet'),'head':(0,646,220,112,1.1,190,0),'board':(228,646,236,112,1.1,190,0),'timber':(0,766,560,150,.8,228,0),'dark':(824,640,100,60,.4,225,0)}
material.make('post_mill',list(M.values()))
