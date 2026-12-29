"""The mile marker's letters, as a sheet and a table of where each is on it."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, cv2, sys
from PIL import Image, ImageDraw, ImageFont
R=ART_OUT; FONT='/usr/share/fonts/truetype/google-fonts/ofl/archivoblack/ArchivoBlack-Regular.ttf'; H=64; SS=4; W_,H_=1024,512
CAP=-ImageFont.truetype(FONT,1000).getbbox('H',anchor='ls')[1]/1000; f=lambda h:ImageFont.truetype(FONT,int(round(h*SS/CAP)))
PAD=8; cells=[]
def cell(name,adv,l,t,r,b,draw):       # l,t,r,b round the origin (baseline left), in units of the sheet
    w,h=int(np.ceil(r-l))+2*PAD,int(np.ceil(b-t))+2*PAD; im=Image.new('L',(w*SS,h*SS),0); ox,oy=PAD-l,PAD-t; draw(ImageDraw.Draw(im),ox*SS,oy*SS); cells.append((name,w,h,ox,oy,adv,np.asarray(im)))
for c in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789&.':
    F=f(H); bb=[v/SS for v in F.getbbox(c,anchor='ls')]; cell(c,F.getlength(c)/SS,*bb,lambda d,x,y,c=c,F=F:d.text((x,y),c,font=F,fill=255,anchor='ls'))
for k,(a,b) in enumerate((('1','4'),('1','2'),('3','4')),1):
    def dr(d,x,y,a=a,b=b):
        F=f(H*.43); m=x+H*SS*.40
        for t,yy in((a,y-H*SS*.57),(b,y)): d.text((m,yy),t,font=F,fill=255,anchor='ms')
        d.rectangle((m-H*SS*.28,y-H*SS*.53,m+H*SS*.28,y-H*SS*.47),fill=255)
    cell('q%d'%k,H*.80,H*.08,-H*1.02,H*.72,H*.02,dr)
cell('bar',H,0,-H*.09,H*2.7,0,lambda d,x,y:d.rectangle((x,y-H*SS*.13,x+H*SS*2.7,y),fill=255))
cell('rule',H,0,-H*.18,H*3,0,lambda d,x,y:d.polygon([(x,y-H*SS*.09),(x+H*SS*1.5,y-H*SS*.18),(x+H*SS*3,y-H*SS*.09),(x+H*SS*1.5,y)],fill=255))
al=np.zeros((H_,W_),np.float32); lit=np.zeros((H_,W_),np.float32); x=y=0; rowh=0; out=[]
for name,w,h,ox,oy,adv,m in sorted(cells,key=lambda c:-c[2]):
    if x+w>W_: x=0; y+=rowh; rowh=0
    assert y+h<=H_,(name,y,h); a=cv2.resize(m,(w,h),interpolation=cv2.INTER_AREA).astype(np.float32); al[y:y+h,x:x+w]=a
    d=cv2.distanceTransform((m>127).astype(np.uint8),cv2.DIST_L2,5)/SS; hh=cv2.GaussianBlur(np.sqrt(np.clip(1-(1-np.clip(d/6,0,1))**2,0,1))*6,(0,0),SS*.6); gx=cv2.Sobel(hh,cv2.CV_32F,1,0)/8*SS; gy=cv2.Sobel(hh,cv2.CV_32F,0,1)/8*SS; n=1/np.sqrt(1+gx*gx+gy*gy); s=np.clip((-gx*-.45-gy*-.75+.55)*n,0,1.2)*(m>40)
    lit[y:y+h,x:x+w]=cv2.resize(s.astype(np.float32),(w,h),interpolation=cv2.INTER_AREA); out.append((name,x,y,w,h,ox,oy,adv)); x+=w; rowh=max(rowh,h)
flat=.55; c=np.stack([24+np.clip(lit-flat,0,1)*150+(lit*0),24+np.clip(lit-flat,0,1)*152,27+np.clip(lit-flat,0,1)*160],-1); c*=np.where(lit>0,np.clip(.45+lit,.5,1),1)[...,None]
Image.fromarray(np.dstack([c,al]).round().clip(0,255).astype(np.uint8),'RGBA').save(R+'UnitTextures/milestone_letters.png')
order=[c[0] for c in cells]; T={o[0]:o for o in out}; L=["-- The raised letters of the mile markers, on UnitTextures/milestone_letters.png: Archivo Black (SIL","-- Open Font License). Made with the picture, so change both together. In letter heights, from the","-- letter's origin (the left end of its baseline): left, bottom, right, top, then how far the next","-- letter is; and the place on the picture: left, top, right, bottom (0-1).","-- q1, q2 and q3 are a quarter, a half and three quarters; bar and rule are the lines between names.","return {"]
for k in order:
    n,x,y,w,h,ox,oy,adv=T[k]; L.append('\t["%s"] = { %s },'%(k,', '.join('%.4f'%v for v in(-ox/H,(oy-h)/H,(w-ox)/H,oy/H,adv/H,x/W_,y/H_,(x+w)/W_,(y+h)/H_))))
open(R+'LuaRules/Configs/milestone_letters.lua','w').write('\n'.join(L+['}',''])); print(len(out),'rows used to',y+rowh)
Image.fromarray((255*(1-al/255)[...,None]*np.array([.9,.9,.88])+c*(al/255)[...,None]).clip(0,255).astype(np.uint8)).save('/tmp/glyphs.png')
