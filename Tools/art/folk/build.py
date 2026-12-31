"""The man and the woman: Objects3d/Folk/folk_man.s3o, folk_woman.s3o, and the texture they share."""
import os, sys, struct; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, cv2
from PIL import Image
import shape, looks, material
from occlusion import occl
A, NAME = 1024, 'folk'; R = np.random.default_rng(1850)
# ---- where each part goes on the texture: width and height in pixels, packed in rows
SIZE = dict(waistcoat1=(300, 150), waistcoat2=(300, 150), jacket=(300, 180), bodice1=(270, 130), bodice2=(270, 130), shawl1=(290, 130), shawl2=(290, 130), skirt1=(330, 170), skirt2=(330, 170), skirt3=(330, 170), apron1=(150, 150), apron2=(150, 150), headM=(230, 130), headW=(230, 130),
            hair1=(120, 90), hair2=(120, 90), hair3=(120, 90), hair4=(120, 90), trousers1=(150, 220), trousers2=(150, 220), shirt1=(120, 110), shirt2=(120, 110), jsleeve=(120, 130), sleeve1=(110, 120), sleeve2=(110, 120), cap=(180, 100), felt=(180, 100), bonnet=(180, 130), linen=(170, 100), boot=(120, 110), hand=(80, 50), fore=(80, 50), stocking=(60, 50))
UV = {}; x = y = h = 0
for c, (w, k) in sorted(SIZE.items(), key=lambda i: (-i[1][1], -i[1][0])):
    if x + w > A: x, y, h = 0, y + h + 4, 0
    UV[c] = (x, y, w, k); x += w + 4; h = max(h, k)
assert y + h <= A, y + h
for i, (x, y) in enumerate(((912, 402), (846, 554), (912, 822))): UV['flat%d' % (i + 1)] = (x, y, 108, 126)   # the flat caps, in gaps at the right: the rest stays where it was
# ---- paint. In a chart u runs round from the back (0) by the front (.5); v from its foot (0) to its top (1)
G = lambda a, s, t=None: cv2.GaussianBlur(a.astype(np.float32), (0, 0), s, sigmaY=t or s, borderType=cv2.BORDER_REFLECT)
def noise(h, w, sx, sy=None): n = G(R.normal(size=(h, w)), sx, sy); return (n - n.mean()) / n.std()
rgb = lambda *c: np.array(c, np.float32)
img = np.zeros((A, A, 3), np.float32)
def grid(c): x, y, w, h = UV[c]; return np.meshgrid((np.arange(w) + .5) / w, 1 - (np.arange(h) + .5) / h)
def put(c, a): x, y, w, h = UV[c]; img[y:y + h, x:x + w] = a
def mix(a, b, m): m = np.clip(m, 0, 1)[..., None]; return a * (1 - m) + b * m
def cloth(c, col, folds=.1, nap=.05, long=26):
    u, v = grid(c); h, w = u.shape; return np.ones((h, w, 1)) * rgb(*col) * np.exp(folds * noise(h, w, 5, long) * .8 + folds * .5 * noise(h, w, 13, 9) + nap * noise(h, w, .7) + .05 * noise(h, w, 28))[..., None]
def crease(a, u, v, lines, k=.4):                              # dark lines with a lit lower lip, as sewn edges
    h, w = u.shape
    for u0, v0, u1, v1, t in lines:
        d = np.array([(u1 - u0) * w, (v1 - v0) * h]); L = d @ d; p = np.clip(((u - u0) * w * d[0] + (v - v0) * h * d[1]) / L, 0, 1); q = np.hypot((u - u0 - p * (u1 - u0)) * w, (v - v0 - p * (v1 - v0)) * h); a = a * (1 - k * np.clip(t + .6 - q, 0, 1))[..., None]
    return a
def dots(a, u, v, at, r, col):
    h, w = u.shape
    for x, y in at:
        q = np.hypot((u - x) * w, (v - y) * h); a = mix(a * (1 - .45 * np.clip(r + 1.8 - q, 0, 1))[..., None], rgb(*col), np.clip(r + .4 - q, 0, 1))
    return a
def stripes(a, t, col, width, k=.6): return mix(a, rgb(*col), k * np.clip(1.5 - np.abs((t + .5) % 1 - .5) / width, 0, 1))
SKIN, LINEN, FUSTIAN = (208, 158, 130), (214, 205, 186), (112, 92, 66)
HAIR = dict(hair1=(46, 34, 27), hair2=(98, 66, 40), hair3=(118, 80, 52), hair4=(138, 132, 124))
for c, col in HAIR.items():
    u, v = grid(c); h, w = u.shape; put(c, np.ones((h, w, 1)) * rgb(*col) * np.exp(.2 * noise(h, w, 1.1, 14) + .1 * noise(h, w, 4, 20))[..., None] * (.8 + .3 * v)[..., None])
def face(c, lo, hi, eye, woman):
    u, v = grid(c); h, w = u.shape; Y = lo + v * (hi - lo); a = cloth(c, SKIN, .015, .03); X = (u - .5) * 4.6   # elmos across the face, roughly
    b = lambda x, y, sx, sy: np.exp(-((X - x) / sx) ** 2 - ((Y - y) / sy) ** 2)
    a = mix(a, rgb(186, 104, 84), .42 * (b(-.36, eye - .36, .2, .16) + b(.36, eye - .36, .2, .16)) + .3 * b(0, eye - .3, .12, .12))
    a = a * (1 - .30 * (b(-.27, eye, .19, .11) + b(.27, eye, .19, .11)))[..., None]                                 # sockets
    for s in (-1, 1):
        a = mix(a, rgb(222, 214, 202), .8 * b(s * .27, eye, .1, .045)); a = mix(a, rgb(38, 32, 30), 1.2 * b(s * .27, eye, .05, .055))
        a = mix(a, rgb(60, 42, 30), (.55 if woman else .85) * b(s * .28, eye + .15 + .0 * s, .16, .035))
    a = mix(a, rgb(164, 82, 74) if woman else rgb(140, 84, 70), .8 * b(0, eye - .56, .17, .045)); a = a * (1 - .25 * b(0, eye - .68, .14, .04))[..., None]
    if not woman: a = mix(a, rgb(120, 98, 86), .38 * np.clip(1.4 - np.abs(X) / .62, 0, 1) * np.clip((eye - .38 - Y) / .15, 0, 1) * np.clip((Y - (lo + .5)) / .1, 0, 1))   # stubble
    a = a * (1 - .35 * np.clip((lo + .62 - Y) / .25, 0, 1))[..., None]; put(c, a)
face('headM', 11.15, 13.52, 12.62, False); face('headW', 10.45, 12.7, 11.84, True)
for c in ('hand', 'fore'): u, v = grid(c); a = cloth(c, SKIN, .04, .04); put(c, a * (.86 + .14 * v)[..., None] if c == 'hand' else a)
# men
def neck(a, u, v, y, col):                                      # a neckerchief, knotted in front
    a = mix(a, rgb(*col) * np.exp(.12 * noise(*u.shape, 2, 5))[..., None], np.clip((v - y + .008 * np.cos((u - .5) * 40)) * 60, 0, 1)); return dots(a, u, v, [(.5, y + .015)], 4, col)
for c, col, back, sh, scarf in (('waistcoat1', (92, 66, 44), (74, 62, 52), 'shirt1', (142, 44, 36)), ('waistcoat2', (52, 60, 66), (48, 46, 46), 'shirt2', (176, 150, 84))):
    u, v = grid(c); a = cloth(c, col, .09, .07); d = np.abs(u - .5)
    if c == 'waistcoat1': a = stripes(a, u * 46, (122, 94, 62), .16, .35)
    a = mix(a, cloth(c, back, .1, .03), np.clip((np.abs(u - .5) - .29) * 80, 0, 1))
    y = 7.35 + v * (11.62 - 7.35); vee = np.clip((d - (y - 9.7) * .062) * -90, 0, 1) * (y > 9.6)                     # open at the neck
    s = cloth(c, LINEN if sh == 'shirt1' else (120, 140, 160), .08, .03); a = mix(a, s, vee); edge = np.abs(d - (y - 9.7) * .062) * u.shape[1]; a = a * (1 - .42 * np.clip(2.2 - edge, 0, 1) * (y > 9.6))[..., None]
    a = crease(a, u, v, [(.5, 0, .5, .55, 1.2), (.38, .27, .45, .25, 1.2), (.55, .25, .62, .27, 1.2), (.4, .52, .45, .51, 1), (.0, 0, .0, .9, 1), (.21, 0, .21, .8, 1), (.79, 0, .79, .8, 1)])
    a = dots(a, u, v, [(.512, t) for t in np.linspace(.06, .5, 6)], 1.6, (156, 132, 82)); a = mix(a, rgb(62, 50, 40), .8 * np.clip(3 - np.abs(v - .22) * u.shape[0], 0, 1) * (np.minimum(u, 1 - u) < .1)); put(c, neck(a, u, v, .93, scarf))
u, v = grid('jacket'); y = 5.95 + v * 5.8; a = cloth('jacket', FUSTIAN, .11, .07); d = np.abs(u - .5); gap = .018 + np.clip(y - 7., 0, 3) * .011 + np.clip(y - 9.8, 0, 2) * .006 + np.clip(7.4 - y, 0, 2) * .02
w_ = cloth('jacket', (70, 58, 56), .08, .05); w_ = dots(w_, u, v, [(.5, t) for t in np.linspace(.38, .7, 6)], 1.6, (150, 126, 78)); w_ = mix(w_, cloth('jacket', LINEN, .06, .03), np.clip((y - 10.2 - d * 9) * 6, 0, 1)); w_ = mix(w_, cloth('jacket', (76, 62, 48), .08, .05), np.clip((7.5 - y) * 9, 0, 1))
a = mix(w_ * .8, a, np.clip((d - gap) * 120, 0, 1)); e = (d - gap) * u.shape[1]; a = a * (1 - .5 * np.exp(-(e / 2.) ** 2))[..., None]
lap = (y > 9.2) & (e > 0) & (e < 5 + (y - 9.2) * 9); a = np.where(lap[..., None], a * 1.13, a); a = crease(a, u, v, [(.3, .3, .42, .28, 2), (.58, .28, .7, .3, 2), (0, 0, 0, .93, 1), (0, 0, 0, .3, 1.6), (.22, 0, .22, .85, 1), (.78, 0, .78, .85, 1), (.4, .62, .4, .53, 1), (.6, .62, .6, .53, 1)])
a = dots(a, u, v, [(.445, t) for t in (.36, .45, .54)], 2, (70, 54, 38)); put('jacket', neck(a, u, v, .94, (58, 74, 92)))
u, v = grid('jsleeve'); a = cloth('jsleeve', FUSTIAN, .16, .07, 9); a = crease(a, u, v, [(0, .09, 1, .09, 1)]); a = mix(a, rgb(136, 116, 84), .3 * np.exp(-((v - .47) / .07) ** 2 - ((u - .1) / .15) ** 2)); put('jsleeve', a)
for c, col, st in (('shirt1', LINEN, (120, 130, 150)), ('shirt2', (128, 146, 166), (206, 206, 200))):
    u, v = grid(c); a = cloth(c, col, .13, .04, 10); a = stripes(a, u * 14, st, .09, .5); a = stripes(a, v * 11, st, .09, .5) if c == 'shirt2' else a; a = np.where((v < .27)[..., None], cloth(c, col, .1, .04) * (.86 + .16 * np.cos(v * 75))[..., None], a); put(c, a)
for c, col in (('trousers1', (122, 104, 76)), ('trousers2', (76, 74, 74))):
    u, v = grid(c); h, w = u.shape; a = cloth(c, col, .13, .05, 12)
    if c == 'trousers1': a = a * (.95 + .09 * np.cos(u * w * 2 * np.pi / 4.))[..., None]                                # corduroy
    a = a * (1 - .16 * np.exp(-((v - .36) / .03) ** 2) * np.abs(noise(h, w, 9, 1.6)))[..., None]; a = mix(a, a * 1.18, .8 * np.exp(-((v - .4) / .035) ** 2 - ((u - .5) / .14) ** 2)); a = mix(a, rgb(84, 68, 50), np.clip(.75 - v / .1, 0, 1) * np.clip(.7 + .4 * noise(h, w, 6), 0, 1)); a = crease(a, u, v, [(.5, .8, .5, 1, 1), (.25, 0, .25, .77, .8), (.75, 0, .75, .77, .8)])
    if c == 'trousers1': a = np.where(((v > .19) & (v < .205))[..., None], a * [.62, .5, .42], a)
    put(c, a)                                 # tied below the knee
u, v = grid('boot'); h, w = u.shape; a = cloth('boot', (58, 44, 34), .12, .08, 5); a = mix(a, rgb(104, 84, 62), .55 * np.clip(noise(h, w, 7) - .4, 0, 1)); d = np.abs(u - .5); a = np.where(((v < .62) & (d > .36))[..., None], a * .55, a); a = crease(a, u, v, [(.44, t, .56, t, 1) for t in (.3, .36, .42, .7, .78, .86)], .5); put('boot', a)
u, v = grid('cap'); a = cloth('cap', (88, 80, 68), .07, .09); a = stripes(a, u * 22, (62, 56, 50), .16, .5); a = stripes(a, v * 9, (62, 56, 50), .16, .5); a = crease(a, u, v, [(0, .3, 1, .3, 1.4)]); a = np.where((v < .16)[..., None], a * .72, a); put('cap', a)
u, v = grid('felt'); a = cloth('felt', (72, 58, 46), .06, .05); t = np.where((v > .52) & (v < .63), 1., 0); a = mix(a, rgb(34, 30, 30), t); a = np.where((v < .27)[..., None], a * .6, a); put('felt', a)
# women
for c, s, col, pr in (('bodice1', 'sleeve1', (104, 62, 60), (168, 128, 112)), ('bodice2', 'sleeve2', (72, 86, 108), (150, 162, 176))):
    for k in (c, s):                                             # printed cotton
        u, v = grid(k); h, w = u.shape; a = cloth(k, col, .12, .04, 12); P = (u * w / 9 + np.floor(v * h / 7) * .5, v * h / 7); a = mix(a, rgb(*pr), .65 * np.clip(1.5 - np.hypot((P[0] % 1 - .5) * 9, (P[1] % 1 - .5) * 7), 0, 1))
        if k == c: a = crease(a, u, v, [(.5, 0, .5, .95, 1.1), (.42, .1, .37, .6, .9), (.58, .1, .63, .6, .9), (0, 0, 0, .9, .9)]); a = dots(a, u, v, [(.5, t) for t in np.linspace(.18, .86, 8)], 1.3, (58, 44, 40)); m = np.clip((v - .93 + .006 * np.cos(u * 60)) * 70, 0, 1); a = mix(a, rgb(*LINEN), m); a = a * (1 - .3 * np.exp(-((v - .925) * h / 1.6) ** 2))[..., None]
        else: a = mix(a, rgb(*LINEN) * .96, np.clip((.06 - v) * 80, 0, 1)); a = crease(a, u, v, [(0, .06, 1, .06, 1)])
        put(k, a)
for c, col in (('skirt1', (92, 72, 58)), ('skirt2', (66, 76, 92)), ('skirt3', (112, 58, 48))):
    u, v = grid(c); h, w = u.shape; a = cloth(c, col, .05, .05, 40); q = u + .006 * noise(h, w, 30, 40) * (1 - v); f = np.cos(q * 2 * np.pi * 16) * .16 + np.cos(q * 2 * np.pi * 27 + 1) * .11 * v + np.cos(q * 2 * np.pi * 9 + 2) * .06; a = a * np.exp(f)[..., None]
    if c == 'skirt3': a = stripes(a, q * 32, (54, 34, 34), .2, .55)
    for t in ((.1, .13, .16) if c == 'skirt2' else (.12,)): a = a * (1 - .32 * np.exp(-((v - t) * h / 1.2) ** 2))[..., None]
    a = mix(a, rgb(92, 74, 54), .75 * np.clip(.9 - v / .07 + .3 * noise(h, w, 8, 3), 0, 1)); put(c, a)
for c in ('apron1', 'apron2'):
    u, v = grid(c); h, w = u.shape; a = cloth(c, LINEN if c == 'apron1' else (178, 182, 186), .05, .035, 30); a = a * np.exp(.09 * np.cos(u * 2 * np.pi * 7 + 1.5 * v) * (.4 + v * .7))[..., None]
    if c == 'apron2': a = stripes(a, u * 13, (70, 88, 124), .22, .55); a = stripes(a, v * 15, (70, 88, 124), .22, .55)
    a = crease(a, u, v, [(0, .05, 1, .05, .9), (0, .93, 1, .93, 1.2)], .3); a = mix(a, rgb(132, 112, 88), .35 * np.clip(noise(h, w, 9) - .5, 0, 1) * (1 - v)); e = np.minimum(u, 1 - u) * w; a = a * (1 - .3 * np.clip(2.5 - e, 0, 1) * (v < .93))[..., None]; put(c, a)
for c, col, l1, l2 in (('shawl1', (112, 104, 92), (62, 56, 54), (158, 60, 48)), ('shawl2', (58, 74, 66), (30, 38, 38), (176, 158, 110))):
    u, v = grid(c); h, w = u.shape; a = cloth(c, col, .1, .07, 9); X, Y = u * w, v * h; D1, D2 = (X + Y) / 34, (X - Y) / 34
    for D in (D1, D2): a = stripes(a, D, l1, .16, .6); a = stripes(a, D + .3, l2, .04, .65)
    f = np.clip((.09 - v) * 60, 0, 1); a = a * (1 - f * .55 * (np.sin(X * 1.7) > 0))[..., None]; a = a * (1 - .5 * np.exp(-((u - .5 - (v - .5) * .12) * w / 2.4) ** 2))[..., None]; put(c, a)
u, v = grid('bonnet'); h, w = u.shape; a = cloth('bonnet', (206, 196, 176), .06, .04, 8); a = a * np.exp(np.where(v < .34, .10 * np.cos(v * h * .9), .14 * np.cos(u * 2 * np.pi * 22) * np.clip((v - .4) * 3, 0, 1)))[..., None]; a = crease(a, u, v, [(0, .36, 1, .36, 1.4)]); put('bonnet', a)
u, v = grid('linen'); h, w = u.shape; a = cloth('linen', (222, 216, 202), .07, .03, 8); a = a * np.exp(np.where(v < .16, .2 * np.cos(u * 2 * np.pi * 30), .1 * np.cos(u * 2 * np.pi * 15) * np.exp(-((v - .3) / .2) ** 2)))[..., None]; a = crease(a, u, v, [(0, .16, 1, .16, 1.)]); put('linen', a)
put('stocking', cloth('stocking', (92, 90, 94), .06, .06))
# flat caps, last and with random numbers of their own, so that the rest comes out as it did: a grey herringbone, a brown check, a drab tweed
R = np.random.default_rng(1851)
for c, col, thread in (('flat1', (124, 121, 114), (74, 72, 70)), ('flat2', (114, 95, 72), (68, 54, 42)), ('flat3', (98, 96, 78), (62, 60, 50))):
    u, v = grid(c); h, w = u.shape; X, Y = u * w, v * h; top = v > shape.FLAT; a = cloth(c, col, .06, .09, 7)
    if c == 'flat1': a = stripes(a, (Y + np.abs(X % 18 - 9)) / 5, thread, .17, .55)
    if c == 'flat2': a = stripes(a, X / 9, thread, .15, .5); a = stripes(a, Y / 9, thread, .15, .5); a = stripes(a, X / 27, (140, 84, 58), .03, .35); a = stripes(a, Y / 27, (140, 84, 58), .03, .35)
    if c == 'flat3': a = mix(a, rgb(148, 138, 104), .5 * np.clip(noise(h, w, .9) - 1.1, 0, 1)); a = mix(a, rgb(*thread), .5 * np.clip(noise(h, w, .9) - 1.1, 0, 1))
    a = np.where((~top & (u < .49))[..., None], a * .9, a); a = np.where((~top & (u >= .49))[..., None], a * .85, a)
    k = int(w * .47); a[~top[:, 0], :k] = (a[~top[:, 0], :k] + a[~top[:, 0], :k][:, ::-1]) / 2; put(c, a)   # (its two ends meet at the back)
# ---- the shade, from the shapes, in the pose they stand in
figs = {'folk_man': (shape.man(), looks.man, dict(hair=1)), 'folk_woman': (shape.woman(), looks.woman, dict(hair=1))}
c3 = lambda a: np.stack([a[..., 0], -a[..., 2], a[..., 1]], -1) / 8.
S = 2; shade = np.zeros((A // S, A // S)); hits = np.zeros_like(shade)
def alike(piece): return piece.split('_')[0]
for name, (F, look, kw) in figs.items():
    for piece, T in F.tris.items():
        base = look(**kw); slot = alike(piece)
        if slot == 'sides': continue                              # (part of the hair, which has been done)
        seen = [p for p in base if alike(p) != slot] + [piece]
        if slot in ('torso', 'skirt', 'pelvis', 'shawl', 'apron'): seen = [p for p in seen if 'arm' not in p]
        if slot[1:] in ('uparm', 'loarm', 'thigh', 'leg', 'foot'): seen = [p for p in seen if p == piece or p[0] not in 'lr']   # not by the next part of the same limb
        if slot in ('skirt',): seen = [p for p in seen if p[0] not in 'lr']
        occluders = np.concatenate([np.array([t[1] for t in F.tris[p]]) for p in seen]); g = np.array([[[-300, 0, -300], [-300, 0, 300], [300, 0, 300]], [[-300, 0, -300], [300, 0, 300], [300, 0, -300]]], float); occluders = c3(np.concatenate([occluders, g]))
        for chart, P, uv, N in T:
            x, y, w, h = UV[chart]; q = np.stack([x + uv[:, 0] % 1.0001 * w, y + (1 - uv[:, 1]) * h], -1) / S; lo, hi = np.floor(q.min(0)).astype(int), np.ceil(q.max(0)).astype(int); X, Y = np.meshgrid(np.arange(lo[0], hi[0]) + .5, np.arange(lo[1], hi[1]) + .5)
            ar = (q[1, 0] - q[0, 0]) * (q[2, 1] - q[0, 1]) - (q[1, 1] - q[0, 1]) * (q[2, 0] - q[0, 0])
            if abs(ar) < 1e-6: continue
            l1 = ((X - q[0, 0]) * (q[2, 1] - q[0, 1]) - (Y - q[0, 1]) * (q[2, 0] - q[0, 0])) / ar; l2 = ((q[1, 0] - q[0, 0]) * (Y - q[0, 1]) - (q[1, 1] - q[0, 1]) * (X - q[0, 0])) / ar; l0 = 1 - l1 - l2; m = (l0 > -.02) & (l1 > -.02) & (l2 > -.02)
            if not m.any(): continue
            L = np.stack([l0[m], l1[m], l2[m]], -1); n = L @ N; n /= np.linalg.norm(n, axis=1, keepdims=True); p = L @ P + n * .09; o = occl(occluders, c3(p), np.stack([n[:, 0], -n[:, 2], n[:, 1]], -1), 72, 1)
            iy, ix = np.floor(Y[m]).astype(int).clip(0, A // S - 1), np.floor(X[m]).astype(int).clip(0, A // S - 1); np.add.at(shade, (iy, ix), o); np.add.at(hits, (iy, ix), 1)
for c, (x, y, w, h) in UV.items():
    s = np.s_[y // S:(y + h + S - 1) // S, x // S:(x + w + S - 1) // S]; a, n = shade[s], hits[s]; f = G(n > 0, 3) + 1e-4; a = np.where(n > 0, a / np.maximum(n, 1), G(np.where(n > 0, a / np.maximum(n, 1), 0), 3) / f); q = G(a, 1.3) / max(np.percentile(a, 90), .3); q = cv2.resize(q.astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC); img[y:y + h, x:x + w] *= (1 - .6 * (1 - np.clip(q, 0, 1.03)))[..., None]
Image.fromarray(np.dstack([img.clip(0, 255), np.zeros((A, A))]).round().astype(np.uint8), 'RGBA').save(ART_TEX + NAME + '.png'); t2 = np.zeros((A, A, 4), np.uint8); t2[..., 3] = 255; Image.fromarray(t2, 'RGBA').save(ART_TEX + NAME + '2.png')
ROUGH = dict(headM=(.35, 190), headW=(.35, 190), hand=(.3, 190), fore=(.3, 190), boot=(.8, 165), felt=(.4, 235)); ROUGH.update({c: (.7, 185) for c in HAIR})
material.make(NAME, [(*UV[c], *ROUGH.get(c, (.9, 236)), 0, 'soft') for c in UV], glass=False)
# ---- the models: the skeleton, and the looks hung on it
def geo(tris):
    V, I, seen = [], [], {}
    for chart, P, uv, N in tris:
        x, y, w, h = UV[chart]; q = np.stack([(x + 1 + uv[:, 0].clip(0, 1) * (w - 2)) / A, (y + 1 + (1 - uv[:, 1].clip(0, 1)) * (h - 2)) / A], -1)
        for k in range(3):
            key = (*np.round(P[k], 3), *np.round(N[k], 3), *np.round(q[k], 5))
            if key not in seen: seen[key] = len(V); V.append(key)
            I.append(seen[key])
    return np.array(V, '<f4').reshape(-1, 8), np.array(I, '<i4')
os.makedirs(ART_OUT + 'Objects3d/Folk', exist_ok=True)
for name, (F, look, kw) in figs.items():
    b = bytearray(52); add = lambda x: (len(b), b.extend(x))[0]
    def node(n, kids, at, up, tris):
        o = add(bytes(52)); s = add(n.encode() + b'\0'); b.extend(bytes(-len(b) % 4)); V, I = geo(tris)
        if len(V): V[:, :3] -= np.float32(at)
        v = add(V.tobytes()) if len(V) else 0; i = add(I.tobytes()) if len(I) else 0; ks = [node(*k) for k in kids]; c = add(struct.pack('<%di' % len(ks), *ks)) if ks else 0
        b[o:o + 52] = struct.pack('<10i3f', s, len(ks), c, len(V), v, 0, 0, len(I), i, 0, *(np.array(at, float) - up)); return o
    def tree(j, up): at = F.joints[j][1]; return (j, [tree(k, at) for k, (p, _) in F.joints.items() if p == j] + [(p, [], at, at, F.tris[p]) for p, q in F.on.items() if q == j], at, up, [])
    r = node(*tree('ground', (0, 0, 0))); t1 = add(NAME.encode() + b'.png\0'); t2_ = add(NAME.encode() + b'2.png\0')
    b[:52] = struct.pack('<12si5f4i', b'Spring unit\0', 0, 7.5, 14., 0., 7., 0., r, 0, t1, t2_); open(ART_OUT + 'Objects3d/Folk/' + name + '.s3o', 'wb').write(b)
    print(name, len(b), 'bytes', len(F.tris) + len(F.joints), 'pieces', sum(map(len, F.tris.values())), 'triangles in all; seen:', F.count(look(**kw)), 'plain,', *(('%d in a flat cap,' % max(F.count(look(hair=1, beard=True, hat='flat1', top=t)) for t in ('waistcoat1', 'jacket')),) if 'folk_man' in name else ()), F.count(look(**dict(kw, **(dict(beard=True, hat='felt', top='jacket') if 'folk_man' in name else dict(hat='bonnet', apron=1, shawl=1))))), 'at most')
