"""Ground plate for the weavers' cottages: 144 x 96 elmos (9 x 6), 12 px an elmo. It is cottage/plate.py with other sizes, and flags along the front."""
import os
R = [('W_,H_=128*K,96*K; FX,FZ=38.,11.     # half the floor (walls: 48, 20)', 'W_,H_=144*K,96*K; FX,FZ=46.,11.'),
     ('X=(X+.5)/K-64', 'X=(X+.5)/K-72'),
     ('house=box(48,-20,20); path=box(7.5,20,48)', 'house=np.minimum(box(56,-20,20),np.hypot(np.maximum(abs(X+42)-8,0),np.maximum(np.maximum(20-Z,Z-31),0))); DX=(-10.5,26.5); path=np.min([np.hypot(np.maximum(abs(X-d)-5.5,0),np.maximum(20-Z,0)) for d in DX]+[np.hypot(np.maximum(abs(X+2)-28,0),np.maximum(abs(Z-30)-5,0))],0)'),
     ('P=(P+[64,48])*K', 'P=(P+[72,48])*K'),
     ('((q+[64,48])*K-[X0,Z0])', '((q+[72,48])*K-[X0,Z0])'),
     ('flags(-7,7,14,20.6,l=(5,8))', 'for d_ in DX: flags(d_-6,d_+6,14,20.6,l=(5,8))\n#'),
     ('flags(-17,17,20.6,32,lambda x,z:1. if abs(x)<10 else .8)', 'flags(-33,34,20.6,36,lambda x,z:.97 if z<31 else .72)\n#'),
     ('flags(-7.5,7.5,32,47.5,l=(5.5,8.5))', 'for d_ in DX: flags(d_-5,d_+5,36,47.5,l=(4.5,7))\n#'),
     ('smooth(np.hypot(X/1.3,Z-27),15,34)', 'smooth(np.hypot(X/2.8,Z-27),13,30)'),
     ('p=((x+64)*K,(z+48)*K)', 'p=((x+72)*K,(z+48)*K)'),
     ('dist0=lambda x,z:np.hypot(max(abs(x)-48,0),max(abs(z)-20,0))', 'dist0=lambda x,z:float(house[min(max(int((z+48)*K),0),H_-1),min(max(int((x+72)*K),0),W_-1)])'),
     ('x,z=rng.uniform(-63,63)', 'x,z=rng.uniform(-71,71)'),
     ('int((x+64)*K)', 'int((x+72)*K)'),
     ('abs(abs(X)-48)', 'abs(abs(X)-56)'),
     ('np.minimum(48-abs(X)', 'np.minimum(56-abs(X)'),
     ('*(abs(X)<48))', '*(abs(X)<56))'),
     ('np.minimum(X+64,64-X)', 'np.minimum(X+72,72-X)'),
     ('x,z=rng.uniform(-62,62)', 'x,z=rng.uniform(-70,70)'),
     ('np.array([p,mid,e])+[64,48]', 'np.array([p,mid,e])+[72,48]'),
     ('im,(128*OUT,96*OUT)', 'im,(144*OUT,96*OUT)'),
     ('res_cottage_plate.png', 'res_weavers_plate.png')]
f = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../cottage/plate.py'); s = open(f).read()
for a, b in R: assert a in s, a; s = s.replace(a, b)
exec(compile(s, f, 'exec'), dict(globals(), __file__=f))
