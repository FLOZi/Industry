"""The quarry: quarry.s3o, and the crane that could be a part of it, quarry_crane.s3o. They share quarry_works.png. python3 quarry/build.py
What is in store is seen, a piece for each stone: stone1.. to stone40. The crane's slew turns on its mast, and hoist is the rope with what hangs from it."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../town', '../windmill', '../folk', '../artlib')]
import numpy as np, cv2
from PIL import Image
from paths import *
import paint, material
from paint import noise, smooth, relief, grain
from subdivide import write
A = 1024; SIZE = 1024.; PX = 7.; R = np.random.default_rng(1851); V = lambda *a: np.array(a, float); out = {}; N = 'quarry_works'; PLACES = {}
UV = dict(dry=(0, 0, 560, 180), flags=(0, 188, 560, 210), board=(0, 406, 520, 110), plank=(0, 524, 520, 56), sawn=(0, 588, 300, 40), bark=(308, 588, 212, 56), rock=(568, 0, 220, 130), waste=(568, 138, 220, 130), rafter=(568, 276, 220, 150), cope=(796, 0, 226, 50),
          iron=(796, 58, 226, 26), rope=(796, 92, 226, 18), dark=(796, 118, 60, 40), logend=(864, 118, 64, 64), grind=(936, 118, 86, 86), ash=(796, 212, 226, 40), spoil=(568, 440, 290, 290))
exec(open(ART_DIR + 'artlib/shapes.py').read())
S = 3; GRIT = [(146, 130, 100), (132, 118, 94), (152, 136, 106), (120, 108, 88), (138, 124, 102), (128, 110, 84), (110, 104, 92)]
def courses(w, h, tall, long, gap=(34, 30, 26), dip=.2, wob=4., black=.35):
    """stones in courses, tall and long: from, to, in elmos"""
    rs = paint.rng; W, H = w * S, h * S; E = PX * S; c = np.empty((H, W, 3), np.float32); c[:] = gap; Hh = np.zeros((H, W), np.float32); y = float(H)
    while y > 0:
        t = rs.uniform(*tall) * E; x = -rs.uniform(0, 2) * E
        while x < W: l = rs.uniform(*long) * E; paint.draw(c, Hh, x + 2, y - t + 2 + rs.uniform(0, dip) * E, x + l - 2, y - 2, np.float32(GRIT[rs.integers(len(GRIT))]) * rs.uniform(.82, 1.1), wob, 1.); x += l
        y -= t
    soot = np.clip(.5 * noise(H, W, 60) + .3 * noise(H, W, 14), 0, 1)[..., None] * black; c = c * (1 - soot) + np.float32((64, 60, 54)) * soot; return relief(grain(c, .07), Hh + .5 * noise(H, W, 7), .08)
def lichen(c, k=.3): m = np.clip(noise(*c.shape[:2], 24) * .5 - .25, 0, k)[..., None]; return c * (1 - m) + np.float32((98, 104, 62)) * m
def picture():
    paint.rng = rng = np.random.default_rng(1851); img = np.empty((A, A, 3), np.float32); img[:] = (104, 94, 78); size = lambda k: (UV[k][2] * S, UV[k][3] * S); put = lambda k, c: paint.put(img, c, *UV[k])
    old = np.asarray(Image.open(GAME_TEX + 'timber_works.png').convert('RGB')).astype(np.float32); take = lambda k, x, y: img.__setitem__(np.s_[UV[k][1]:UV[k][1] + UV[k][3], UV[k][0]:UV[k][0] + UV[k][2]], old[y:y + UV[k][3], x:x + UV[k][2]])
    take('rafter', 100, 430); take('board', 10, 290); take('plank', 504, 422); take('sawn', 510, 488); take('bark', 510, 560); x, y, w, h = UV['logend']; img[y:y + h, x:x + w] = cv2.resize(old[546:636, 842:932], (w, h), interpolation=cv2.INTER_AREA)
    put('dry', lichen(courses(*UV['dry'][2:], (.7, 1.5), (1.4, 4.2), dip=.25))); put('cope', courses(*UV['cope'][2:], (7, 7.2), (1., 1.9), dip=.9, wob=6.))
    w, h = UV['flags'][2:]; c = np.empty((h * S, w * S, 3), np.float32); c[:] = (36, 33, 30); Hh = np.zeros(c.shape[:2], np.float32); y = 0.; k = 0; E = PX * S        # big thin flags, smaller towards the top
    while y < h * S:
        t = (3.2 + 2.6 * y / (h * S)) * E; x = -rng.uniform(0, 3) * E
        while x < w * S: l = rng.uniform(2.6, 5.4) * E; paint.draw(c, Hh, x + 2, y - 4, x + l - 2, y + t - 5 + rng.uniform(-7, 4), np.float32([(118, 112, 96), (104, 100, 88), (128, 120, 102), (96, 90, 80), (112, 102, 84)][rng.integers(5)]) * rng.uniform(.86, 1.08), 4., 1.6); x += l
        y += t; k += 1
    put('flags', lichen(relief(grain(c, .07), Hh + .6 * noise(*c.shape[:2], 9), .09), .5))
    w, h = size('rock'); c = np.float32(GRIT[2]) * np.ones((h, w, 1), np.float32) * (1 + .10 * noise(h, w, 9) + .09 * noise(h, w, 32) + .05 * noise(h, w, 90, 5))[..., None]; rust = np.clip(noise(h, w, 40, 14) - .8, 0, 1)[..., None] * .45; c = c * (1 - rust) + np.float32((142, 96, 52)) * rust; put('rock', grain(relief(c, 1.1 * noise(h, w, 9) + .6 * noise(h, w, 3), .07), .07))
    c = np.empty((*size('waste')[::-1], 3), np.float32); c[:] = (92, 80, 62); Hh = np.zeros(c.shape[:2], np.float32)
    for i in range(2300): x, y = rng.uniform(0, c.shape[1]), rng.uniform(0, c.shape[0]); l = rng.uniform(8, 20) * (1 + 2.2 * (rng.random() < .22)); paint.draw(c, Hh, x, y, x + l, y + l * rng.uniform(.35, .8), np.float32(GRIT[rng.integers(6)]) * rng.uniform(.85, 1.15), 4., 1.)
    put('waste', relief(grain(c, .08), Hh, .10))
    w, h = size('iron'); c = np.empty((h, w, 3), np.float32); c[:] = (58, 54, 52); m = np.clip(noise(h, w, 7) - .2, 0, 1)[..., None] * .7; put('iron', grain(c * (1 - m) + np.float32((116, 68, 42)) * m, .08)); w, h = size('dark'); put('dark', grain(np.full((h, w, 3), 24, np.float32), .1))
    w, h = size('rope'); X, Y = np.meshgrid(np.arange(w), np.arange(h)); put('rope', np.float32((148, 124, 86)) * (.8 + .28 * np.cos((X + Y * 1.4) * .5))[..., None] * (1 + .08 * noise(h, w, 3))[..., None]); w, h = size('ash'); put('ash', np.float32((158, 132, 96)) * np.exp(.10 * noise(h, w, 60, 2) + .05 * noise(h, w, 20, 8))[..., None])
    w, h = size('grind'); Y, X = np.mgrid[0:h, 0:w].astype(np.float32) / h - .5; q = np.hypot(X, Y); put('grind', grain(np.float32((150, 136, 108)) * (1 + .05 * np.cos(q * 130) + .07 * noise(h, w, 8))[..., None] * np.where(q < .07, .35, 1.)[..., None], .06))
    # the waste heaps' own: what falls off the stones, from dust to lumps, one picture over all of it. 10 pixels an elmo
    w, h = size('spoil'); k = SPX * S; c = np.float32((112, 99, 77)) * (1 + .09 * noise(h, w, 50) + .10 * noise(h, w, 9) + .09 * noise(h, w, 3))[..., None]; Hh = .8 * noise(h, w, 30) + .5 * noise(h, w, 8)
    for n, lo, hi in ((5200, .12, .3), (2600, .25, .6), (800, .6, 1.15)):
        for i in range(n):
            x, y = rng.uniform(0, w), rng.uniform(0, h); l = rng.uniform(lo, hi) * k; t = l * rng.uniform(.45, .85); x, y, l, t = (x, y, l, t) if rng.random() < .5 else (x, y, t, l); col = np.float32(GRIT[rng.integers(7)]) * rng.uniform(.84, 1.16); paint.draw(c, Hh, x, y, x + l, y + t, col, max(l * .13, 1.), 1.3)
    put('spoil', relief(grain(c, .08), Hh, .11))
    Image.fromarray(np.dstack([img.clip(0, 255), np.zeros((A, A))]).round().astype(np.uint8), 'RGBA').save(ART_TEX + N + '.png'); t2 = np.zeros((A, A, 4), np.uint8); t2[..., 3] = 255; Image.fromarray(t2, 'RGBA').save(ART_TEX + N + '2.png')
    K = dict(dry=(1.4, 236, 0, 'soft'), flags=(1.5, 226, 0, 'soft'), iron=(.5, 130, 150), dark=(.1, 240, 0)); material.make(N, [(*UV[k], *K.get(k, (1.1, 232, 0))) for k in UV], glass=False)

# ---- shapes
def block(st, c, size, M=np.eye(3), jit=.2, ch='rock'):
    """a rough stone: a box with its corners knocked about. c: the middle of its foot"""
    L, H, W = size; P = {(i, j, k): V(*c) + M @ V(i * L / 2, (j + 1) * H / 2, k * W / 2) + R.uniform(-jit, jit, 3) for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)}
    for q, a, b in (([(-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)], L, H), ([(1, -1, -1), (-1, -1, -1), (-1, 1, -1), (1, 1, -1)], L, H), ([(1, -1, 1), (1, -1, -1), (1, 1, -1), (1, 1, 1)], W, H), ([(-1, -1, -1), (-1, -1, 1), (-1, 1, 1), (-1, 1, -1)], W, H), ([(-1, 1, 1), (1, 1, 1), (1, 1, -1), (-1, 1, -1)], L, W)): quad(st, [P[i] for i in q], patch(ch, a, b))
def wall(st, a, b, thick, ha, hb, cope=True):
    """dry stone from a to b (x, z), leaning in a little, as high as ha at a and hb at b"""
    a, b = V(a[0], 0, a[1]), V(b[0], 0, b[1]); d = b - a; L = np.linalg.norm(d); d /= L; n = V(-d[2], 0, d[0]) * thick / 2; u = V(0, 1, 0); x, y, w, h = UV['dry']; o = x + 2 + R.uniform(0, max(w - 4 - L * PX, 0)); t = lambda s, v: (o + s * PX, y + h - 2 - (v + 3) * PX); f = .86; D = V(0, -3, 0)               # (its foot goes 3 down: the ground is not quite flat)
    quad(st, [a + n + D, b + n + D, b + n * f + u * hb, a + n * f + u * ha], [t(0, -3), t(L, -3), t(L, hb), t(0, ha)]); quad(st, [b - n + D, a - n + D, a - n * f + u * ha, b - n * f + u * hb], [t(0, -3), t(L, -3), t(L, ha), t(0, hb)])
    for p, q, H in ((a, -n, ha), (b, n, hb)): quad(st, [p + q + D, p - q + D, p - q * f + u * H, p + q * f + u * H], patch('dry', thick, H + 3))
    X, Y, W, H = UV['cope']; k = L * PX; quad(st, [a + n * f + u * ha, b + n * f + u * hb, b - n * f + u * hb, a - n * f + u * ha], [(X + 1, Y + H - 1), (X + 1 + min(k, W - 2), Y + H - 1), (X + 1 + min(k, W - 2), Y + 1), (X + 1, Y + 1)])
SPX = 10.                                                                       # (pixels an elmo, on the heaps)
def heaps(st, hills, step=1.45, foot=-2.):
    """waste tipped in heaps that run into one another: one smooth surface, with its picture laid on from above. hills: (x, z, how far out, how high).
    Returns how high it is at x, z"""
    q = np.random.default_rng(1852); hills = np.array(hills); ph = q.uniform(0, 6.28, (len(hills), 4)); bump = q.uniform(0, 6.28, (7, 3)); dirs = q.normal(size=(7, 2)); dirs /= np.linalg.norm(dirs, axis=1)[:, None]
    def high(x, z):
        t = 0.
        for (a, b, r, h), f in zip(hills, ph):
            an = np.arctan2(z - b, x - a); rr = r * (1 + .07 * np.sin(2 * an + f[0]) + .05 * np.sin(3 * an + f[1]) + .025 * np.sin(5 * an + f[2])); d = np.hypot(x - a, z - b) / rr
            y = h * (1.12 - np.sqrt(d * d * 1.18 + .0144)); y = np.where(d > .8, np.maximum(y, 1.3 - 6. * (d - .8) - 9. * np.maximum(d - 1.02, 0)), y); t = t + np.exp(y / .55)                                      # a cone with its top worn round, and a foot that spreads
        return .55 * np.log(t) + sum(.11 * np.sin((x * u + z * v) * w_ + p) for (u, v), (p, w_, _) in zip(dirs, np.c_[bump[:, 0], .45 + bump[:, 1] * .13, bump[:, 2]]))
    x0, x1, z0, z1 = (hills[:, 0] - hills[:, 2]).min() - 3, (hills[:, 0] + hills[:, 2]).max() + 3, (hills[:, 1] - hills[:, 2]).min() - 3, (hills[:, 1] + hills[:, 2]).max() + 3; nx, nz = int(np.ceil((x1 - x0) / step)), int(np.ceil((z1 - z0) / step)); gx, gz = np.linspace(x0, x1, nx + 1), np.linspace(z0, z1, nz + 1)
    G = np.array([[(x + (q.uniform(-.3, .3) * step), z + (q.uniform(-.3, .3) * step)) for z in gz] for x in gx]); Y = high(G[..., 0], G[..., 1]); e = .05
    X_, Z_ = G[..., 0], G[..., 1]; N_ = np.stack([-(high(X_ + e, Z_) - high(X_ - e, Z_)) / (2 * e), np.ones_like(Y), -(high(X_, Z_ + e) - high(X_, Z_ - e)) / (2 * e)], -1); N_ /= np.linalg.norm(N_, axis=-1, keepdims=True); x, y, w, h = UV['spoil']
    wide = max(np.ptp(X_[Y > foot]), np.ptp(Z_[Y > foot])); mx, mz = X_[Y > foot].min(), Z_[Y > foot].min(); k = min(SPX, (w - 4) / wide); P = lambda i, j: V(X_[i, j], Y[i, j], Z_[i, j]); T = lambda i, j: (x + 2 + np.clip((X_[i, j] - mx) * k, 0, w - 4), y + 2 + np.clip((Z_[i, j] - mz) * k, 0, h - 4))
    for i in range(nx):
        for j in range(nz):
            c = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            if abs(Y[c[0]] - Y[c[2]]) > abs(Y[c[1]] - Y[c[3]]): c = c[1:] + c[:1]
            for t in ((c[0], c[1], c[2]), (c[0], c[2], c[3])):
                if min(Y[a] for a in t) > foot and max(Y[a] for a in t) > -.9: tri(st, [P(*a) for a in t], [T(*a) for a in t], [N_[a] for a in t])
    return high
def pole(st, p, q, r0, r1, n=6): round_(st, p, q, r0, r1, n, 'bark', 'logend')
def chain(st, p, q, w=.32, ch='iron'): beam(st, p, q, w, w, ch)
def pick(st, p, q, turn=0.):
    """leaning: from its butt on the ground to its head"""
    p, q = V(*p), V(*q); d = (q - p) / np.linalg.norm(q - p); beam(st, p, q, .34, .34, 'ash', True); s = V(np.cos(turn), 0, np.sin(turn)); beam(st, q - d * .3 - s * 2.1 - V(0, .55, 0), q - d * .3, .3, .42, 'iron', True); beam(st, q - d * .3, q - d * .3 + s * 2.1 - V(0, .55, 0), .3, .42, 'iron', True)
STOCK = []
for y in range(2):
    for z in range(2):
        for x in range(10): STOCK.append((5.6 + x * 3.95 + (y % 2) * .3, y * 2.12, 19. + z * 2.9))
def quarry():
    # a shelter for the tools, three walls of waste stone and a roof of flags that slopes to the back
    x0, x1, z0, z1, hb, hf = -45., -9., -28., -5., 9.6, 15.2; t = 3.6
    wall('1', (x1, z0 + t / 2), (x0, z0 + t / 2), t, hb, hb); wall('1', (x0 + t / 2, z0 + t), (x0 + t / 2, z1), t, hb + .9, hf); wall('1', (x1 - t / 2, z1), (x1 - t / 2, z0 + t), t, hf, hb + .9)
    beam('2', (x0 - .5, hf, z1 + .2), (x1 + .5, hf, z1 + .2), 1.7, 1.7, 'plank', True); sl = (hf + .9 - hb) / (z1 - z0 - 1.5); y = lambda z: hb + .1 + sl * (z - z0)
    for x in (-32., -21.): box('2', (x, 0, z1 + .2), (1.6, hf - .8, 1.6), rot('y', R.uniform(-.1, .1)), side='plank')
    for x in np.linspace(x0 + 1.5, x1 - 1.5, 7): beam('2', (x, y(z0 - .6) + .4, z0 - .6), (x, y(z1 + 2.2) + .4, z1 + 2.2), 1., .9)
    a, b, za, zb, th = x0 - 1.4, x1 + 1.4, z0 - 1.6, z1 + 2.8, .9; P = lambda x, z, u: V(x, y(z) + 1. + u, z); m = np.linspace(a, b, 3); X, Y, W, H = UV['flags']
    for p, q in zip(m, m[1:]): quad('3', [P(q, za, th), P(p, za, th), P(p, zb, th), P(q, zb, th)], [(X + 2 + (q - a) * PX, Y + H - 2), (X + 2 + (p - a) * PX, Y + H - 2), (X + 2 + (p - a) * PX, Y + H - 2 - (zb - za) * 1.03 * PX), (X + 2 + (q - a) * PX, Y + H - 2 - (zb - za) * 1.03 * PX)])
    quad('3', [P(a, za, 0), P(b, za, 0), P(b, zb, 0), P(a, zb, 0)], patch('rafter', 34, 24)); quad('3', [P(a, zb, 0), P(b, zb, 0), P(b, zb, th), P(a, zb, th)], patch('cope', b - a, th)); quad('3', [P(b, za, 0), P(a, za, 0), P(a, za, th), P(b, za, th)], patch('cope', b - a, th))
    quad('3', [P(b, zb, 0), P(b, za, 0), P(b, za, th), P(b, zb, th)], patch('cope', zb - za, th)); quad('3', [P(a, za, 0), P(a, zb, 0), P(a, zb, th), P(a, za, th)], patch('cope', zb - za, th))
    for x, z in ((-40, -24), (-27, -20), (-14, -25), (-30, -6)): block('3', P(x, z, th), (2.2, .9, 1.5), rot('y', R.uniform(0, 3)) @ rot('x', -np.arctan(sl)))                           # stones to hold it down
    # in it and by it: a bench, an anvil on a stump, bars and picks, and a grindstone for their points
    f = '4'; box(f, (-34, 5.8, -20), (15, .9, 5), side='plank', skip=''); [box(f, (-34 + s * 6, 0, -20 + k * 1.8), (1, 5.8, 1), side='plank') for s in (-1, 1) for k in (-1, 1)]; block(f, (-36.5, 6.7, -20), (3.6, 2.2, 2.6)); round_(f, V(-18, 0, -14), V(-18, 4.4, -14), 2., 1.9, 8, 'bark', 'logend'); box(f, (-18, 4.4, -14), (3.6, 1.5, 1.3), side='iron', skip='', taper=1.15)
    for i, (x, q) in enumerate(((-44.2, .1), (-42.4, -.05))): beam(f, (x + 1, 0, -1.6), (x + q, 12.5, -4.4), .4, .4, 'iron')
    pick(f, (-12.2, 0, -1.2), (-11.4, 8.4, -4.2)); pick(f, (-9.4, 0, -1.6), (-9.9, 8.2, -4.3), .25); gx, gz = -30., 9.
    for s in (-1, 1): beam(f, (gx - 3.6, 0, gz + s * 1.9), (gx - .4, 6.4, gz + s * 1.3), .8, .8); beam(f, (gx + 3.6, 0, gz + s * 1.9), (gx + .4, 6.4, gz + s * 1.3), .8, .8); beam(f, (gx - 4.6, 4.2, gz + s * 1.7), (gx + 4.6, 4.2, gz + s * 1.7), .7, .9, 'plank', True)
    round_('wheel', V(0, 0, -.6), V(0, 0, .6), 3.1, 3.1, 14, 'rock', 'grind'); round_('wheel', V(0, 0, -2.6), V(0, 0, 3.4), .28, .28, 5, 'iron', 'iron'); beam('wheel', (0, 0, 3.2), (0, 2.1, 3.2), .4, .4, 'iron', True); beam('wheel', (0, 2.1, 3.1), (0, 2.1, 4.6), .5, .5, 'ash', True); PLACES['wheel'] = (gx, 6.2, gz)
    box(f, (gx, 0, gz), (6.4, 1.7, 2.4), side='plank', top='dark')
    # shear-legs: three poles lashed together, and a big stone in their chain
    top = V(12., 27.5, -11.); [pole(f, (x, -2., z), top + (top - V(x, 0, z)) * .07, .95, .7) for x, z in ((0.5, -26.), (24., -25.), (12.5, 6.5))]; round_(f, top - V(0, 1.6, 0), top + V(0, .5, 0), 1.5, 1.5, 7, 'rope'); box(f, top - V(0, 5.2, 0), (1.3, 2.6, .9), side='iron', skip=''); chain(f, top - V(0, 5.2, 0), (12.1, 9.4, -11)); [chain(f, (12.1, 9.4, -11), (12.1 + s * 2.6, 6.6, -11), .3) for s in (-1, 1)]; box(f, (11.3, 12, -10.6), (.9, 1.5, .7), side='iron', skip='')
    block(f, (12, 1.6, -11), (7.2, 5., 5.), rot('y', .2), .35); [chain(f, (12 + s * 3.9, 2.4, -11 + s * .7), (12 + s * 2.6, 6.8, -11 + s * .5), .3) for s in (-1, 1)]; box(f, (8.6, 0, -11), (1.5, 1.6, 7), side='plank', skip=''); box(f, (15.4, 0, -10.6), (1.5, 1.6, 7), side='plank', skip='')
    # waste, and a sledge on rollers
    high = heaps(f, [(39., -21., 9., 6.6), (31., -15.5, 7.6, 4.1), (41.5, -10.5, 6.2, 3.)])
    for x, z, s in ((27, -8, 1.), (31.4, -5.2, .8), (44.6, -4.2, 1.1), (37.6, -18.4, .9), (29.6, -14., 1.), (45.4, -13., .8), (38.6, -13.6, .8)): block(f, (x, high(x, z) - s * .55 if high(x, z) > 0 else -.35, z), (s * 2.6, s * 1.5, s * 1.9), rot('x', R.uniform(-.25, .25)) @ rot('y', R.uniform(0, 3)), .25)
    for q, r_ in zip(np.arange(20) * 2.4, np.linspace(.2, 1.12, 20)): x, z = 38. + r_ * 11.5 * np.cos(q), -18. + r_ * 11.5 * np.sin(q); s = R.uniform(.55, 1.1); block(f, (x, max(high(x, z), 0.) - .4 * s, z), (1.7 * s, 1.1 * s, 1.3 * s), rot('z', R.uniform(-.4, .4)) @ rot('y', q), .22)
    sx, sz = -12., 20.; [round_(f, V(sx + k, .6, sz - 4.5), V(sx + k, .6, sz + 4.5), .6, .6, 6, 'bark', 'logend') for k in (-5.5, 0, 5.2)]; [box(f, (sx, 1.2, sz + s * 2.6), (15, 1.1, 1.1), side='plank', skip='') for s in (-1, 1)]; [box(f, (sx + k, 2.3, sz), (2., .5, 7), side='plank', skip='') for k in (-5, -2.5, 0, 2.5, 5)]; block(f, (sx + 1, 2.8, sz), (5.4, 3., 4.4), rot('y', .15), .3); beam(f, (sx - 7.5, 1.9, sz - 2), (sx - 13.5, .2, sz + .5), .35, .35, 'rope'); beam(f, (sx - 7.5, 1.9, sz + 2), (sx - 13.5, .2, sz + .5), .35, .35, 'rope')
    for x in (4.2, 12.1, 20., 27.9, 35.8, 43.): box(f, (x, -2., 20.5), (1., 2.8, 7), side='plank')
    for i, (x, y_, z) in enumerate(STOCK): block('stone%d' % (i + 1), (x, y_ + .8, z), (3.6, 2.05, 2.6), rot('y', R.uniform(-.06, .06)), .16)
def crane():
    """a derrick of timber, worked by hand: two stays weighted down with stone, and a mast that turns with its jib and winch"""
    mx, mz, H = 0., 4., 41.; feet = [(-35., -34.), (35., -34.)]; top = V(mx, H, mz)
    beam('1', (mx, 1., mz), (feet[0][0], 1., feet[0][1]), 2., 2., 'plank', True); beam('1', (mx, 1., mz), (feet[1][0], 1., feet[1][1]), 2., 2., 'plank', True); beam('1', (feet[0][0], .9, feet[0][1]), (feet[1][0], .9, feet[1][1]), 1.8, 1.8, 'plank', True); round_('1', V(mx, 0, mz), V(mx, 2.6, mz), 3.4, 3., 9, 'iron', 'iron')
    for x, z in feet:
        d = V(x - mx, 0, z - mz) / np.hypot(x - mx, z - mz); beam('2', V(x, 1.5, z), top + d * 1.2, 2., 2., 'plank', True)
        M = rot('y', np.arctan2(-d[2], d[0])); c = V(x, 0, z) - d * 5.5; [box('2', c + M @ V(s * 4.4, 2., 0), (.9, 5., 8), M, side='plank', skip='') for s in (-1, 1)]; [box('2', c + M @ V(0, 2., s * 3.8), (8.8, 5., .8), M, side='plank', skip='') for s in (-1, 1)]; [block('2', c + M @ V(a, 2. + yy, b), (3.8, 2.4, 3.4), M @ rot('y', R.uniform(-.2, .2)), .3) for yy in (0, 2.3, 4.) for a, b in (((-2., -1.8), (2., -1.7), (-1.9, 1.8), (2.1, 1.8)) if yy < 4 else ((-1., -.6), (1.6, 1.)))]
    round_('3', top - V(0, 1., 0), top + V(0, .6, 0), 2.1, 2.1, 9, 'iron', 'iron')
    # what turns: about the mast. Its own space: the jib goes out along +z
    st = 'slew'; L, a = 44., np.radians(52); foot, tip = V(0, 5., 2.4), V(0, 5. + L * np.sin(a), 2.4 + L * np.cos(a)); box(st, (0, 2.6, 0), (2.6, H - 3.4, 2.6), side='plank', skip=''); [round_(st, V(0, y, 0), V(0, y + .9, 0), 2., 2., 8, 'iron') for y in (4., 20., 36.)]
    beam(st, foot, tip, 1.9, 2.1, 'plank', True); [box(st, foot + (tip - foot) * k - V(0, 1.3, 0), (2.4, 2.6, .6), rot('x', -a), side='iron') for k in (.06, .5, .95)]; box(st, (0, 3.6, 2.), (3.4, 3., 2.2), side='iron', skip=''); round_(st, tip + V(-.9, .4, .4), tip + V(.9, .4, .4), 1.7, 1.7, 10, 'iron', 'iron')
    chain(st, V(0, H - 1.5, 1.2), tip + V(-.5, .8, 0), .36, 'rope'); chain(st, V(0, H - 1.5, 1.2), tip + V(.5, .8, 0), .36, 'rope'); round_(st, V(-.5, H - 2.3, 1.7), V(.5, H - 2.3, 1.7), 1., 1., 8, 'iron', 'iron')
    for s in (-1, 1): beam(st, (s * 3.2, 2.2, -2.), (s * 3.2, 10.2, -3.8), .9, 1.1, 'iron'); beam(st, (s * 3.2, 2.2, -8.), (s * 3.2, 10.2, -4.8), .9, 1.1, 'iron')
    beam(st, (0, 2.2, 2.), (0, 2.2, -9.), 5.4, 1., 'plank', True); round_(st, V(-2.9, 6., -4.9), V(2.9, 6., -4.9), 1.5, 1.5, 9, 'rope', 'iron'); round_(st, V(-3.4, 6., -4.9), V(-2.9, 6., -4.9), 3.2, 3.2, 14, 'iron', 'iron'); chain(st, V(.4, 7.4, -4.4), V(.4, H - 3.2, 1.9), .3, 'rope')
    round_('crank', V(-5.6, 0, 0), V(5.6, 0, 0), .32, .32, 5, 'iron', 'iron'); round_('crank', V(-3.5, 0, 0), V(-2.9, 0, 0), 1.1, 1.1, 8, 'iron', 'iron')
    for s in (-1, 1): beam('crank', (s * 5.4, 0, 0), (s * 5.4, 2.6 * s, 0), .45, .45, 'iron', True); beam('crank', (s * 5.2, 2.6 * s, 0), (s * 8., 2.6 * s, 0), .5, .5, 'ash', True)
    tx, ty, tz = tip + V(0, .4, 2.1); drop = 19.; chain('hoist', (0, 0, 0), (0, -drop, 0), .32, 'rope'); box('hoist', (0, -drop - 1.6, 0), (1.3, 1.8, 1.), side='iron', skip=''); [chain('hoist', (0, -drop - 1.4, 0), (s * 2.3, -drop - 5.4, 0), .3) for s in (-1, 1)]; block('hoist', (0, -drop - 9.6, 0), (6.4, 4.4, 4.6), np.eye(3), .35)
    PLACES.update(slew=(mx, 0, mz), crank=('slew', (0, 8.9, -4.5)), hoist=('slew', (tx, ty, tz)), winder1=('slew', (6.6, 0, -8.)), winder2=('slew', (-6.6, 0, -1.)))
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
    for name, make, head in (('quarry', quarry, (58., 30., 0., 11., 0.)), ('quarry_crane', crane, (60., 44., 0., 16., 0.))):
        out.clear(); PLACES.clear(); make(); unmirror(); key = lambda n: (n.rstrip('0123456789'), int('0' + n[len(n.rstrip('0123456789')):]))
        kid = lambda n: (n, weld(out[n]) if n in out else none, PLACES[n][1] if n in PLACES and isinstance(PLACES[n][0], str) else PLACES.get(n, (0., 0., 0.)), [kid(k) for k in PLACES if isinstance(PLACES[k][0], str) and PLACES[k][0] == n])
        names = [n for n in sorted({*out, *PLACES}, key=key) if not (n in PLACES and isinstance(PLACES[n][0], str))]; write(ART_OBJ + name + '.s3o', (N + '.png', N + '2.png'), none, [kid(n) for n in names], head)
        print(name, sum(len(T) for T in out.values()), {n: len(T) for n, T in out.items() if not n.startswith('stone')})
