"""The cottage: model and textures, from the Rhino file. python3 cottage/build.py"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
from geo import *
from paint import *
M=8.                                     # elmos to a metre
UV={}                                    # name -> x,y,w,h in the atlas
rows=[('front',0,0,672,140),('back',0,148,672,140),('roofF',0,296,672,195),('roofB',0,499,672,195),('gabL',0,702,280,308),('gabR',290,702,280,308),
 ('rubble',684,0,336,78),('dressed',684,88,336,100),('shade',684,198,336,60),('win1',684,268,106,160),('win2',800,268,106,160),('door',914,268,106,160),('pot',684,438,160,60),('iron',684,508,160,30),('dark',684,546,60,30)]
for n,x,y,w,h in rows: UV[n]=(x,y,w,h)
SL=np.hypot(2.5,2.4)
# ---- faces: (stage, positions (3,3) metres, uv px (3,2), normals (3,3))
out={1:[],2:[],3:[],4:[]}; charts={}
def emit(stage,T,n,uv,N=None):
    n=np.asarray(n,float); n/=np.linalg.norm(n)
    for i,t in enumerate(T):
        c=np.cross(t[1]-t[0],t[2]-t[0]); k=[0,1,2] if c@n>0 else [0,2,1]; out[stage].append((t[k],uv[i][k],(np.tile(n,(3,1)) if N is None else N[i][k])))
def axes(n):
    up=np.array([0,0,1.]) if abs(n[2])<.99 else np.array([0,1.,0]); up=up-n*(up@n); up/=np.linalg.norm(up); return np.cross(-n,up),up
def chart(name,T,n,o):   # its own place in the atlas; o: the metres at the chart's lower left
    x,y,w,h=UV[name]; u,v=axes(n); q=T-np.asarray(o); return np.stack([x+q@u*PPM,y+h-q@v*PPM],-1),(u,v)
def trim(name,T,n,seed,flip=False):   # anywhere on a strip that is shared
    x,y,w,h=UV[name]; u,v=axes(n); P=T.reshape(-1,3); a,b=P@u,P@v
    if np.ptp(b)>np.ptp(a)*1.2 and not flip: u,v=v,-u; a,b=P@u,P@v
    k=min(1,(w-4)/PPM/np.ptp(a),(h-4)/PPM/max(np.ptp(b),1e-6)); r=np.random.default_rng(seed); sx=r.uniform(2,max(w-2-np.ptp(a)*k*PPM,2.01)); sy=r.uniform(2,max(h-2-np.ptp(b)*k*PPM,2.01)) if not flip else 2
    return np.stack([x+sx+(T@u-a.min())*k*PPM,y+h-sy-(T@v-b.min())*k*PPM],-1)
WIN={25:'win1',26:'win1',108:'win2',109:'win1',43:'win1',82:'win2'}
main=[]; MID=lambda lo,hi:3 if abs(lo[0]+hi[0])<2 else 2
for idx,(i,T,n,a,b) in enumerate(kept):
    P=T.reshape(-1,3); lo,hi=P.min(0),P.max(0)
    if i in(39,128): nm,o,st=('front',(-6,-2.5,0),1) if i==39 else ('back',(6,2.5,0),1)
    elif i in(75,117): nm,o,st=('roofF',(-6,-2.5,2.5),3) if i==75 else ('roofB',(6,2.5,2.5),3)
    elif i in(44,95): nm,o,st='gabL',(-6,2.5,0),1 if i==44 else 2
    elif i in(131,96): nm,o,st='gabR',(6,-2.5,0),1 if i==131 else 2
    else: nm=None
    if nm: uv,ax=chart(nm,T,n,o); emit(st,T,n,uv); main.append((nm,T,n,np.array(o,float),ax)); continue
    if abs(n[1])>.9 and lo[0]>-.75 and hi[0]<.75 and hi[1]<-2.1 and lo[1]>-2.45 and hi[2]>2.: print('door slab',i); continue   # painted below
    if i in WIN:
        x,y,w,h=UV[WIN[i]]; u,v=axes(n); q=P@u; uv=np.stack([x+(T@u-q.min())/np.ptp(q)*w,y+h-(T[...,2]-lo[2])/(hi[2]-lo[2])*h],-1); emit(4,T,n,uv); continue
    if i in(97,99,100,101,103,115,116,123,124,125): emit(MID(lo,hi),T,n,trim('rubble',T,n,idx,True)); continue     # chimney sides
    if i in(32,80): emit(4,T,n,trim('iron',T,n,idx)); continue
    if lo[2]>4.3 or i in(14,92): emit(MID(lo,hi) if lo[2]>4.3 else 3,T,n,trim('dressed',T,n,idx)); continue
    rev=(abs(n[1])<.1 and abs(n[2])<.1 and (hi-lo)[1]<.25)                                               # sides of the openings
    emit(1,T,n,trim('shade' if rev else 'dressed',T,n,idx))
def quad(st,p,n,uv): p=np.array(p,float); uv=np.array(uv,float); emit(st,p[[[0,1,2],[0,2,3]]],n,uv[[[0,1,2],[0,2,3]]])
x,y,w,h=UV['door']; quad(4,[(-.7,-2.3,.2),(.7,-2.3,.2),(.7,-2.3,2.3),(-.7,-2.3,2.3)],(0,-1,0),[(x,y+h),(x+w,y+h),(x+w,y),(x,y)])
ix,iy,iw,ih=UV['iron']; dx,dy,dw,dh=UV['dark']
for s in(-1,1):                          # gutters are open on top; downpipes
    quad(4,[(-6,2.51*s,2.47),(6,2.51*s,2.47),(6,2.70*s,2.47),(-6,2.70*s,2.47)],(0,0,1),[(dx+4,dy+4),(dx+dw-4,dy+4),(dx+dw-4,dy+dh-4),(dx+4,dy+dh-4)])
    cx=-5.94*-s if s==1 else -5.94; cx=5.94 if s==1 else -5.94; r=.035; y0,y1=s*2.5,s*2.575
    for p,q,n in(((cx-r,y1),(cx+r,y1),(0,s,0)),((cx-r,y0),(cx-r,y1),(-1,0,0)),((cx+r,y0),(cx+r,y1),(1,0,0))):
        quad(4,[(*p,0),(*q,0),(*q,2.4),(*p,2.4)],n,[(ix+4,iy+20),(ix+4,iy+26),(ix+iw-4,iy+26),(ix+iw-4,iy+20)])
px,py,pw,ph=UV['pot']; K=8
for cx,cy in((5.65,0),(-5.65,0),(0,.2),(0,-.2)):
    prof=[(.143,5.70),(.122,6.02),(.146,6.02+.0),(.142,6.09)]; prof=[(.143,5.70),(.120,6.08)]
    for k in range(K):
        a0,a1=(k+.5)*2*np.pi/K,(k+1.5)*2*np.pi/K; c0,c1=np.array([np.cos(a0),np.sin(a0)]),np.array([np.cos(a1),np.sin(a1)]); (r0,z0),(r1,z1)=prof
        p=np.array([(cx+c0[0]*r0,cy+c0[1]*r0,z0),(cx+c1[0]*r0,cy+c1[1]*r0,z0),(cx+c1[0]*r1,cy+c1[1]*r1,z1),(cx+c0[0]*r1,cy+c0[1]*r1,z1)]); u0,u1=px+4+(pw-8)*k/K,px+4+(pw-8)*(k+1)/K
        uv=np.array([(u0,py+ph-3),(u1,py+ph-3),(u1,py+3),(u0,py+3)]); N=np.array([(*c0,.06),(*c1,.06),(*c1,.06),(*c0,.06)]); N/=np.linalg.norm(N,axis=1)[:,None]
        ii=np.array([[0,1,2],[0,2,3]]); emit(4,p[ii],np.array([*(c0+c1),0]),uv[ii],N[ii])
    top=np.array([(cx+np.cos((k+.5)*2*np.pi/K)*.120,cy+np.sin((k+.5)*2*np.pi/K)*.120,6.08) for k in range(K)]); tuv=np.array([(dx+dw/2+np.cos(k)*4,dy+dh/2+np.sin(k)*4) for k in range(K)])
    ii=np.array([[0,k,k+1] for k in range(1,K-1)]); emit(4,top[ii],(0,0,1),tuv[ii])
# insides, only ever seen while it is being built: walls .2 thick up to the eaves, then the gables
UV['inside']=(30,712,220,250)
def fill(st,p,n,k): 
    n=np.array(n,float)
    T=np.array(p,float)[[[0,1,2],[0,2,3]]] if len(p)==4 else np.array([p],float); emit(st,T,n,trim('inside',T,n,900+k,True))
for s,op in((-1,[(-5,-4,.8,2.3),(-.7,.7,0,2.3),(4,5,.8,2.3)]),(1,[(-5,-4,.8,2.3),(-.5,.5,.8,2.3),(4,5,.8,2.3)])):
    y=2.3*s; x=-5.8
    for a,b,z0,z1 in op+[(5.8,5.8,0,0)]:
        fill(1,[(x,y,0),(a,y,0),(a,y,2.5),(x,y,2.5)],(0,-s,0),int(a*7)%90); x=b
        if b>a:
            fill(1,[(a,y,z1),(b,y,z1),(b,y,2.5),(a,y,2.5)],(0,-s,0),3)
            if z0: fill(1,[(a,y,0),(b,y,0),(b,y,z0),(a,y,z0)],(0,-s,0),4)
    fill(1,[(-6,2.5*s,2.5),(6,2.5*s,2.5),(6,y,2.5),(-6,y,2.5)],(0,0,1),5)
    x=5.8*s; fill(1,[(x,-2.3,0),(x,2.3,0),(x,2.3,2.5),(x,-2.3,2.5)],(-s,0,0),6); fill(2,[(x,-2.5,2.5),(x,2.5,2.5),(x,0,4.9)],(-s,0,0),7)
# ---- texture
img=np.empty((A,A,3),np.float32); img[:]=(132,120,98)
fo=[(1,2,.8,2.3),(5.3,6.7,.2,2.3),(10,11,.8,2.3)]; bo=[(1,2,.8,2.3),(5.5,6.5,.8,2.3),(10,11,.8,2.3)]
put(img,wall(12,2.5,fo),*UV['front']); put(img,wall(12,2.5,bo,tone=.97),*UV['back']); put(img,roof(12,SL),*UV['roofF']); put(img,roof(12,SL),*UV['roofB'])
put(img,wall(5,5.5),*UV['gabL']); put(img,wall(5,5.5,tone=.98),*UV['gabR']); 
rb=wall(6,1.39,quoins=(False,False)); hh=rb.shape[0]; t=(np.arange(hh)/hh)[:,None,None]; rb*=1-.38*np.exp(-t/.28); put(img,rb,*UV['rubble'])
put(img,dressed_strip(6,1.8),*UV['dressed']); put(img,dressed_strip(6,1.07,.66),*UV['shade'])
for k in(1,2): put(img,window(106,160,k),*UV[f'win{k}'])
put(img,door(106,160),*UV['door'])
Y,X=np.mgrid[0:120,0:320]; p=np.empty((120,320,3),np.float32); p[:]=(158,92,62); p=grain(p,.06); yy=Y/120; p*=(1-.55*np.exp(-yy/.10)*(yy>.0)+.18*((yy>.0)&(yy<.13))-.35*np.exp(-((yy-.17)/.025)**2))[...,None]; put(img,p,*UV['pot'])
g=np.empty((60,320,3),np.float32); g[:]=(52,54,52); g=grain(g,.08); g[:6]*=1.5; put(img,g,*UV['iron']); g=np.empty((60,120,3),np.float32); g[:]=(30,30,28); put(img,g,*UV['dark'])
# shading baked in from the geometry, for the big faces that have a chart to themselves
SC=np.concatenate([np.array([t[0] for s in out for t in out[s]])]); ao=np.ones((A,A),np.float32); st=4
for nm in('front','back','roofF','roofB','gabL','gabR'):
    x,y,w,h=UV[nm]; f=[m for m in main if m[0]==nm][0]; _,T,n,o,(u,v)=f; gx,gy=np.meshgrid(np.arange(st/2,w+st/2,st),np.arange(st/2,h+st/2,st)); P=o+gx.reshape(-1,1)/PPM*u+(h-gy).reshape(-1,1)/PPM*v
    q=occl(SC,P,np.tile(n,(len(P),1)),220,1).reshape(gx.shape); q=cv2.GaussianBlur(q,(0,0),1.1); ref=np.percentile(q,90); q=np.clip(q/ref,0,1.05); ao[y:y+h,x:x+w]=cv2.resize(q,(w,h),interpolation=cv2.INTER_CUBIC)
img*=(1-.62*(1-np.clip(ao,0,1)))[...,None]
rgba=np.dstack([img.clip(0,255),np.zeros((A,A))]).round().astype(np.uint8)      # alpha is team colour: none
Image.fromarray(rgba,'RGBA').save(ART_TEX+'res_cottage.png')
t2=np.zeros((A//2,A//2,4),np.uint8); t2[...,3]=255; t2[...,1]=6
for n in('win1','win2'): x,y,w,h=[k//2 for k in UV[n]]; b=img[y*2:(y+h)*2:2,x*2:(x+w)*2:2].mean(2)<75; t2[y:y+h,x:x+w,1]=np.where(b[:h,:w],110,10)
Image.fromarray(t2,'RGBA').save(ART_TEX+'res_cottage2.png')
# ---- s3o: x right, y up, z towards the front, which is Rhino's -y
def conv(a): return np.stack([a[...,0],a[...,2],-a[...,1]],-1)
def piece(L_):
    V,I,seen=[],[],{}
    for p,uv,n in L_:
        for k in range(3):
            key=(*np.round(conv(p[k])*M,3),*np.round(conv(n[k]),3),*np.round(uv[k]/A,5))
            if key not in seen: seen[key]=len(V); V.append(key)
            I.append(seen[key])
    return np.array(V,'<f4'),np.array(I,'<i4')
def s3o(path,pieces,t1,t2,rad,hei,mid):
    b=bytearray(52); put_=lambda x:(len(b),b.extend(x))[0]
    def node(name,V,I,kids):
        o=put_(bytes(52)); n=put_(name+b'\0'); b.extend(bytes(-len(b)%4)); v=put_(V.tobytes()) if len(V) else 0; i=put_(I.tobytes()) if len(I) else 0; ks=[node(*k) for k in kids]; c=put_(struct.pack(f'<{len(ks)}i',*ks)) if ks else 0
        b[o:o+52]=struct.pack('<10i3f',n,len(ks),c,len(V),v,0,0,len(I),i,0,0.,0.,0.); return o
    r=node(b'base',np.zeros((0,8),'<f4'),np.zeros(0,'<i4'),pieces); a=put_(t1+b'\0'); c=put_(t2+b'\0')
    b[:52]=struct.pack('<12si5f4i',b'Spring unit\0',0,rad,hei,0.,mid,0.,r,0,a,c); open(path,'wb').write(b)
ps=[(str(s).encode(),*piece(out[s]),[]) for s in out]
s3o(ART_OBJ+'res_cottage.s3o',ps,b'res_cottage.png',b'res_cottage2.png',58.,49.,20.)
print({s:len(out[s]) for s in out},'triangles',sum(len(out[s]) for s in out),'vertices',sum(len(p[1]) for p in ps),os.path.getsize(ART_OBJ+'res_cottage.s3o'))
allv=np.concatenate([p[1] for p in ps]); print(allv[:,:3].min(0),allv[:,:3].max(0),'uv',allv[:,6:].min(0),allv[:,6:].max(0))
# ---- normals and roughness
import material
C=[(0,0,672,140,1.6,232,0,'soft'),(0,148,672,140,1.6,232,0,'soft'),(0,296,672,195,1.6,218,0,'soft'),(0,499,672,195,1.6,218,0,'soft'),(0,702,280,308,1.6,232,0,'soft'),(290,702,280,308,1.6,232,0,'soft'),(684,0,336,78,1.6,232,0,'soft'),(684,88,336,100,.8,230,0),(684,198,336,60,.8,230,0),(684,268,106,160,.6,190,0),(800,268,106,160,.6,190,0),(914,268,106,160,.8,190,0),(684,438,160,60,.6,215,0),(684,508,160,30,.4,150,90),(684,546,60,30,.3,225,0)]
material.make('res_cottage',C)
