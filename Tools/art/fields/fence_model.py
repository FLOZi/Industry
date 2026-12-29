import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
src=open(ART_DIR+'fields/gate_model.py').read()
exec(src.split("PX=14.2")[0]); exec("def piece_bytes"+src.split("def piece_bytes")[1].split("(Va,Ia)")[0])
def write(L,out):
    # built along x, then turned to run along +z, the front: a feature's heading is then the way it runs
    base=Mesh(); upright(base,9,-.95,.95,-4.,10.3,.55,.5)
    rails=Mesh(); x0,x1=-.8,L+.8
    for k,y in enumerate((3.0,6.0,9.0)):
        k2=k*2; f=min((x1-x0)/28,1); o=(k*.31)%max(1-f,.001); u=(o,o+f); s=len(rails.V)
        plank(rails,k2,x0,x1,(y,y),.62,-.22,.22,u)
        for x,d in ((x0,-1),(x1,1)):   # cut ends: they show past a post
            rails.poly([(x,y-.62,-.22),(x,y-.62,.22),(x,y+.62,.22),(x,y+.62,-.22)],[(.70,pv(9,.5)),(.72,pv(9,.5)),(.72,pv(9,14.5)),(.70,pv(9,14.5))],(d,0,0))
    # lapped: it passes in front of the post it starts at and behind the next
    rails.V=[(v[0],v[1],v[2]+.82*(1-2*min(max(v[0]/L,-.1),1.1)),*v[3:]) for v in rails.V]
    for m in (base,rails): m.V=[(-v[2],v[1],v[0],-v[5],v[4],v[3],v[6],v[7]) for v in m.V]
    return base,rails
def save(m,name,L,out):
    V,I=piece_bytes(m); names=name+b'\0field_gate.png\0field_gate2.png\0'; va=104; ia=va+V.nbytes; so=ia+I.nbytes; n=len(name)+1
    b=struct.pack('<12si5f4i',b'Spring unit\0',0,L+4.,11.,0.,5.5,0.,52,0,so+n,so+n+15)
    b+=struct.pack('<10i3f',so,0,0,len(V),va,0,0,len(I),ia,0,0.,0.,0.)+V.tobytes()+I.tobytes()+names
    open(ART_OBJ+out,'wb').write(b); print(out,m.tris(),'triangles')
save(write(8,'')[0],b'stake',4,'fence_stake.s3o')
for L in range(4,33,2): save(write(L,'')[1],b'rails',L,f'fence_rails_{L:02d}.s3o')
