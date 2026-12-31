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
          wet=(816, 0, 100, 88), wettop=(920, 0, 100, 88), dry=(816, 94, 100, 88), drytop=(920, 94, 100, 88), red=(874, 188, 72, 88), redtop=(950, 188, 72, 88), arch=(874, 284, 60, 60), fire=(942, 284, 60, 60),
          clay=(568, 336, 200, 90), daub=(776, 352, 246, 130), earth=(528, 434, 240, 90), hurdle=(528, 532, 240, 100), stone=(776, 490, 246, 50), barrel=(776, 548, 246, 70), iron=(776, 626, 246, 26), dark=(528, 640, 60, 40), logend=(596, 640, 64, 64), sand=(668, 640, 90, 60))
exec(open(ART_DIR + 'artlib/shapes.py').read())

# ---- the picture
S = 3
def laid(w, h, course, long, pal, mortar, gap=1.1, header=.33, wobble=.8, shut=1.):
    """bricks, w x h pixels: courses of `course` pixels, some of them end on"""
    W, H_ = w * S, h * S; c = np.empty((H_, W, 3), np.float32); c[:] = mortar; H = np.zeros((H_, W), np.float32); y = float(H_); k = 0
    while y > 0:
        ch = course * S; end = header >= 1 or header > 0 and k % max(int(round(1 / header)), 1) == 1; l = long * S * (.5 if end else 1); x = -l * (k % 2) * .5 - paint.rng.uniform(0, 2)
        while x < W: paint.draw(c, H, x + gap * S / 2, y - ch + gap * S / 2, x + l - gap * S / 2, y - gap * S / 2, np.float32(pal[paint.rng.integers(len(pal))]) * paint.rng.uniform(.9, 1.08), wobble, .7); x += l
        y -= ch; k += 1
    return relief(grain(c, .06), H, .10)
def picture():
    paint.rng = rng = np.random.default_rng(1850); img = np.empty((A, A, 3), np.float32); img[:] = (104, 94, 78); size = lambda k: (UV[k][2] * S, UV[k][3] * S); put = lambda k, c: paint.put(img, c, *UV[k])
    old = np.asarray(Image.open(GAME_TEX + 'timber_works.png').convert('RGB')).astype(np.float32); take = lambda k, x, y: img.__setitem__(np.s_[UV[k][1]:UV[k][1] + UV[k][3], UV[k][0]:UV[k][0] + UV[k][2]], old[y:y + UV[k][3], x:x + UV[k][2]])
    from paint import roof; put('roof', roof(UV['roof'][2] / 56, UV['roof'][3] / 56)); take('rafter', 100, 430); take('board', 10, 290); take('plank', 504, 422); take('sawn', 510, 488); take('bark', 510, 560); img[640:704, 596:660] = cv2.resize(old[546:636, 842:932], (64, 64), interpolation=cv2.INTER_AREA)
    RED = [(168, 86, 60), (152, 76, 54), (180, 98, 66), (142, 72, 56), (174, 90, 58), (128, 70, 60)]; WET = [(116, 94, 74), (106, 86, 68), (122, 100, 80)]; DRY = [(186, 160, 126), (174, 150, 118), (196, 170, 136), (180, 152, 116)]
    def under(k, c, top=.45, foot=.25):                                          # soot from above, damp from below
        h, w = c.shape[:2]; Y = (np.arange(h) / h)[:, None]; n = noise(h, w, 30, 60); c = c * (1 - top * smooth(1 - Y + .12 * n, .45, 1.))[..., None]; m = (foot * smooth(Y + .08 * n, .82, 1.))[..., None]; put(k, c * (1 - m) + np.float32((92, 96, 62)) * m)
    w, h, = UV['kbrick'][2:]; under('kbrick', laid(w, h, 6.2, 18, RED + [(112, 62, 54)], (134, 118, 98)) * (1 - .16 * np.clip(noise(h * S, w * S, 40), -.5, 2))[..., None]); w, h = UV['soot'][2:]; put('soot', laid(w, h, 6.2, 18, RED, (60, 50, 44)) * .38)
    for k, pal, gap in (('wet', WET, (40, 32, 26)), ('dry', DRY, (62, 50, 38)), ('red', RED, (58, 34, 26))):
        w, h = UV[k][2:]; put(k, laid(w, h, 9.6, 12.5, pal, gap, 1.9, 0, 1.)); w, h = UV[k + 'top'][2:]; put(k + 'top', laid(w, h, 12, 25, pal, gap, 1.9, 0, 1.))
    def lumps(k, col, a, b, crack=0.):
        w, h = size(k); H = .6 * noise(h, w, a * S) + .35 * noise(h, w, b * S); c = np.empty((h, w, 3), np.float32); c[:] = col; c *= (1 + .10 * noise(h, w, 22 * S))[..., None]
        if crack: v = np.min([np.abs(noise(h, w, s * S)) for s in (9, 6)], 0); c *= (1 - crack * np.exp(-(v / .035) ** 2))[..., None]
        put(k, relief(grain(c, .07), H, .42))
    lumps('clay', (128, 102, 78), 5, 2); lumps('daub', (158, 128, 96), 7, 2.5, .5); lumps('earth', (96, 82, 58), 4, 1.6); lumps('sand', (196, 170, 124), 6, 1.)
    x, y, w, h = UV['daub']; Y, X = np.mgrid[0:h, 0:w].astype(np.float32); n = noise(h, w, 9); m = np.clip(.62 * smooth(1 - Y / h + .16 * n, .62, 1.05) + .3 * np.clip(n - .8, 0, 1), 0, .8)[..., None]; img[y:y + h, x:x + w] = img[y:y + h, x:x + w] * (1 - m) + np.float32((56, 46, 40)) * m       # scorched at the top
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
    Image.fromarray(np.dstack([img.clip(0, 255), np.zeros((A, A))]).round().astype(np.uint8), 'RGBA').save(ART_TEX + N + '.png'); t2 = np.zeros((A, A, 4), np.uint8); t2[..., 3] = 255; x, y, w, h = UV['fire']; Y, X = np.mgrid[0:h, 0:w].astype(np.float32) / np.float32([h, w])[:, None, None]; q = np.where(Y > .5, np.abs(X - .5), np.hypot(X - .5, (Y - .5) * .9)); t2[y:y + h, x:x + w, 0] = np.where(q < .30, 255, 40 * (q < .45))
    Image.fromarray(t2, 'RGBA').save(ART_TEX + N + '2.png'); K = dict(roof=(1.6, 218, 0, 'soft'), kbrick=(1.2, 226, 0), iron=(.5, 130, 150), clay=(1.2, 170, 0), wet=(1.2, 170, 0), wettop=(1.2, 170, 0), fire=(.3, 235, 0), dark=(.1, 240, 0)); material.make(N, [(*UV[k], *K.get(k, (1., 230, 0))) for k in UV], glass=False)

# ---- parts they share
def stock(name, i, c, size, M=np.eye(3)):
    """place i for bricks, in three colours, and one or two lying on top"""
    L, H, W = size; j = rot('y', R.uniform(-.035, .035)); s = R.uniform(-.32, .32) * L, R.uniform(-.2, .2) * W, R.uniform(-.5, .5)
    for n, ch in (('formed', 'wet'), ('dried', 'dry'), ('red', 'red')):
        if n not in name: continue
        box('%s%d' % (n, i), c, (L * .96, H, W * .94), M @ j, side=ch, top=ch + 'top', s=2.2)
        box('%s%d' % (n, i), V(*c) + M @ V(s[0], H, s[1]), (1.9, .62, .95), M @ rot('y', s[2]), side=ch, top=ch + 'top', s=1.5)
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
            y = .7 + t * 5.5; box('4', (0, y - .5, r * 12.2), (84, .5, 8.4), side='plank', skip='')
            if t: [box('4', (x, 0, r * (12.2 + q * 3.6)), (.8, y - .5, .8), side='plank') for x in np.linspace(-41.5, 41.5, 7) for q in (-1, 1)]
            for i in range(10): k += 1; stock(('formed', 'dried'), k, (-37.4 + i * 8.3, y, r * 12.2), (7.4, 3.9, 6.6))
def lump(st, c, r, h):
    K = 7; a0 = R.uniform(0, 6); rr = R.uniform(.82, 1.16, K); e = lambda k, q, y: V(*c) + V(np.cos(a0 + k * 2 * np.pi / K) * r * rr[k % K] * q, y, -np.sin(a0 + k * 2 * np.pi / K) * r * rr[k % K] * q)
    for (q0, y0), (q1, y1) in zip([(1, 0), (.86, h * .55)], [(.86, h * .55), (.42, h)]):
        for k in range(K): quad(st, [e(k, q0, y0), e(k + 1, q0, y0), e(k + 1, q1, y1), e(k, q1, y1)], patch('clay', r, h * .6))
    for k in range(1, K - 1): tri(st, [e(0, .42, h), e(k, .42, h), e(k + 1, .42, h)], patch('clay', r, r)[:3])
def brick_press():
    """an open shed with a moulder's bench and a lever press, a pug mill, the clay in a heap and the wet bricks set down"""
    x0, x1, z0, z1, E, SL = -45., 13., -24., 15., 18.4, .66; xs = np.linspace(x0, x1, 4); frame('1', xs, z0, z1, E, SL, '2'); y = gabled('3', x0, x1, z0, z1, E + .5, SL, 'roof'); zm = (z0 + z1) / 2; h = (z1 - z0) / 2
    boards('4', [V(x1, 0, z0 - .9), V(x0, 0, z0 - .9), V(x0, E, z0 - .9), V(x1, E, z0 - .9)], x1 - x0, E); boards('4', [V(x0 - .9, 0, z0), V(x0 - .9, 0, 0), V(x0 - .9, E, 0), V(x0 - .9, E, z0)], 24, E)       # its back, and half of one end
    for x, s in ((x0 - .9, -1), (x1 + .9, 1)): P = [V(x, E, z0), V(x, E, z1), V(x, E + SL * h, zm)]; T = patch('board', 39, 13); T = [T[0], T[1], ((T[0][0] + T[1][0]) / 2, T[2][1])]; P = P if s < 0 else [P[1], P[0], P[2]]; tri('4', P, T); tri('4', P[::-1], T[::-1])
    # the bench: a mould on it, clay, a box of sand and a bowl of water, and a few just made
    b = '5'; bx, bz = -30., 2.; box(b, (bx, 6.1, bz), (17, .9, 8.4), side='plank', skip=''); [box(b, (bx + sx * 7.4, 0, bz + sz * 3.4), (1.1, 6.1, 1.1), side='plank') for sx in (-1, 1) for sz in (-1, 1)]; lump(b, (bx - 5., 7., bz - .6), 2.5, 2.2)
    for q in (-1, 1): box(b, (bx + .8, 7., bz + 1.6 + q * .75), (3., .95, .22), side='sawn'); box(b, (bx + .8 + q * 1.4, 7., bz + 1.6), (.22, .95, 1.5), side='sawn')
    box(b, (bx + 6.2, 7., bz - 1.6), (3.6, 1.5, 3.2), side='plank', top='sand'); [box(b, (bx + 4.6 + i * 1.3, 7., bz + 2.4), (1., .65, 1.9), side='wet', top='wettop', s=1.5) for i in range(3)]
    # the press: an iron frame on a block, a plunger, and a long lever to pull down
    px, pz = -4., -2.; box(b, (px, 0, pz), (9, 1.6, 7), side='plank', skip=''); box(b, (px, 1.6, pz), (6.4, 4.2, 4.6), side='iron', skip='', taper=.86); box(b, (px, 5.8, pz), (7.6, .8, 5.), side='iron', skip=''); box(b, (px, 6.6, pz + .2), (2.8, 1., 1.7), side='wet', top='wettop', s=1.5)
    for q in (-1, 1): box(b, (px + q * 2.9, 6.6, pz), (.9, 8.4, 1.4), side='iron')
    box(b, (px, 14.6, pz), (7.4, 1.5, 2.), side='iron', skip=''); round_(b, V(px, 7.8, pz), V(px, 14.8, pz), .55, .55, 6, 'iron'); box(b, (px, 7.7, pz), (2.6, .7, 1.6), side='iron', skip='')
    beam('lever', (0, 0, -2.4), (0, 1.8, 13.4), .9, .9, 'iron', True); round_('lever', V(-1.8, 1.75, 13.), V(1.8, 1.75, 13.), .4, .4, 5, 'sawn', 'logend'); PLACES['lever'] = (px, 16.3, pz)
    # the pug mill, which mixes the clay: a tub, with a beam to walk round
    mx, mz = 33., -14.; round_('4', V(mx, 0, mz), V(mx, 1.2, mz), 6.6, 6.2, 9, 'dark'); round_('4', V(mx, 1.2, mz), V(mx, 12.4, mz), 5.0, 5.5, 10, 'barrel'); K = 10
    for k in range(1, K - 1): tri('4', [V(mx + 5.1 * np.cos(q * 2 * np.pi / K), 11.4, mz - 5.1 * np.sin(q * 2 * np.pi / K)) for q in (0, k, k + 1)], patch('clay', 8, 8)[:3])
    box('4', (mx, 1.2, mz + 5.2), (3.4, 2.4, 1.6), side='plank', top='clay', skip=''); round_('sweep', V(0, -2.4, 0), V(0, 5.8, 0), .8, .7, 6, 'plank', 'logend'); beam('sweep', (-4., 4.6, 0), (13.6, 3.2, 0), 1.1, 1.2, 'plank', True); PLACES['sweep'] = (mx, 12., mz)
    for i, (x, z, yy, r) in enumerate([(27, 8, 0, 4.4), (33.4, 5.6, 0, 4.6), (39.6, 8.4, 0, 4.2), (30.4, 12.2, 0, 4.), (36.6, 12.4, 0, 4.1), (42.4, 12.6, 0, 3.), (30.6, 8.2, 2.7, 3.8), (36.4, 8.4, 2.8, 3.9), (33.6, 11., 3.1, 3.3), (33.8, 8.6, 5.6, 2.9)]): lump('clay%d' % (i + 1), (x, yy, z), r, r * .92)
    box('4', (32, 0, 24.6), (30, .5, 11.4), side='plank', skip='b')
    for i in range(20): stock(('formed',), i + 1, (20.2 + (i % 5) * 5.9, .5 + (i // 10) * 3.1, 21.8 + ((i // 5) % 2) * 5.6), (5.4, 3., 4.6))
    PLACES.update(moulder=(bx, 0, bz + 7.), presser=(px, 0, pz + 15.))
def holes(st, xs, zf, y, w, h, ch, lean=0., d=.18):
    for x in xs:
        for s in (1, -1): P = [V(x - s * w / 2, y, s * (zf + d)), V(x + s * w / 2, y, s * (zf + d)), V(x + s * w / 2, y + h, s * (zf + d - lean * h)), V(x - s * w / 2, y + h, s * (zf + d - lean * h))]; X, Y, W, H = UV[ch]; quad(st, P, [(X + 1, Y + H - 1), (X + W - 1, Y + H - 1), (X + W - 1, Y + 1), (X + 1, Y + 1)])
def clamp():
    """the bricks themselves, set up over fire-holes between hurdles that keep the wind off; daubed with clay and earth while it burns"""
    cz = -5.; box('1', (0, 0, cz), (48, .7, 33), side='red', top='redtop', s=1.6); n = '1'
    def hurdle(x, z, a):
        M = rot('y', a); box(n, (x, .8, z), (19, 13, .7), M, side='hurdle', skip=''); [box(n, V(x, -.5, z) + M @ V(q, 0, 0), (.9, 16, .9), M, side='bark') for q in (-8.6, 0, 8.6)]; beam(n, V(x, 11, z) + M @ V(4, 0, 0), V(x, 0, z) + M @ V(4, 0, -5 if z < 0 else -5), .7)
    for x, a in ((-20, .05), (0, -.03), (20, .04)): hurdle(x, -26.6, a)
    hurdle(-29.2, -14, np.pi / 2 + .06)
    k = 0
    for t in range(2):
        q = (1., .91)[t]
        for r in (1, -1):
            for i in range(5): k += 1; stock(('dried', 'red'), k, ((i - 2) * 9.1 * q, .7 + t * 8.2, cz + r * 7.6 * q), (9.0 * q, 8.1, 15. * q))
    b = 'burning'; P = lambda x, y, z: V(x, y, cz + z)
    for (y0, a0, b0), (y1, a1, b1) in (((0, 25.6, 18.2), (17.6, 22., 14.8)), ((17.6, 22., 14.8), (20.4, 17., 10.4))):
        for F, w in (([P(-a0, y0, b0), P(a0, y0, b0), P(a1, y1, b1), P(-a1, y1, b1)], 2 * a0), ([P(a0, y0, -b0), P(-a0, y0, -b0), P(-a1, y1, -b1), P(a1, y1, -b1)], 2 * a0), ([P(a0, y0, b0), P(a0, y0, -b0), P(a1, y1, -b1), P(a1, y1, b1)], 2 * b0), ([P(-a0, y0, -b0), P(-a0, y0, b0), P(-a1, y1, b1), P(-a1, y1, -b1)], 2 * b0)):
            T = patch('daub' if y0 == 0 else 'earth', w, np.hypot(y1 - y0, 4)); c = (1 - np.linalg.norm(F[2] - F[3]) / w) / 2 * (T[1][0] - T[0][0]); quad(b, F, [T[0], T[1], (T[2][0] - c, T[2][1]), (T[3][0] + c, T[3][1])])
    quad(b, [P(-17, 20.4, 10.4), P(17, 20.4, 10.4), P(17, 20.4, -10.4), P(-17, 20.4, -10.4)], patch('earth', 34, 13))
    for x in (-18, -9, 0, 9, 18):
        for s in (1, -1): X, Y, W, H = UV['fire']; l = (18.2 - 14.8) / 17.6; e = [P(x - s * 2.5, .3, s * 18.4), P(x + s * 2.5, .3, s * 18.4), P(x + s * 2.5, 5.3, s * (18.4 - 5 * l)), P(x - s * 2.5, 5.3, s * (18.4 - 5 * l))]; quad('fire', e, [(X + 1, Y + H - 1), (X + W - 1, Y + H - 1), (X + W - 1, Y + 1), (X + 1, Y + 1)])
    faggots([(x, y * 2.35, 23.4 + z * 2.6) for y in range(3) for x in (-14.5, -3.8) for z in (0, 1)], 0.); [log('1', (x, -.5, 28.), (x, 8.6, 27.7), .45, .36) for x in (-17.5, -11.5, -6.8, -.8)]
    beam('1', (12, .4, 24), (12.6, 13.4, 15.4), .5, .5, 'sawn'); box('1', (12, 0, 24.4), (2.2, 3.4, .35), rot('x', -.5), side='iron', skip='')                    # a spade
    for i, (x, z) in enumerate(((-11, 0), (0, 3), (11, -2), (3, -6))): PLACES['smoke%d' % (i + 1)] = (x, 21., cz + z)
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
    box('1', (cx, 0, 0), (56, .8, 28), side='soot', top='soot'); xs = cx + np.linspace(-27, 27, 7); holes('1', xs, HZ - .05, .2, 5.6, 6.2, 'arch', l); holes('fire', xs, HZ - .05, .2, 5.6, 6.2, 'fire', l, .3)
    X, Y, W, Hc = UV['wicket']; f = cx - HX - .2; q = lambda y, z: V(f + l * y, y, z); tt = [(X + 1, Y + Hc - 1), (X + W - 1, Y + Hc - 1), (X + W - 1, Y + 1), (X + 1, Y + 1)]; quad('4', [q(0, -5.6), q(0, 5.6), q(17.4, 5.6), q(17.4, -5.6)], tt); f2 = cx + HX + .2; q = lambda y, z: V(f2 - l * y, y, z); quad('4', [q(13.4, 5.), q(13.4, -5.), q(28.6, -5.), q(28.6, 5.)], tt)
    for x in cx + V(-31.5, -13.5, 13.5, 31.5):                                     # balks and rods, that stop the walls from spreading
        for s in (-1, 1): beam('4', (x, 0, s * (HZ + 1.2)), (x, H + 3.4, s * (HZ + 1.2 - l * H)), 1.8, 1.8, 'plank', True)
        beam('4', (x, H + 2.6, -HZ + 1), (x, H + 2.6, HZ - 1), .5, .5, 'iron')
    for z in (-1.9, 1.9): beam('4', (39.4, 0, 9.4 + z), (cx + HX - 1.6, 32.6, 9.4 + z), .8, .8, 'sawn')                               # a ladder
    for k in range(9): r = (k + .7) / 9.4; p = V(39.4, 0, 9.4) * (1 - r) + V(cx + HX - 1.6, 32.6, 9.4) * r; beam('4', p - V(0, 0, 1.9), p + V(0, 0, 1.9), .5, .5, 'sawn')
    k = 0
    for t in range(4):
        for r in (1, -1):
            for i in range(5): k += 1; stock(('dried', 'red'), k, (cx + (i - 2) * 10.8, .8 + t * 6.3, r * 6.7), (10.6, 6.2, 13.2))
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
    for name, make, head in (('brick_press', brick_press, (60., 34., 0., 14., 0.)), ('drying_yard', drying_yard, (58., 28., 0., 12., 0.)), ('brick_clamp', clamp, (44., 24., 0., 10., 0.)), ('brick_kiln', kiln, (58., 36., 0., 16., 0.))):
        out.clear(); PLACES = {}; make(); unmirror(); key = lambda n: (n.rstrip('0123456789'), int('0' + n[len(n.rstrip('0123456789')):]))
        kids = [(n, weld(out[n]), PLACES.pop(n, (0., 0., 0.))) for n in sorted(out, key=key)] + [(n, none, p) for n, p in PLACES.items()]; write(ART_OBJ + name + '.s3o', (N + '.png', N + '2.png'), none, kids, head)
        c = {}; [c.__setitem__(n.rstrip('0123456789') or 'stages', c.get(n.rstrip('0123456789') or 'stages', 0) + len(g[1]) // 3) for n, g, _ in kids]; print(name, c, 'in all', sum(c.values()))
