"""The communal bakehouse, in elmos: x right, y up, z towards the front. Footprint 5 x 3 squares (80 x 48)."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, struct
R=np.random.default_rng(1853); A=1024; PX=7.
UV={'front':(0,0,540,147),'back':(0,154,540,147),'roofF':(0,308,560,216),'roofB':(0,531,560,216),
 'gabL':(568,0,290,294),'gabR':(568,301,290,294),
 'ch0':(568,602,92,350),'ch1':(664,602,92,350),'ch2':(760,602,92,350),'ch3':(856,602,92,350),
 'door':(866,0,152,192),'winA':(866,200,152,108),'winB':(866,316,110,108),'dorm':(866,432,110,92),'hatch':(866,532,88,62),
 'quoin':(956,602,64,150),'pot':(956,760,60,60),
 'dressed':(0,756,336,60),'shade':(344,756,216,60),'rubble':(0,824,336,68),'plank':(344,824,216,60),
 'logs':(0,900,250,112),'iron':(258,900,120,30),'dark':(258,938,60,40),'brick':(386,892,174,120),'copper':(326,938,50,40)}
out={}
exec(open(ART_DIR+'artlib/shapes.py').read())
V=lambda *a:np.array(a,float)
HX,HZ,EA,RI=38.4,20.4,21.,41.6; T_=1.6                       # half length and depth of the walls, eaves, ridge, thickness
FO=[(-29.5,-19.5,6.2,17.4,'winB'),(-10.2,3.8,0,17.6,'door'),(13.6,28.6,6.2,17.4,'winA')]      # x0 x1 y0 y1
BO=[(-28.,-18.,7.2,17.4,'winB'),(2.,12.,7.2,17.4,'winB')]    # in the back wall's own x, seen from behind
GL=[(-4.4,4.4,24.4,33.2,'hatch')]; GR=[(-5.,5.,6.2,17.4,'winB')]
def wallface(st,ch,f,W,top,ops,o):
    """f(u,y,d): a point u along, y up, d in from the face. A wall with openings, cut into rectangles; its inside too"""
    q=lambda a,b,c,d_:(quad(st,[f(a,c,0),f(b,c,0),f(b,d_,0),f(a,d_,0)],[at(ch,a+o,c),at(ch,b+o,c),at(ch,b+o,d_),at(ch,a+o,d_)]),
                       quad(1,[f(b,c,T_),f(a,c,T_),f(a,d_,T_),f(b,d_,T_)],patch('rubble',b-a,d_-c)))
    x=-W
    for a,b,c,d_,nm in sorted(ops):
        q(x,a,0,top); q(a,b,d_,top); x=b
        if c: q(a,b,0,c)
    q(x,W,0,top)
def opening(f,a,b,c,d_,nm,st=1):
    """reveals, sill and lintel, and what fills it"""
    r=1.1; e=dict(ch='shade') 
    for P,w,h in(([f(a,c,0),f(a,c,r),f(a,d_,r),f(a,d_,0)],r,d_-c),([f(b,c,r),f(b,c,0),f(b,d_,0),f(b,d_,r)],r,d_-c),([f(a,d_,0),f(a,d_,r),f(b,d_,r),f(b,d_,0)],b-a,r),([f(a,c,r),f(a,c,0),f(b,c,0),f(b,c,r)],b-a,r)): quad(st,P,patch('shade',w,h))
    x,y,w,h=UV[nm]; quad(4,[f(a,c,r),f(b,c,r),f(b,d_,r),f(a,d_,r)],[(x,y+h),(x+w,y+h),(x+w,y),(x,y)])
    def slab(a,b,c,d_,out_,ch='dressed'):
        F=lambda u,y,d:f(u,y,d)
        quad(st,[F(a,c,-out_),F(b,c,-out_),F(b,d_,-out_),F(a,d_,-out_)],patch(ch,b-a,d_-c)); quad(st,[F(a,d_,-out_),F(b,d_,-out_),F(b,d_,.0),F(a,d_,.0)],patch(ch,b-a,out_)); quad(st,[F(a,c,0),F(b,c,0),F(b,c,-out_),F(a,c,-out_)],patch('shade',b-a,out_))
        quad(st,[F(a,c,0),F(a,c,-out_),F(a,d_,-out_),F(a,d_,0)],patch(ch,out_,d_-c)); quad(st,[F(b,c,-out_),F(b,c,0),F(b,d_,0),F(b,d_,-out_)],patch(ch,out_,d_-c))
    slab(a-1.6,b+1.6,d_,d_+2.3,.45)
    if c: slab(a-.9,b+.9,c-1.1,c,.9)
fF=lambda u,y,d:V(u,y,HZ-d); fB=lambda u,y,d:V(-u,y,-HZ+d); fR=lambda u,y,d:V(HX-d,y,-u); fL=lambda u,y,d:V(-HX+d,y,u)
wallface(1,'front',fF,HX,EA,FO,HX+.2); wallface(1,'back',fB,HX,EA,BO,HX+.2)
wallface(1,'gabR',fR,HZ,EA,GR,HZ+.3); wallface(1,'gabL',fL,HZ,EA,[],HZ+.3)
for f,ops in((fF,FO),(fB,BO),(fR,GR)):
    for o in ops: opening(f,*o)
# the gables, above the eaves: the left one round its hatch
yy=lambda u:RI-(RI-EA)*abs(u)/HZ
def gab(ch,f,op):
    t=lambda *P:tri(2,[f(u,y,0) for u,y in P],[at(ch,u+HZ+.3,y) for u,y in P]); ti=lambda *P:tri(2,[f(u,y,T_) for u,y in P[::-1]],[at('gabR',u+HZ+.3,y) for u,y in P[::-1]])
    if not op: t((-HZ,EA),(HZ,EA),(0,RI)); ti((-HZ,EA),(HZ,EA),(0,RI)); return
    a,b,c,d_,_=op[0]
    for P in(((-HZ,EA),(a,EA),(a,yy(a))),((b,EA),(HZ,EA),(b,yy(b))),((a,EA),(b,EA),(b,c)),((a,EA),(b,c),(a,c)),((a,d_),(b,d_),(b,yy(b))),((a,d_),(b,yy(b)),(0,RI)),((a,d_),(0,RI),(a,yy(a)))): t(*P); ti(*P)
gab('gabL',fL,GL); gab('gabR',fR,[]); opening(fL,*GL[0],st=2)
# pilasters at the corners, on the gables, and the stepped stones they carry
for sx in(-1,1):
    for sz in(-1,1):
        c=V(sx*(HX-1.9),0,sz*(HZ-1.6)); w,d=6.2,5.2; X=[c[0]-w/2,c[0]+w/2]; Z=[c[2]-d/2,c[2]+d/2]; x,y,W,H=UV['quoin']; h=EA-1.2
        for k,(p,q,wd) in enumerate((((X[0],Z[1]),(X[1],Z[1]),w),((X[1],Z[1]),(X[1],Z[0]),d),((X[1],Z[0]),(X[0],Z[0]),w),((X[0],Z[0]),(X[0],Z[1]),d))):
            n=[(0,1),(1,0),(0,-1),(-1,0)][k]
            if (n[0] and n[0]!=sx) or (n[1] and n[1]!=sz): 
                pass
            u0=x if k%2==0 else x+W-d*PX*.98; u1=u0+wd*PX*.98 if k%2==0 else x+W
            quad(1,[V(p[0],0,p[1]),V(q[0],0,q[1]),V(q[0],h,q[1]),V(p[0],h,p[1])],[(u0,y+H),(u1,y+H),(u1,y),(u0,y)])
        for j,(e,y0,hh) in enumerate(((.45,h,1.1),(.95,h+1.1,1.2))): box(1,(c[0]+sx*e/2,y0,c[2]+sz*e/2),(w+e,hh,d+e),side='dressed',skip='' )
# ---------------------------------------------------------------- the roof, between stone copings
S=(RI-EA)/HZ; OV=2.0; L_=np.hypot(HZ+OV,(HZ+OV)*S); TH=.9
for s,ch in((1,'roofF'),(-1,'roofB')):
    x,y,w,h=UV[ch]; a,b=(-HX,HX) if s>0 else (HX,-HX); z=s*(HZ+OV); ye=RI-S*(HZ+OV)+TH
    quad(3,[V(a,ye,z),V(b,ye,z),V(b,RI+TH,0),V(a,RI+TH,0)],[(x+2,y+h-1),(x+w-2,y+h-1),(x+w-2,y+1),(x+2,y+1)])
    quad(3,[V(a,ye-.9,z),V(b,ye-.9,z),V(b,ye,z),V(a,ye,z)],patch('shade',76.8,.9)); quad(3,[V(b,ye-.9,z),V(a,ye-.9,z),V(a,EA-.4,s*HZ),V(b,EA-.4,s*HZ)],patch('dark',6,2.))
    quad(3,[V(b,ye-.9,z),V(a,ye-.9,z),V(a,RI-.3,0),V(b,RI-.3,0)],patch('plank',28,8))    # its boards, from inside
    for sx in(-1,1):                                                                       # copings
        c0,c1=V(sx*(HX-.9),RI-S*(HZ+1.9)+.55,s*(HZ+1.9)),V(sx*(HX-.9),RI+.55,-s*.3); beam(3,c0,c1,4.2,2.2,'dressed',True)
    # gutter, on its brackets, and a downpipe
    box(4,(0,ye-2.2,s*(HZ+OV+.35)),(75.,1.1,1.2),side='iron',top='dark'); beam(4,(s*34.6,ye-1.4,s*(HZ+OV)),(s*34.6,ye-4.6,s*(HZ+.5)),.75,ch='iron'); beam(4,(s*34.6,ye-4.4,s*(HZ+.5)),(s*34.6,0,s*(HZ+.5)),.75,ch='iron')
for k in range(9): x0=-HX+1.2+k*8.34; box(3,(x0+4.1,RI+.1,0),(8.2,1.9,2.6),side='dressed',skip='b',taper=.985)
# two dormers over the eaves, their roofs a flatter slope of the same slates
def dormer(cx,w,z0,yb,yt,zt=3.2):
    ys=lambda z:RI+TH-S*z; a,b=cx-w/2,cx+w/2; f=lambda u,y,d:V(cx+u,y,z0-d); yk=lambda z:yt+(ys(zt)-yt)*(z0-z)/(z0-zt)
    m=1.0; quad(3,[V(a,ys(z0)-.6,z0),V(a+m,ys(z0)-.6,z0),V(a+m,yt,z0),V(a,yt,z0)],patch('dressed',m,yt-ys(z0))); quad(3,[V(b-m,ys(z0)-.6,z0),V(b,ys(z0)-.6,z0),V(b,yt,z0),V(b-m,yt,z0)],patch('dressed',m,yt-ys(z0))); quad(3,[V(a+m,yt-.9,z0),V(b-m,yt-.9,z0),V(b-m,yt,z0),V(a+m,yt,z0)],patch('dressed',w-2*m,.9))
    x,y,W,H=UV['dorm']; quad(4,[V(a+m,yb,z0-.5),V(b-m,yb,z0-.5),V(b-m,yt-.9,z0-.5),V(a+m,yt-.9,z0-.5)],[(x,y+H),(x+W,y+H),(x+W,y),(x,y)])
    for u,n in((a+m,1),(b-m,-1)): p=[V(u,yb,z0-.5),V(u,yb,z0),V(u,yt-.9,z0),V(u,yt-.9,z0-.5)]; quad(3,p if n<0 else p[::-1],patch('shade',.5,yt-yb))
    box(3,(cx,yb-.9,z0+.1),(w+.6,.9,1.6),side='dressed')
    for u,sg in((a,-1),(b,1)):
        P=[V(u,ys(z0)-.6,z0),V(u,yt,z0),V(u,ys(zt)-.2,zt)]; x_,y_,W,H=UV['rubble']; T=[(x_+20+(z0-p[2])*PX,y_+H-2-(p[1]-ys(z0)+.6)*PX*.68) for p in P]
        if sg>0: P,T=P[::-1],T[::-1]
        tri(3,P[::-1],T[::-1])
    o=1.1; ze=z0+1.7; slope=(ys(zt)-yt)/(z0-zt); ye=yt-slope*1.7+.75; yt2=ys(zt)+.1; l=np.hypot(ze-zt,yt2-ye); x,y,W,H=UV['roofB']; u0=x+(34+(18 if cx>0 else 0))*PX
    quad(3,[V(a-o,ye,ze),V(b+o,ye,ze),V(b+o,yt2,zt),V(a-o,yt2,zt)],[(u0,y+H-2),(u0+(w+2*o)*PX,y+H-2),(u0+(w+2*o)*PX,y+H-2-l*PX),(u0,y+H-2-l*PX)])
    quad(3,[V(a-o,ye-.75,ze),V(b+o,ye-.75,ze),V(b+o,ye,ze),V(a-o,ye,ze)],patch('shade',w+2*o,.75)); quad(3,[V(b+o,ye-.75,ze),V(a-o,ye-.75,ze),V(a-o,yt,z0),V(b+o,yt,z0)],patch('dark',6,1))
    for u,sg in((a-o,-1),(b+o,1)):
        P=[V(u,ye-.75,ze),V(u,ye,ze),V(u,yt2,zt),V(u,yt2-.75,zt)]; quad(3,P[::-1] if sg<0 else P,patch('shade',.8,16),True)
        Q=[V(u,yt2-.75,zt),V(u,ye-.75,ze),V(u-sg*o,ye-.75,ze),V(u-sg*o,yt2-.75,zt)]; quad(3,Q if sg>0 else Q[::-1],patch('dark',5,2))
for cx in(-20.5,8.): dormer(cx,11.4,17.2,26.2,33.4)
# ---------------------------------------------------------------- the oven, and its great stack: just behind the ridge
CX,CZ=23.5,-3.6
box(1,(CX,0,CZ-2),(24,13,26),side='brick',skip='b'); box(1,(CX,13,CZ-2),(20,3.6,21),side='brick',skip='b',taper=.72); quad(1,[V(CX-12.1,5.5,CZ+4),V(CX-12.1,5.5,CZ-8),V(CX-12.1,10.5,CZ-8),V(CX-12.1,10.5,CZ+4)][::-1],patch('dark',6,4))
def shaft(st,y0,y1,w0,w1,ch=None,v0=0.,side='dressed'):
    for k in range(4):
        a=k*np.pi/2; M=rot('y',a); p=lambda x,y,w:V(CX,y,CZ)+M@V(x*w/2,0,w/2); P=[p(-1,y0,w0),p(1,y0,w0),p(1,y1,w1),p(-1,y1,w1)]
        if ch: x,y,W,H=UV['ch%d'%k]; m=x+W/2; T=[(m-w0/2*PX,y+H-(y0-v0)*PX),(m+w0/2*PX,y+H-(y0-v0)*PX),(m+w1/2*PX,y+H-(y1-v0)*PX),(m-w1/2*PX,y+H-(y1-v0)*PX)]
        else: T=patch(side,w0,max(y1-y0,abs(w0-w1)/2))
        quad(st,P,T)
Y0,Y1,W0,W1=36.,82.,11.6,8.8
shaft(2,16,26,13.2,13.2,side='brick'); [shaft(2,p,q,13.4,13.4,side='rubble') for p,q in((26,36.2),(36.2,46.2))]; shaft(2,46.2,47.4,13.4,11.2)      # a plinth of the walls' stone where it leaves the roof
shaft(2,Y0,Y1,W0,W1,'c',Y0-2.)
for y0,y1,a,b in((Y1-9.,Y1-8.2,10.2,10.2),(Y1-8.2,Y1-7.7,10.2,9.4),(Y1,Y1+1.,9.7,9.7),(Y1+1.,Y1+2.2,10.6,10.6),(Y1+2.2,Y1+3.6,11.4,11.4),(Y1+3.6,Y1+4.4,11.4,10.2)): shaft(2,y0,y1,a,b,side='brick' if a>10 and y1!=Y1+4.4 else 'dressed')
for y,a,b in((Y1-9.,10.2,9.2),(Y1,9.7,W1),(Y1+1.,10.6,9.7),(Y1+2.2,11.4,10.6)): shaft(2,y,y+.001,b,a,side='shade')       # the undersides of the steps
def ring(y,a,b,ch):
    for k in range(4):
        M=rot('y',k*np.pi/2); p=lambda x,w:V(CX,y,CZ)+M@V(x*w/2,0,w/2); quad(2,[p(-1,a),p(1,a),p(1,b),p(-1,b)],patch(ch,a,(a-b)/2))
ring(Y1+4.4,10.2,6.,'dressed')
for k in range(4): M=rot('y',k*np.pi/2); p=lambda x,y:V(CX,y,CZ)+M@V(x*3.,0,3.); quad(2,[p(1,Y1+1.4),p(-1,Y1+1.4),p(-1,Y1+4.4),p(1,Y1+4.4)],patch('dark',6,3))
quad(2,[V(CX-3.,Y1+1.4,CZ+3.),V(CX+3.,Y1+1.4,CZ+3.),V(CX+3.,Y1+1.4,CZ-3.),V(CX-3.,Y1+1.4,CZ-3.)],patch('dark',6,4))
# ---------------------------------------------------------------- odds and ends
for x in(7.6,):                                                                      # wall ties, as on the old cottage
    box(4,(x,12.4,HZ+.25),(6.,.8,.5),side='iron'); box(4,(x,9.8,HZ+.3),(.8,6.,.6),side='iron')
for u in(-11.5,11.5):
    box(4,(HX+.25,22.8,u),(.5,.8,5.6),side='iron'); box(4,(HX+.3,20.2,u),(.6,6.,.8),side='iron')      # and on the gable
box(4,(-3.2,20.0,HZ+.4),(17.6,.5,1.4),side='dressed')                                       # a drip stone over the door
box(4,(-3.2,0,HZ+1.1),(16.,.9,3.2),side='dressed')                                          # its step
beam(4,(-14.1,18.6,HZ),(-14.1,18.6,HZ+2.6),.35,ch='iron'); box(4,(-14.1,15.5,HZ+2.4),(1.5,2.4,1.5),side='copper',top='iron',skip=''); box(4,(-14.1,17.9,HZ+2.4),(1.8,.6,1.8),side='iron',taper=.4)       # lamp
beam(4,(-HX+1.,36.6,0),(-HX-6.2,36.6,0),1.3,1.6,'plank',True); beam(4,(-HX-.2,33.6,0),(-HX-4.4,36.,0),.8,ch='plank'); beam(4,(-HX-5.2,36.,0),(-HX-5.2,31.2,0),.3,ch='plank'); box(4,(-HX-5.2,30.,0),(1.3,1.4,.6),side='iron')     # the hoist for sacks of flour
box(4,(21.1,3.7,HZ+2.0),(15.5,.6,2.7),side='plank',skip='')                                 # a bench, for those who wait
for x in(15.2,27.): box(4,(x,0,HZ+2.0),(1.1,3.7,2.3),side='dressed')
M=rot('z',.13); beam(4,(11.9,0,HZ+2.4),(11.3,14.,HZ+.9),.5,ch='plank'); box(4,(11.3,13.6,HZ+.6),(3.,4.6,.35),side='plank',skip='')                 # a peel, leant by the door
x,y,W,H=UV['logs']                                                                         # wood for the oven, against the back
lx,ln,lh,ld=-23.6,18.,10.6,3.0; z1=-HZ-ld
quad(4,[V(lx+ln/2,0,z1),V(lx-ln/2,0,z1),V(lx-ln/2,lh-1,z1+.3),V(lx+ln/2,lh,z1+.3)],[(x,y+H),(x+W*.76,y+H),(x+W*.76,y+H*.05),(x,y)])
quad(4,[V(lx+ln/2,lh,z1+.3),V(lx-ln/2,lh-1,z1+.3),V(lx-ln/2,lh-.4,-HZ),V(lx+ln/2,lh+.6,-HZ)],patch('plank',28,3))
for u,s in((lx+ln/2,1),(lx-ln/2,-1)): P=[V(u,0,-HZ),V(u,0,z1),V(u,lh-(s<0),z1+.3),V(u,lh+.6-(s<0),-HZ)]; quad(4,P if s>0 else P[::-1],patch('plank',11,3) )
