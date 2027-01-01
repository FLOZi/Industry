"""The builder's yard, in elmos: x right, y up, z towards the front (the gap in the fence)."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, struct
R=np.random.default_rng(1851); A=1024; PX=8.
UV={'sideE':(0,0,424,184),'sideW':(432,0,424,184),'door':(864,0,156,184),'gabF':(0,192,300,272),'gabB':(308,192,300,272),'roof1':(616,192,404,200),'roof2':(616,400,404,200),
 'fence':(0,472,608,96),'tin':(0,576,300,140),'plank':(308,576,300,140),'pend':(0,724,200,110),'pside':(208,724,400,110),'brick':(616,608,404,200),'btop':(616,816,200,150),
 'bark':(0,842,300,110),'logend':(308,842,104,104),'barrel':(420,842,188,104),'canvas':(824,816,196,120),'dark':(824,944,100,60),'stone':(0,968,460,54),'stop':(468,968,200,54),'rock':(676,968,140,54)}
out={}
def tri(st,p,uv,n=None):
    p=np.array(p,float); uv=np.array(uv,float); c=np.cross(p[1]-p[0],p[2]-p[0]); l=np.linalg.norm(c)
    if l<1e-6: return
    out.setdefault(st,[]).append((p,uv,np.tile(c/l,(3,1)) if n is None else np.array(n,float)))
def quad(st,p,uv,two=False,n=None):            # p anticlockwise from outside
    for k in((0,1,2),(0,2,3)): tri(st,[p[i] for i in k],[uv[i] for i in k],None if n is None else [n[i] for i in k])
    if two:
        for k in((0,2,1),(0,3,2)): tri(st,[p[i] for i in k],[uv[i] for i in k])
def at(ch,u,v): x,y,w,h=UV[ch]; return (x+u*PX,y+h-v*PX)                       # elmos from the lower left
def patch(ch,w,h,s=1.):                                                          # a w x h piece from somewhere on a chart
    x,y,W,H=UV[ch]; k=min(PX*s,(W-4)/w,(H-4)/h); a=x+2+R.uniform(0,max(W-4-w*k,0)); b=y+2+R.uniform(0,max(H-4-h*k,0)); return [(a,b+h*k),(a+w*k,b+h*k),(a+w*k,b),(a,b)]
def rot(ax,a): 
    c,s=np.cos(a),np.sin(a); return np.array({'x':[[1,0,0],[0,c,-s],[0,s,c]],'y':[[c,0,s],[0,1,0],[-s,0,c]],'z':[[c,-s,0],[s,c,0],[0,0,1]]}[ax])
def box(st,c,size,M=np.eye(3),side='plank',end=None,top=None,skip='b',s=1.,taper=1.):
    """length along local x; c is the middle of its foot"""
    L,H,W=np.array(size,float); c=np.array(c,float); P=lambda x,y,z:c+M@np.array([x*L/2*(taper if y else 1),y*H,z*W/2*(taper if y else 1)]); end=end or side; top=top or side
    f={'f':([(-1,0,1),(1,0,1),(1,1,1),(-1,1,1)],side,L,H),'k':([(1,0,-1),(-1,0,-1),(-1,1,-1),(1,1,-1)],side,L,H),'r':([(1,0,1),(1,0,-1),(1,1,-1),(1,1,1)],end,W,H),'l':([(-1,0,-1),(-1,0,1),(-1,1,1),(-1,1,-1)],end,W,H),
       't':([(-1,1,1),(1,1,1),(1,1,-1),(-1,1,-1)],top,L,W),'b':([(-1,0,-1),(1,0,-1),(1,0,1),(-1,0,1)],side,L,W)}
    for k,(q,ch,a,b) in f.items():
        if k in skip: continue
        if b>a and ch=='plank': uv=patch(ch,b,a,s); uv=[uv[1],uv[2],uv[3],uv[0]]
        else: uv=patch(ch,a,b,s)
        quad(st,[P(*v) for v in q],uv)
def beam(st,p,q,w,h=None,ch='plank',caps=False):
    p,q=np.array(p,float),np.array(q,float); d=q-p; L=np.linalg.norm(d); d/=L; a=np.cross(d,[0,1.,0]) if abs(d[1])<.95 else np.array([0,0,1.]); a/=np.linalg.norm(a); b=np.cross(a,d)
    box(st,p+d*L/2-b*(h or w)/2,(L,h or w,w),np.stack([d,b,a],1),ch,skip='' if caps else 'lr')
def round_(st,p,q,r0,r1,n,side,end=None,ends=(1,1)):
    p,q=np.array(p,float),np.array(q,float); d=(q-p)/np.linalg.norm(q-p); a=np.cross(d,[0,1.,0]) if abs(d[1])<.95 else np.array([1.,0,0]); a/=np.linalg.norm(a); b=np.cross(a,d); x,y,w,h=UV[side]; ph=R.uniform(0,6)
    e=lambda k:a*np.cos(ph+k*2*np.pi/n)+b*np.sin(ph+k*2*np.pi/n)
    for k in range(n):
        e0,e1=e(k),e(k+1); f=[k/n,(k+1)/n]
        if side=='barrel' or side=='dark': uv=[(x+2+(w-4)*f[0],y+h-2),(x+2+(w-4)*f[1],y+h-2),(x+2+(w-4)*f[1],y+2),(x+2+(w-4)*f[0],y+2)]
        else: uv=[(x+2,y+2+(h-4)*f[0]),(x+2,y+2+(h-4)*f[1]),(x+w-2,y+2+(h-4)*f[1]),(x+w-2,y+2+(h-4)*f[0])]
        P=[p+e0*r0,p+e1*r0,q+e1*r1,q+e0*r1]; o=[0,1,2,3]
        if np.cross(P[1]-P[0],P[2]-P[0])@(e0+e1)<0: o=[1,0,3,2]
        quad(st,[P[i] for i in o],[uv[i] for i in o],n=[(e0,e1,e1,e0)[i] for i in o])
    if end:
        X,Y,W,H=UV[end]
        for c,r,s,on in((p,r0,-1,ends[0]),(q,r1,1,ends[1])):
            if not on: continue
            for k in range(1,n-1):
                i=(0,k,k+1); P=[c+e(j)*r for j in i]; u=[(X+W/2+np.cos(j*2*np.pi/n)*W*.48,Y+H/2+np.sin(j*2*np.pi/n)*H*.48) for j in i]
                if np.cross(P[1]-P[0],P[2]-P[0])@(d*s)<0: P=[P[0],P[2],P[1]]; u=[u[0],u[2],u[1]]
                tri(st,P,u)
# ---------------------------------------------------------------- the shed: 36 x 52, ridge along z
DZ=-12.; X0,X1,Z0,Z1=-46.,-10.,-8.+DZ,44.+DZ; N=4   # DZ: set back, so that the doors can open
zs=[Z0,4.6+DZ,17.8+DZ,31.+DZ,Z1]; lean=[1.8,1.2,2.2,1.6,.6]                                 # the tops of the walls lean to the right
eW=[20.2,19.3,18.7,19.6,20.6]; eE=[19.0,18.6,17.6,18.9,19.8]; rh=[33.6,31.6,30.6,31.8,34.4]; rx=[-27.2,-28.0,-27.0,-26.4,-27.6]
foot=lambda x,k:(x+[.0,.5,-.4,.3,.0][k],-2.,zs[k]); V=lambda *a:np.array(a,float)
for ch,x,e in(('sideW',X0,eW),('sideE',X1,eE)):
    for k in range(N):
        a,b=(k,k+1) if ch=='sideW' else (k+1,k)
        p=[V(*foot(x,a)),V(*foot(x,b)),V(x+lean[b],e[b],zs[b]),V(x+lean[a],e[a],zs[a])]; U=(lambda j:(zs[j]-Z0)) if ch=='sideW' else (lambda j:(Z1-zs[j]))
        quad(1,p,[at(ch,U(a)+.5,0),at(ch,U(b)+.5,0),at(ch,U(b)+.5,e[b]+2),at(ch,U(a)+.5,e[a]+2)],True)
for ch,k,s in(('gabF',N,1),('gabB',0,-1)):
    z=zs[k]; L,R_=(X0,X1) if s>0 else (X1,X0); eL,eR=(eW[k],eE[k]) if s>0 else (eE[k],eW[k]); U=lambda x:(x-X0 if s>0 else X1-x)+.7
    P=[V(L,-2,z),V(R_,-2,z),V(R_+lean[k],eR,z-.3*s),V(rx[k]+lean[k]*.7,rh[k]-.3,z+.7*s),V(L+lean[k],eL,z-.3*s)]; T=[at(ch,U(p[0]),p[1]+2) for p in P]
    for i in((0,1,2),(0,2,4),(2,3,4)): tri(1,[P[j] for j in i],[T[j] for j in i]); tri(1,[P[i[0]],P[i[2]],P[i[1]]],[T[i[0]],T[i[2]],T[i[1]]])
# double doors in the front gable: one shut, one off its top hinge
dx,dy,dw,dh=UV['door']; half=lambda a:[(dx+a*dw/2,dy+dh),(dx+(a+1)*dw/2,dy+dh),(dx+(a+1)*dw/2,dy),(dx+a*dw/2,dy)]
quad(1,[V(-36.5,-.6,44.7+DZ),V(-28.2,-.6,44.7+DZ),V(-27.6,16.2,44.5+DZ),V(-35.9,16.4,44.5+DZ)],half(0))
h0=V(-19.6,0,44.7+DZ); d_=V(np.sin(1.05)*-.4,0,.9); d_/=np.linalg.norm(d_); up=V(.05,1,-.03)
quad(1,[h0+d_*9.0-V(0,1.4,0),h0-V(0,.2,0),h0+up*16.4,h0+d_*8.8+up*14.9],half(1),True)
# posts at the corners, a rail, and two props that hold the west wall up
for x,z,k in((X0-.3,Z0-.3,0),(X1+.3,Z0-.3,0),(X0-.3,Z1+.3,4),(X1+.3,Z1+.3,4)): beam(1,(x,-3,z),(x+lean[k],(eW if x<-20 else eE)[k]+.3,z),1.7)
for z,k in((8+DZ,1.1),(26+DZ,2.7)): beam(1,(-49.3,-2,z+R.uniform(-1,1)),(X0+1.2,14.5+k,z),1.3)
# ---- its roof: sags in the middle, and overhangs
def rl(k,side,t):   # t 0 at the ridge, 1 at the wall, more beyond it
    e=V(X0+lean[k],eW[k],0) if side<0 else V(X1+lean[k],eE[k],0); r=V(rx[k]+lean[k]*.7,rh[k],0); q=r+(e-r)*t; z=zs[k]+(-2.6 if k==0 else 2.4 if k==N else 0); return V(q[0],q[1]+.5,z)
bow=[0,-.5,-1.1,-.3,.0]
for side,ch in((-1,'roof1'),(1,'roof2')):
    x,y,w,h=UV[ch]
    for k in range(N):
        a,b=(k,k+1) if side<0 else (k+1,k); u=lambda j:x+2+(w-4)*(j/N if side<0 else 1-j/N)
        for t0,t1 in((0,.55),(.55,1.17)):
            g=lambda j,t:rl(j,side,t)+V(0,bow[j]*(1 if t==.55 else 0),0); v=lambda t:y+h-2-(h-4)*(1-t/1.17)
            quad(2,[g(a,t1),g(b,t1),g(b,t0),g(a,t0)],[(u(a),v(t1)),(u(b),v(t1)),(u(b),v(t0)),(u(a),v(t0))])
            if t1>1: quad(2,[g(b,t1),g(a,t1),g(a,.98),g(b,.98)],patch('dark',6,3))      # the underside at the eaves
# ridge boards, verges, and sheets of tin nailed over the holes
for k in range(N): beam(2,rl(k,1,0)+V(0,.3,0),rl(k+1,1,0)+V(0,.3,0),2.2,.7)
for k,z in((0,-.1),(N,.1)):
    for s in(-1,1): beam(2,rl(k,s,-.01)+V(0,-.3,z),rl(k,s,1.19)+V(0,-.3,z),.6,1.5)
def onroof(side,z,t,w,l,ang,ch,up=.75):
    f=np.interp(z,zs,range(N+1)); k=min(int(f),N-1); q=lambda t:rl(k,side,t)*(1-(f-k))+rl(k+1,side,t)*(f-k); d=q(1)-q(0); d/=np.linalg.norm(d); a=(rl(k+1,side,t)-rl(k,side,t)); a/=np.linalg.norm(a); n=np.cross(a,d); n*=np.sign(n[1]); c=q(t)+n*up; c,s=c,np.array([np.cos(ang),np.sin(ang)]); u_=a*s[0]+d*s[1]; v_=-a*s[1]+d*s[0]
    p=[c-u_*w/2+v_*l/2,c+u_*w/2+v_*l/2,c+u_*w/2-v_*l/2,c-u_*w/2-v_*l/2]; uv=patch(ch,w,l)
    if np.cross(p[1]-p[0],p[2]-p[0])@n<0: p=[p[1],p[0],p[3],p[2]]; 
    quad(2,p,uv)
onroof(-1,10+DZ,.5,11,9,.12,'tin'); onroof(1,33+DZ,.42,10,8,-.1,'tin'); onroof(-1,34+DZ,.8,8,7,-.16,'canvas'); 
for z,s in((29.8,1),(36.6,1)): pass
# stovepipe, not quite straight
round_(2,(-35.2,22,2+DZ),(-35.4,33.5,2.2+DZ),1.05,1.05,6,'dark'); round_(2,(-35.4,33.2,2.2+DZ),(-34.2,37.6,2.6+DZ),1.05,1.0,6,'dark'); round_(2,(-34.2,38.2,2.6+DZ),(-34.1,39.6,2.6+DZ),2.1,.3,6,'dark')
# ---- the lean-to on the yard side: tin on crooked poles, a bench beneath
lz=[3.+DZ,16.+DZ,28.5+DZ,39.5+DZ]; ly=[16.4,15.6,16.2,17.0]; oy=[11.6,10.4,11.3,12.1]; ox=[5.,5.8,4.6,5.4]
for k in range(3):
    a=V(-9.6,ly[k],lz[k]); b=V(-9.6,ly[k+1],lz[k+1]); c=V(ox[k+1],oy[k+1]+(.5 if k==1 else 0),lz[k+1]+.6); d=V(ox[k],oy[k],lz[k]-.4*k); quad(2,[d,c,b,a][::-1] if np.cross(c-d,b-d)[1]<0 else [d,c,b,a],[(p[0],p[1]) for p in patch('tin',12.6,16)],True)
for z,x,t in((4.+DZ,3.2,10.6),(17+DZ,4.4,9.8),(28+DZ,3.,10.4),(38.6+DZ,3.9,11.4)): beam(1,(x+R.uniform(-.8,.8),-2,z+R.uniform(-.8,.8)),(x,t,z),1.1)
beam(1,(3.4,10.5,3.+DZ),(4.1,9.6,17+DZ),.9); beam(1,(4.1,9.6,17+DZ),(3.7,11.0,39.4+DZ),.9)
box(3,(-6.4,4.6,20+DZ),(16,.8,4.6),rot('y',np.pi/2)); [beam(3,(x,-1,z+DZ),(x,4.7,z+DZ),.8) for x,z in((-8.2,13),(-4.6,13),(-8.2,27),(-4.6,27))]
box(3,(-6.8,5.4,16+DZ),(4,1.6,1.4),rot('y',.5)); box(3,(-6.,5.4,24+DZ),(6.5,.5,1.3),rot('y',1.2))
# ---------------------------------------------------------------- the fence: odd boards between posts, with a gap in front
B=50.
def run(p,q,n,first=True,last=True):
    p,q=V(*p),V(*q); d=(q-p)/np.linalg.norm(q-p); o=np.cross(d,[0,1.,0]); x,y,w,h=UV['fence']; pts=[p+(q-p)*((k+(R.uniform(-.12,.12) if 0<k<n else 0))/n) for k in range(n+1)]; tilt=[R.normal(0,.75) for _ in pts]
    for k in range(n):
        a,b=pts[k],pts[k+1]; L=np.linalg.norm(b-a); u=x+4+R.uniform(0,w-8-L*PX); sag=[R.uniform(-.7,.4),R.uniform(-.7,.4)]
        P=[a+V(0,-1.4+sag[0],0),b+V(0,-1.4+sag[1],0),b+o*tilt[k+1]+V(0,10.6+sag[1],0),a+o*tilt[k]+V(0,10.6+sag[0],0)]; T=[(u,y+h),(u+L*PX,y+h),(u+L*PX,y),(u,y)]
        quad(3,P,T,True)
    for k in range(n+1):
        if (k==0 and not first) or (k==n and not last): continue
        g=k in(0,n); beam(3,pts[k]-o*.7+V(0,-3,0),pts[k]-o*.7+o*tilt[k]*1.1+V(R.uniform(-.3,.3),R.uniform(8.6,10.4)+(0),R.uniform(-.3,.3)),1.25)
run((-B,0,B),(9,0,B),4); run((31,0,B),(B,0,B),1,True,True); run((B,0,B),(B,0,-B),6,False); run((B,0,-B),(-B,0,-B),6,False); run((-B,0,-B),(-B,0,B),6,False,False)
for x,t in((9.2,14.2),(30.8,13.4)): beam(3,(x,-3,B),(x+R.uniform(-.5,.5),t,B+R.uniform(-.5,.5)),2.2,caps=True)
fx,fy,fw,fh=UV['fence']; g0=V(30.4,.6,B+.8); gd=V(.62,0,.78); T=[(fx+40,fy+fh-11),(fx+40+17*PX,fy+fh-11),(fx+40+17*PX,fy),(fx+40,fy)]
quad(3,[g0,g0+gd*17-V(0,1.3,0),g0+gd*17+V(0,8.9,0),g0+V(0,10,0)],T,True); beam(3,g0+gd*.5+V(0,8.2,.25),g0+gd*16.4+V(0,.2,.25),.9)   # the gate, open and dropped on its hinge
# clutter: water butt, a ladder on the wall, a saw horse with a plank across, a barrow
round_(3,(-6.8,-1,31.2),(-6.8,7.2,31.4),2.5,2.6,8,'barrel','dark',(0,1))
for x in(-2.0,): 
    a0,a1=V(-13.6,-.5,Z1+7.),V(-13.,18.6,Z1+1.2)
    for s in(-1.5,1.5): beam(3,a0+V(s,0,0),a1+V(s,0,0),.5)
    for k in range(7): c=a0+(a1-a0)*((k+.8)/7.6); beam(3,c-V(1.5,0,0),c+V(1.5,0,0),.4)
for x in(13.,20.):
    for s in(-1,1): beam(3,(x,-1,18+s*2.2),(x,5.2,18+s*.3),.7)
    beam(3,(x,5.,15.6),(x,5.2,20.4),.9)
box(3,(16.8,5.5,18.),(17,.5,1.9),rot('y',.08)@rot('z',.02)); box(3,(17.5,0,24.),(5,.45,1.4),rot('y',.7)); box(3,(12.5,0,22.6),(4,.45,1.2),rot('y',-.4))
bM=rot('y',2.2); bc=V(20,0,34)
box(3,bc+V(0,2.0,0),(6.5,2.6,4.4),bM,skip='bt',taper=1.18); quad(3,[bc+bM@V(*p) for p in((-3.4,3.6,2.3),(3.4,3.6,2.3),(3.4,3.6,-2.3),(-3.4,3.6,-2.3))],patch('stop',6,4))
for s in(-1,1): beam(3,bc+bM@V(-9,2.6,s*1.9),bc+bM@V(5.6,1.7,s*.8),.55); beam(3,bc+bM@V(-3.2,2.4,s*1.7),bc+bM@V(-3.6,-.6,s*1.8),.5)
round_(3,bc+bM@V(5.4,1.6,-.45),bc+bM@V(5.4,1.6,.45),1.9,1.9,8,'dark','dark')
# ---------------------------------------------------------------- the stock. brick1..5 and timber1..5 come and go
def stack(st,x,y,z,l,h,w,a):                                   # sawn boards, in layers, and a loose one or two on top
    M=rot('y',a); box(st,(x,y,z),(l,h,w),M,'pside','pend','pside')
def loose(st,x,y,z,l,w,a,b=0.): box(st,(x,y,z),(l,.6,w),rot('y',a)@rot('z',b))
stack('timber1',-26,-1,-42.4,40,4.6,8,.02); loose('timber1',-24,3.6,-42.8,41,1.7,-.03); loose('timber1',-28,0,-36,30,1.6,.06)
stack('timber2',-25,-1,-30.6,38,5.4,8.5,-.03); loose('timber2',-22,4.4,-31.6,40,1.8,.0)
stack('timber3',-27,3.6,-42.2,37,4.6,7.2,-.02); loose('timber3',-24,8.2,-42.6,39,1.7,.05); loose('timber3',-27,8.2,-40.8,33,1.5,-.02)
stack('timber4',-26,4.4,-30.8,35,5.0,7.6,.02); loose('timber4',-24,9.4,-31.,38,1.8,-.05)
for k,(x,y) in enumerate(((0,1.6),(3.5,1.7),(7.,1.6),(1.8,4.6),(5.3,4.7),(3.5,7.6))): round_('timber5',(3+x+R.uniform(-.2,.2),y,-46+R.uniform(-1,1)),(3.+x+R.uniform(-.4,.4),y,-20+R.uniform(-1.6,1.6)),1.75,1.55,6,'bark','logend')
def bricks(st,x,y,z,l,h,w,a,step=0): 
    M=rot('y',a); box(st,(x,y,z),(l,h,w),M,'brick','brick','btop')
    if step: box(st,V(x,y+h,z)+M@V(-l*.2,0,0),(l*.52,step,w*.96),M,'brick','brick','btop')
def brick(st,x,y,z,a): box(st,(x,y,z),(1.9,.68,.95),rot('y',a),'brick','brick','btop')
bricks('brick1',40.,-1,-36,13,7.6,8,.05,1.4); [brick('brick1',*p) for p in((31.5,0,-31,.4),(33.2,0,-28.6,1.3),(30.6,0,-33.8,2.2))]
bricks('brick2',39.6,-1,-23.6,13,6.9,8,-.06,1.4); [brick('brick2',*p) for p in((31.6,0,-22.4,.9),(30.8,0,-20.6,.2))]
bricks('brick3',40.2,6.6,-35.8,12,5.6,7.4,-.03,1.4); bricks('brick3',40.4,-1,-11.4,13,5.0,8,.04)
bricks('brick4',39.4,5.9,-23.8,12,5.9,7.4,.05,1.4); bricks('brick4',40.8,4,-11.2,12,4.6,7.4,-.05,.7)
bricks('brick5',40.,-1,1.2,13,8.4,8,-.04,2.1); bricks('brick5',26,-1,-40.,8,6.5,12,.06,.7)

# ---- and undressed stone, stone1..5: rough blocks stacked up, and a few on top and about. (With dice of its own, so that nothing above changes)
RS=np.random.default_rng(1852)
def block(st,x,y,z,a,l=2.9,h=1.7,w=1.8):
    M=rot('y',a); c={(i,j,k):V(x,y,z)+M@V(i*l/2,(j+1)*h/2,k*w/2)+RS.uniform(-.2,.2,3) for i in(-1,1) for j in(-1,1) for k in(-1,1)}
    for q,a_,b_ in(([(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)],l,h),([(1,-1,-1),(-1,-1,-1),(-1,1,-1),(1,1,-1)],l,h),([(1,-1,1),(1,-1,-1),(1,1,-1),(1,1,1)],w,h),([(-1,-1,-1),(-1,-1,1),(-1,1,1),(-1,1,-1)],w,h),([(-1,1,1),(1,1,1),(1,1,-1),(-1,1,-1)],l,w)):
        x_,y_,W,H=UV['rock']; k=PX*.9; u=x_+2+RS.uniform(0,max(W-4-a_*k,0)); v=y_+2+RS.uniform(0,H-4-b_*k); quad(st,[c[i] for i in q],[(u,v+b_*k),(u+a_*k,v+b_*k),(u+a_*k,v),(u,v)])
def stones(st,x,y,z,l,h,w,a,top,about=()):
    """a stack, leaning in a little; top: how many lie on it; about: (x, z, turn) of some on the ground"""
    M=rot('y',a); f=.88; P=lambda i,j,k:V(x,y,z)+M@V(i*l/2*(f if j else 1),j*h,k*w/2*(f if j else 1)); x_,y_,W,H=UV['stone']
    for q,b_ in(([(-1,0,1),(1,0,1),(1,1,1),(-1,1,1)],l),([(1,0,-1),(-1,0,-1),(-1,1,-1),(1,1,-1)],l),([(1,0,1),(1,0,-1),(1,1,-1),(1,1,1)],w),([(-1,0,-1),(-1,0,1),(-1,1,1),(-1,1,-1)],w)):
        u=x_+2+RS.uniform(0,W-4-b_*PX); quad(st,[P(*i) for i in q],[(u,y_+H-1),(u+b_*PX,y_+H-1),(u+b_*PX,y_+H-1-h*PX),(u,y_+H-1-h*PX)])
    x_,y_,W,H=UV['stop']; quad(st,[P(*i) for i in((-1,1,1),(1,1,1),(1,1,-1),(-1,1,-1))],[(x_+2,y_+2+w*6),(x_+2+l*7,y_+2+w*6),(x_+2+l*7,y_+2),(x_+2,y_+2)])
    for i in range(top): p=P(0,1,0)+M@V((i-(top-1)/2)*(l*.78/max(top,1)),-.15,RS.uniform(-.24,.24)*w); block(st,*p,a+RS.uniform(-.5,.5))
    for q in about: block(st,q[0],-.15,q[1],q[2])
stones('stone1',40.6,-1,13.2,12.6,6.2,8,.05,3,((32.2,11.4,.4),(31.6,15.,1.9)))
stones('stone2',40.2,-1,24.6,12.8,6.6,8.2,-.07,4,((32.,23.6,1.),))
stones('stone3',40.8,-1,36.4,12.4,6.,8.4,.06,3,((32.6,35.,.2),(32.,38.6,1.2)))
stones('stone4',40.6,5.1,13.3,10.4,5.2,6.6,.0,3); stones('stone4',40.1,5.5,24.5,10.6,4.9,6.8,-.02,2)
stones('stone5',40.7,4.9,36.3,10.2,5.1,6.9,.1,3); stones('stone5',40.,-1,45.6,10,4.2,5.4,-.03,2)

# ---- the porter's hand cart, stood on its legs: a piece of its own, seen while it is not out. (carts.py has its shape: gfx_carried.lua draws the same one)
sys.path.append(ART_DIR+'carried'); from carts import CARTS, rest
def standing(st,name,x,z,a):
    c=CARTS[name]; A_=V(0,*c['axle']); M=rot('y',a); K=rot('x',np.radians(rest(c))); D=dict(iron='dark')
    def spar(p,q,w,h,what,roll=0.,wheel=False):
        d=q-p; L=np.linalg.norm(d); d=d/L; s=np.cross(d,[0,1.,0]) if abs(d[1])<.95 else V(1,0,0); s/=np.linalg.norm(s); k=np.cross(s,d)
        if wheel: s=V(1,0,0) if abs(d[0])<.5 else V(0,0,1); k=np.cross(s,d)
        F_=M@np.stack([d,k,np.cross(d,k)],1); ch=D.get(what,'plank'); box(st,V(x,0,z)+M@((p+q)/2)-F_@V(0,h/2,0),(L,h,w),F_,ch,skip='')
    for p,q,*k in c['body']: spar(A_+K@(V(*p)-A_),A_+K@(V(*q)-A_),*k)
    for w in c['wheels']:
        for p,q,*k in c['wheel']: spar(A_+V(w,0,0)+V(*p),A_+V(w,0,0)+V(*q),*k,wheel=True)
standing('cart','handcart',23.5,-14.,.16)
