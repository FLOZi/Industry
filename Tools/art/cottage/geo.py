"""Farm_Cottage_Only.3dm (decoded by rhino.py) -> faces to keep, turned to face outwards. Metres, z up."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
os.environ['RHINO_FILE'] = ART_SOURCE + 'Farm_Cottage_Only.3dm'
from rhino import *
from occlusion import occl
FRAMES={1,2,24,26,51}; POTS={0,45,98,127}; PIPES={3,34}
faces=[]   # (brep, tris (n,3,3), normal)
everything=[]
for i,bb,ms in B:
    for V,N,F in ms:
        t=np.concatenate([F[:,:3],F[F[:,2]!=F[:,3]][:,[0,2,3]]]); T=V[t].astype(float)
        n=np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0]); a=np.linalg.norm(n,axis=1); T,n,a=T[a>1e-7],n[a>1e-7],a[a>1e-7]
        if not len(T): continue
        everything.append(T)
        if i in FRAMES|POTS|PIPES: continue
        nn=n.sum(0) if abs((n/a[:,None])@(n[0]/a[0])).min()>.999 else None; assert nn is not None,i
        # triangles of one face can be wound either way
        s=np.sign(n@n[0]); T[s<0]=T[s<0][:,[0,2,1]]; faces.append([i,T,n[0]/a[0]])
G=60.; GROUND=np.array([[[-G,-G,-.001],[G,-G,-.001],[G,G,-.001]],[[-G,-G,-.001],[G,G,-.001],[-G,G,-.001]]]); E_=np.concatenate(everything+[GROUND])
kept=[]; dropped=[]
rng=np.random.default_rng(0)
for i,T,n in faces:
    ar=np.linalg.norm(np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0]),axis=1); k=rng.choice(len(T),60,p=ar/ar.sum()); r=rng.random((60,2)); r[r.sum(1)>1]=1-r[r.sum(1)>1]; r=.02+r*.94
    P=T[k,0]+(T[k,1]-T[k,0])*r[:,:1]+(T[k,2]-T[k,0])*r[:,1:]
    f,b=occl(E_,P,np.tile(n,(60,1)),200),occl(E_,P,np.tile(-n,(60,1)),200); A,Bk=np.percentile(f,85),np.percentile(b,85)
    if i in(32,80): c=T.reshape(-1,3).mean(0); Bk=A+1 if n[2]>.9 or n[2]*0+n[1]*np.sign(c[1])<-.3 else 0
    if max(A,Bk)<.10: dropped.append(i); continue
    if Bk>A: T=T[:,[0,2,1]]; n=-n
    kept.append((i,T,n,max(A,Bk),min(A,Bk)))
