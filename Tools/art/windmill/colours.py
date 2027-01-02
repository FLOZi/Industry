"""The windmill's colours, as FLOZi chose them on 2 January 2027: tarred all over, roof and all, with white sails, and red tile on the roundhouse, much as the later tower
mills will be. build.py runs it last. Run by itself it paints the game's own picture, for which the Rhino file is not needed; done twice it changes nothing more."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, cv2, re, material
from PIL import Image
_s = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'mill.py')).read(); _i = _s.index('UV={'); UV = eval(_s[_i + 3:_s.index('}', _i) + 1])
CHARTS={'wall':(0,0,1024,96,1.6,232,0,'soft'),'cone':(0,104,1024,144,1.2,222,0,'soft'),'sideL':(0,256,300,250,1.1,190,0),'sideR':(308,256,300,250,1.1,190,0),'front':(616,256,200,250,1.1,190,0),'back':(824,256,196,376,1.1,190,0),'sail':(0,514,464,124,.5,228,0),'roofA':(472,514,344,84,1.1,190,0),'roofB':(472,606,344,86,1.1,190,0),'head':(0,646,220,112,1.1,190,0),'board':(228,646,236,112,1.1,190,0),'timber':(0,766,560,150,.8,228,0),'dark':(824,640,100,60,.4,225,0)}                 # x, y, w, h, and for material.py: strength, roughness, metalness
TAR, WHITE = (58, 56, 55), (212, 207, 193)
def paint(a):
    """a: the picture, RGBA"""
    R = np.random.default_rng(1852); a = a.astype(np.float32); at = lambda n: np.s_[UV[n][1]:UV[n][1] + UV[n][3], UV[n][0]:UV[n][0] + UV[n][2]]
    if a[at('roofA')][..., 0].mean() < 1.3 * a[at('roofA')][..., 2].mean(): print('already done'); return a
    def noise(h, w, sx, sy): n = cv2.GaussianBlur(R.normal(size=(h, w)).astype(np.float32), (0, 0), sx, sigmaY=sy); return (n - n.mean()) / n.std()
    for n, first in (('roofA', 40), ('roofB', 120)):                                 # lapped boards, as the sides have, under the shade that the iron had
        w, h = UV[n][2:]; q = a[at('sideL')][first:first + h, :, :3]; q = np.concatenate([q, q[:, ::-1]], 1)[:, :w]; old = cv2.GaussianBlur(a[at(n)][..., :3].mean(-1), (0, 0), 14); g = q.mean(-1); g = g / cv2.GaussianBlur(g, (0, 0), 14); a[at(n)][..., :3] = np.float32(TAR) * (g * np.clip(old / old.mean(), .6, 1.25) * (1 + .07 * noise(h, w, 25, 12)))[..., None]
    for n in ('sail', 'timber'):                                                     # limewash white, worn back to the wood here and there
        w, h = UV[n][2:]; c = a[at(n)][..., :3].copy(); g = c.mean(-1, keepdims=True); worn = np.clip(noise(h, w, 22, 1.6) * .6 + noise(h, w, 5, 2) * .5 - 1.15, 0, 1)[..., None] * .8; a[at(n)][..., :3] = np.float32(WHITE) * (1 + .55 * (g / g.mean() - 1)) * (1 - worn) + c * worn
    return a.clip(0, 255)
def run(folder):
    """reads post_mill.png and post_mill2.png there, and writes them and the normal map to out/"""
    Image.fromarray(paint(np.asarray(Image.open(folder + 'post_mill.png').convert('RGBA'))).round().astype(np.uint8), 'RGBA').save(ART_TEX + 'post_mill.png')
    if folder != ART_TEX: Image.open(folder + 'post_mill2.png').save(ART_TEX + 'post_mill2.png')
    material.make('post_mill', list(CHARTS.values()))
if __name__ == '__main__': run(GAME_TEX)
