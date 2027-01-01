"""The brickworks: the press, the drying yard, the clamp and the kiln, and the picture they share, brick_works.png. python3 bricks/build.py
What is in store is seen, a piece for each: formed1.., dried1.., red1.. (the same places in three colours), clay1.., faggot1..
fire is seen while the clamp or the kiln burns, and glows (texture 2's red). Smoke comes from smoke1.. ; lever and sweep can turn."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../town', '../windmill', '../folk', '../artlib')]
import numpy as np, cv2
from PIL import Image
from paths import *
import paint, material
from paint import noise, smooth, relief, grain
from subdivide import write
A = 1024; SIZE = 1024.; PX = 7.; R = np.random.default_rng(1850); V = lambda *a: np.array(a, float); out = {}; N = 'brick_works'
UV = dict(roof=(0, 0, 560, 180), kbrick=(0, 188, 560, 224), soot=(568, 188, 200, 120), rafter=(568, 0, 240, 180), wicket=(776, 188, 90, 140), board=(0, 420, 520, 110), plank=(0, 538, 520, 56), sawn=(0, 602, 300, 40), bark=(308, 602, 212, 56),
          wet=(816, 0, 100, 88), wettop=(920, 0, 100, 88), dry=(816, 94, 100, 88), drytop=(920, 94, 100, 88), red=(600, 712, 100, 88), redtop=(708, 712, 100, 88), arch=(874, 284, 60, 60), fire=(942, 284, 60, 60),
          clay=(568, 336, 200, 90), daub=(776, 352, 246, 130), earth=(528, 434, 240, 90), hurdle=(528, 532, 240, 100), stone=(776, 490, 246, 50), barrel=(776, 548, 246, 70), iron=(776, 626, 246, 26), dark=(528, 640, 60, 40), logend=(596, 640, 64, 64), sand=(668, 640, 90, 60),
          casing=(0, 712, 348, 126), casend=(356, 712, 236, 126), cap=(0, 846, 340, 172), kcap=(348, 846, 420, 172), floor=(776, 846, 246, 172), onewet=(816, 712, 60, 50), onedry=(884, 712, 60, 50), onered=(952, 712, 60, 50))
exec(open(ART_DIR + 'artlib/shapes.py').read())
from walk import POLE, LEVER                                                   # where whoever pushes a beam has their hands, and whoever pulls the lever
SWEEP = 18.                                                                    # how far out they walk

# ---- the picture
S = 3
FINE = 2                                                                        # the picture is this many times as large as the numbers in UV
BL, BH = 12, 7                                                                 # a brick in the charts of the stacks: 8 along and 12 courses up, whole from the bottom left corner
def neat(w, h, pal, mortar):
    c = np.empty((h * S, w * S, 3), np.float32); c[:] = mortar; H = np.zeros(c.shape[:2], np.float32); g = .45 * S
    for k in range(h // BH + 1):
        for i in range(-1, w // BL + 2): x, y = (i * BL - (k % 2) * BL / 2) * S, (h - k * BH) * S; paint.draw(c, H, x + g, y - BH * S + g, x + BL * S - g, y - g, np.float32(pal[paint.rng.integers(len(pal))]) * paint.rng.uniform(.88, 1.1), 1., .7)
    return relief(grain(c, .05), H, .08)
def laid(w, h, course, long, pal, mortar, gap=1.1, header=.33, wobble=.8, shut=1.):
    """bricks, w x h pixels: courses of `course` pixels, some of them end on"""
    W, H_ = w * S, h * S; c = np.empty((H_, W, 3), np.float32); c[:] = mortar; H = np.zeros((H_, W), np.float32); y = float(H_); k = 0
    while y > 0:
        ch = course * S; end = header >= 1 or header > 0 and k % max(int(round(1 / header)), 1) == 1; l = long * S * (.5 if end else 1); x = -l * (k % 2) * .5 - paint.rng.uniform(0, 2)
        while x < W: paint.draw(c, H, x + gap * S / 2, y - ch + gap * S / 2, x + l - gap * S / 2, y - gap * S / 2, np.float32(pal[paint.rng.integers(len(pal))]) * paint.rng.uniform(.9, 1.08), wobble, .7); x += l
        y -= ch; k += 1
    return relief(grain(c, .06), H, .10)
def picture():
    paint.rng = rng = np.random.default_rng(1850); paint.A = A * FINE; img = np.empty((A * FINE, A * FINE, 3), np.float32); img[:] = (104, 94, 78); size = lambda k: (UV[k][2] * S, UV[k][3] * S); put = lambda k, c: paint.put(img, c, *(q * FINE for q in UV[k]))
    old = np.asarray(Image.open(GAME_TEX + 'timber_works.png').convert('RGB')).astype(np.float32); take = lambda k, x, y: put(k, cv2.resize(old[y:y + UV[k][3], x:x + UV[k][2]], None, fx=FINE, fy=FINE, interpolation=cv2.INTER_CUBIC))
    from paint import roof; put('roof', roof(UV['roof'][2] / 56, UV['roof'][3] / 56)); take('rafter', 100, 430); take('board', 10, 290); take('plank', 504, 422); take('sawn', 510, 488); take('bark', 510, 560); put('logend', old[546:636, 842:932])
    RED = [(168, 86, 60), (152, 76, 54), (180, 98, 66), (142, 72, 56), (174, 90, 58), (128, 70, 60)]; WET = [(116, 94, 74), (106, 86, 68), (122, 100, 80)]; DRY = [(186, 160, 126), (174, 150, 118), (196, 170, 136), (180, 152, 116)]
    def under(k, c, top=.45, foot=.25):                                          # soot from above, damp from below
        h, w = c.shape[:2]; Y = (np.arange(h) / h)[:, None]; n = noise(h, w, 30, 60); c = c * (1 - top * smooth(1 - Y + .12 * n, .45, 1.))[..., None]; m = (foot * smooth(Y + .08 * n, .82, 1.))[..., None]; put(k, c * (1 - m) + np.float32((92, 96, 62)) * m)
    w, h, = UV['kbrick'][2:]; under('kbrick', laid(w, h, 6.2, 18, RED + [(112, 62, 54)], (134, 118, 98)) * (1 - .16 * np.clip(noise(h * S, w * S, 40), -.5, 2))[..., None]); w, h = UV['soot'][2:]; put('soot', laid(w, h, 6.2, 18, RED, (60, 50, 44)) * .38)
    for k, pal, gap in (('wet', WET, (40, 32, 26)), ('dry', DRY, (62, 50, 38)), ('red', RED, (58, 34, 26))):
        w, h = UV[k][2:]; put(k, neat(w, h, pal, gap)); put(k + 'top', neat(w, h, pal, gap))
    def lumps(k, col, a, b, crack=0.):
        w, h = size(k); H = .6 * noise(h, w, a * S) + .35 * noise(h, w, b * S); c = np.empty((h, w, 3), np.float32); c[:] = col; c *= (1 + .10 * noise(h, w, 22 * S))[..., None]
        if crack: v = np.min([np.abs(noise(h, w, s * S)) for s in (9, 6)], 0); c *= (1 - crack * np.exp(-(v / .035) ** 2))[..., None]
        put(k, relief(grain(c, .07), H, .42))
    lumps('clay', (118, 94, 72), 9, 3.5); lumps('daub', (158, 128, 96), 7, 2.5, .5); lumps('earth', (96, 82, 58), 4, 1.6); lumps('sand', (196, 170, 124), 6, 1.)
    x, y, w, h = (q * FINE for q in UV['daub']); Y, X = np.mgrid[0:h, 0:w].astype(np.float32); n = noise(h, w, 9 * FINE); m = np.clip(.62 * smooth(1 - Y / h + .16 * n, .62, 1.05) + .3 * np.clip(n - .8, 0, 1), 0, .8)[..., None]; img[y:y + h, x:x + w] = img[y:y + h, x:x + w] * (1 - m) + np.float32((56, 46, 40)) * m       # scorched at the top
    w, h = size('hurdle'); c = np.empty((h, w, 3), np.float32); c[:] = (44, 36, 28); H = np.zeros((h, w), np.float32); p = 24 * S; r = 4.4 * S
    for i in range(int(h / r) + 1):                                              # woven hazel
        for j in range(-1, w // p + 2): col = np.float32([(128, 106, 80), (112, 92, 68), (142, 120, 92)][rng.integers(3)]) * rng.uniform(.85, 1.1) * (1.1 if (i + j) % 2 else .72); paint.draw(c, H, j * p + (i % 2) * 2, i * r, (j + 1) * p + 6, (i + 1) * r - 1, col, 1.5, 1.)
    put('hurdle', relief(grain(c, .07), H, .12)); put('stone', paint.wall(UV['stone'][2] / 56, UV['stone'][3] / 56, quoins=(False, False)))
    w, h = size('barrel'); c = np.empty((h, w, 3), np.float32); c[:] = (118, 98, 74); t = np.arange(w) / w * 16; c *= (np.array([1, .88, 1.08, .95, 1.03, .9, 1.05, .97] * 2)[t.astype(int)] * (1 - .55 * np.exp(-np.minimum(t % 1, 1 - t % 1) / .05)))[None, :, None]; c *= (1 + .10 * noise(h, w, 2, 50))[..., None]
    for v in (.08, .46, .86): a = int(v * h); c[a:a + 14] = (52, 48, 46); c[a + 14:a + 20] *= .6
    put('barrel', c); w, h = size('iron'); c = np.empty((h, w, 3), np.float32); c[:] = (58, 54, 52); m = np.clip(noise(h, w, 7) - .4, 0, 1)[..., None] * .6; put('iron', grain(c * (1 - m) + np.float32((112, 66, 42)) * m, .08)); w, h = size('dark'); put('dark', grain(np.full((h, w, 3), 24, np.float32), .1))
    # a fire-hole, out and lit; and the way in, bricked up and daubed
    for k, lit in (('arch', False), ('fire', True)):
        w, h = size(k); Y, X = np.mgrid[0:h, 0:w].astype(np.float32) / np.float32([h, w])[:, None, None]; c = laid(UV[k][2], UV[k][3], 6.2, 18, RED, (120, 104, 88)); q = np.where(Y > .5, np.abs(X - .5), np.hypot(X - .5, (Y - .5) * .9)); a = np.degrees(np.arctan2(.5 - Y, X - .5)); ring = (q >= .30) & (q < .45); c[ring] = (np.float32((150, 80, 58)) * (1 - .5 * np.exp(-(((a % 22) - 11) / 1.6) ** 2)[..., None]))[ring]
        f = np.clip(1.5 - np.hypot((X - .5) * 2.6, (Y - .95) * 1.5) + .22 * noise(h, w, 14, 7), 0, 1)[..., None]; hot = np.float32((255, 206, 96)) * f ** .8 + np.float32((196, 52, 14)) * (1 - f); hole = q < .30; c[hole] = hot[hole] if lit else (np.float32((30, 24, 21)) + 26 * np.clip(Y - .7, 0, 1)[..., None])[hole]; c[(q >= .30) & (q < .34)] *= .5; 
        if lit: c[~hole] = c[~hole] * .75 + np.float32((70, 26, 6))
        put(k, c)
    w, h = size('wicket'); Y, X = np.mgrid[0:h, 0:w].astype(np.float32); X /= w; Y = Y / w; q = np.where(Y > .5, np.abs(X - .5), np.hypot(X - .5, Y - .5)); c = laid(UV['wicket'][2], UV['wicket'][3], 6.2, 18, [(150, 84, 62), (136, 78, 60), (164, 100, 74)], (128, 108, 86)); m = np.clip(.75 + .5 * noise(h, w, 20), 0, 1)[..., None] * .8; c = np.where((q < .38)[..., None], c * (1 - m) + np.float32((150, 122, 92)) * m, c); r = (q >= .38) & (q < .5); a = np.degrees(np.arctan2(.5 - Y, X - .5)); c[r] = (np.float32((146, 76, 56)) * (1 - .5 * np.exp(-(((np.where(Y < .5, a % 12, (Y * 60) % 12)) - 6) / 1.) ** 2)[..., None]))[r]; c[(q > .36) & (q < .385)] *= .4; put('wicket', c)
    # the outside of a burning clamp: old bricks, daubed with clay that has cracked and come away, sooty over each hole
    OLD = [(134, 72, 54), (120, 66, 52), (150, 84, 60), (104, 60, 50), (84, 56, 50), (164, 118, 86), (142, 96, 70)]; glow = {}
    for k, at_ in (('casing', (7.5, 16, 24.5, 33, 41.5)), ('casend', ())):
        x, y, w, h = UV[k]; c = laid(w, h, 6.6, 12.6, OLD, (58, 44, 36), 1.3, .33, 1.4); H_, W_ = c.shape[:2]; Y, X = np.mgrid[0:H_, 0:W_].astype(np.float32) / S; d = .75 * noise(H_, W_, 26 * S) + .45 * noise(H_, W_, 9 * S) + .2 * noise(H_, W_, 3 * S) + .9 * (Y / h - .42); m = smooth(d, .12, .3); edge = np.exp(-((d - .12) / .07) ** 2)
        clay = relief(grain(np.ones((H_, W_, 3), np.float32) * (166, 138, 106), .06), .25 * noise(H_, W_, 8 * S) + .1 * noise(H_, W_, 3 * S), .5) * (1 + .10 * noise(H_, W_, 30 * S))[..., None]; v = np.abs(noise(H_, W_, 15 * S)); clay *= (1 - .5 * np.exp(-(v / .03) ** 2))[..., None]
        c = c * (1 - .35 * edge)[..., None]; c = c * (1 - m[..., None] * .96) + clay * m[..., None] * .96; soot = .5 * smooth(1 - Y / h + .12 * noise(H_, W_, 14 * S), .78, 1.05)
        for u in at_: e = (X - u * w / 49) / (17 + 9 * (1 - Y / h)); soot = np.maximum(soot, .78 * np.exp(-(e * 1.9 + .25 * noise(H_, W_, 18 * S)) ** 2) * np.clip((Y / h) * 1.15 + .05, 0, 1))
        c = c * (1 - soot[..., None]) + np.float32((34, 29, 27)) * soot[..., None]; hot = np.zeros((H_, W_), np.float32)
        for u in at_:                                                          # a hole left between the bricks, each course a little closer, with the fire in it
            up = (h - Y) / 6.6; n = np.floor(up); wide = np.where(n < 3, 9.5, 9.5 - (n - 2) * 3.4) + 1.1 * np.sin(n * 2.3 + u); e = np.abs(X - u * w / 49); hole = (e < wide) & (up < 5); rim = (e < wide + 5) & (up < 6) & ~hole; c[rim] *= .5; g = np.clip(1.25 - e / 11 - up * .17 + .2 * noise(H_, W_, 5 * S), 0, 1); g = np.where(hole, g, 0); c[hole] = (np.float32((255, 190, 84)) * g[..., None] ** .9 + np.float32((120, 30, 10)) * (1 - g[..., None]))[hole]; hot = np.maximum(hot, np.where(hole, .35 + .65 * g, 0))
        put(k, c); glow[k] = cv2.resize(hot, (w * FINE, h * FINE), interpolation=cv2.INTER_AREA)
    # and its top, and the kiln's: old bricks laid flat and close, ash over them, and the fire seen in a few of the joints
    for k in ('cap', 'kcap'):
        x, y, w, h = UV[k]; c = laid(w, h, 5.1, 13.6, OLD, (40, 32, 28), 1.1, 0, 1.2); H_, W_ = c.shape[:2]; gap = smooth(-(c.sum(2) / 3), -62, -44); ash = np.clip(.5 + .5 * noise(H_, W_, 22 * S) + .25 * noise(H_, W_, 6 * S), 0, 1) * .7; c = c * (1 - ash[..., None]) + np.float32((132, 122, 110)) * (1 + .08 * noise(H_, W_, 3 * S))[..., None] * ash[..., None]; dark = np.clip(noise(H_, W_, 34 * S) * .6, 0, .7)[..., None]; c = c * (1 - dark) + np.float32((40, 34, 31)) * dark
        hot = gap * smooth(noise(H_, W_, 20 * S), .55, 1.25) * (1 - .8 * ash); c = c * (1 - hot[..., None]) + np.float32((250, 128, 34)) * hot[..., None]; put(k, c); glow[k] = cv2.resize(hot.astype(np.float32), (w * FINE, h * FINE), interpolation=cv2.INTER_AREA)
    for k, col in (('onewet', WET[2]), ('onedry', DRY[0]), ('onered', RED[2])): h, w = size(k)[::-1]; put(k, relief(grain(np.float32(col) * np.ones((h, w, 1), np.float32) * (1 + .09 * noise(h, w, 26) + .05 * noise(h, w, 6))[..., None], .06), .5 * noise(h, w, 9) + .25 * noise(h, w, 3), .05))       # one brick by itself: no joints
    # the floor that bricks are stacked on: old ones laid flat, trodden, with ash and dust in the joints
    w, h = UV['floor'][2:]; c = laid(w, h, 4.8, 9.6, OLD, (62, 50, 42), 1.1, 0, 1.2); H_, W_ = c.shape[:2]; m = np.clip(.45 + .35 * noise(H_, W_, 24 * S) + .25 * noise(H_, W_, 7 * S), 0, 1)[..., None] * .5; c = c * (1 - m) + np.float32((98, 78, 60)) * m; d = np.clip(noise(H_, W_, 30 * S) * .5, 0, .55)[..., None]; put('floor', c * (1 - d) + np.float32((46, 38, 33)) * d)
    Image.fromarray(np.dstack([img.clip(0, 255), np.zeros((A * FINE, A * FINE))]).round().astype(np.uint8), 'RGBA').save(ART_TEX + N + '.png'); t2 = np.zeros((A * FINE, A * FINE, 4), np.uint8); t2[..., 3] = 255; x, y, w, h = (q * FINE for q in UV['fire']); Y, X = np.mgrid[0:h, 0:w].astype(np.float32) / np.float32([h, w])[:, None, None]; q = np.where(Y > .5, np.abs(X - .5), np.hypot(X - .5, (Y - .5) * .9)); t2[y:y + h, x:x + w, 0] = np.where(q < .30, 255, 40 * (q < .45))
    for k, g in glow.items(): x, y, w, h = (q * FINE for q in UV[k]); t2[y:y + h, x:x + w, 0] = (g * 235).clip(0, 255)
    Image.fromarray(t2, 'RGBA').save(ART_TEX + N + '2.png'); K = dict(roof=(1.6, 218, 0, 'soft'), kbrick=(1.2, 226, 0), iron=(.5, 130, 150), clay=(.55, 205, 0), wet=(1.2, 170, 0), wettop=(1.2, 170, 0), fire=(.3, 235, 0), dark=(.1, 240, 0)); material.make(N, [(*(q * FINE for q in UV[k]), *(lambda a, *b: (a * 1.5, *b))(*K.get(k, (1., 230, 0)))) for k in UV], glass=False)

# ---- parts they share
def stack(st, c, size, M, ch):
    """a stack of bricks, of whole ones: its edges come at the edges of bricks, on every side"""
    L, H, W = size; P = lambda i, j, k: V(*c) + M @ V(i * L / 2, j * H, k * W / 2); rows = max(round(H / .64), 1)
    def face(q, chart, a, b, rows, turned=False):
        x, y, w, h = UV[chart]; n = min(max(round(a / 1.85), 1), 8); rows = min(rows, 12); u = x + BL * R.integers(0, 8 - n + 1); v = y + h - 2 * BH * R.integers(0, (12 - rows) // 2 + 1); uv = [(u, v), (u + n * BL, v), (u + n * BL, v - rows * BH), (u, v - rows * BH)]; quad(st, [P(*i) for i in (q[1:] + q[:1] if turned else q)], uv)
    face([(-1, 0, 1), (1, 0, 1), (1, 1, 1), (-1, 1, 1)], ch, L, H, rows); face([(1, 0, -1), (-1, 0, -1), (-1, 1, -1), (1, 1, -1)], ch, L, H, rows); face([(1, 0, 1), (1, 0, -1), (1, 1, -1), (1, 1, 1)], ch, W, H, rows); face([(-1, 0, -1), (-1, 0, 1), (-1, 1, 1), (-1, 1, -1)], ch, W, H, rows)
    t = W > L; face([(-1, 1, 1), (1, 1, 1), (1, 1, -1), (-1, 1, -1)], ch + 'top', max(L, W), min(L, W), max(round(min(L, W) / .93), 1), t)
def stock(name, i, c, size, M=np.eye(3)):
    """place i for bricks, in three colours, and one or two lying on top"""
    L, H, W = size; j = rot('y', R.uniform(-.035, .035)); s = R.uniform(-.32, .32) * L, R.uniform(-.2, .2) * W, R.uniform(-.5, .5)
    for n, ch in (('formed', 'wet'), ('dried', 'dry'), ('red', 'red')):
        if n not in name: continue
        stack('%s%d' % (n, i), c, (L * .96, H, W * .94), M @ j, ch)
        box('%s%d' % (n, i), V(*c) + M @ V(s[0], H, s[1]), (1.9, .62, .95), M @ rot('y', s[2]), side='one' + ch)
def pile(places):
    """pile1..: red bricks set down beside it, when there is no more room inside"""
    for i, c in enumerate(places): stack('pile%d' % (i + 1), c, (5., 3., 4.5), rot('y', R.uniform(-.04, .04)), 'red')
FLOOR = 2.                                                                     # how high. The ground under a building is not quite flat in the game: a floor of .7 was half under the turf
def floor(st, c, l, w):
    """old bricks laid flat, with their edge going well down into the ground"""
    x, y, W, H = UV['floor']; a, b = V(c[0], 0, c[1]), FLOOR; P = lambda i, j, v: a + V(i * l / 2, v, j * w / 2); quad(st, [P(-1, 1, b), P(1, 1, b), P(1, -1, b), P(-1, -1, b)], [(x + 1, y + H - 1), (x + W - 1, y + H - 1), (x + W - 1, y + 1), (x + 1, y + 1)])
    for (i, j), (p, q), L in (((-1, 1), (1, 1), l), ((1, -1), (-1, -1), l), ((1, 1), (1, -1), w), ((-1, -1), (-1, 1), w)): quad(st, [P(i, j, -4), P(p, q, -4), P(p, q, b), P(i, j, b)], patch('kbrick', L, b + 4))
def log(st, p, q, r0, r1, n=5): round_(st, p, q, r0, r1, n, 'bark', 'logend')
def faggots(places, along):
    """faggot1..: bundles of firewood, the size of those elsewhere"""
    r = 1.22
    for i, p in enumerate(places):
        n = 'faggot%d' % (i + 1); c = V(*p) + V(0, .15 + r, 0); w_ = along + R.uniform(-.04, .04); a = V(np.cos(w_), R.uniform(-.012, .012), np.sin(w_)); side = V(-np.sin(w_), 0, np.cos(w_)); t0 = R.uniform(0, 6)
        for d, t, w in [(0., 0., .5)] + [(r * .66, t0 + q * 2 * np.pi / 7 + R.uniform(-.14, .14), R.uniform(.34, .5)) for q in range(7)]: p_ = c + side * np.cos(t) * d + V(0, 1, 0) * np.sin(t) * d; e, f = R.uniform(4.3, 5.1, 2); log(n, p_ + a * e, p_ - a * f, w, w * R.uniform(.75, .95))
        for q in (-2.5, 2.5): round_(n, c + a * (q - .2), c + a * (q + .2), r * .98, r * .98, 7, 'sawn')
def gabled(st, x0, x1, z0, z1, eaves, slope, ch, laps=1, over=2.2, th=.8, timbers=None):
    """a roof with its ridge along x, over posts at z0 and z1"""
    zm, h = (z0 + z1) / 2, (z1 - z0) / 2 + over; y = lambda d: eaves + slope * ((z1 - z0) / 2 - d); X0, X1 = x0 - over, x1 + over; m = max(int(round((X1 - X0) / 44)), 1); g = np.linspace(X0, X1, m + 1)
    for s in (1, -1):
        for l in range(laps):
            d0, d1 = h * (laps - l) / laps, h * (laps - l - 1) / laps; up0, up1 = th + .5 * (laps > 1), th - (.1 if laps > 1 and l < laps - 1 else 0)
            for a, b in zip(g, g[1:]):
                q = lambda x, d, u: V(x, y(d) + u, zm + s * d); P = [q(a, d0, up0), q(b, d0, up0), q(b, d1, up1), q(a, d1, up1)]; T = patch(ch, b - a, (d0 - d1) * np.hypot(1, slope)); quad(st, P if s > 0 else [P[1], P[0], P[3], P[2]], T)
                P = [q(a, d0, up0 - th), q(b, d0, up0 - th), q(b, d0, up0), q(a, d0, up0)]; quad(st, P if s > 0 else [P[1], P[0], P[3], P[2]], patch('plank', b - a, th))
        P = [V(X1, y(h), zm + s * h), V(X0, y(h), zm + s * h), V(X0, y(0), zm), V(X1, y(0), zm)]; quad(st, P if s > 0 else [P[1], P[0], P[3], P[2]], patch('rafter', 34, 24))
        for x, k in ((X0, -1), (X1, 1)): P = [V(x, y(h), zm + s * h), V(x, y(0), zm), V(x, y(0) + th, zm), V(x, y(h) + th, zm + s * h)]; quad(st, P if s * k > 0 else P[::-1], patch('plank', 24, th))
    beam(st, (X0, y(0) + th + .1, zm), (X1, y(0) + th + .1, zm), 2., .9, 'stone' if ch == 'roof' else 'plank', True); return y
def frame(st, xs, z0, z1, eaves, slope, top):
    """posts, plates, ties and the timbers of the roof"""
    zm = (z0 + z1) / 2
    for z in (z0, z1): beam(top, (xs[0] - 1, eaves - .8, z), (xs[-1] + 1, eaves - .8, z), 1.5)
    for x in xs:
        for z, s in ((z0, 1), (z1, -1)):
            box(st, (x, 0, z), (1.6, eaves - 1.4, 1.6), rot('y', R.uniform(-.06, .06)), side='plank'); box(st, (x, 0, z), (2.6, .9, 2.6), side='stone')
            beam(top, (x, eaves - 5., z), (x, eaves - .9, z + s * 4.), .8)
        beam(top, (x, eaves - .2, z0), (x, eaves - .2, z1), 1.3); beam(top, (x, eaves - .2, zm), (x, eaves + slope * (z1 - z0) / 2 - .6, zm), 1.2)
        for s in (-1, 1): beam(top, (x, eaves - .1, zm + s * (z1 - z0) / 2), (x, eaves + slope * (z1 - z0) / 2 - .5, zm), 1.1)
def boards(st, P, w, h, two=True):
    quad(st, P, patch('board', w, h)); quad(st, P[::-1], patch('board', w, h)) if two else None

# ---- the four
def drying_yard():
    """a long low open shed, with the bricks on two shelves each side of a gangway: 40, wet and dry together"""
    xs = np.linspace(-43, 43, 6); z = 21.; E, SL = 12.6, .60; frame('1', xs, -z, z, E, SL, '2'); gabled('3', -43, 43, -z, z, E + .5, SL, 'board', laps=3)
    for s in (-1, 1):                                                           # the gables, boarded: some are gone
        x = s * 44.; P = [V(x, E, z), V(x, E, -z), V(x, E + SL * z, 0)]; T = patch('board', 42, 13); T = [T[0], T[1], ((T[0][0] + T[1][0]) / 2, T[2][1])]; P, T = (P, T) if s > 0 else ([P[1], P[0], P[2]], T); tri('3', P, T); tri('3', P[::-1], T[::-1])
    k = 0
    for r in (1, -1):
        for t in range(2):
            y = (FLOOR, 7.)[t]; d = (4., .5)[t]; box('4', (0, y - d, r * 12.2), (84, d, 8.4), side='plank', skip='')
            if t: [box('4', (x, 0, r * (12.2 + q * 3.6)), (.8, y - .5, .8), side='plank') for x in np.linspace(-41.5, 41.5, 7) for q in (-1, 1)]
            for i in range(10): k += 1; stock(('formed', 'dried'), k, (-37.4 + i * 8.3, y, r * 12.2), (7.4, 3.8, 6.6))
def soften(st, start, above=None):
    """one smooth surface of the triangles of a piece from number `start` on: where they meet, they have one normal"""
    T = out[st][start:]; N_ = {}; key = lambda p: tuple(np.round(p, 3))
    for p, uv, n in T:
        c = np.cross(p[1] - p[0], p[2] - p[0])
        for q in p: N_[key(q)] = N_.get(key(q), 0) + c
    out[st][start:] = [(p, uv, np.array([N_[key(q)] / np.linalg.norm(N_[key(q)]) for q in p])) for p, uv, n in T]
def mound(st, c, r, rings, K, rough, ch='clay', squash=1.):
    """a smooth heap. rings: (how far out, how high), from the foot to the top, which is one point; rough: how uneven it is"""
    start = len(out.get(st, [])); a0 = R.uniform(0, 6); rr = 1 + rough * (np.sin(a0 + np.arange(K) * 2 * np.pi / K * 2) * .6 + R.uniform(-.5, .5, K)); hh = R.uniform(-.5, .5, (len(rings), K)) * rough; x, y, W, H = UV[ch]
    P = [[V(*c) + V(np.cos(a) * r * q * rr[k], h + hh[i][k] * r * .35 * (0 < i < len(rings) - 1), -np.sin(a) * r * q * rr[k] * squash) for k, a in enumerate(a0 + np.arange(K) * 2 * np.pi / K)] for i, (q, h) in enumerate(rings)]
    arc = np.concatenate([np.cumsum([np.hypot((q1 - q0) * r, h1 - h0) for (q0, h0), (q1, h1) in zip(rings, rings[1:])][::-1])[::-1], [0]]); k_ = min(PX, (H / 2 - 2) / arc[0]); T = [[(x + W / 2 + np.cos(a) * d * k_, y + H / 2 - np.sin(a) * d * k_) for a in a0 + np.arange(K) * 2 * np.pi / K] for d in arc]
    for i in range(len(rings) - 1):                                            # its picture goes out from the top, with no joins
        for k in range(K):
            m = (k + 1) % K
            if i == len(rings) - 2: tri(st, [P[i][k], P[i][m], P[-1][0]], [T[i][k], T[i][m], T[-1][0]])
            else: quad(st, [P[i][k], P[i][m], P[i + 1][m], P[i + 1][k]], [T[i][k], T[i][m], T[i + 1][m], T[i + 1][k]])
    soften(st, start)
def lump(st, c, r, h): mound(st, V(*c) - V(0, .3, 0), r, [(1., 0), (.99, h * .32), (.84, h * .64), (.52, h * .92), (0, h * 1.06)], 10, .22)
PUG = dict(full=8.3, low=3.4, rim=9.8)                                          # how high the clay in the mill is (Brick_Press.lua has these too)
def pug_mill(mx, mz):
    """a tub with thick staves on a round floor of boards; the post with its knives turns in the clay, which sinks as it is used"""
    n, lo, hi = 16, 1., PUG['rim']; round_('4', V(mx, -3, mz), V(mx, lo, mz), 6.7, 6.7, n, 'plank', 'board'); ph = 0.; C = lambda k: V(np.cos(k * 2 * np.pi / n), 0, -np.sin(k * 2 * np.pi / n)); O = V(mx, 0, mz); up = V(0, 1, 0); x, y, w, h = UV['barrel']
    ro, ri = (5.0, 5.5), (4.25, 4.75); t = lambda k, v: (x + 2 + (w - 4) * k / n, y + h - 2 - (h - 4) * v)
    for k in range(n):
        a, b = C(k), C(k + 1); quad('4', [O + a * ro[0] + up * lo, O + b * ro[0] + up * lo, O + b * ro[1] + up * hi, O + a * ro[1] + up * hi], [t(k, 0), t(k + 1, 0), t(k + 1, 1), t(k, 1)], n=[a, b, b, a])
        quad('4', [O + b * ri[0] + up * lo, O + a * ri[0] + up * lo, O + a * ri[1] + up * hi, O + b * ri[1] + up * hi], [(lambda q: (q[0] + 2 + (q[2] - 4) * i / n, q[1] + q[3] * v))(UV['clay']) for i, v in ((k + 1, .95), (k, .95), (k, .05), (k + 1, .05))], n=[-b, -a, -a, -b])     # the inside, smeared with clay
        X, Y, W, H = UV['plank']; u = X + 4 + (k * 37) % 400; quad('4', [O + a * ro[1] + up * hi, O + b * ro[1] + up * hi, O + b * ri[1] + up * hi, O + a * ri[1] + up * hi], [(u, Y + 20), (u + 14, Y + 20), (u + 14, Y + 14), (u, Y + 14)])
    # where the clay comes out at the foot, onto a tray
    z = mz + 5.05; quad('4', [V(mx - 1.5, 1.5, z + .06), V(mx + 1.5, 1.5, z + .06), V(mx + 1.5, 3.9, z + .2), V(mx - 1.5, 3.9, z + .2)], patch('dark', 3, 2.4)); box('4', (mx, 1., z + 1.9), (4., .4, 4.2), side='plank'); [box('4', (mx + s * 1.9, 1.4, z + 1.9), (.35, 1.1, 4.2), side='plank') for s in (-1, 1)]; box('4', (mx, 4., z + .2), (4., .5, .7), side='plank', skip='')
    start = len(out['4']); box('4', (mx, 1.4, z + 1.3), (2.6, 1.9, 3.), side='clay', taper=.86); mound('4', (mx + .2, 1.4, z + 3.1), 1.35, [(1., 0), (1., .6), (.7, 1.2), (0, 1.45)], 8, .2)
    # what turns: the post, its knives, and the beam
    at_ = lambda r: POLE['high'] + POLE['slope'] * (SWEEP - r); Y0 = 10.4; round_('sweep', V(0, 1.3 - Y0, 0), V(0, 6.2, 0), .8, .7, 8, 'plank', 'logend'); beam('sweep', (-4., at_(-4) - Y0, 0), (20., at_(20) - Y0, 0), 2 * POLE['half'] * .8, 1.1, 'plank', True)
    for i, yy in enumerate((3., 5.2, 7.4)): d = rot('y', i * 1.1) @ V(3.9, 0, 0); beam('sweep', V(0, yy - Y0, 0) - d, V(0, yy - Y0, 0) + d, .25, .8, 'iron', True)
    mound('pug', (0, 0, 0), 4.85, [(1., .25), (.8, .1), (.55, -.15), (.3, .1), (0, .5)], 14, .07); PLACES['pug'] = (mx, PUG['full'], mz)
    PLACES['sweep'] = (mx, Y0, mz); PLACES['pugman'] = ('sweep', (SWEEP, -Y0, POLE['ahead']))
def brick_press():
    """an open shed with a moulder's bench and a lever press, a pug mill, the clay in a heap and the wet bricks set down"""
    x0, x1, z0, z1, E, SL = -60., -2., -29., 2.5, 18., .68; xs = np.linspace(x0, x1, 4); frame('1', xs, z0, z1, E, SL, '2'); y = gabled('3', x0, x1, z0, z1, E + .5, SL, 'roof'); zm = (z0 + z1) / 2; h = (z1 - z0) / 2
    boards('4', [V(x1, 0, z0 - .9), V(x0, 0, z0 - .9), V(x0, E, z0 - .9), V(x1, E, z0 - .9)], x1 - x0, E); boards('4', [V(x0 - .9, 0, z0), V(x0 - .9, 0, -5), V(x0 - .9, E, -5), V(x0 - .9, E, z0)], 24, E)       # its back, and half of one end
    for x, s in ((x0 - .9, -1), (x1 + .9, 1)): P = [V(x, E, z0), V(x, E, z1), V(x, E + SL * h, zm)]; T = patch('board', 39, 13); T = [T[0], T[1], ((T[0][0] + T[1][0]) / 2, T[2][1])]; P = P if s < 0 else [P[1], P[0], P[2]]; tri('4', P, T); tri('4', P[::-1], T[::-1])
    # in the shed: water, boards to carry the bricks on, and some that wait to go to the yard
    for x, z in ((-54, -22), (-46.5, -23.5)): round_('4', V(x, 0, z), V(x, 8.4, z), 3., 3.2, 8, 'barrel', 'dark')
    [box('4', (-32 + .4 * (i % 2), i * .7, -19), (17, .55, 5.4), rot('y', R.uniform(-.03, .03)), side='sawn' if i % 3 else 'plank') for i in range(6)]; [stack('4', (-13 + 5.4 * i, 0, -19), (5, 5.4 - 1.8 * i, 7), np.eye(3), 'wet') for i in range(2)]
    # the bench, out at the front where there is light: a mould on it, clay, a box of sand and a bowl of water, and a few just made
    b = '5'; bx, bz = -50., 9.; box(b, (bx, 6.1, bz), (17, .9, 8.4), side='plank', skip=''); [box(b, (bx + sx * 7.4, 0, bz + sz * 3.4), (1.1, 6.1, 1.1), side='plank') for sx in (-1, 1) for sz in (-1, 1)]; lump(b, (bx - 5., 7., bz - .6), 2.5, 2.2)
    for q in (-1, 1): box(b, (bx + .8, 7., bz + 1.6 + q * .75), (3., .95, .22), side='sawn'); box(b, (bx + .8 + q * 1.4, 7., bz + 1.6), (.22, .95, 1.5), side='sawn')
    box(b, (bx + 6.2, 7., bz - 1.6), (3.6, 1.5, 3.2), side='plank', top='sand'); [box(b, (bx + 4.6 + i * 1.3, 7., bz + 2.4), (1., .65, 1.9), side='onewet') for i in range(3)]
    # the press: an iron frame on a block, a plunger, and a long lever to pull down, out to the right
    px, pz = -25., 9.; box(b, (px, 0, pz), (7, 1.6, 9), side='plank', skip=''); box(b, (px, 1.6, pz), (4.6, 3.6, 6.4), side='iron', skip='', taper=.86); box(b, (px, 5.2, pz), (5., .8, 7.6), side='iron', skip='')
    for q in (-1, 1): box(b, (px, 6., pz + q * 2.9), (1.4, 8.6, .9), side='iron'); box(b, (px - 3.2, 6., pz + q * 1.3), (.8, LEVER['y'] - 5.4, .6), side='iron')
    box(b, (px, 14.6, pz), (2., 1.3, 7.4), side='iron', skip=''); round_('plunger', V(0, .7, 0), V(0, LEVER['y'] - 8.1, 0), .5, .5, 6, 'iron'); box('plunger', (0, 0, 0), (1.6, .7, 2.6), side='iron', skip=''); PLACES['plunger'] = (px, 7.9, pz); box(b, (px, 6., pz), (1.8, .7, 2.8), side='onewet')
    beam('lever', (-.6, 0, 0), (LEVER['long'], 0, 0), .9, 1., 'iron', True); round_('lever', V(LEVER['long'] - .5, 0, -2.2), V(LEVER['long'] - .5, 0, 2.2), .4, .4, 5, 'sawn', 'logend'); PLACES['lever'] = (px - 3.2, LEVER['y'], pz)
    [box(b, (px - 7.5 + (i % 2) * 1.5, .0 + (i // 4) * .65, pz - 5 + (i // 2 % 2) * 2.3), (1., .65, 1.9), side='onewet') for i in range(10)]
    # the pug mill, which mixes the clay: a tub, with a beam to walk round. The ring is wide enough for a horse, some day
    pug_mill(36., -13.)
    for i, (x, z, yy, r) in enumerate([(x - 19., z + 15., yy, r_) for x, z, yy, r_ in ((27, 8, 0, 4.4), (33.4, 5.6, 0, 4.6), (39.6, 8.4, 0, 4.2), (30.4, 12.2, 0, 4.), (36.6, 12.4, 0, 4.1), (42.4, 12.6, 0, 3.), (30.6, 8.2, 2.7, 3.8), (36.4, 8.4, 2.8, 3.9), (33.6, 11., 3.1, 3.3), (33.8, 8.6, 5.6, 2.9))]): lump('clay%d' % (i + 1), (x, yy, z), r, r * .92)
    box('4', (46, -3, 25.6), (30, 3 + FLOOR, 11.4), side='plank', skip='b')
    for i in range(20): stock(('formed',), i + 1, (34.2 + (i % 5) * 5.9, FLOOR + (i // 10) * 3.1, 22.8 + ((i // 5) % 2) * 5.6), (5.4, 3., 4.6))
    PLACES.update(moulder=(bx - .2, 0, bz - 5.6), presser=(px - 3.2 + LEVER['long'] - .5 + LEVER['stand'], 0, pz))
def holes(st, xs, zf, y, w, h, ch, lean=0., d=.18):
    for x in xs:
        for s in (1, -1): P = [V(x - s * w / 2, y, s * (zf + d)), V(x + s * w / 2, y, s * (zf + d)), V(x + s * w / 2, y + h, s * (zf + d - lean * h)), V(x - s * w / 2, y + h, s * (zf + d - lean * h))]; X, Y, W, H = UV[ch]; quad(st, P, [(X + 1, Y + H - 1), (X + W - 1, Y + H - 1), (X + W - 1, Y + 1), (X + 1, Y + 1)])
def clamp():
    """the bricks themselves, set up over fire-holes between hurdles that keep the wind off; daubed with clay and earth while it burns"""
    cz = -5.; floor('1', (0, cz), 48, 33); n = '1'
    def hurdle(x, z, a):
        M = rot('y', a); box(n, (x, .8, z), (19, 13, .7), M, side='hurdle', skip=''); [box(n, V(x, -.5, z) + M @ V(q, 0, 0), (.9, 16, .9), M, side='bark') for q in (-8.6, 0, 8.6)]; beam(n, V(x, 11, z) + M @ V(4, 0, 0), V(x, 0, z) + M @ V(4, 0, -5 if z < 0 else -5), .7)
    for x, a in ((-20, .05), (0, -.03), (20, .04)): hurdle(x, -26.6, a)
    hurdle(-29.2, -14, np.pi / 2 + .06)
    k = 0
    for t in range(2):
        q = (1., .91)[t]
        for r in (1, -1):
            for i in range(5): k += 1; stock(('dried', 'red'), k, ((i - 2) * 9.1 * q, FLOOR + t * 7.8, cz + r * 7.6 * q), (9.0 * q, 7.7, 15. * q))
    b = 'burning'; P = lambda x, y, z: V(x, y, cz + z)
    def tier(A0, B0, y0, A1, B1, y1, ch, end, top, k=1.):
        """four leaning sides and a top; k: how much of the height of their pictures the sides have"""
        def side(p, q, c): x, y, w, h = UV[c]; f = (np.linalg.norm(p[1] - p[0]) - np.linalg.norm(q[1] - q[0])) / np.linalg.norm(p[1] - p[0]) / 2 * w; quad(b, [*p, q[1], q[0]], [(x + 1, y + k * h - 1), (x + w - 1, y + k * h - 1), (x + w - 1 - f, y + 1), (x + 1 + f, y + 1)])
        c = lambda A, B, y: [P(-A, y, B), P(A, y, B), P(A, y, -B), P(-A, y, -B)]; lo, hi = c(A0, B0, y0), c(A1, B1, y1)
        for n, m, t in ((0, 1, ch), (1, 2, end), (2, 3, ch), (3, 0, end)): side((lo[n], lo[m]), (hi[n], hi[m]), t)
        X, Y, W, H = UV['cap']; t = lambda p: (X + W / 2 + p[0] / 23 * (W / 2 - 2), Y + H / 2 + (p[2] - cz) / 16 * (H / 2 - 2)); m = P(1.5, y1 + top, -.5)
        for n in range(4): tri(b, [hi[n], hi[(n + 1) % 4], m], [t(hi[n]), t(hi[(n + 1) % 4]), t(m)])
    tier(25.4, 17.9, 0, 22.4, 15.2, 13.4, 'casing', 'casend', 0); tier(20.6, 13.2, 13.4, 19.2, 11.8, 17.2, 'casend', 'casend', 1.1, .34)
    for x, y, z, a in ((-15, 17.3, 6, .3), (-4, 17.7, -7, 1.2), (13, 17.4, 5, .1), (16, 17.2, -6, 1.5), (-9, 17.8, -2, .2), (7, 17.9, 2, 1.), (-21.3, 13.4, 9, 1.5), (-12, 13.4, 14.3, .1), (4, 13.4, 14.1, -.1), (10.5, 13.4, 14.3, .2), (21.5, 13.4, -3, 1.6), (21.4, 13.4, 8, 1.4)): box(b, (x, y, cz + z), (1.9, .65, .95), rot('y', a), side='onered')
    faggots([(x, y * 2.35, 23.4 + z * 2.6) for y in range(3) for x in (-14.5, -3.8) for z in (0, 1)], 0.); [log('1', (x, -.5, 28.), (x, 8.6, 27.7), .45, .36) for x in (-17.5, -11.5, -6.8, -.8)]
    pile([(12.4 + x * 5.3, y * 3.1, 18.4 + z * 4.8) for y in range(2) for z in range(2) for x in range(3)][:10])
    beam('1', (-22.4, .4, 21), (-22., 13.4, 12.8), .5, .5, 'sawn'); box('1', (-22.4, 0, 21.4), (2.2, 3.4, .35), rot('x', -.5), side='iron', skip='')                    # a spade
    for i, (x, z) in enumerate(((-11, 0), (0, 3), (11, -2), (3, -6))): PLACES['smoke%d' % (i + 1)] = (x, 18.4, cz + z)
def kiln():
    """a Scotch kiln: four thick walls and no roof, fire-holes along both sides, and a way in at each end, bricked up while it burns"""
    cx, HX, HZ, H, T_, l = -9., 36., 22., 30., 6., .075; o = lambda x, z, y: V(cx + x - np.sign(x) * l * y, y, z - np.sign(z) * l * y); u0, v0, w, h = UV['kbrick']
    side = {'f': ((-HX, HZ), (HX, HZ)), 'r': ((HX, HZ), (HX, -HZ)), 'k': ((HX, -HZ), (-HX, -HZ)), 'l': ((-HX, -HZ), (-HX, HZ))}
    for n, y0, y1 in (('1', 0, 9.6), ('2', 9.6, 20), ('3', 20, H)):
        for (ax, az), (bx, bz) in side.values():
            L = np.hypot(bx - ax, bz - az); off = 2 if L > 50 else 40 + R.uniform(0, 200); t = lambda u, y: (u0 + off + u * PX, v0 + h - 2 - y * 7.2); quad(n, [o(ax, az, y0), o(bx, bz, y0), o(bx, bz, y1), o(ax, az, y1)], [t(0, y0), t(L, y0), t(L, y1), t(0, y1)])
            i = lambda x, z, y: V(cx + x - np.sign(x) * (T_ + 2), y, z - np.sign(z) * (T_ + 2)); M = 3 if L > 50 else 2
            for m in range(M): p, q = [np.array([ax, az]) + (np.array([bx, bz]) - (ax, az)) * f for f in (m / M, (m + 1) / M)]; ins = lambda r, y: V(cx + np.clip(r[0], -HX + T_ + 2, HX - T_ - 2), y, np.clip(r[1], -HZ + T_ + 2, HZ - T_ - 2)); quad(n, [ins(q, y0), ins(p, y0), ins(p, y1), ins(q, y1)], patch('soot', L / M, y1 - y0))
            c = [o(ax, az, y1), o(bx, bz, y1), i(bx, bz, y1), i(ax, az, y1)]; quad(n, c, patch('kbrick' if n != '3' else 'stone', L, 6)) if n != '3' else None
    g = np.linspace(cx - HX + 1.4, cx + HX - 1.4, 6)
    for z in (-1, 1): [beam('3', (a + .12, H + .5, z * (HZ - 5)), (b - .12, H + .5 + R.uniform(-.1, .1), z * (HZ - 5)), 8.2, 1.4, 'stone', True) for a, b in zip(g, g[1:])]                 # flags along the top
    for x in (-1, 1): beam('3', (cx + x * (HX - 5), H + .5, -HZ + 9), (cx + x * (HX - 5), H + .5, HZ - 9), 8.2, 1.4, 'stone', True)
    floor('1', (cx, 0), 56, 28); box('1', (cx, -4, 0), (2 * HX, 4.02, 2 * HZ), side='kbrick', skip='bt'); xs = cx + np.linspace(-27, 27, 7); holes('1', xs, HZ - .05, .2, 5.6, 6.2, 'arch', l); holes('fire', xs, HZ - .05, .2, 5.6, 6.2, 'fire', l, .3)
    X, Y, W, Hc = UV['wicket']; f = cx - HX - .2; q = lambda y, z: V(f + l * y, y, z); tt = [(X + 1, Y + Hc - 1), (X + W - 1, Y + Hc - 1), (X + W - 1, Y + 1), (X + 1, Y + 1)]; quad('4', [q(0, -5.6), q(0, 5.6), q(17.4, 5.6), q(17.4, -5.6)], tt); f2 = cx + HX + .2; q = lambda y, z: V(f2 - l * y, y, z); quad('4', [q(13.4, 5.), q(13.4, -5.), q(28.6, -5.), q(28.6, 5.)], tt)
    for x in cx + V(-31.5, -13.5, 13.5, 31.5):                                     # balks and rods, that stop the walls from spreading
        for s in (-1, 1): beam('4', (x, 0, s * (HZ + 1.2)), (x, H + 3.4, s * (HZ + 1.2 - l * H)), 1.8, 1.8, 'plank', True)
        beam('4', (x, H + 2.6, -HZ + 1), (x, H + 2.6, HZ - 1), .5, .5, 'iron')
    for z in (-1.9, 1.9): beam('4', (39.4, 0, 9.4 + z), (cx + HX - 1.6, 32.6, 9.4 + z), .8, .8, 'sawn')                               # a ladder
    for k in range(9): r = (k + .7) / 9.4; p = V(39.4, 0, 9.4) * (1 - r) + V(cx + HX - 1.6, 32.6, 9.4) * r; beam('4', p - V(0, 0, 1.9), p + V(0, 0, 1.9), .5, .5, 'sawn')
    k = 0
    for t in range(4):
        for r in (1, -1):
            for i in range(5): k += 1; stock(('dried', 'red'), k, (cx + (i - 2) * 10.8, FLOOR + t * 6.2, r * 6.7), (10.6, 6.1, 13.2))
    box('burning', (cx, 27.1, 0), (58, 1.2, 30), side='soot', top='kcap')
    for q in range(len(out['burning'])):
        p, uv, n = out['burning'][q]
        if n[0][1] > .99: X, Y, W, Hc = UV['kcap']; out['burning'][q] = (p, np.stack([X + 1 + (p[:, 0] - cx + 29) / 58 * (W - 2), Y + 1 + (p[:, 2] + 15) / 30 * (Hc - 2)], 1), n)
    pile([(34.6 + x * 5.3, y * 3.1, 16.6 + z * 4.8) for y in range(3) for z in range(3) for x in range(2)])
    faggots([(35.6 + x * 2.6, y * 2.35, z) for y in range(4) for z in (-21.5, -10.8) for x in (0, 1)], np.pi / 2); [log('4', (40.6, -.5, z), (40.4, 10.6, z), .45, .36) for z in (-24.4, -18.4, -13.8, -7.8)]
    for i, (x, z) in enumerate(((-18, 3), (-4, -4), (8, 5), (20, -3))): PLACES['smoke%d' % (i + 1)] = (cx + x, 31., z)

def weld(L_):
    v, i, seen = [], [], {}
    for p, uv, n in L_:
        for k in range(3):
            key = (*np.round(p[k], 3), *np.round(n[k], 3), *np.round(np.asarray(uv[k]) / SIZE, 6))
            if key not in seen: seen[key] = len(v); v.append(key)
            i.append(seen[key])
    return np.array(v, '<f4').reshape(-1, 8), np.array(i, '<i4')
def unmirror():
    for T in out.values():
        for i, (p, uv, m) in enumerate(T):
            uv = np.asarray(uv, float); a, b = uv[1] - uv[0], uv[2] - uv[0]; area = a[1] * b[0] - a[0] * b[1]
            if abs(area) < 1e-6 or area * (np.cross(p[1] - p[0], p[2] - p[0]) @ np.sum(m, 0)) > 0: continue
            k = [k for k, (x, y, w, h) in UV.items() if x - 1 <= uv[:, 0].min() and uv[:, 0].max() <= x + w + 1 and y - 1 <= uv[:, 1].min() and uv[:, 1].max() <= y + h + 1]; assert k, uv; k = min(k, key=lambda k: UV[k][2] * UV[k][3]); x, y, w, h = UV[k]; T[i] = (p, np.stack([2 * x + w - uv[:, 0], uv[:, 1]], 1), m)
if __name__ == '__main__':
    picture(); none = (np.zeros((0, 8), '<f4'), np.zeros(0, '<i4'))
    for name, make, head in (('brick_press', brick_press, (74., 34., 0., 14., 0.)), ('drying_yard', drying_yard, (58., 28., 0., 12., 0.)), ('brick_clamp', clamp, (44., 24., 0., 10., 0.)), ('brick_kiln', kiln, (58., 36., 0., 16., 0.))):
        out.clear(); PLACES = {}; make(); unmirror(); key = lambda n: (n.rstrip('0123456789'), int('0' + n[len(n.rstrip('0123456789')):]))
        on = {}; [on.setdefault(PLACES[n][0], []).append((n, none, PLACES.pop(n)[1])) for n in [*PLACES] if isinstance(PLACES[n][0], str)]; kids = [(n, weld(out[n]), PLACES.pop(n, (0., 0., 0.)), on.get(n, [])) for n in sorted(out, key=key)] + [(n, none, p) for n, p in PLACES.items()]; write(ART_OBJ + name + '.s3o', (N + '.png', N + '2.png'), none, kids, head)
        c = {}; [c.__setitem__(n.rstrip('0123456789') or 'stages', c.get(n.rstrip('0123456789') or 'stages', 0) + len(g[1]) // 3) for n, g, *_ in kids]; print(name, c, 'in all', sum(c.values()))
