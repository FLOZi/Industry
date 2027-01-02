"""The builder's yard: model and textures. x right, y up, z towards the front (the gateway), in elmos. python3 yard/build.py
Pieces: 1 the shed's walls and doors, 2 its roof, 3 the fence and all that stands about; cart, the porter's hand cart; and what is in store, five piles of
each: stone1.., brick1.. and timber1.. (some lie on earlier ones). Everything in a pile is whole, and as big as what folk carry."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../town', '../carried', '../artlib')]
import numpy as np, cv2
from PIL import Image
from paths import *
import paint, material
from paint import noise, smooth, relief, grain
from subdivide import write
from carts import CARTS, rest
A = 1024; SIZE = 1024.; PX = 7.; FINE = 2; S = 2; R = np.random.default_rng(1851); V = lambda *a: np.array(a, float); out = {}; N = 'log_buildersyard'
# where each thing is in the picture, which is FINE times as large as these numbers
UV = dict(gabF=(0, 0, 252, 240), gabB=(260, 0, 252, 240), sideE=(520, 0, 364, 154), sideW=(520, 162, 364, 154), red=(892, 0, 100, 88), redtop=(892, 96, 100, 88), onered=(892, 192, 60, 50), pot=(960, 192, 60, 50), slate=(892, 250, 124, 60),
          roof1=(0, 248, 400, 176), roof2=(0, 432, 400, 176), inside=(408, 324, 364, 130), window=(780, 324, 49, 46), water=(837, 324, 50, 50), rafter=(780, 382, 240, 150), fboard=(408, 462, 320, 98), gboard=(408, 568, 104, 116), stone=(520, 568, 208, 60), flags=(736, 540, 284, 120),
          board=(0, 616, 400, 110), plank=(0, 734, 400, 56), sawn=(0, 798, 300, 48), bark=(308, 798, 212, 56), send=(520, 636, 208, 40), logend=(520, 692, 64, 64), barrel=(592, 692, 136, 70), rock=(736, 668, 220, 91), rockq=(736, 767, 221, 26), dressed=(528, 801, 236, 44), ridge=(772, 801, 236, 36), edge=(0, 854, 400, 14), iron=(408, 862, 226, 26), rope=(642, 862, 226, 18),
          ash=(0, 876, 226, 40), dark=(234, 876, 60, 40), floor=(0, 924, 290, 96), sand=(302, 896, 200, 100), hemp=(510, 896, 120, 80))
exec(open(ART_DIR + 'artlib/shapes.py').read())
FB, GB, SB = (20, 16), (8, 13), (4, 12)                                         # how many boards side by side in fboard, gboard and sawn, and how wide

# ---- the picture
GRIT = [(146, 130, 100), (132, 118, 94), (152, 136, 106), (120, 108, 88), (138, 124, 102), (128, 110, 84), (110, 104, 92)]
WOOD = [(134, 123, 106), (120, 111, 98), (146, 133, 112), (108, 99, 87), (128, 112, 92), (98, 90, 80), (140, 128, 110), (116, 98, 78)]
SAWN = [(188, 156, 112), (176, 144, 102), (196, 168, 124), (182, 152, 114)]
def picture():
    paint.rng = rng = np.random.default_rng(1851); paint.A = A * FINE; K = FINE * S; img = np.empty((A * FINE, A * FINE, 3), np.float32); img[:] = (104, 94, 78); size = lambda k: (UV[k][2] * K, UV[k][3] * K); put = lambda k, c: paint.put(img, c, *(q * FINE for q in UV[k])); old = np.asarray(Image.open(GAME_TEX + 'brick_works.png').convert('RGB')).astype(np.float32)
    def take(k, x, y): w, h = UV[k][2:]; put(k, old[y * 2:(y + h) * 2, x * 2:(x + w) * 2])
    take('red', 600, 712); take('redtop', 708, 712); take('onered', 952, 712); take('bark', 308, 602); take('logend', 596, 640); take('rafter', 568, 0); take('iron', 776, 626); take('dark', 528, 640); take('board', 60, 420); take('plank', 60, 538)
    def grained(w, h, k=1., up=True): a, b = (1.5, 90) if up else (90, 1.5); return (1 + k * (.09 * noise(h, w, a, b) + .05 * noise(h, w, a * 4, b)))[..., None]
    m = lambda e: (e + FOOT) / 8                                                # elmos up the wall, in the metres of paint.wall
    for k, W, H, holes, top in (('gabF', 36, 34, FRONT, None), ('gabB', 36, 34, BACK, None), ('sideE', 52, 22, EAST, 1), ('sideW', 52, 22, WEST, 1)):
        c = paint.wall(W / 8, UV[k][3] / 56, [(a / 8, b / 8, max(m(y0), 0), m(y1)) for a, b, y0, y1 in holes], tone=.96); h, w = c.shape[:2]; P = 56 * paint.S; Y = (h - np.arange(h))[:, None] / P * 8 - FOOT; X = np.arange(w)[None] / P * 8
        roof = EAVES + (0 if top else 1) * (W / 2 - abs(X - W / 2)) * SLOPE; c = c * (1 - .42 * np.exp(-np.clip(roof - Y, 0, None) / 1.5))[..., None]; put(k, c)        # in the shade of the roof
    for k in ('roof1', 'roof2'): put(k, paint.roof(UV[k][2] / 56, UV[k][3] / 56) * (1.03, 1., .98))
    c = paint.wall(UV['inside'][2] / 56, UV['inside'][3] / 56, quoins=(False, False)); g = c.mean(2, keepdims=True); h, w = c.shape[:2]; lime = np.clip(.5 + .4 * noise(h, w, 40) + .2 * noise(h, w, 8), 0, 1)[..., None] * .6; put('inside', (c * (1 - lime) + (g * .45 + 92) * np.float32((1.04, 1., .9)) * lime) * np.linspace(.46, .40, h)[:, None, None])         # limewashed, once
    put('stone', paint.wall(UV['stone'][2] / 56, UV['stone'][3] / 56, quoins=(False, False))); put('dressed', paint.dressed_strip(UV['dressed'][2] / 56, UV['dressed'][3] / 56, .94, False)); put('ridge', paint.dressed_strip(UV['ridge'][2] / 56, UV['ridge'][3] / 56, .74, False))
    # boards, whole ones, side by side: of the fence, of the doors, and sawn ones in store
    def strips(k, n, wide, cols, green=0., foot=0., split=.3):
        w, h = size(k); c = np.zeros((h, w, 3), np.float32); W = wide * K; Y = (np.arange(h) / h)[:, None]
        for i in range(n):
            b = np.ones((h, W, 1), np.float32) * np.float32(cols[rng.integers(len(cols))]) * rng.uniform(.86, 1.12) * grained(W, h); X = np.arange(W)
            for _ in range(rng.integers(0, 3)): p = (int(rng.uniform(.2, .8) * W), int(rng.uniform(.05, .95) * h)); cv2.ellipse(b, p, (int(rng.uniform(3, 6)), int(rng.uniform(5, 9))), 0, 0, 360, (70, 58, 44), -1, cv2.LINE_AA)
            if rng.random() < split: x = int(rng.uniform(.25, .75) * W); y = int(rng.uniform(0, .7) * h); b[y:y + int(rng.uniform(.1, .3) * h), x:x + 2] *= .42
            if green: q = np.clip(.62 + .45 * noise(h, W, 4, 34) + .3 * noise(h, W, 14), 0, 1)[..., None] * green; b = b * (1 - q) + np.float32((62, 84, 72)) * (b.mean(2, keepdims=True) / 112) ** .6 * q
            e = np.minimum(X, W - 1 - X); b *= (1 - .30 * np.exp(-e / 2.))[None, :, None]; c[:, i * W:(i + 1) * W] = b
        c[:, n * W:] = c[:, n * W - 1:n * W]
        if foot: d = (foot * smooth(Y + .05 * noise(h, w, 14, 20), .70, .96))[..., None]; c = c * (1 - d) + np.float32((80, 88, 52)) * (.5 + .5 * c.mean(2, keepdims=True) / 110) * d
        return c
    c = strips('fboard', *FB, WOOD, foot=.6); h = c.shape[0]
    for y in (3.4, 9.2):                                                        # the nails that hold them to the rails, and the rust under them
        for i in range(FB[0]):
            for u in (.25, .75): p = (int((i + u) * FB[1] * K), int(h - (y + FOOT) * PX * K)); c[p[1]:p[1] + 26, p[0] - 1:p[0] + 2] *= (.86, .78, .7); cv2.circle(c, p, 2, (46, 38, 34), -1, cv2.LINE_AA)
    put('fboard', c); put('gboard', strips('gboard', *GB, WOOD, green=.85, foot=.45)); w, h = size('sawn'); paint_ = np.transpose(strips_sawn(rng, h, w, grained), (1, 0, 2)); put('sawn', paint_)
    w, h = size('send'); Y, X = np.mgrid[0:h, 0:w].astype(np.float32); c = np.float32((170, 138, 98)) * (1 + .10 * np.sin((Y + .004 * (X % 90 - 45) ** 2) * .55 + 2 * noise(h, w, 30)) + .06 * noise(h, w, 5) + .06 * noise(h, w, 50))[..., None]; put('send', grain(c, .05))
    w, h = size('ash'); put('ash', np.float32((158, 132, 96)) * np.exp(.10 * noise(h, w, 60, 2) + .05 * noise(h, w, 20, 8))[..., None]); w, h = size('rope'); X, Y = np.meshgrid(np.arange(w), np.arange(h)); put('rope', np.float32((148, 124, 86)) * (.8 + .28 * np.cos((X + Y * 1.4) * .4))[..., None] * (1 + .08 * noise(h, w, 3))[..., None])
    # rough stone: a whole face of a block to each place, so that its edges come at the block's edges
    for k, tw in (('rock', 22), ('rockq', 13)):
        w, h = size(k); c = np.empty((h, w, 3), np.float32); c[:] = (74, 65, 50); Hh = np.zeros((h, w), np.float32); q = 13 * K
        for y in range(0, h, q):
            for x in range(0, w, tw * K): paint.draw(c, Hh, x + 1, y + 1, x + tw * K - 1, y + q - 1, np.float32(GRIT[rng.integers(7)]) * rng.uniform(.96, 1.2), 1.2, 1.6)
        rust = np.clip(noise(h, w, 24, 10) - 1., 0, 1)[..., None] * .35; c = c * (1 + .05 * noise(h, w, 9) + .05 * noise(h, w, 24))[..., None] * (1 - rust) + np.float32((140, 98, 56)) * rust; put(k, relief(grain(c, .07), 1.1 * Hh + .32 * noise(h, w, 9) + .16 * noise(h, w, 3), .08))
    def bed(k, tall, long, pal, gap, wob):
        w, h = size(k); c = np.empty((h, w, 3), np.float32); c[:] = gap; Hh = np.zeros((h, w), np.float32); y = float(h); E = PX * K
        while y > 0:
            t = rng.uniform(*tall) * E; x = -rng.uniform(0, 2) * E
            while x < w: l = rng.uniform(*long) * E; paint.draw(c, Hh, x + 2, y - t + 2, x + l - 2, y - 2, np.float32(pal[rng.integers(len(pal))]) * rng.uniform(.88, 1.08), wob, 1.2); x += l
            y -= t
        return relief(grain(c, .07), Hh + .5 * noise(h, w, 9), .08)
    c = bed('flags', (3.6, 5.2), (3.4, 6.5), [(126, 116, 98), (114, 106, 92), (134, 122, 102)], (62, 54, 44), 3.); h, w = c.shape[:2]; d = np.clip(.4 + .4 * noise(h, w, 50) + .2 * noise(h, w, 9), 0, 1)[..., None] * .55; c = c * (1 - d) + np.float32((110, 92, 68)) * d; put('flags', c); w_, h_ = size('floor'); put('floor', c[:h_, :w_] * .46); put('edge', bed('edge', (.48, .52), (2.2, 4.4), [(112, 104, 90), (96, 90, 80), (124, 114, 96)], (44, 40, 35), 1.))
    w, h = size('slate'); c = np.float32((118, 110, 96)) * (1 + .07 * noise(h, w, 30) + .06 * noise(h, w, 7))[..., None]; put('slate', relief(grain(c, .06), .8 * noise(h, w, 10), .05)); w, h = size('pot'); put('pot', grain(np.float32((168, 112, 78)) * (np.linspace(.5, 1.05, h)[:, None] * (1 + .06 * noise(h, w, 20)))[..., None], .05))
    w, h = size('barrel'); t = np.arange(w) / w * 14; c = np.ones((h, w, 1), np.float32) * np.float32((112, 94, 72)) * (np.array([1, .88, 1.08, .95, 1.03, .9, 1.05] * 2)[t.astype(int) % 14] * (1 - .55 * np.exp(-np.minimum(t % 1, 1 - t % 1) / .05)))[None, :, None] * grained(w, h)
    for v in (.06, .30, .62, .88): a = int(v * h); c[a:a + 12] = (60, 52, 47); c[a + 12:a + 17] *= .6
    put('barrel', c); w, h = size('water'); put('water', np.float32((52, 58, 56)) * (1 + .08 * noise(h, w, 30))[..., None]); w, h = size('hemp'); X, Y = np.meshgrid(np.arange(w), np.arange(h)); put('hemp', np.float32((156, 136, 102)) * (1 + .07 * np.sin(X * 1.1) * np.sin(Y * 1.1) + .10 * noise(h, w, 20))[..., None])
    w, h = size('sand'); put('sand', relief(grain(np.float32((178, 154, 112)) * (1 + .07 * noise(h, w, 40))[..., None], .08), .5 * noise(h, w, 22) + .25 * noise(h, w, 6) + .12 * noise(h, w, 2), .35))
    # a casement of small panes; one is gone, and there is a board in its place
    w, h = size('window'); Y, X = np.mgrid[0:h, 0:w].astype(np.float32); c = np.float32((44, 50, 52)) * (1.15 - .4 * Y / h)[..., None] + (np.exp(-(((X + Y * .6) / w - .8) / .14) ** 2) * 26)[..., None]; f, b = int(.055 * w), int(.016 * w); glass = np.ones((h, w), bool); col = np.float32((134, 126, 108)); x0, y0, pw, ph = f, f, (w - 2 * f) / 4, (h - 2 * f) / 3; c[int(y0 + ph):int(y0 + 2 * ph), int(x0 + 2 * pw):int(x0 + 3 * pw)] = (120, 104, 80); glass[int(y0 + ph):int(y0 + 2 * ph), int(x0 + 2 * pw):int(x0 + 3 * pw)] = False
    def bar(a, t, r, e): c[t:e + 4, a:r + 3] *= .7; c[t:e, a:r] = col; c[t:t + 2, a:r] *= 1.14; c[e - 2:e, a:r] *= .75; glass[t:e, a:r] = False
    for i in range(1, 4): x = int(x0 + i * pw); bar(x - (2 * b if i == 2 else b), 0, x + (2 * b if i == 2 else b), h)
    for i in range(1, 3): y = int(y0 + i * ph); bar(0, y - b, w, y + b)
    for q in ((0, 0, w, f), (0, h - f, w, h), (0, 0, f, h), (w - f, 0, w, h)): bar(*q)
    put('window', c * np.linspace(.62, 1, h)[:, None, None] ** .7); x, y, w_, h_ = (q * FINE for q in UV['window']); pane = cv2.resize(glass.astype(np.uint8), (w_, h_), interpolation=cv2.INTER_NEAREST) > 0
    Image.fromarray(np.dstack([img.clip(0, 255), np.zeros((A * FINE, A * FINE))]).round().astype(np.uint8), 'RGBA').save(ART_TEX + N + '.png'); t2 = np.zeros((A * FINE, A * FINE, 4), np.uint8); t2[..., 3] = 255; t2[y:y + h_, x:x + w_, 1] = pane * 100; x, y, w, h = (q * FINE for q in UV['water']); t2[y:y + h, x:x + w, 1] = 100; Image.fromarray(t2, 'RGBA').save(ART_TEX + N + '2.png')
    Q = dict(roof1=(1.1, 218, 0, 'soft'), roof2=(1.1, 218, 0, 'soft'), iron=(.5, 130, 150), dark=(.1, 240, 0), rock=(.6, 236, 0, 'soft'), rockq=(.6, 236, 0, 'soft'), dressed=(.3, 232, 0, 'soft'), ridge=(.35, 228, 0, 'soft'), slate=(.4, 220, 0, 'soft'), sand=(.35, 240, 0, 'soft'), flags=(.7, 228, 0, 'soft'), floor=(.5, 228, 0, 'soft'), stone=(.8, 232, 0, 'soft'), hemp=(.3, 240, 0), onered=(.5, 235, 0), gboard=(.55, 205, 0), fboard=(.55, 232, 0), plank=(.65, 230, 0), window=(.6, 200, 0), water=(.0, 30, 0), barrel=(1., 205, 0)); material.make(N, [(*(q * FINE for q in UV[k]), *(lambda a, *b: (a * 1.5, *b))(*Q.get(k, (1., 230, 0)))) for k in UV])
def strips_sawn(rng, h, w, grained):
    """four sawn boards, along x in the end (made standing up)"""
    K = FINE * S; W = SB[1] * K; c = np.zeros((w, h, 3), np.float32)
    for i in range(SB[0]):
        b = np.ones((w, W, 1), np.float32) * np.float32(SAWN[i]) * grained(W, w, .7); X = np.arange(W); saw = 1 + .025 * np.sin(np.arange(w) * .9 + 3 * np.sin(np.arange(w) * .01)); b *= saw[:, None, None]; e = np.minimum(X, W - 1 - X); c[:, i * W:(i + 1) * W] = b * (1 - .34 * np.exp(-e / 2.2))[None, :, None]
    return c

# ---- the shed: 36 x 52, its ridge along z
X0, X1, Z0, Z1 = -46., -10., -20., 32.; EAVES, SLOPE, FOOT, T = 19., .64, 3., 3.2; INSIDE = 1.3   # FOOT: how far everything goes down, as the ground is not quite flat; T: how thick the walls are; INSIDE: its floor
FRONT = [(9., 27., -FOOT, 16.8), (15.5, 20.5, 21., 26.6)]; BACK = [(14.5, 21.5, 7.4, 14.)]; EAST = [(8., 15., 7.4, 14.), (30., 37., 7.4, 14.)]; WEST = [(21., 28., 7.4, 14.)]       # openings: from, to, from the left as seen from outside; up from, up to
WALLS = dict(gabF=(V(X0, 0, Z1), V(1, 0, 0), V(0, 0, 1), 36., FRONT), gabB=(V(X1, 0, Z0), V(-1, 0, 0), V(0, 0, -1), 36., BACK), sideE=(V(X1, 0, Z1), V(0, 0, -1), V(1, 0, 0), 52., EAST), sideW=(V(X0, 0, Z0), V(0, 0, 1), V(-1, 0, 0), 52., WEST))
def on_wall(k): o, u, n, *_ = WALLS[k]; return lambda a, y, d=0.: o + u * a + V(0, y, 0) - n * d, np.stack([u, V(0, 1, 0), n], 1)      # along it, up, and how far in; and its directions
def walls(st):
    for k, (o, u, n, W, holes) in WALLS.items():
        P, _ = on_wall(k); gable = k[0] == 'g'; top = lambda a: EAVES + (W / 2 - abs(a - W / 2)) * SLOPE * gable
        for d, lo, hi in ((0., 0., W), (T, T, W - T)):
            g = sorted({lo, hi, *([W / 2] if gable else []), *(q for h in holes for q in h[:2])}); x, y, w, h = UV[k if not d else 'inside']; uv = lambda a, v: (x + 1 + min(a * PX, w - 2), y + h - 1 - (v + FOOT) * PX * (1 if not d else min(1, (h - 3) / PX / (34 if gable else 22))))
            for a, b in zip(g, g[1:]):
                cut = sorted((h[2], h[3]) for h in holes if h[0] <= a and h[1] >= b); v = -FOOT
                for p, q in [*cut, (None, None)]:
                    t = (top(a), top(b)) if p is None else (p, p)
                    if max(t) - v > .01: c = [(a, v), (b, v), (b, t[1]), (a, t[0])]; quad(st, [P(i, j, d) for i, j in (c if not d else c[::-1])], [uv(i, j) for i, j in (c if not d else c[::-1])])
                    v = q if p is not None else v
        for a, b, p, q in holes:                                               # the thickness of it, at the openings
            for c in ([(a, p, T), (a, p, 0), (a, q, 0), (a, q, T)][::-1], [(b, p, 0), (b, p, T), (b, q, T), (b, q, 0)][::-1]): quad(st, [P(*i) for i in c], patch_up('dressed', T, q - p, c))
            quad(st, [P(a, q, 0), P(b, q, 0), P(b, q, T), P(a, q, T)], patch('plank', b - a, T)); 
            if p > 0: quad(st, [P(a, p, T), P(b, p, T), P(b, p, 0), P(a, p, 0)][::-1], patch('dressed', b - a, T)[::-1])
        m = [0, W / 2, W] if gable else [0, W]
        for a, b in zip(m, m[1:]): quad(st, [P(a, top(a), 0), P(b, top(b), 0), P(b, top(b), T), P(a, top(a), T)], patch('stone', b - a, T))       # their tops, until the roof is on
def patch_up(ch, w, h, c):
    """a piece of a chart for a tall thin face whose corners are c: (along, up, in)"""
    x, y, W, H = UV[ch]; k = min(PX, (W - 4) / h, (H - 4) / w); a = x + 2 + R.uniform(0, max(W - 4 - h * k, 0)); b = y + 2 + R.uniform(0, max(H - 4 - w * k, 0)); lo = min(q[1] for q in c); return [(a + (q[1] - lo) * k, b + q[2] * k) for q in c]
def upright(st, c, w, h, th, M, ch, many, k=None, y0=0.):
    """a board stood on end, a whole one from a chart. c: the middle of its foot; y0: how far up the board of the chart it starts"""
    n, wide = many; k = R.integers(n) if k is None else k; x, y, W, H = UV[ch]; x += k * wide; u = min(w * PX, wide - .6); a = x + .3 + R.uniform(0, max(wide - .6 - u, 0)); lo, hi = y + H - 1 - y0 * PX, max(y + H - 1 - (y0 + h) * PX, y + 1); P = lambda i, j, l: V(*c) + M @ V(i * w / 2, j * h, l * th / 2); e = min(th * PX, 3.)
    for q, l, r in (([(-1, 0, 1), (1, 0, 1), (1, 1, 1), (-1, 1, 1)], a, a + u), ([(1, 0, -1), (-1, 0, -1), (-1, 1, -1), (1, 1, -1)], a, a + u), ([(1, 0, 1), (1, 0, -1), (1, 1, -1), (1, 1, 1)], a + 2, a + 2 + e), ([(-1, 0, -1), (-1, 0, 1), (-1, 1, 1), (-1, 1, -1)], a + 4, a + 4 + e)): quad(st, [P(*i) for i in q], [(l, lo), (r, lo), (r, hi), (l, hi)])
    quad(st, [P(*i) for i in ((-1, 1, 1), (1, 1, 1), (1, 1, -1), (-1, 1, -1))], patch('plank', w, th)); quad(st, [P(*i) for i in ((-1, 0, -1), (1, 0, -1), (1, 0, 1), (-1, 0, 1))], patch('plank', w, th))
def leaf(st, hinge, along, w, h, out_, n, sag=0., ledges=(1.2, 7.6, 14.), wood='gboard', many=GB, y0=.3):
    """a ledged and braced door of n boards. hinge: the foot of its hanging edge; along: which way it goes from there; out_: 1 or -1, the side its boards and straps are on; sag: how far it has dropped, in radians"""
    d = V(*along); d /= np.linalg.norm(d); z = np.cross(d, (0, 1, 0)); M = np.stack([d, V(0, 1, 0), z], 1) @ rot('z', -sag); o = V(*hinge); b = w / n; at = lambda x, y, k=0.: o + M @ V(x, y, k * out_)
    for i in range(n): upright(st, at((i + .5) * b, R.uniform(-.12, .1)), b * .97, h + R.uniform(-.15, .1), .38, M, wood, many, y0=y0)
    for y in ledges: box(st, at(w / 2, y, -.42), (w * .93, 1.25, .46), M, side='plank', skip='')
    for y, t in zip(ledges, ledges[1:]): p, q = at(.9, y + 1.1, -.42), at(w - .9, t + .1, -.42); D = q - p; L = np.linalg.norm(D); D /= L; box(st, (p + q) / 2 - np.cross(M[:, 2], D) * .5, (L, 1., .42), np.stack([D, np.cross(M[:, 2], D), M[:, 2]], 1), side='plank', skip='')
    for y in (ledges[0], ledges[-1]): box(st, at(w * .36, y + .3, .25), (w * .74, .62, .16), M, side='iron', skip=''); box(st, at(-.15, y - .1, .2), (.5, 1.4, .5), M, side='iron', skip='')
    return at
def shed():
    st = '1'; walls(st); xm = (X0 + X1) / 2
    fx, fy, fw, fh = UV['flags']; a = (X0 + T, X1 - T, Z0 + T, Z1 - T); w, l = a[1] - a[0], a[3] - a[2]                              # its floor, of flags, and the sill at the door
    for z0, z1 in ((a[2], (a[2] + a[3]) / 2), ((a[2] + a[3]) / 2, a[3])): quad(st, [V(a[0], INSIDE, z1), V(a[1], INSIDE, z1), V(a[1], INSIDE, z0), V(a[0], INSIDE, z0)], patch('floor', w, 17.))
    D = X0 + 9., X0 + 27.; quad(st, [V(D[0], INSIDE, Z1 + .5), V(D[1], INSIDE, Z1 + .5), V(D[1], INSIDE, Z1 - T), V(D[0], INSIDE, Z1 - T)], patch('dressed', 18, 3.7)); quad(st, [V(D[0], -1.2, Z1 + 5.5), V(D[1], -1.2, Z1 + 5.5), V(D[1], INSIDE, Z1 + .5), V(D[0], INSIDE, Z1 + .5)], patch('flags', 18, 5.6))
    for x, s in ((D[0], -1), (D[1], 1)): p = [V(x, INSIDE, Z1), V(x, -3, Z1), V(x, -3, Z1 + 5.5), V(x, -1.2, Z1 + 5.5), V(x, INSIDE, Z1 + .5)]; [tri(st, [p[0], p[i], p[i + 1]][::-s], patch('stone', 5, 4)[:3]) for i in (1, 2, 3)]
    # the doorway: an oak lintel and posts, one leaf shut and one that has dropped on its hinges and stands open
    f = '1'; box(f, (xm, 16.6, Z1 - .9), (22., 2.2, 2.9), side='plank', skip=''); [box(f, (x, INSIDE - .3, Z1 - 1.), (1.2, 15.8, 1.5), side='plank') for x in (D[0] + .6, D[1] - .6)]
    at = leaf(f, (D[0] + 1.2, INSIDE + .25, Z1 - .1), (1, 0, 0), 7.75, 14.7, 1, 5); box(f, at(6.9, 7.6, .25), (1.5, .35, .2), side='iron', skip=''); q = 1.95; leaf(f, (D[1] - 1.2, INSIDE + .7, Z1 + .2), (-np.cos(q), 0, np.sin(q)), 7.75, 14.7, -1, 5, .035)
    # the loft's hatch, hung open, with a beam to hoist by
    P, M = on_wall('gabF'); h = FRONT[1]; quad(f, [P(h[0], h[2], 2.6), P(h[1], h[2], 2.6), P(h[1], h[3], 2.6), P(h[0], h[3], 2.6)], patch('dark', 5, 5)); box(f, P((h[0] + h[1]) / 2, h[2] - 1., .6), (7.4, 1., 2.6), side='dressed', skip=''); q = 2.3; leaf(f, P(h[1] + .2, h[2] + .2, -.5), (-np.cos(q), 0, np.sin(q)), 4.8, 5.2, -1, 3, .02, (.6, 3.5), y0=6.)
    b = P(18., 28.1, 2.); box(f, b + V(0, 0, 4.), (1.2, 1.3, 11.), side='plank', skip=''); e = V(xm, 27., Z1 + 6.6); round_(f, e - V(.35, 0, 0), e + V(.35, 0, 0), 1.05, 1.05, 10, 'iron', 'iron'); [box(f, e + V(s * .55, -.4, 0), (.16, 2., .5), side='iron', skip='') for s in (-1, 1)]; [beam(f, e + V(0, 0, s * 1.05), V(xm, y, Z1 + 6.6 + s * 1.05), .22, .22, 'rope', True) for s, y in ((1, 12.), (-1, 17.))]; box(f, (xm, 10.9, Z1 + 7.65), (.9, 1.2, .3), side='iron', skip='')
    # windows, set back in the wall: three are glazed, and one is shuttered
    for k in ('gabB', 'sideE', 'sideW'):
        P, M = on_wall(k)
        for a, b, p, q in WALLS[k][4]:
            if k == 'sideW':
                for i in range(4): upright(f, P(a + (i + .5) * (b - a) / 4, p + .1, .5), (b - a) / 4 * .97, q - p - .2, .4, M, 'fboard', FB, y0=3.)
                for y in (p + 1., q - 2.): box(f, P((a + b) / 2, y, .1), (b - a - .5, 1., .4), M, side='plank', skip='')
            else: x, y, w, h = UV['window']; uv = [(x + .5, y + h - .5), (x + w - .5, y + h - .5), (x + w - .5, y + .5), (x + .5, y + .5)]; c = [P(a, p, 1.5), P(b, p, 1.5), P(b, q, 1.5), P(a, q, 1.5)]; quad(f, c, uv, True)
            box(f, P((a + b) / 2, p - 1.1, .7), (b - a + 2.2, 1.1, 3.), M, side='dressed', skip='')
    for z, y in ((-6., 15.5), (17., 14.8)): beam(f, (X0 - 3., -3, z + R.uniform(-.8, .8)), (X0 - .1, y, z), 1.5, caps=True); box(f, (X0 - .25, y - 3.2, z), (.5, 5., 2.6), side='plank', skip='')                            # props, where the wall has moved
    # in it, for whoever looks in at the door: a bench, boards on end, sacks and a cask
    box(f, (-36., INSIDE + 6., -13.), (15, .9, 6), side='plank', skip=''); [box(f, (-36. + s * 6.4, INSIDE, -13 + k * 2.2), (1.1, 6., 1.1), side='plank') for s in (-1, 1) for k in (-1, 1)]; [box(f, (x, INSIDE + 6.9, -13.), s, rot('y', q), side=c, skip='') for x, s, q, c in ((-39, (3.4, 1.2, 1.5), .4, 'ash'), (-33., (5., .5, 1.2), -.3, 'iron'))]
    [beam(f, (x, INSIDE, -2. + 3 * i), (X1 - T - .5, INSIDE + 14.5, -3. + 3 * i), 1.7, .5, 'plank', True) for i, x in enumerate((-17.2, -16.6, -17.8))]; round_(f, V(-38.5, INSIDE, 12), V(-38.5, INSIDE + 6.6, 12), 2.3, 2.3, 10, 'barrel', 'ash', (0, 1)); [round_(f, V(*c), V(*c) + V(5., 0, q), 1.5, 1.5, 7, 'hemp', 'hemp') for *c, q in ((-41.5, INSIDE + 1.3, 4., .5), (-41.3, INSIDE + 1.3, .6, .2), (-41.2, INSIDE + 3.6, 2.4, .4))]
def roof():
    """stone slates, on timbers that have sagged; stone ridge tiles; the chimney; and the lean-to"""
    st = '2'; xm = (X0 + X1) / 2; half = 18. + 1.9; th = 1.; g = np.linspace(Z0 - 1.4, Z1 + 1.4, 8); f = np.array([0, .36, .7, 1.]); sink = [[0 if i in (0, 7) else (-.35 - .55 * np.sin(np.pi * i / 7)) * k + R.uniform(-.14, .14) for k in (1.3, 1.5, .7, .25)] for i in range(8)]
    for s, ch in ((1, 'roof1'), (-1, 'roof2')):
        x, y, w, h = UV[ch]; L = half * np.hypot(1, SLOPE); P = lambda i, j, u=0.: V(xm + s * half * f[j], EAVES + (18. - half * f[j]) * SLOPE + .15 + sink[i][j] + u, g[i]); uv = lambda i, j: (x + 2 + (g[i] - g[0] if s < 0 else g[-1] - g[i]) * PX, y + 3 + f[j] * L * PX)
        for i in range(7):
            a, b = (i, i + 1) if s < 0 else (i + 1, i)
            for j in range(3): quad(st, [P(a, j + 1, th), P(b, j + 1, th), P(b, j, th), P(a, j, th)], [uv(a, j + 1), uv(b, j + 1), uv(b, j), uv(a, j)]); quad(st, [P(b, j + 1), P(a, j + 1), P(a, j), P(b, j)], patch('rafter', 8., 7.5))
            quad(st, [P(a, 3), P(b, 3), P(b, 3, th), P(a, 3, th)], patch('edge', 8., th))
        for i, k in ((0, 1), (7, -1)):
            for j in range(3): c = [P(i, j + 1), P(i, j), P(i, j, th), P(i, j + 1, th)]; quad(st, c if s * k < 0 else c[::-1], patch('edge', 7.5, th))
        on = lambda z, t, u: V(*[np.interp(z, g, [P(i, 0, u)[q] * (1 - t) + P(i, 3, u)[q] * t for i in range(8)]) for q in range(3)]); tilt = rot('z', -s * np.arctan(SLOPE))
        for z, t, a in ((R.uniform(-14, 26), R.uniform(.25, .9), R.uniform(-.3, .3)) for _ in range(5)): box(st, on(z, t, th - .05), (2.5, .28, 1.9), tilt @ rot('y', a), side='edge', top='slate')                    # some that have slipped
    top = lambda z: np.interp(z, g, [EAVES + 18 * SLOPE + .15 + sink[i][0] for i in range(8)]) + th; n = 9; e = np.linspace(g[0] - .2, g[-1] + .2, n + 1)
    for z0, z1 in zip(e, e[1:]):                                               # the ridge: stone, in lengths, each a little its own way
        z1 -= .22; j = R.uniform(-.15, .15); up = R.uniform(-.1, .12); q = lambda a, b, z: V(xm + a + j, top(z) + b + up, z); w, d = 1.6, 1.6 * SLOPE
        for s in (-1, 1): a, b = (z0, z1) if s < 0 else (z1, z0); quad(st, [q(s * w, .35 - d, a), q(s * w, .35 - d, b), q(0, .6, b), q(0, .6, a)], patch('ridge', z1 - z0, 2.3)); quad(st, [q(s * w, -.3 - d, a), q(s * w, -.3 - d, b), q(s * w, .35 - d, b), q(s * w, .35 - d, a)], patch('ridge', z1 - z0, .65))
        for z, s in ((z0, -1), (z1, 1)):
            for c in ([q(-w, -.3 - d, z), q(0, -.1, z), q(0, .6, z), q(-w, .35 - d, z)], [q(0, -.1, z), q(w, -.3 - d, z), q(w, .35 - d, z), q(0, .6, z)]): quad(st, c if s > 0 else c[::-1], patch('ridge', 2.2, .7))
    for z in (-3., 15.):                                                       # a truss or two, and purlins
        beam(st, (X0 + 2, EAVES - .6, z), (X1 - 2, EAVES - .6, z), 1.4, 1.5); beam(st, (xm, EAVES, z), (xm, EAVES + 10., z), 1.3); [beam(st, (xm + s * 16, EAVES - .2, z), (xm + s * .5, EAVES + 10., z), 1.2) for s in (-1, 1)]
    c = V(xm, 0, Z0 + 3.); box(st, c + V(0, 27., 0), (5., 9.6, 4.6), side='stone', skip='b'); box(st, c + V(0, 36.6, 0), (6.2, 1., 5.8), side='dressed', skip=''); box(st, c + V(0, 37.6, 0), (4.4, .6, 4.), side='dressed'); round_(st, c + V(0, 38.1, 0), c + V(0, 41.4, 0), 1.3, 1.05, 10, 'pot', 'dark', (0, 1)); round_(st, c + V(0, 41., 0), c + V(0, 41.7, 0), 1.3, 1.3, 10, 'pot', 'dark', (0, 1))
    # the lean-to on the side of the yard: boards on crooked poles, with stones to hold them down
    zs = [-9.5, 3.5, 16., 28.]; yi = [16.9, 16.5, 16.3, 16.8]; yo = [11.8, 11.1, 10.9, 11.7]; xo = [5.2, 5.8, 5.4, 5.]; xi = X1; Q = lambda k, t, u=0.: V(xi + (xo[k] - xi) * t, yi[k] + (yo[k] - yi[k]) * t + u, zs[k])
    for l in range(4):
        t0, t1 = l / 4, (l + 1) / 4 + .05; run = R.uniform(0, 55) + 2; row = 27 * l * .98
        for k in range(3):
            W = np.linalg.norm(Q(k + 1, t0) - Q(k, t0)); d = np.linalg.norm(Q(k, t1) - Q(k, t0)); c = [Q(k, t1, .95), Q(k + 1, t1, .95), Q(k + 1, t0, .55), Q(k, t0, .55)]; x, y, w, h = UV['board']; a = x + run + (zs[3] - zs[k + 1]) * PX; b = y + 1 + row; quad(st, c, [(a, b + d * PX), (a + W * PX, b + d * PX), (a + W * PX, b), (a, b)][::1]); quad(st, [Q(k, t1, .5), Q(k + 1, t1, .5), Q(k + 1, t1, .95), Q(k, t1, .95)], patch('plank', W, .45))
            quad(st, [Q(k, t0, .1), Q(k + 1, t0, .1), Q(k + 1, t1, .5), Q(k, t1, .5)], patch('board', W, d))
        for k, s in ((0, 1), (3, -1)): c = [Q(k, t0, .1), Q(k, t1, .5), Q(k, t1, .95), Q(k, t0, .55)]; quad(st, c if s < 0 else [c[1], c[0], c[3], c[2]], patch('plank', 4, .45))
    for k in range(4): a, b = Q(k, .02, -.35), Q(k, .97, -.35); beam(st, a, b, .9, .9, caps=True)
    for k in range(3): beam(st, Q(k, .9, -1.1), Q(k + 1, .9, -1.1), 1.1, 1.1, caps=True)
    for k in range(4): p = Q(k, .9, -1.6); q = V(R.uniform(-.7, .7), 0, R.uniform(-.7, .7)); round_(st, V(p[0], -3, p[2]) + q, p, .85, .68, 7, 'bark'); stone_block(st, V(p[0], -1.1, p[2]) + q, (2.9, 1.9, 2.6), rot('y', R.uniform(0, 3)))
    for k, t in ((0, .55), (1, .3), (1, .8), (2, .6)): p = Q(k, t, .8) * .55 + Q(k + 1, t, .8) * .45; stone_block(st, p, (2.5, 1., 1.7), rot('z', -.34) @ rot('y', R.uniform(0, 3)))

# ---- the fence and what stands about
def stone_block(st, c, size=(2.9, 1.7, 1.7), M=np.eye(3), jit=.13, skip=''):
    """a rough stone, the size that folk carry: a box with its corners knocked about. c: the middle of its foot"""
    L, H, W = size; P = {(i, j, k): V(*c) + M @ V(i * L / 2, (j + 1) * H / 2, k * W / 2) + R.uniform(-jit, jit, 3) for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)}
    def whole(a, b): ch, n = ('rock', 22) if a > 1.3 * b else ('rockq', 13); x, y, w, h = UV[ch]; x += n * R.integers(w // n) + .4; y += 13 * R.integers(h // 13) + .4; p, q = x + n - .8, y + 12.2; return [(x, q), (p, q), (p, y), (x, y)]
    for k, q, a, b in (('f', [(-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)], L, H), ('k', [(1, -1, -1), (-1, -1, -1), (-1, 1, -1), (1, 1, -1)], L, H), ('r', [(1, -1, 1), (1, -1, -1), (1, 1, -1), (1, 1, 1)], W, H), ('l', [(-1, -1, -1), (-1, -1, 1), (-1, 1, 1), (-1, 1, -1)], W, H), ('t', [(-1, 1, 1), (1, 1, 1), (1, 1, -1), (-1, 1, -1)], L, W)):
        if k not in skip: quad(st, [P[i] for i in q], whole(a, b))
B = 50.
def fence(st):
    """odd boards, nailed to two rails between posts; the gateway has posts of stone, and a gate that has dropped"""
    def run(p, q, n, first=True, last=True):
        p, q = V(p[0], 0, p[1]), V(q[0], 0, q[1]); L = np.linalg.norm(q - p); d = (q - p) / L; o = np.cross(d, (0, 1., 0)); pts = [p + d * L * (k + (R.uniform(-.1, .1) if 0 < k < n else 0)) / n for k in range(n + 1)]; lean = [R.normal(0, .5) for _ in pts]; M = np.stack([d, V(0, 1, 0), o], 1)          # o: outward
        for k in range(n + 1):
            if (k or first) and (k < n or last): upright(st, pts[k] - o * 1.25 - V(0, FOOT, 0), 1.5, FOOT + R.uniform(9.6, 10.8), 1.5, M @ rot('x', lean[k] / 11), 'fboard', FB)
        for k in range(n):
            a, b = pts[k], pts[k + 1]; l = np.linalg.norm(b - a); tilt = lambda s, y: o * (lean[k] * (1 - s) + lean[k + 1] * s) * y / 11
            for y in (3., 8.8): beam(st, a - o * .45 + tilt(0, y) + V(0, y + R.uniform(-.25, .25), 0), b - o * .45 + tilt(1, y) + V(0, y + R.uniform(-.25, .25), 0), .5, 1.1)
            x = R.uniform(0, .15)
            while x < l - .5:
                w = min(R.uniform(1.5, 2.2), l - x); s = (x + w / 2) / l; short = R.random() < .05
                if R.random() > .03 and w > .7: upright(st, a + d * (x + w / 2) + V(0, -FOOT, 0) + tilt(s, -FOOT), w, FOOT + (R.uniform(5, 8) if short else R.normal(10.4, .45)), .34, M @ rot('x', (lean[k] * (1 - s) + lean[k + 1] * s) / 11) @ rot('z', R.normal(0, .008 if not short else .02)), 'fboard', FB)
                x += w + R.choice([.05, .12, .3], p=[.5, .35, .15])
    run((-B, B), (8., B), 4, True, False); run((32., B), (B, B), 1, False); run((B, B), (B, -B), 6, False); run((B, -B), (-B, -B), 6, False); run((-B, -B), (-B, B), 6, False, False)
    for x, h in ((9.2, 14.2), (30.8, 13.6)): M = rot('z', R.uniform(-.02, .02)) @ rot('y', R.uniform(-.05, .05)); c = V(x, -FOOT, B); stoop(st, c, h + FOOT, M)
    g = V(29.4, 1.1, B + .9); q = .95; leaf(st, g, (-np.cos(np.pi - q), 0, np.sin(np.pi - q)), 17.5, 9.4, -1, 9, .03, (1., 7.), 'fboard', FB, 3.)
def stoop(st, c, h, M, w=2.9):
    """a gatepost of dressed stone, with a rounded top"""
    P = lambda i, y, k: c + M @ V(i * w / 2, y, k * w / 2); up = lambda a, b: patch_up('dressed', w, h, [(0, 0, 0), (0, 0, w), (0, h, w), (0, h, 0)])
    for q in ([(-1, 1), (1, 1)], [(1, -1), (-1, -1)], [(1, 1), (1, -1)], [(-1, -1), (-1, 1)]): (a, b), (e, f) = q; quad(st, [P(a, 0, b), P(e, 0, f), P(e, h - .8, f), P(a, h - .8, b)], up(0, 0)); quad(st, [P(a, h - .8, b), P(e, h - .8, f), P(e * .55, h, f * .55), P(a * .55, h, b * .55)], patch('dressed', w, 1.))
    quad(st, [P(-.55, h, .55), P(.55, h, .55), P(.55, h, -.55), P(-.55, h, -.55)], patch('dressed', 1.6, 1.6))
def tub(st, x, z, r0, r1, h, n=12):
    """a cask with its top out, and water in it"""
    a, b = V(x, -1., z), V(x, h, z); round_(st, a, b, r0, r1, n, 'barrel'); e = lambda k, r, y: V(x + r * np.cos(k * 2 * np.pi / n), y, z - r * np.sin(k * 2 * np.pi / n)); X, Y, W, H = UV['water']
    for k in range(n): quad(st, [e(k + 1, r1 - .25, h - 1.1), e(k, r1 - .25, h - 1.1), e(k, r1 - .25, h), e(k + 1, r1 - .25, h)], patch('barrel', 1.2, 1.1)); quad(st, [e(k, r1, h), e(k + 1, r1, h), e(k + 1, r1 - .25, h), e(k, r1 - .25, h)], patch('ash', 1.2, .25)); tri(st, [V(x, h - 1., z), e(k, r1 - .2, h - 1.), e(k + 1, r1 - .2, h - 1.)], [(X + W / 2 + W * .45 * q * np.cos(j * 2 * np.pi / n), Y + H / 2 + H * .45 * q * np.sin(j * 2 * np.pi / n)) for q, j in ((0, 0), (1, k), (1, k + 1))])
def heap(st, c, rx, rz, h, ch, n=14):
    """a smooth heap"""
    rr = 1 + .08 * np.sin(np.arange(n) * 2.1) + R.uniform(-.04, .04, n); L = [(1.06, -.2), (.8, .36), (.5, .74), (.2, .97)]; p = lambda k, j: V(*c) + V(np.cos(k * 2 * np.pi / n) * rx * rr[k % n] * L[j][0], h * L[j][1], -np.sin(k * 2 * np.pi / n) * rz * rr[k % n] * L[j][0]); m = lambda k, j: (lambda v: v / np.linalg.norm(v))(V(np.cos(k * 2 * np.pi / n) * h / rx, .75 if j else .5, -np.sin(k * 2 * np.pi / n) * h / rz) * (1, 1 + .8 * (j == 3), 1)); X, Y, W, H = UV[ch]; uv = lambda q: (X + W / 2 + (q[0] - c[0]) * PX * .95, Y + H / 2 + (q[2] - c[2]) * PX * .95)
    for j in range(3):
        for k in range(n): q = [(k, j), (k + 1, j), (k + 1, j + 1), (k, j + 1)]; quad(st, [p(*i) for i in q], [uv(p(*i)) for i in q], n=[m(*i) for i in q])
    t = V(*c) + V(0, h, 0)
    for k in range(n): tri(st, [p(k, 3), p(k + 1, 3), t], [uv(p(k, 3)), uv(p(k + 1, 3)), uv(t)], [m(k, 3), m(k + 1, 3), V(0, 1, 0)])
def clutter(st):
    zb = (4., 18.); box(st, (-6.2, 5.4, 11.), (17, 1., 5.), rot('y', np.pi / 2), side='plank', skip=''); [box(st, (x, -2, z), (1., 7.4, 1.), side='plank') for x in (-8., -4.4) for z in (4., 18.)]; box(st, (-8., 1.6, 11.), (14., .9, .7), rot('y', np.pi / 2), side='plank', skip='')                   # the bench, and on it a vice, a plane and a mallet
    box(st, (-3.4, 3.6, 6.5), (2.4, 2.9, .6), rot('y', np.pi / 2), side='plank', skip=''); round_(st, V(-3.2, 4.6, 6.5), V(-1.7, 4.6, 6.5), .3, .3, 6, 'iron', 'iron'); beam(st, (-1.9, 4.6, 5.3), (-1.9, 4.6, 7.7), .28, .28, 'ash', True); box(st, (-6.2, 6.4, 13.6), (4., .9, 1.), rot('y', 1.3), side='ash', skip=''); box(st, (-6.2, 7.3, 13.2), (.5, .9, .3), rot('y', 1.3) @ rot('z', .5), side='iron', skip=''); box(st, (-7.2, 6.4, 8.6), (1.9, 1.1, 1.1), rot('y', .4), side='ash', skip=''); beam(st, (-7., 6.9, 8.6), (-4.6, 6.7, 9.9), .32, .32, 'ash', True)
    tub(st, -5.6, 33.2, 2.3, 2.5, 7.4); tub(st, -1.2, -11.5, 2.1, 2.3, 5.2)
    a, b = V(-13.6, -1., Z1 + 7.4), V(-13., 19.6, Z1 + .9)                        # a ladder, against the front
    for s in (-1.5, 1.5): beam(st, a + V(s, 0, 0), b + V(s * .9, 0, 0), .45, .6, 'ash', True)
    for k in range(10): c = a + (b - a) * (k + .8) / 10.6; round_(st, c - V(1.45, 0, 0), c + V(1.45, 0, 0), .2, .2, 5, 'ash')
    for x in (13., 20.):                                                       # saw horses, a plank on them, and the saw in it
        for s in (-1, 1): beam(st, (x + .3 * s, -1.5, 18 + s * 2.3), (x, 5.5, 18 + s * .35), .7, .7, caps=True)
        beam(st, (x, 5.3, 15.5), (x, 5.3, 20.5), 1., 1., caps=True); beam(st, (x, 2.1, 16.6), (x, 2.1, 19.4), .4, .7)
    sawn(st, (16.6, 5.8, 18.), 18., 1.65, .5, rot('y', .06), 2); M = rot('y', -1.45) @ rot('z', .45); c = V(18.6, 6.6, 18.3); box(st, c, (5.4, 1.3, .1), M, side='iron', skip=''); box(st, c + M @ V(3.1, .0, 0), (1.1, 1.5, .4), M, side='ash', skip='')
    for x, z, l, q in ((15.4, 24.4, 5.2, .7), (11.4, 23., 4.2, -.4), (21.6, 22.6, 3., 1.2)): sawn(st, (x, -.15, z), l, 1.6, .5, rot('y', q), 1)
    standing(st, 'barrow', 21.5, 31., 2.35)
    heap(st, (-43., -.3, 42.4), 5.4, 5.2, 4.4, 'sand'); M = rot('z', .28) @ rot('x', -.1); c = V(-38.9, 1.6, 42.); box(st, c, (1.9, 2.6, .22), M @ rot('y', 1.2), side='iron', skip=''); beam(st, c + M @ V(0, 2.2, 0), c + M @ V(0, 9.4, 0), .38, .38, 'ash', True); beam(st, c + M @ V(-.8, 9.4, .0), c + M @ V(.8, 9.4, 0), .34, .34, 'ash', True)                   # sand for the mortar, and a spade in it
    for i in range(7): box(st, (-9.2 - .1 * i, -.2, 36.5 - i * .42 - 1.2), (3. - .05 * i, 4.2, .3), rot('y', R.uniform(-.06, .06)) @ rot('x', -.24), side='slate', end='edge', top='edge')                 # spare slates, leaning by the corner
def standing(st, name, x, z, a):
    """a cart from carts.py, let down on its legs (gfx_carried.lua draws the same one in use)"""
    c = CARTS[name]; A_ = V(0, *c['axle']); M = rot('y', a); K = rot('x', np.radians(rest(c))); D = dict(iron='iron', ash='ash')
    def spar(p, q, w, h, what, roll=0., wheel=False):
        d = q - p; L = np.linalg.norm(d); d = d / L; s = np.cross(d, [0, 1., 0]) if abs(d[1]) < .95 else V(1, 0, 0); s /= np.linalg.norm(s); k = np.cross(s, d)
        if wheel: s = V(1, 0, 0) if abs(d[0]) < .5 else V(0, 0, 1); k = np.cross(s, d)
        F_ = np.stack([d, k, np.cross(d, k)], 1); r = np.radians(roll); F_ = M @ F_ @ rot('x', r); box(st, V(x, 0, z) + M @ ((p + q) / 2) - F_ @ V(0, h / 2, 0), (L, h, w), F_, D.get(what, 'plank'), skip='')
    for p, q, *k in c['body']: spar(A_ + K @ (V(*p) - A_), A_ + K @ (V(*q) - A_), *k)
    for w in c['wheels']:
        for p, q, *k in c['wheel']: spar(A_ + V(w, 0, 0) + V(*p), A_ + V(w, 0, 0) + V(*q), *k, wheel=True)

# ---- what is in store
def sawn(st, c, l, w, h, M, k=None, faces='fklrt'):
    """a sawn board, a whole one from the chart. c: the middle of its foot"""
    x, y, W, H = UV['sawn']; k = R.integers(SB[0]) if k is None else k; y += k * SB[1]; a = x + 1 + R.uniform(0, max(W - 2 - l * PX, 0)); u = min(l * PX, W - 2); P = lambda i, j, q: V(*c) + M @ V(i * l / 2, j * h, q * w / 2); e = h * PX
    for f, q, p0, p1 in (('f', [(-1, 0, 1), (1, 0, 1), (1, 1, 1), (-1, 1, 1)], 6, 6 + e), ('k', [(1, 0, -1), (-1, 0, -1), (-1, 1, -1), (1, 1, -1)], 5, 5 + e), ('t', [(-1, 1, 1), (1, 1, 1), (1, 1, -1), (-1, 1, -1)], .3, SB[1] - .3)):
        if f in faces: quad(st, [P(*i) for i in q], [(a, y + p1), (a + u, y + p1), (a + u, y + p0), (a, y + p0)])
    for f, q in (('r', [(1, 0, 1), (1, 0, -1), (1, 1, -1), (1, 1, 1)]), ('l', [(-1, 0, -1), (-1, 0, 1), (-1, 1, 1), (-1, 1, -1)])): quad(st, [P(*i) for i in q], patch('send', w, h))
WIDE, THICK, STICK = 1.64, .66, .42
def boards(st, c, l, layers, a, bearers=False, across=5):
    """sawn boards in layers, with sticks between them to let the air through"""
    M = rot('y', a); c = V(*c); y = 0.
    if bearers: [box(st, c + M @ V(s * l * .36, -1.5, 0), (1.5, 2.7, across * WIDE + 1.4), M, side='plank', skip='') for s in (-1, 0, 1)]; y = 1.2
    for j in range(layers):
        if j or not bearers: [box(st, c + M @ V(s * l * .36 + R.uniform(-.3, .3), y, 0), (.8, STICK, across * WIDE + .5), M, side='ash', skip='bt') for s in (-1, 0, 1)]; y += STICK
        for i in range(across): sawn(st, c + M @ V(R.uniform(-.8, .8), y, (i - (across - 1) / 2) * WIDE), l + R.uniform(-1.6, .6), WIDE * .96, THICK, M, faces='t' + ('f' if i == across - 1 else '') + ('k' if i == 0 else ''))
        y += THICK
    return c[1] + y
BL, BH = 12, 7                                                                 # a brick in red and redtop: 8 along and 12 courses up, whole from the bottom left corner (bricks/build.py)
def bricks(st, c, along, courses, deep, M):
    """a stack of whole bricks. c: the middle of its foot"""
    L, H, W = along * 1.85, courses * .64, deep * .93; P = lambda i, j, k: V(*c) + M @ V(i * L / 2, j * H, k * W / 2)
    def face(q, ch, n, rows): x, y, w, h = UV[ch]; u = x + BL * R.integers(0, 8 - n + 1); v = y + h - 2 * BH * R.integers(0, (12 - rows) // 2 + 1); quad(st, [P(*i) for i in q], [(u, v), (u + n * BL, v), (u + n * BL, v - rows * BH), (u, v - rows * BH)])
    for q, n in (([(-1, 0, 1), (1, 0, 1), (1, 1, 1), (-1, 1, 1)], along), ([(1, 0, -1), (-1, 0, -1), (-1, 1, -1), (1, 1, -1)], along), ([(1, 0, 1), (1, 0, -1), (1, 1, -1), (1, 1, 1)], deep // 2), ([(-1, 0, -1), (-1, 0, 1), (-1, 1, 1), (-1, 1, -1)], deep // 2)): face(q, 'red', n, courses)
    face([(-1, 1, 1), (1, 1, 1), (1, 1, -1), (-1, 1, -1)], 'redtop', along, deep); return c[1] + H
def brick(st, x, y, z, a): box(st, (x, y, z), (1.85, .64, .93), rot('y', a), side='onered')
def stack(st, x, z, a, courses, y=None, more=3, along=7, deep=8):
    """... on two bearers, or on the one under it; a few courses more at one end, and some loose"""
    M = rot('y', a); c = V(x, 0 if y is None else y, z)
    if y is None: [box(st, c + M @ V(s * along * .6, -1.5, 0), (1.6, 2.5, deep * .93 + 1.), M, side='plank') for s in (-1, 1)]; c[1] = 1.
    t = bricks(st, c, along, courses, deep, M)
    if more: s = R.choice([-1, 1]); k = V(c[0], t, c[2]) + M @ V(s * (along - 3) * 1.85 / 2, 0, 0); bricks(st, k, 3, more, deep, M)
    for _ in range(2): p = V(c[0], t, c[2]) + M @ V(-s * R.uniform(.5, 4.5) if more else R.uniform(-4, 4), 0, R.uniform(-2.5, 2.5)); brick(st, *p, a + R.uniform(-1, 1))
    return t
def stones(st, x, z, y=-.5, along=4, deep=4, layers=4, a=0., last=.6, about=()):
    """rough stones stacked up, each of them whole. last: how much of the top layer there is"""
    M = rot('y', a); L, W, H = 2.95, 1.78, 1.68
    for j in range(layers):
        k = 1 - .035 * j; off = (j % 2) * .36 - .18; n = along; top = j == layers - 1
        for q in range(deep):
            for i in range(n):
                hid = 0 < q < deep - 1 and 0 < i < n - 1
                if hid and j < layers - 2 or top and R.random() > last: continue
                l = L * R.uniform(.9, 1.0); stone_block(st, V(x, y + j * H, z) + M @ V(((i - (n - 1) / 2) * L + off * (1 if q % 2 else -1)) * k, 0, (q - (deep - 1) / 2) * W * k), (l, H * R.uniform(.96, 1.06), W * R.uniform(.93, 1.0)), M @ rot('y', R.uniform(-.05, .05) * (4 if top else 1)))
    for p in about: stone_block(st, (p[0], -.3, p[1]), (2.9, 1.7, 1.7), rot('y', p[2]))
    return y + (layers - 1) * H
def stock():
    t = boards('timber1', (-26, 0, -42.3), 40, 4, .015, True); boards('timber3', (-26.6, t, -42.3), 37.5, 4, -.02); t = boards('timber2', (-25, 0, -31.), 38, 5, -.02, True); boards('timber4', (-25.6, t, -31.), 35.5, 4, .02)
    for st, c, l, a in (('timber1', (-28, -.2, -36.6), 31, .03), ('timber2', (-24., 0, -25.6), 34, -.03)): sawn(st, c, l, 1.64, .66, rot('y', a))
    f = 'timber5'; [box(f, (6.6, -1.5, z), (12.6, 2.4, 1.4), side='plank', skip='') for z in (-40., -26.)]; [box(f, (6.6 + s * 5.9, .9, z), (.9, 1.3, 1.1), rot('z', s * .3), side='plank', skip='') for s in (-1, 1) for z in (-40., -26.)]
    for x, y in ((3.1, 2.55), (6.6, 2.6), (10.1, 2.55), (4.85, 5.5), (8.35, 5.55), (6.6, 8.5)): a, b = R.uniform(-1.2, 1.2, 2); round_(f, V(x + R.uniform(-.1, .1), y, -46.4 + a), V(x + R.uniform(-.1, .1), y, -20. + b), 1.78, 1.6, 9, 'bark', 'logend')
    t1 = stack('brick1', 40.2, -36.2, .03, 12); t2 = stack('brick2', 40., -24., -.04, 11, more=2); stack('brick3', 40.3, -36.1, -.02, 9, t1, 2, 6, 6); stack('brick3', 40.3, -12., .04, 8, more=2); stack('brick4', 39.9, -24., .05, 9, t2, 3, 6, 6); stack('brick4', 40.3, -12., -.03, 7, 1 + 8 * .64, 0, 6, 6); stack('brick5', 40.2, .4, -.03, 12, more=4); stack('brick5', 25.4, -40.6, 1.5, 10, more=0, along=6)
    for st, x, z, a in (('brick1', 31.4, -31., .4), ('brick1', 33., -28.8, 1.3), ('brick1', 30.8, -33.6, 2.2), ('brick2', 31.8, -21.4, .9), ('brick2', 31., -19.8, .2)): brick(st, x, -.05, z, a)
    a = stones('stone1', 40.6, 13.2, a=.04, about=((32.4, 11.4, .4), (31.8, 15., 1.9))); b = stones('stone2', 40.4, 24.6, a=-.05, about=((32., 23.6, 1.),)); c = stones('stone3', 40.8, 36., a=.05, about=((32.6, 34.8, .2), (32., 38.4, 1.2)))
    stones('stone4', 40.6, 13.2, a + .6, 3, 3, 3, .05, .55); stones('stone4', 40.3, 24.6, b + .6, 3, 3, 3, -.03, .55); stones('stone5', 40.8, 36., c + .6, 3, 3, 3, .05, .55); stones('stone5', 40., 46.1, along=4, deep=2, layers=3, a=-.02, last=.7)

def weld(L_):
    v, i, seen = [], [], {}
    for p, uv, n in L_:
        for k in range(3):
            key = (*np.round(p[k], 3), *np.round(n[k], 3), *np.round(np.asarray(uv[k]) / SIZE, 6))
            if key not in seen: seen[key] = len(v); v.append(key)
            i.append(seen[key])
    return np.array(v, '<f4').reshape(-1, 8), np.array(i, '<i4')
def unmirror():
    for T_ in out.values():
        for i, (p, uv, m) in enumerate(T_):
            uv = np.asarray(uv, float); a, b = uv[1] - uv[0], uv[2] - uv[0]; area = a[1] * b[0] - a[0] * b[1]
            if abs(area) < 1e-6 or area * (np.cross(p[1] - p[0], p[2] - p[0]) @ np.sum(m, 0)) > 0: continue
            k = [k for k, (x, y, w, h) in UV.items() if x - 1 <= uv[:, 0].min() and uv[:, 0].max() <= x + w + 1 and y - 1 <= uv[:, 1].min() and uv[:, 1].max() <= y + h + 1]; assert k, uv; k = min(k, key=lambda k: UV[k][2] * UV[k][3]); x, y, w, h = UV[k]; T_[i] = (p, np.stack([2 * x + w - uv[:, 0], uv[:, 1]], 1), m)
if __name__ == '__main__':
    if '--model' not in sys.argv: picture()
    shed(); roof(); fence('3'); clutter('3'); stock(); standing('cart', 'handcart', 23.5, -14., .16); unmirror(); none = (np.zeros((0, 8), '<f4'), np.zeros(0, '<i4'))
    names = ['1', '2', '3', *(k + str(i) for k in ('stone', 'brick', 'timber') for i in range(1, 6)), 'cart']; write(ART_OBJ + N + '.s3o', (N + '.png', N + '2.png'), none, [(n, weld(out[n]), (0., 0., 0.)) for n in names], (72., 40., 0., 16., 0.))
    print(sum(len(T_) for T_ in out.values()), {n: len(out[n]) for n in names})
