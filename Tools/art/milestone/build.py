"""West Riding milepost. Elmos, x right, y up, z to the front."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, cv2, struct, re
from PIL import Image, ImageDraw, ImageFont
rng=np.random.default_rng(1836); A=1024; LP=80
OUT=ART_OUT
RO,RI,YC,YB=3.75,3.02,9.9,7.86; ZF,ZR=-.35,.27; ZL=-.7; ZS=-2.8; RS=3.55; ZB=.1; AP=(6.45,2.65); FOOT=-1.2
sl=(AP[0]-(YB+.12))/(AP[1]-ZF); ye=YB+.12+sl*(ZB-ZF); YL=ye-.02     # the shelf's slope, its height at the sides, and where the hood's legs end
SW=np.hypot(RO,AP[1]-ZB)                       # width of a side face
# --- charts (x,y,w,h)
UV={'names_left':(4,4,360,480),'names_right':(372,4,360,480),'names_road':(4,494,484,404),'sideL':(744,4,132,272),'sideR':(884,4,132,272),'face':(744,284,200,180),'shelf':(500,494,226,84),
    'hood':(500,592,512,56),'stone':(500,660,512,48),'bolt':(954,284,62,62),'cheek':(954,354,40,110),'stoneB':(500,820,200,196)}
pieces={k:[] for k in('base','names_road','names_left','names_right')}
def tri(pc,p,uv,n=None):
    p=np.array(p,float); uv=np.array(uv,float); c=np.cross(p[1]-p[0],p[2]-p[0]); l=np.linalg.norm(c)
    if l<1e-9: return
    c/=l
    if n is not None:
        n=np.array(n,float)
        if c@n.sum(0)<0: p,uv,n=p[[0,2,1]],uv[[0,2,1]],n[[0,2,1]]
    pieces[pc].append((p,uv,np.tile(c,(3,1)) if n is None else n))
def poly(pc,P,uv,out):                          # flat, convex, facing `out`
    out=np.array(out,float)
    for k in range(1,len(P)-1):
        c=np.cross(np.subtract(P[k],P[0]),np.subtract(P[k+1],P[0])); i=(0,k,k+1) if c@out>0 else (0,k+1,k); tri(pc,[P[j] for j in i],[uv[j] for j in i])
def lin(ch,u0,u1,v0,v1,pad=2):                  # u right, v up, stretched over the chart
    x,y,w,h=UV[ch]; return lambda u,v:(x+pad+(u-u0)/(u1-u0)*(w-2*pad),y+h-pad-(v-v0)/(v1-v0)*(h-2*pad))
SEG=15
arch=lambda r,n=SEG,yb=YB:[(-r,yb)]+[(r*np.cos(a),YC+r*np.sin(a)) for a in np.linspace(np.pi,0,n+1)]+[(r,yb)]
# hood: the profile, from behind over the lip to the recessed face, swept round the arch
prof=[(RO,ZL,1,0),(RO,.0,1,.12),(RO-.16,ZR-.05,.62,.78),(RO-.38,ZR,0,1),(RI+.12,ZR-.07,-.5,.86),(RI,ZF,-1,.12)]
pl=np.r_[0,np.cumsum([np.hypot(b[0]-a[0],b[1]-a[1]) for a,b in zip(prof,prof[1:])])]
ths=np.linspace(np.pi,0,SEG+1); st=[(None,YL,np.pi)]+[(1,None,t) for t in ths]+[(None,YL,0.)]
def P(s,r,z):
    f,y,t=s; return np.array([r*np.cos(t),YC+r*np.sin(t) if f else y,z])
s_len=[0]+[YC-YB+RO*(np.pi-t) for t in ths]+[2*(YC-YB)+RO*np.pi]; H=lin('hood',0,s_len[-1],pl[-1],0)
for a in range(len(st)-1):
    for b in range(len(prof)-1):
        q=[(a,b),(a+1,b),(a+1,b+1),(a,b+1)]; p=[P(st[i],prof[j][0],prof[j][1]) for i,j in q]; uv=[H(s_len[i],pl[j]) for i,j in q]
        n=[np.array([prof[j][2]*np.cos(st[i][2]),prof[j][2]*np.sin(st[i][2]),prof[j][3]]) for i,j in q]; n=[v/np.linalg.norm(v) for v in n]
        for k in((0,1,2),(0,2,3)): tri('base',[p[i] for i in k],[uv[i] for i in k],[n[i] for i in k])
for s in(-1,1): poly('base',[(s*r,YL,z) for r,z,_,_ in prof],[H(.2,v) for v in pl],(0,-1,0))      # the ends of the legs
# recessed face
fc=arch(RI); F=lin('face',-RI,RI,YB,YC+RI); poly('base',[(x,y,ZF) for x,y in fc],[F(x,y) for x,y in fc],(0,0,1))
# shelf, and the two sides
sh=[(-RO,ye,ZB),(-RI,YB+.12,ZF),(RI,YB+.12,ZF),(RO,ye,ZB),(0,AP[0],AP[1])]; Sx=lin('shelf',-RO,RO,AP[1],ZF); poly('base',sh,[Sx(p[0],-p[2]+AP[1]+ZF) if 0 else Sx(p[0],p[2]) for p in sh],(0,1,.5))
for s,ch in((-1,'sideL'),(1,'sideR')):
    U=lin(ch,0,SW,FOOT,ye); u=(lambda x:(1-abs(x)/RO)*SW) if s<0 else (lambda x:abs(x)/RO*SW)
    p=[(s*RO,FOOT,ZB),(0,FOOT,AP[1]),(0,AP[0],AP[1]),(s*RO,ye,ZB)]; n=(s*(AP[1]-ZB),0,RO); poly('base',p,[U(u(q[0]),q[1]) for q in p],n)
    C=lin('cheek',0,.8,FOOT,YB); p=[(s*RO,FOOT,ZL),(s*RO,FOOT,ZB),(s*RO,ye,ZB),(s*RO,ye,ZL)]; poly('base',p,[C((q[2]-ZL) if s<0 else (ZB-q[2]),q[1]) for q in p],(s,0,0))
    # lettering, a hair in front of the blank side
    nm='names_left' if s<0 else 'names_right'; nn=np.array(n)/np.linalg.norm(n); x,y,w,h=UV[nm]; y0=.45; L_=lambda a,b:(x+a*LP,y+h-(b-y0)*LP); top=y0+h/LP
    q=lambda a,b:tuple(np.array([(-RO+a*RO/SW) if s<0 else a*RO/SW,b,(ZB+(AP[1]-ZB)*a/SW) if s<0 else AP[1]-(AP[1]-ZB)*a/SW])+nn*.035)
    e=.03; k=(AP[0]-ye)/SW; tp=lambda a:min(top,(ye+k*a if s<0 else AP[0]-k*a)-.02); pts=[(e,y0),(SW-e,y0),(SW-e,tp(SW-e)),(e,tp(e))]
    poly(nm,[q(*t) for t in pts],[L_(*t) for t in pts],n)
ra=arch(RI-.03,SEG,YB+.14); x,y,w,h=UV['names_road']; poly('names_road',[(a,b,ZF+.035) for a,b in ra],[(x+w/2+a*LP,y+h-(b-YB-.1)*LP) for a,b in ra],(0,0,1))
# stone behind: rough arch, and its back
pts=[(-RS,FOOT)]+arch(RS)[1:-1]+[(RS,FOOT)]; ln=np.r_[0,np.cumsum(np.hypot(*np.diff(np.array(pts),axis=0).T))]; S_=lin('stone',0,ln[-1],ZL,ZS)
nr=lambda i:np.array([0,0,0])+([-1.,0,0] if pts[i][1]<=YC+1e-6 and pts[i][0]<0 else [1.,0,0] if pts[i][1]<=YC+1e-6 else [pts[i][0]/RS,(pts[i][1]-YC)/RS,0])
for i in range(len(pts)-1):
    q=[(i,ZS),(i+1,ZS),(i+1,ZL),(i,ZL)]; p=[(*pts[j],z) for j,z in q]; uv=[S_(ln[j],z) for j,z in q]
    for k in((0,1,2),(0,2,3)): tri('base',[p[t] for t in k],[uv[t] for t in k],[nr(q[t][0]) for t in k])
Bk=lin('stoneB',-RS,RS,FOOT,YC+RS); poly('base',[(a,b,ZS) for a,b in pts],[Bk(-a,b) for a,b in pts],(0,0,-1))
# the back edge of the iron, where it stands out round the stone
ro,ri=[[(-r,FOOT)]+arch(r)[1:-1]+[(r,FOOT)] for r in(RO,RS)]
for i in range(len(ro)-1): poly('base',[(*ro[i],ZL),(*ro[i+1],ZL),(*ri[i+1],ZL),(*ri[i],ZL)],[H(.3+t,v) for t,v in((0,0),(.6,0),(.6,.2),(0,.2))] if 0<i<len(ro)-2 else [lin('cheek',0,.8,FOOT,YC)(a,b) for a,b in((0,ro[i][1]),(0,ro[i+1][1]),(.2,ro[i+1][1]),(.2,ro[i][1]))],(0,0,-1))
# bolts
bx,by,bw,bh=UV['bolt']
for s in(-1,1):
    c=np.array([s*1.72,10.02,ZF]); K=7; an=[(k+.5)*2*np.pi/K for k in range(K)]; R0,R1,h1,h2=.27,.17,.10,.2
    rg=lambda R,z:[c+np.array([np.cos(a)*R,np.sin(a)*R,z]) for a in an]; a0,a1,a2=rg(R0,0),rg(R0,h1),rg(R1,h2); uvr=lambda R:[(bx+bw/2+np.cos(a)*R*bw/.62,by+bh/2-np.sin(a)*R*bh/.62) for a in an]
    for k in range(K):
        j=(k+1)%K
        for (x0,x1),(u0,u1),zz in(((a0,a1),(uvr(.3),uvr(.27)),.25),((a1,a2),(uvr(.27),uvr(.17)),.9)):
            n=[np.array([np.cos(an[t]),np.sin(an[t]),zz]) for t in(k,j,j,k)]; n=[v/np.linalg.norm(v) for v in n]; p=[x0[k],x0[j],x1[j],x1[k]]; uv=[u0[k],u0[j],u1[j],u1[k]]
            for t in((0,1,2),(0,2,3)): tri('base',[p[i] for i in t],[uv[i] for i in t],[n[i] for i in t])
    poly('base',a2,uvr(.17),(0,0,1))
# ===================================================================== paint
def noise(h,w,s): n=cv2.GaussianBlur(rng.normal(size=(h,w)).astype(np.float32),(0,0),s,borderType=cv2.BORDER_REFLECT); return (n-n.mean())/n.std()
alpha=np.full((A,A),255,np.float32); rough=np.full((A,A),105,np.float32)
sl_=lambda c:np.s_[UV[c][1]-3:UV[c][1]+UV[c][3]+3,max(UV[c][0]-3,0):UV[c][0]+UV[c][2]+3]
WHITE=np.array((234,233,226.)); img=np.tile(WHITE,(A,A,1)); img*=(1+.010*noise(A,A,9)+.006*noise(A,A,1.5))[...,None]; hgt=(noise(A,A,1.6)*.03+noise(A,A,5)*.025).astype(np.float32)      # the skin of a casting, under fresh gloss
for c in('sideL','sideR','cheek'):                                   # a splash of road at the very bottom
    x,y,w,h=UV[c]; Y=(1-np.arange(h)[:,None]/h)*(ye-FOOT)+FOOT; k=np.clip((.42+.16*noise(h,w,5)-Y)/.6,0,1)[...,None]; img[y:y+h,x:x+w]=img[y:y+h,x:x+w]*(1-.28*k)+np.array((138,126,104))*.28*k; rough[y:y+h,x:x+w]+=45*k[...,0]
def shade(c,f): x,y,w,h=UV[c]; Y,X=np.mgrid[0:h,0:w]; img[y:y+h,x:x+w]*=f(X/w,1-Y/h)[...,None]
shade('shelf',lambda u,v:1-.22*np.exp(-(1-v)/.10))
def fs(u,v):
    a,b=(u*2-1)*RI,YB+v*(YC+RI-YB); d=np.where(b>YC,RI-np.hypot(a,b-YC),RI-abs(a)); return 1-.30*np.exp(-np.clip(d,0,9)/.16)-.10*np.exp(-(b-YB)/.2)
shade('face',fs)
s=sl_('hood'); img[s]=np.array((40,62,128))*(1+.03*noise(A,A,3)[s])[...,None]; x,y,w,h=UV['hood']; v=np.arange(h)/h; img[y:y+h,x:x+w]*=(1-.30*np.exp(-(1-v)/.10))[:,None,None]
for c in('stone','stoneB'):
    x,y,w,h=UV[c]; s=sl_(c); t=noise(A,A,1.1)*.5+noise(A,A,3.5)*.5+noise(A,A,14)*.5; img[s]=(np.array((150,136,110))*(1+.075*t)[...,None])[s]; d=np.clip(noise(A,A,16)-.4,0,1)[...,None]*.3; img[s]=(img*(1-d)+np.array((104,100,82))*d)[s]; rough[s]=232; hgt[s]=(noise(A,A,1.2)*.35+noise(A,A,4)*.9)[s]
    if c=='stoneB': Y=np.linspace(YC+RS,FOOT,h)[:,None]; k=np.clip((1.6+.7*noise(h,w,9)-Y)/2,0,1)[...,None]*.45; img[y:y+h,x:x+w]=img[y:y+h,x:x+w]*(1-k)+np.array((92,98,62))*k
img[sl_('bolt')]=WHITE*.97
# --- lettering
FONT='/usr/share/fonts/truetype/google-fonts/ofl/archivoblack/ArchivoBlack-Regular.ttf'; SS=4; CAP=ImageFont.truetype(FONT,1000).getbbox('H',anchor='ls'); CAP=-CAP[1]/1000
def glyph(ch,H_,sx=1.):                       # a letter H_ px tall; returns mask, advance, and where its origin is
    f=ImageFont.truetype(FONT,int(H_/CAP)); w=f.getlength(ch); im=Image.new('L',(int(w)+40,int(H_*1.6)),0); ImageDraw.Draw(im).text((20,int(H_*1.3)),ch,font=f,fill=255,anchor='ls')
    if sx!=1: im=im.resize((int(im.width*sx),im.height),Image.LANCZOS)
    return np.asarray(im),w*sx,20*sx,int(H_*1.3)
def stamp(M,g,cx,cy,ang,ox,oy):               # g's point ox,oy goes to cx,cy, turned by ang
    c,s=np.cos(ang),np.sin(ang); T=np.array([[c,-s,cx-c*ox+s*oy],[s,c,cy-s*ox-c*oy]],np.float32); r=cv2.warpAffine(g,T,M.shape[::-1],flags=cv2.INTER_LINEAR); np.maximum(M,r,out=M)
def fraction(M,x,y,H_,a,b,sx):                # small figures over and under a bar
    m=x+H_*.40*sx
    for t,yy in((a,y-H_*.57),(b,y)): g,ad,ox,oy=glyph(t,H_*.43,sx); stamp(M,g,m-ad/2,yy,0,ox,oy)
    cv2.rectangle(M,(int(m-H_*.28*sx),int(y-H_*.53)),(int(m+H_*.28*sx),int(y-H_*.47)),255,-1)
def line(M,t,cx,y,H_,sx=1.,tr=0,maxw=None):    # {3/4} is a fraction
    tok=re.findall(r'\{\d/\d\}|.',t); W=lambda sx:sum(H_*.80*sx if len(c)>1 else H_*.42*sx if c==' ' else glyph(c,H_,sx)[1] for c in tok)+tr*(len(tok)-1)
    if maxw and W(sx)>maxw: sx*=maxw/W(sx)
    x=cx-W(sx)/2
    for c in tok:
        if len(c)>1: fraction(M,x,y,H_,c[1],c[3],sx); x+=H_*.80*sx+tr
        elif c==' ': x+=H_*.42*sx+tr
        else: g,ad,ox,oy=glyph(c,H_,sx); stamp(M,g,x,y,0,ox,oy); x+=ad+tr
def rule(M,cx,y,w,t): cv2.fillPoly(M,[np.array([[cx-w/2,y],[cx,y-t],[cx+w/2,y],[cx,y+t]],np.int32)],255,cv2.LINE_AA)
E=LP*SS
x,y,w,h=UV['names_road']; M=np.zeros((h*SS,w*SS),np.uint8); cx=w*SS/2; yy=lambda b:h*SS-(b-YB-.1)*E
def arc(t,R,H_,sx,tr):
    adv=[H_*.42 if c==' ' else glyph(c,H_,sx)[1] for c in t]; tot=sum(adv)+tr*(len(t)-1); a=-tot/2/R
    for c,d in zip(t,adv):
        if c!=' ': g,ad,ox,oy=glyph(c,H_,sx); m=a+ad/2/R; stamp(M,g,cx+R*np.sin(m),yy(YC)-R*np.cos(m),m,ox+ad/2,oy)
        a+=(d+tr)/R
    return np.degrees(tot/R)
print('arc degrees',arc('WAKETON & OULFORD',2.36*E,.43*E,.80,.035*E))
line(M,'ROAD',cx,yy(10.62),.46*E,1.05,.05*E); cv2.rectangle(M,(int(cx-.62*E),int(yy(10.44))),(int(cx+.62*E),int(yy(10.37))),255,-1)
line(M,'CLECKTON.',cx,yy(8.78),.50*E,1.0,.04*E,4.7*E)
MS={'names_road':M}
for nm,L_ in(('names_left',[('OULFORD','4{1/2} MILES'),('HUDDERTON','9 MILES')]),('names_right',[('WAKETON','3 MILES'),('DEWSFIELD','10{3/4} MILES')])):
    x,y,w,h=UV[nm]; M=np.zeros((h*SS,w*SS),np.uint8); c=SW*E/2; b=lambda v:h*SS-(v-.45)*E; Y=5.25
    for t,m in L_: line(M,t,c,b(Y),.62*E,.95,.04*E,4.0*E); line(M,m,c,b(Y-.86),.52*E,.92,.04*E,3.5*E); Y-=2.35
    rule(M,c,b(3.98),1.5*E,.05*E); MS[nm]=M
for nm,M in MS.items():
    x,y,w,h=UV[nm]; m=cv2.resize(M,(w,h),interpolation=cv2.INTER_AREA).astype(np.float32); s=np.s_[y:y+h,x:x+w]; o=np.s_[y-3:y+h+3,x-3:x+w+3]; alpha[o]=0; alpha[s]=m
    d=cv2.distanceTransform((M>127).astype(np.uint8),cv2.DIST_L2,5)/E; hh=np.sqrt(np.clip(1-(1-np.clip(d/.075,0,1))**2,0,1))*.05*LP       # a rounded edge .075 elmos wide, .05 high
    img[o]=(24,24,27); rough[o]=95; hgt[o]=0; hgt[s]=cv2.resize(hh.astype(np.float32),(w,h),interpolation=cv2.INTER_AREA)
gx=cv2.Sobel(hgt,cv2.CV_32F,1,0)/8; gy=cv2.Sobel(hgt,cv2.CV_32F,0,1)/8; N=np.dstack([-gx,gy,np.ones_like(gx)]); N/=np.linalg.norm(N,axis=2,keepdims=True)
U=OUT+'UnitTextures/milestone'; z=np.zeros((A,A)); u8=lambda *a:np.dstack(a).round().clip(0,255).astype(np.uint8)
Image.fromarray(u8(img,z),'RGBA').save(U+'.png'); Image.fromarray(u8(z,z,rough,alpha),'RGBA').save(U+'2.png'); Image.fromarray(u8((N*.5+.5)*255,z+255),'RGBA').save(U+'_normal.png')
# ===================================================================== s3o
def geo(L_):
    V,I,sn=[],[],{}
    for p,uv,n in L_:
        for k in range(3):
            key=(*np.round(p[k],4),*np.round(n[k],3),*np.round(np.asarray(uv[k])/A,5))
            if key not in sn: sn[key]=len(V); V.append(key)
            I.append(sn[key])
    return np.array(V,'<f4').reshape(-1,8),np.array(I,'<i4')
b=bytearray(52); put=lambda x:(len(b),b.extend(x))[0]
def node(name,g,kids):
    V,I=g; o=put(bytes(52)); n=put(name.encode()+b'\0'); b.extend(bytes(-len(b)%4)); v=put(V.tobytes()); i=put(I.tobytes()); ks=[node(*k) for k in kids]; c=put(struct.pack(f'<{len(ks)}i',*ks)) if ks else 0
    b[o:o+52]=struct.pack('<10i3f',n,len(ks),c,len(V),v,0,0,len(I),i,0,0.,0.,0.); return o
gs={k:geo(v) for k,v in pieces.items()}; r=node('base',gs['base'],[(k,gs[k],[]) for k in gs if k!='base']); a_=put(b'milestone.png\0'); c_=put(b'milestone2.png\0')
b[:52]=struct.pack('<12si5f4i',b'Spring unit\0',0,8.,14.,0.,6.5,0.,r,0,a_,c_); open(OUT+'Objects3d/Building/milestone.s3o','wb').write(b)
print({k:len(g[1])//3 for k,g in gs.items()},sum(len(g[1])//3 for g in gs.values()),'tris',sum(len(g[0]) for g in gs.values()),'verts'); V=np.concatenate([g[0] for g in gs.values()]); print(V[:,:3].min(0),V[:,:3].max(0))
for k,g in gs.items():
    for t in g[0][g[1]].reshape(-1,3,8):
        a,c=t[1]-t[0],t[2]-t[0]; 
        if a[6]*c[7]-c[6]*a[7]>1e-9: print('mirrored',k,t[:,:3].mean(0).round(1))
