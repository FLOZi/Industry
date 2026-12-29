"""Boxes, beams and round things, in elmos: x right, y up, z towards the front. exec() this file in a model's own
module, after it has set UV (its charts), PX (pixels an elmo), R (a random generator) and out = {} (triangles by piece)."""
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
