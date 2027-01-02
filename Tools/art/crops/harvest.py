"""A field in harvest, with its sheaves and stooks, drawn with the corn's own shaders as preview.py does: out/stooks_field.png"""
import os, sys; B = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + '/'; sys.path[:0] = [B + d for d in ('crops', 'folk', 'artlib')]
import preview as P, numpy as np
from PIL import Image
from folk_sheet import *
def st(n,x,z,yaw): T,t,_=model(find('Objects3d/Building/',n+'.s3o'),None); M=turn('y',yaw); T=T.copy(); T[...,:3]=T[...,:3]@M.T; T[...,3:6]=T[...,3:6]@M.T; return P.thing((T,textures(*t),x,z))
R=np.random.default_rng(4)
w=[1]*9+[.8,.55,.2]; rows=12; X0=-96
CUT=[(X0+16*i,X0+16+16*i,a,b,t) for i in range(12) for q in [int(-80+160*w[i])] for a,b,t in ((-80,q,P.STUBBLE),(q,80,P.SOIL)) if b>a]
th=[st('stook_wheat_10',x+R.normal(0,2),z+R.normal(0,3),R.normal(0,6)) for x in (-72,-24) for z in (-58,-14,30,66)]+[st('stook_wheat_4',24,-58,3)]
th+=[st('sheaf_wheat',x,z,90+R.normal(0,16)) for x in (24,40) for z in np.arange(-30,74,13)]+[st('sheaf_wheat',56,z,90+R.normal(0,16)) for z in np.arange(-70,36,13)]
man=lambda x,z,y,i=0:P.thing(person('man',x=x,z=z,yaw=y,**MEN[i])); wife=lambda x,z,y,i=0:P.thing(person('woman',x=x,z=z,yaw=y,**WOMEN[i]))
folk=[(56,50),(72,10),(88,-46)]
things=[P.plane(P.soil(400,360,CUT),400,360)]+th+[man(56,48,0),wife(72,8,0),man(88,-48,0,1),wife(30,-44,160,1)]
with P.Chrome() as c:
    f=[P.field('wheat',0,0,12,160,1.,w,folk=folk)]
    a=c.draw(1500,800,(-150,95,170),(0,0,0),f,things); b=c.draw(1500,700,(-40,20,78),(6,5,10),f,things)
o=Image.new('RGB',(1500,1500)); o.paste(a,(0,0)); o.paste(b,(0,800)); o.save(B+'out/stooks_field.png')
