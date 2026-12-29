"""Post_Mill_Only.3dm -> post_mill.s3o. Metres, z up, sails towards -y."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
os.environ['RHINO_FILE'] = ART_SOURCE + 'Post_Mill_Only.3dm'
from rhino import *
from occlusion import occl
import json
A=1024; M=8.; FWD=np.array([0,-.9679,.2514]); FWD/=np.linalg.norm(FWD); UP=np.array([0,-FWD[1]*0+.2514,.9679]); UP/=np.linalg.norm(UP); RT=np.array([1.,0,0])
SAILS={144,145,147,148,150,151,153,155,156,157,160}; SHAFT={146}
STEPS=set(range(3,5))|set(range(10,55))|{56}
UV={'wall':(0,0,1016,96),'cone':(0,104,1016,144),'sideL':(0,256,300,250),'sideR':(308,256,300,250),'front':(616,256,200,250),'back':(824,256,196,376),
 'sail':(0,514,464,124),'roofA':(472,514,344,84),'roofB':(472,606,344,86),'head':(0,646,220,112),'board':(228,646,236,112),'timber':(0,766,560,150),'dark':(824,640,100,60)}
G={i:ms for i,bb,ms in B}
def tris_of(ms):
    V,N,F=ms; t=np.concatenate([F[:,:3],F[F[:,2]!=F[:,3]][:,[0,2,3]]]); T=V[t].astype(float); n=np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0]); a=np.linalg.norm(n,axis=1); return T[a>1e-7],n[a>1e-7]
def simplify(T):
    """a flat face: its outline without the points along straight edges, cut into triangles again"""
    n=np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0]); a=np.linalg.norm(n,axis=1); u=n/a[:,None]; r=u[a.argmax()]
    if (abs(u@r)<.9995).any() or abs((T.reshape(-1,3)-T[0,0])@r).max()>.004: return T
    s=np.sign(u@r); T=T.copy(); T[s<0]=T[s<0][:,[0,2,1]]; key=lambda p:tuple(np.round(p,3)); E={}
    for t in T:
        for k in range(3):
            e=(key(t[k]),key(t[(k+1)%3]))
            if e[::-1] in E: del E[e[::-1]]
            else: E[e]=1
    nxt={}
    for a_,b_ in E:
        if a_ in nxt: return T
        nxt[a_]=b_
    st=next(iter(nxt)); loop=[st]; c=nxt[st]
    while c!=st:
        loop.append(c); c=nxt.get(c)
        if c is None or len(loop)>len(nxt): return T
    if len(loop)!=len(nxt): return T           # has a hole
    P=[np.array(p) for p in loop]; ch=True
    while ch:
        ch=False
        for i in range(len(P)):
            a_,b_,c_=P[i-1],P[i],P[(i+1)%len(P)]
            if np.linalg.norm(np.cross(b_-a_,c_-b_))<.0035*max(np.linalg.norm(c_-a_),.02): P.pop(i); ch=True; break
    out=[]
    while len(P)>3:
        for i in range(len(P)):
            a_,b_,c_=P[i-1],P[i],P[(i+1)%len(P)]; x=np.cross(b_-a_,c_-b_)@r
            if x<=1e-9: continue
            ins=False
            for q in P:
                if any(q is z for z in(a_,b_,c_)): continue
                if all(np.cross(e1-e0,q-e0)@r>=-1e-9 for e0,e1 in((a_,b_),(b_,c_),(c_,a_))): ins=True;break
            if not ins: out.append((a_,b_,c_)); P.pop(i); break
        else: return T
    out.append(tuple(P)); out=np.array(out); return out if len(out)<len(T) else T
out={k:[] for k in(1,2,3,4,'shaft',5)}; charts=[]
def axes(n):
    up=np.array([0,0,1.]) if abs(n[2])<.99 else np.array([0,1.,0]); up=up-n*(up@n); up/=np.linalg.norm(up); return np.cross(-n,up),up
def emit(st,T,n,uv,N=None):
    for i,t in enumerate(T):
        nn=np.asarray(n if np.ndim(n)==1 else n[i],float); c=np.cross(t[1]-t[0],t[2]-t[0]); k=[0,1,2] if c@nn>0 else [0,2,1]
        out[st].append((t[k],uv[i][k],np.tile(nn,(3,1)) if N is None else N[i][k]))
def fit(name,T,n,lo,hi,flipu=False):    # stretch metres lo..hi (along u, v) over the whole chart
    x,y,w,h=UV[name]; u,v=axes(n); a=(T@u-lo[0])/(hi[0]-lo[0]); b=(T@v-lo[1])/(hi[1]-lo[1]); a=1-a if flipu else a; return np.stack([x+a*w,y+h-b*h],-1)
def trim(name,T,n,seed,ppm):            # anywhere on a shared strip, the grain along the longer side
    x,y,w,h=UV[name]; u,v=axes(n); P=T.reshape(-1,3); c=P-P.mean(0); _,_,vt=np.linalg.svd(c,full_matrices=False)
    if name=='timber': u=vt[0]; v=np.cross(n,u)
    a,b=P@u,P@v; k=min(ppm,(w-4)/np.ptp(a),(h-4)/max(np.ptp(b),1e-6)); r=np.random.default_rng(seed); sx=r.uniform(2,max(w-2-np.ptp(a)*k,2.01)); sy=r.uniform(2,max(h-2-np.ptp(b)*k,2.01))
    return np.stack([x+sx+(T@u-a.min())*k,y+h-sy-(T@v-b.min())*k],-1)
allT=np.concatenate([tris_of(m)[0] for i in G for m in G[i]]); g=60.; GR=np.array([[[-g,-g,-.001],[g,-g,-.001],[g,g,-.001]],[[-g,-g,-.001],[g,g,-.001],[-g,g,-.001]]])
still=np.concatenate([tris_of(m)[0] for i in G if i not in SAILS|SHAFT for m in G[i]]+[GR]); rng=np.random.default_rng(0)
def face(i,T,scene):                    # simplified and facing out, or None if nothing sees it
    T=simplify(T); n=np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0]); ar=np.linalg.norm(n,axis=1); n0=n[ar.argmax()]/ar.max(); s=n@n0<0; T[s]=T[s][:,[0,2,1]]
    k=rng.choice(len(T),80,p=ar/ar.sum()); r=rng.random((80,2)); r[r.sum(1)>1]=1-r[r.sum(1)>1]; r=.02+r*.94; P=T[k,0]+(T[k,1]-T[k,0])*r[:,:1]+(T[k,2]-T[k,0])*r[:,1:]
    f,b=[np.percentile(occl(scene,P,np.tile(q,(80,1)),200),85) for q in(n0,-n0)]
    if max(f,b)<.07: return None
    return (T,n0) if f>=b else (T[:,[0,2,1]],-n0)
ang=lambda p:np.arctan2(p[...,0]-.02,-p[...,1])    # 0 at the front, towards +x
def roundU(T):
    a=ang(T); 
    for t in a:                                    # the seam is at the back
        if np.ptp(t)>np.pi: t[t<0]+=2*np.pi
        if t.min()>np.pi-.01: t-=2*np.pi
    return a/(2*np.pi)+.5
dropped=0; seen=[]; cone_pts=[]
for i in G:
    if i in STEPS|SAILS|SHAFT|{6,7,60,135,141}: continue
    for m in G[i]:
        T,_=tris_of(m)
        if not len(T): continue
        if i in(117,130):                          # the flared skirt in front: its four corners will do
            q=T.reshape(-1,3); o_=np.sign(q[abs(q[:,0]).argmax(),0]); w_=lambda a,c:q[(q@np.array([o_*a,0,c])).argmax()]; T=np.array([w_(-9,1),w_(-9,-1),w_(9,-1),w_(3,9)])[[[0,1,2],[0,2,3]]]
        if i in(105,109):                          # the underside of the lower roof, seen through the gap at the verges
            q=simplify(T); n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]); n=n[np.linalg.norm(n,axis=1).argmax()]; n/=np.linalg.norm(n); side=1 if i==109 else -1
            if abs(n[0])>.7 and np.ptp(q.reshape(-1,3)[:,1])>4: n=-n if n[0]*side>0 else n; emit(3,q,n,trim('dark',q,n,i,14))
            continue
        r=face(i,T,still)
        if r is None: dropped+=1; continue
        T,n=r
        if i in(113,114,115,116,126): emit(3,T[:,[0,2,1]],-n,trim('dark',T,-n,i,20))   # overhangs, seen from behind
        P=T.reshape(-1,3); lo,hi=P.min(0),P.max(0); seen.append((i,len(T),n.round(2),lo.round(2),hi.round(2)))
        if i==136:
            if n[2]<-.9: continue
            x,y,w,h=UV['wall']; uv=np.stack([x+roundU(T)*w,y+h-T[...,2]/2.08*h],-1); q=T-np.array([.02,0,0]); rr=np.hypot(q[...,0],q[...,1]); N=np.stack([q[...,0],q[...,1],0*rr],-1); N/=np.linalg.norm(N,axis=-1,keepdims=True)
            wallface=rr.min()>3.42 and abs(n[2])<.1 and (N@n).min()>.9          # the curve of the wall is smooth; the window and door recesses stay sharp
            emit(1,T,n,uv,N if wallface else None); continue
        if i==139 and abs(n[2])<.98 and n[2]>0:            # in rows, so that the tiles are not skewed over long triangles
            cone_pts.append(P); continue
        if i in(139,135,141): emit(2,T,n,trim('timber' if i==141 else 'dark',T,n,i,60)); continue
        flat=abs(n[2])<.1
        if i in(2,83) and flat: nm='sideR' if n[0]>0 else 'sideL'; emit(3,T,n,fit(nm,T,n,(-1.57 if n[0]>0 else -3.71,4.96),(3.71 if n[0]>0 else 1.57,9.31))); continue
        if (i in(118,132,112)) and n[1]<-.8: emit(3,T,n,fit('front',T,n,(-1.75,4.96),(1.75,9.35))); continue
        if n[1]>.9 and i in(84,72,73,78,101,110): emit(3,T,n,fit('back',T,n,(-1.9,4.96),(1.9,11.59))); continue
        if i in(103,107,105,109,102,106) and abs(n[0])>.7 and hi[1]-lo[1]>4: 
            v0,v1=axes(n)[1]@np.array([np.sign(n[0])*1.9,0,9.13]),axes(n)[1]@np.array([np.sign(n[0])*1.41,0,10.79]); emit(3,T,n,fit('roofA',T,n,*(((-2.94,v0),(3.83,v1)) if n[0]>0 else ((-3.83,v0),(2.94,v1))))); continue
        if i in(76,82,74,80) and n[2]>.5: 
            v0,v1=axes(n)[1]@np.array([np.sign(n[0])*1.48,0,10.73]),axes(n)[1]@np.array([0,0,11.59]); emit(3,T,n,fit('roofB',T,n,*(((-2.94,v0),(3.83,v1)) if n[0]>0 else ((-3.83,v0),(2.94,v1))))); continue
        if i in(127,) and n[1]<0: emit(3,T,n,trim('roofB',T,n,i,50)); continue
        if i==126 and n[1]<0: emit(3,T,n,trim('head',T,n,1,58)); continue
        if i in(5,57,58,62,63): emit(4,T,n,trim('timber',T,n,i,55)); continue
        if n[2]<-.5: emit(3,T,n,trim('dark',T,n,i,20)); continue
        if i in(0,1,64,65,67,69): emit(3,T,n,trim('board',T,n,i,55)); continue
        emit(3,T,n,trim('roofA' if (lo[2]>10.7 and n[2]>.3) else 'board',T,n,i,55))
def quad(st,p,n,uv): p=np.array(p,float); uv=np.array(uv,float); emit(st,p[[[0,1,2],[0,2,3]]],np.array(n,float),uv[[[0,1,2],[0,2,3]]])
# inside the roundhouse, seen only while it is being built: the wall's back and top, the post and its trestle
rg=lambda rad,k,z:np.array([.02+rad*np.sin((k)*np.pi/8),-rad*np.cos(k*np.pi/8),z]); wx,wy,ww,wh=UV['wall']
for k in range(16):
    a0,a1=(k+.5)*np.pi/8,0; n=np.array([-np.sin(a0),np.cos(a0),0]); u0=wx+30+(k%3)*60
    quad(1,[rg(3.1,k,0),rg(3.1,k+1,0),rg(3.1,k+1,2.08),rg(3.1,k,2.08)],n,[(u0,wy+wh-6),(u0+55,wy+wh-6),(u0+55,wy+2),(u0,wy+2)])
    quad(1,[rg(3.5,k,2.08),rg(3.5,k+1,2.08),rg(3.1,k+1,2.08),rg(3.1,k,2.08)],(0,0,1),[(u0,wy+40),(u0+55,wy+40),(u0+55,wy+22),(u0,wy+22)])
def beam(st,p,q,w_,h_,seed):              # four sides of a timber from p to q
    p,q=np.array(p,float),np.array(q,float); d=(q-p)/np.linalg.norm(q-p); a=np.cross(d,[0,0,1.]) if abs(d[2])<.95 else np.array([1.,0,0]); a/=np.linalg.norm(a); b=np.cross(a,d); L_=np.linalg.norm(q-p)*60; x0,y0=UV['timber'][0]+4+seed*31%120,UV['timber'][1]+4+seed*23%90
    for n,o,hw in((a,b*h_/2,w_/2),(-a,b*h_/2,w_/2),(b,a*w_/2,h_/2),(-b,a*w_/2,h_/2)): quad(st,[p+n*hw-o,q+n*hw-o,q+n*hw+o,p+n*hw+o],n,[(x0,y0),(x0+L_,y0),(x0+L_,y0+24),(x0,y0+24)])
beam(1,(0,0,.62),(0,0,7.1),.7,.7,1)
for k,(cx,cy) in enumerate(((1,1),(-1,-1),(1,-1),(-1,1))): beam(1,(cx*1.9,cy*1.9,.6),(cx*.2,cy*.2,3.6),.24,.24,k+2)
for k,cy in enumerate((1,-1)): beam(1,(-2.15,-2.15*cy,.38+.0*k),(2.15,2.15*cy,.38),.3,.3,k+7)
disc=np.array([rg(1.63,k,4.4) for k in range(0,16,2)]); T=disc[[[0,k,k+1] for k in range(1,7)]]; emit(2,T,np.array([0,0,1.]),trim('dark',T,np.array([0,0,1.]),1,20))
cp=np.unique(np.concatenate(cone_pts).round(3),axis=0); lo_,hi_=[cp[abs(cp[:,2]-z)<.02] for z in(cp[:,2].min(),cp[:,2].max())]
def ring(p):
    a=ang(p); o=np.argsort(a); p=p[o]; keep=[0]
    for q in range(1,len(p)):
        if np.linalg.norm(p[q]-p[keep[-1]])>.05: keep.append(q)
    if np.linalg.norm(p[keep[-1]]-p[keep[0]])<.05: keep.pop()
    return p[keep]
lo_,hi_=ring(lo_),ring(hi_); print('cone',len(lo_),len(hi_),lo_[0],hi_[0]); assert len(lo_)==len(hi_); ROWS=5; m_=len(lo_)
for r_ in range(ROWS):
    for k in range(m_):
        k1=(k+1)%m_; e=lambda q,t:lo_[q]+(hi_[q]-lo_[q])*t; T=np.array([e(k,r_/ROWS),e(k1,r_/ROWS),e(k1,(r_+1)/ROWS),e(k,(r_+1)/ROWS)])[[[0,1,2],[0,2,3]]]
        x,y,w,h=UV['cone']; uv=np.stack([x+roundU(T)*w,y+h-(T[...,2]-2.08)/2.37*h],-1); q=T-np.array([.02,0,0]); N=np.stack([q[...,0],q[...,1],np.hypot(q[...,0],q[...,1])*0],-1); N/=np.linalg.norm(N,axis=-1,keepdims=True); N[...,2]=.85; N/=np.linalg.norm(N,axis=-1,keepdims=True); emit(2,T,N.reshape(-1,3).mean(0),uv,N)
# steps: 25 treads between z .2 and 4.83, each a plank seen from above and below
tx_,ty_,tw_,th_=UV['timber']
for k in range(24):
    z=.2+k*(4.83-.2)/23; y=7.83-(z-.2)*(7.83-3.83)/(4.83-.2)
    a=10+k*37%480; b=ty_+4+k*17%120
    for s,zz in((1,z),(-1,z-.05)): quad(4,[(-1,y-.41,zz),(1,y-.41,zz),(1,y,zz),(-1,y,zz)],(0,0,s),[(a,b),(a+70,b),(a+70,b+20),(a,b+20)] if s>0 else [(a,b+2),(a+70,b+2),(a+70,b+12),(a,b+12)])
# the windshaft, and the sails in their own frame round the hub
hub=np.array([0,0,0.]); s0=np.unique(np.concatenate([tris_of(m)[0].reshape(-1,3) for i in(147,151) for m in G[i]]).round(3),axis=0)
c0=np.array([tris_of(m)[0].reshape(-1,3).mean(0) for m in G[148]]).mean(0); sh=np.concatenate([tris_of(m)[0].reshape(-1,3) for m in G[146]]); c1=(sh.min(0)+sh.max(0))/2; axis_pt=c1
hub=axis_pt+FWD*((np.concatenate([tris_of(m)[0].reshape(-1,3) for i in(147,151) for m in G[i]]).mean(0)-axis_pt)@FWD)
loc=lambda P:np.stack([(P-hub)@RT,-(P-hub)@FWD,(P-hub)@UP],-1)       # still x right, -y forward, z up
frame=[]
for i in SAILS|SHAFT:
    for m in G[i]:
        T,_=tris_of(m); T=loc(T); frame.append(T)
FS=np.concatenate(frame)
for i in sorted(SAILS|SHAFT):
    for m in G[i]:
        T,_=tris_of(m); T=loc(T)
        if i in(145,153,156,160):
            # a lattice: along the whip from the hub outwards is u, away from the whip is v
            whip={145:144,153:155,156:150,160:157}[i]; wc=loc(np.concatenate([tris_of(q)[0].reshape(-1,3) for q in G[whip]])).mean(0)
            P=np.unique(T.reshape(-1,3).round(3),axis=0); c=P.mean(0); d_=wc*[1,0,1]; d_/=np.linalg.norm(d_); e=(c-wc)*[1,0,1]; e-=d_*(e@d_); e/=np.linalg.norm(e); U_,V_=P@d_,P@e
            x,y,w,h=UV['sail']; q=[(U_.min(),V_.min()),(U_.max(),V_.min()),(U_.max(),V_.max()),(U_.min(),V_.max())]; pl=lambda s:[d_*a+e*b+np.array([0,c[1]+s,0]) for a,b in q]; uv=[(x,y+h),(x+w,y+h),(x+w,y),(x,y)]
            for s in(-1,1): quad(5,pl(s*.008),(0,s,0),uv)
            continue
        r=face(i,T,FS)
        if r is None: dropped+=1; continue
        T,n=r; emit('shaft' if i in SHAFT else 5,T,n,trim('timber',T,n,i,42))
