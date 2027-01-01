"""What folk carry: LuaRules/Configs/carried_models.lua (the shapes) and UnitTextures/carried.png, which they share.
They are not models for the engine: LuaRules/Gadgets/gfx_carried.lua draws them on a piece of whoever has them,
so each shape is in the space of that piece (see carried.lua): x to their left, y up, z forward, in elmos.
Then sheet.py, to see them carried."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
from paths import *
import numpy as np, cv2
from PIL import Image
from shape import Figure, ring, ALONG_Z
A = 512; R = np.random.default_rng(1851)
UV = dict(plank=(0, 0, 512, 60), bark=(0, 64, 250, 90), wood_end=(254, 64, 64, 64), brick=(322, 64, 100, 48), brick_end=(426, 64, 60, 48), straw=(0, 158, 250, 120), ears=(254, 132, 60, 140), sack=(318, 116, 190, 156), steel=(0, 410, 250, 40), ash=(254, 410, 250, 40), seed=(0, 454, 120, 50), wicker=(0, 282, 250, 70), crust=(254, 282, 100, 70), old=(0, 356, 512, 50), stone=(358, 280, 150, 72), clay=(124, 454, 130, 54), iron=(258, 454, 120, 50))
# ---- paint
G = lambda a, s, t=None: cv2.GaussianBlur(a.astype(np.float32), (0, 0), s, sigmaY=t or s, borderType=cv2.BORDER_REFLECT)
def noise(h, w, sx, sy=None): n = G(R.normal(size=(h, w)), sx, sy); return (n - n.mean()) / n.std()
def grid(c): x, y, w, h = UV[c]; return np.meshgrid((np.arange(w) + .5) / w, 1 - (np.arange(h) + .5) / h)
img = np.zeros((A, A, 3), np.float32)
def put(c, col, f): x, y, w, h = UV[c]; img[y:y + h, x:x + w] = np.float32(col) * np.exp(f)[..., None]
for c, col in (('plank', (186, 150, 104)), ('old', (124, 104, 80))):
    u, v = grid(c); h, w = u.shape; put(c, col, .10 * noise(h, w, 60, 1.6) + .07 * noise(h, w, 22, .8) + .04 * noise(h, w, 90, 9) - .5 * np.clip(noise(h, w, 30, .7) - 2.1, 0, 1))
u, v = grid('bark'); h, w = u.shape; put('bark', (104, 88, 70), .22 * noise(h, w, 13, 1.7) + .15 * noise(h, w, 4, 2) - .5 * np.clip(noise(h, w, 14, 1.5) - 1.2, 0, 1))
u, v = grid('wood_end'); h, w = u.shape; r = np.hypot(u - .5, v - .5); put('wood_end', (190, 154, 108), .10 * np.cos(r * 90 + noise(h, w, 8)) + .04 * noise(h, w, 1) - .9 * np.clip((r - .44) * 30, 0, 1))
for c in ('brick', 'brick_end'): u, v = grid(c); h, w = u.shape; e = np.minimum(np.minimum(u, 1 - u) * w, np.minimum(v, 1 - v) * h); put(c, (156, 82, 58), .10 * noise(h, w, 5) + .08 * noise(h, w, 1) - .45 * np.clip(1 - e / 3, 0, 1))
u, v = grid('straw'); h, w = u.shape; put('straw', (194, 166, 104), .20 * noise(h, w, .9, 26) + .13 * noise(h, w, 2.4, 40) - .9 * np.exp(-((v - .47) / .035) ** 2) * (.7 + .3 * np.cos(u * 400)))
u, v = grid('ears'); h, w = u.shape; put('ears', (186, 150, 86), .22 * np.cos(v * 2 * np.pi * 9 + np.abs(u - .5) * 9) + .1 * noise(h, w, 1))
u, v = grid('sack'); h, w = u.shape; put('sack', (196, 180, 148), .045 * np.cos(u * w * 2.1) + .045 * np.cos(v * h * 2.1) + .08 * noise(h, w, 7, 20) + .07 * noise(h, w, 24) - .5 * np.exp(-((v - .9) / .02) ** 2)); x, y, w, h = UV['sack']; img[y:y + h, x:x + w] += 26 * np.clip(noise(h, w, 16) - .3, 0, 1)[..., None]   # floury
u, v = grid('wicker'); h, w = u.shape; put('wicker', (150, 112, 66), .26 * np.cos(v * h * .9) * np.sign(np.cos(u * 2 * np.pi * 21)) + .16 * np.abs(np.cos(u * 2 * np.pi * 21)) - .2 + .08 * noise(h, w, 2))
u, v = grid('crust'); h, w = u.shape; put('crust', (168, 114, 66), .12 * noise(h, w, 8) + .05 * noise(h, w, 1)); x, y, w, h = UV['crust']; k = np.clip(noise(h, w, 9) - .6, 0, 1)[..., None] * .5; img[y:y + h, x:x + w] = img[y:y + h, x:x + w] * (1 - k) + np.float32((226, 190, 136)) * k
KEEP, R = R, np.random.default_rng(1852)       # (so that the paint for tools changes nothing before or after it)
u, v = grid('steel'); h, w = u.shape; put('steel', (142, 144, 146), .06 * noise(h, w, 30, 1) + .10 * noise(h, w, 9) + .3 * (v > .8))
u, v = grid('ash'); h, w = u.shape; put('ash', (184, 156, 114), .08 * noise(h, w, 50, 1.4) + .06 * noise(h, w, 20, 7))
u, v = grid('seed'); h, w = u.shape; put('seed', (196, 158, 92), .2 * noise(h, w, 1.1))
R = np.random.default_rng(1853); u, v = grid('stone'); h, w = u.shape; put('stone', (164, 146, 112), .10 * noise(h, w, 9) + .09 * noise(h, w, 1.2) + .05 * noise(h, w, 30, 2) - .4 * np.clip(noise(h, w, 3) - 1.9, 0, 1))
R = np.random.default_rng(1854); u, v = grid('clay'); h, w = u.shape; put('clay', (128, 100, 74), .10 * noise(h, w, 7) + .07 * noise(h, w, 2) - .25 * np.clip(noise(h, w, 4) - 1.2, 0, 1)); u, v = grid('iron'); h, w = u.shape; put('iron', (74, 66, 60), .10 * noise(h, w, 9) + .07 * noise(h, w, 1.5) + .1 * (v > .8))
R = KEEP
# ---- shapes
F = Figure({}); TAU = 2 * np.pi
def rot(ax, d): c, s = np.cos(np.radians(d)), np.sin(np.radians(d)); return np.array({'x': [[1, 0, 0], [0, c, -s], [0, s, c]], 'y': [[c, 0, s], [0, 1, 0], [-s, 0, c]], 'z': [[c, -s, 0], [s, c, 0], [0, 0, 1]]}[ax])
def box(piece, middle, size, M=np.eye(3), side='plank', end='wood_end', scale=30.):
    """size: x, y, z; the grain runs along the longest"""
    S = np.array(size, float) / 2; long_ = int(np.argmax(S)); o = F.tris.setdefault(piece, [])
    for ax in range(3):
        for sg in (-1, 1):
            a, b = [i for i in range(3) if i != ax]
            if b == long_: a, b = b, a
            ch = end if ax == long_ else side; x, y, w, h = UV[ch]; du, dv = min(2 * S[a] * scale / w, 1), min(2 * S[b] * scale / h, 1)
            if ch.startswith('brick'): du = dv = 1
            u0, v0 = R.uniform(0, 1 - du) if du < 1 else 0, R.uniform(0, 1 - dv) if dv < 1 else 0; P, T = [], []
            for i, j in ((0, 0), (1, 0), (1, 1), (0, 1)): p = np.zeros(3); p[ax] = sg * S[ax]; p[a] = (2 * i - 1) * S[a]; p[b] = (2 * j - 1) * S[b]; P.append(M @ p + middle); T.append((u0 + i * du, v0 + j * dv))
            n = np.zeros(3); n[ax] = sg; n = M @ n
            q = [0, 1, 2, 3] if np.cross(P[1] - P[0], P[2] - P[0]) @ n > 0 else [0, 3, 2, 1]
            for t in ((0, 1, 2), (0, 2, 3)): k = [q[i] for i in t]; o.append((ch, np.array([P[i] for i in k]), np.array([T[i] for i in k]), np.tile(n, (3, 1))))
def stick(piece, p, q, r, side='old'):
    p, q = np.array(p, float), np.array(q, float); d = q - p; L = np.linalg.norm(d); d /= L; a = np.cross(d, [1., 0, 0]); a /= np.linalg.norm(a); box(piece, (p + q) / 2, (L, 2 * r, 2 * r), np.stack([d, a, np.cross(d, a)], 1), side, side)
# a hod of bricks, on the right shoulder: a trough on a pole. V is its corner
V = np.array([-1.3, .8, -.35])
for s in (-1, 1): box('hod', V + [s * .78, .78, 0], (.12, 2.2, 3.7), rot('z', -s * 45), 'old', 'old')
box('hod', V + [0, .72, -1.8], (1.45, 1.45, .1), rot('z', 45), 'old', 'old'); stick('hod', V + [0, .1, -.1], (-1.15, -4.7, 2.0), .16)
M = rot('z', 45)
for a in range(2):
    for b in range(3):
        for c in range(2):
            if (a, b) == (1, 2) or (b == 2 and c == 1): continue
            box('hod', V + M @ np.array([.12 + .44 + a * .9, .1 + .27 + b * .55, 0]) + [0, 0, -.86 + c * 1.78 + R.uniform(-.06, .06)], (.82, .5, 1.72), M @ rot('y', R.uniform(-3, 3)), 'brick', 'brick_end')
# planks, and a log
for i, (x, y, l, t) in enumerate(((-.55, .28, 17., 0), (-.6, .6, 16., 1.2), (-.48, .92, 16.6, -.8))): box('planks', (x, y + .15, .3 + i * .3), (1.15, .26, l), rot('x', -3) @ rot('y', t))
LZ = np.array(ALONG_Z, float)
def log(r0, r1, l): F.loft('log', '', 'bark', [ring(-l / 2, r0, r0), ring(0, (r0 + r1) / 2 + .04, (r0 + r1) / 2), ring(l / 2, r1, r1)], 8, turn=(rot('x', -4) @ LZ, (-.6, .95, .2)))
log(.86, .7, 12.)
for s, r in ((-1, .86), (1, .7)):       # its sawn ends
    M = rot('x', -4) @ LZ; k = [(np.cos(t), np.sin(t)) for t in np.arange(8) * TAU / 8]
    for i in range(1, 7):
        q = [0, i, i + 1] if s < 0 else [0, i + 1, i]; P = np.array([M @ np.array([k[j][0] * r, s * 6., k[j][1] * r]) + (-.6, .95, .2) for j in q]); n = M @ np.array([0, s, 0.])
        if np.cross(P[1] - P[0], P[2] - P[0]) @ n < 0: P = P[::-1]; q = q[::-1]
        F.tris['log'].append(('wood_end', P, np.array([(.5 + k[j][0] * .46, .5 + k[j][1] * .46) for j in q]), np.tile(n, (3, 1))))
# a sack of flour, on the shoulder, sagging over it
F.loft('sack', '', 'sack', [ring(-2.7, .02, .02, 0, .1), ring(-2.45, .8, .6, 0, .1), ring(-1.2, 1.12, .98, 0, .32), ring(.4, 1.12, .95, 0, .4), ring(1.7, .92, .8, 0, .12), ring(2.15, .34, .3, 0, 0), ring(2.6, .5, .3, 0, -.05), ring(2.62, .02, .02, 0, -.05)], 9, turn=(LZ, (-.95, .78, .1)), square=.85)
# a sheaf of wheat, across the arms: butts to their left, ears to their right
ACROSS = rot('z', 66) @ rot('y', 20); at = (.1, .1, .1)
F.loft('sheaf', '', 'straw', [ring(-3.4, .02, .02), ring(-3.35, 1.0, .95), ring(-.2, .62, .62), ring(.2, .62, .62), ring(2.4, 1.15, 1.1), ring(3.0, .02, .02)], 9, turn=(ACROSS, at))
for i in range(16):
    t = i * TAU * .381966 * 1.; r = 1.12 * np.sqrt((i + .5) / 16); d = np.array([np.cos(t) * r, 0, np.sin(t) * r]); p = ACROSS @ (d * .9 + [0, 2.3 + .4 * (1 - r), 0]) + at; q = ACROSS @ (d * 1.45 + [0, 4.1 + R.uniform(-.25, .25) - .3 * r, 0]) + at; stick('sheaf', p, q, .12, 'ears')
# a basket, and up to five loaves in it
F.loft('basket', '', 'wicker', [ring(-1.0, 1.25, .85), ring(.35, 1.7, 1.12)], 10, u=(0, 1), two=True); F.loft('basket', '', 'wicker', [ring(-1.0, 1.25, .85), ring(-.99, .02, .02)], 10, v=(0, .3), two=True)
F.loft('basket', '', 'wicker', [ring(.25, 1.68, 1.1), ring(.42, 1.84, 1.24), ring(.52, 1.66, 1.08)], 10, v=(0, .2))
for i, (x, y, z, a) in enumerate(((-.72, .22, .22, 10), (.74, .22, .2, -14), (0, .3, -.3, 80), (-.42, .85, 0, -25), (.48, .9, .1, 30))):
    F.loft('loaf_%d' % (i + 1), '', 'crust', [ring(-.42, .44, .34), ring(.05, .68, .5), ring(.38, .46, .34), ring(.5, .02, .02)], 7, turn=(rot('y', a), (x, y, z)))
# ---- tools. The hammer is in the hand (the shaft goes forward when the arm hangs down); the others are on the chest
def rod(piece, pts, r, side='ash'):
    for p, q in zip(pts, pts[1:]): d = np.subtract(q, p); d = d / np.linalg.norm(d) * r * .6; stick(piece, np.subtract(p, d), np.add(q, d), r, side)
rod('hammer', [(0, 0, -.7), (0, 0, 2.9)], .13); box('hammer', (0, .06, 2.75), (.5, 1.35, .5), side='steel', end='steel')
rod('scythe', [(2.1, -.8, .45), (-1.5, -2.2, 1.35), (-2.5, -4.6, 3.2), (-2.75, -7.9, 6.3)], .15)
B = [(-3., -8.0, 6.3), (-1.2, -8.02, 7.5), (1., -8.02, 7.75), (3., -8., 7.1)]
for (p, q, w) in zip(B, B[1:], (.62, .54, .3)):
    d = np.subtract(q, p); L = np.linalg.norm(d); d = d / L; n = np.array([0, 1., 0]); n -= d * (n @ d); n /= np.linalg.norm(n); box('scythe', (np.array(p) + q) / 2, (L + .16, .07, w), np.stack([d, n, np.cross(d, n)], 1), 'steel', 'steel')
rod('axe', [(2.2, -.75, .5), (-2.1, -2.25, 1.15), (-5.6, -3.45, 1.7)], .15); box('axe', (-5.35, -3.35, 2.2), (.28, .8, 1.4), side='steel', end='steel')
F.loft('seedlip', '', 'wicker', [ring(-2.2, 1.45, .8, .35, 0), ring(-.95, 1.75, 1.0, .35, 0)], 10, two=True); F.loft('seedlip', '', 'wicker', [ring(-2.2, 1.45, .8, .35, 0), ring(-2.19, .02, .02, .35, 0)][::-1], 10, v=(0, .3)); F.loft('seedlip', '', 'seed', [ring(-1.25, 1.68, .95, .35, 0), ring(-1.1, .02, .02, .35, 0)], 10)
rod('seedlip', [(1.7, -1., -.3), (1.05, 2.05, -1.65)], .12, 'sack'); rod('seedlip', [(-1.1, -1., -.3), (-.95, 2.05, -1.65)], .12, 'sack')
# a faggot of firewood on the shoulder, tied twice. (Its own dice, so that nothing above changes)
RF = np.random.default_rng(7); FM = rot('x', -4)
for i in range(14):
    t = i * TAU * .381966; r = 1.0 * np.sqrt((i + .3) / 14); l = RF.uniform(8.2, 10.2) / 2; z = RF.uniform(-.5, .5); a = np.array([np.cos(t) * r, np.sin(t) * r, 0]); w = RF.uniform(-.16, .16, 2)
    stick('faggot', FM @ (a * 1.05 + [w[0], w[1], z - l]) + (-.6, 1.35, .3), FM @ (a * 1.05 - [w[0], w[1], -z - l]) + (-.6, 1.35, .3), RF.uniform(.15, .24), 'bark')
for z in (-2.3, 2.3): F.loft('faggot', '', 'sack', [ring(z - .16, 1.24, 1.24), ring(z + .16, 1.24, 1.24)], 8, turn=(FM @ LZ, (-.6, 1.35, .3)))
# a rough block of stone, in both arms against the chest: a box with its corners knocked about (with its own dice)
RS = np.random.default_rng(11); k = len(F.tris.get('stone', [])); box('stone', (0, 0, 0), (2.9, 1.7, 1.7), side='stone', end='stone', scale=40.)
off = {c: RS.uniform(-.2, .2, 3) for c in [(i, j, l) for i in (-1, 1) for j in (-1, 1) for l in (-1, 1)]}; M = rot('y', 6) @ rot('z', -5)
for i, (ch, P, T, _) in enumerate(F.tris['stone']):
    P = np.array([M @ (p + off[tuple(int(np.sign(c)) for c in p)]) + (0, -.35, .75) for p in P]); q = np.cross(P[1] - P[0], P[2] - P[0]); F.tris['stone'][i] = (ch, P, T, np.tile(q / np.linalg.norm(q), (3, 1)))
# ---- a spade, held out from the chest: it is driven in by bending (`dig` in walk.py, which has these numbers)
from walk import SPADE, PICK
g, t = (np.array([0., *SPADE[k]]) for k in ('grip', 'tip')); d = (t - g) / np.linalg.norm(t - g); n = np.cross(d, [1., 0, 0]); rod('spade', [tuple(g), tuple(t - d * 2.1)], .15); box('spade', g, (1.3, .26, .26), side='ash', end='ash')
box('spade', t - d * 1.15, (2.3, .1, 1.5), np.stack([d, n, np.cross(d, n)], 1), 'iron', 'iron')
g, t = (np.array([0., *PICK[k]]) for k in ('grip', 'tip')); d = (t - g) / np.linalg.norm(t - g); n = np.cross(d, [1., 0, 0]); n *= np.sign(n[1]); rod('pick', [tuple(g), tuple(t)], .16); box('pick', t - d * .25, (.55, .7, .55), np.stack([d, n, np.cross(d, n)], 1), 'iron', 'iron')
for s in (-1, 1): a, b, c_ = t - d * .25, t - d * .35 + n * s * 1.2, t - d * .9 + n * s * 2.5; stick('pick', a, b, .2, 'iron'); stick('pick', b, c_, .13, 'steel')
# ---- the barrow, the hand cart, and what is in them. All in the space of whoever pushes them (carts.py)
from carts import CARTS, rest
def spar(piece, p, q, wide, high, what, roll=0.):
    p, q = np.array(p, float), np.array(q, float); d = q - p; L = np.linalg.norm(d); d /= L; a = np.cross(d, [0, 1., 0]) if abs(d[1]) < .95 else np.array([1., 0, 0]); a /= np.linalg.norm(a); k = np.cross(a, d)
    if abs(p[0] - q[0]) < 1e-6 and not abs(d[1]) < .95 or piece.endswith('wheel'): a = np.array([1., 0, 0]) if abs(d[0]) < .5 else np.array([0, 0, 1.]); k = np.cross(a, d)
    k = k * np.cos(np.radians(roll)) + a * np.sin(np.radians(roll)); box(piece, (p + q) / 2, (L, high, wide), np.stack([d, k, np.cross(d, k)], 1), what, what)
for name, c in CARTS.items():
    for b in c['body']: spar(name, *b)
    for x in c['wheels']:
        for p, q, *k in c['wheel']: spar(name + 'wheel', np.add(p, (x, 0, 0)), np.add(q, (x, 0, 0)), *k)
lo, hi, d, k = CARTS['barrow']['tray']; c = (lo + hi) / 2; RC = np.random.default_rng(12)
F.loft('clayheap', '', 'clay', [ring(1.5, 1.95, 2.75), ring(2.5, 1.9, 2.5), ring(3.3, 1.2, 1.6, .1, .2), ring(3.7, .02, .02, .1, .2)], 9, turn=(np.stack([[1., 0, 0], k, d], 1), tuple(c)), square=.8)
for x, y, z, s in ((-.9, 2.9, -1.2, .8), (.8, 3.1, .6, .9), (.2, 3.5, -.3, .75)): box('clayheap', c + k * y + d * z + (x, 0, 0), (1.5 * s, 1.1 * s, 1.2 * s), rot('y', RC.uniform(0, 90)) @ rot('z', RC.uniform(-25, 25)), 'clay', 'clay')
rod('barrowspade', [(.5, 7.3, 2.9), (.1, 5.2, 10.1)], .15); box('barrowspade', (.5, 7.3, 2.9), (1.3, .26, .26), side='ash', end='ash'); box('barrowspade', (.05, 4.9, 11.2), (1.5, .1, 2.3), rot('x', 16), 'iron', 'iron')
for ch, P, uv, _ in list(F.tris['stone']):                                      # a stone in the barrow, lying along it
    P = np.array([c + k * 1.25 + np.stack([d, k, np.cross(d, k)], 1) @ rot('y', 7) @ ((p - (0, -.35, .75)) * 1.3) for p in P]); q = np.cross(P[1] - P[0], P[2] - P[0]); F.tris.setdefault('barrowstone', []).append((ch, P, uv, np.tile(q / np.linalg.norm(q), (3, 1))))
rod('barrowpick', [(.7, 7.1, 3.), (-.2, 4.9, 9.9)], .16)                        # and a pick, its head in the tray and its shaft out over the back
h_ = np.array((-.2, 4.9, 9.9)); [stick('barrowpick', h_, h_ + (s * 1.2, .05, .1), .2, 'iron') or stick('barrowpick', h_ + (s * 1.2, .05, .1), h_ + (s * 2., .3, -.6), .13, 'steel') for s in (-1, 1)]
BED = 6.98                                                                      # the top of the hand cart's boards
for i, (z, a) in enumerate(((8.9, 8), (12.7, -11), (16.6, 5))):
    for ch, P, uv, _ in F.tris['stone']: M = rot('y', a + 90 * i); P = np.array([M @ ((p - (0, -.35, .75)) * 1.15) + (.3 - .7 * (i % 2), BED + .98, z) for p in P]); q = np.cross(P[1] - P[0], P[2] - P[0]); F.tris.setdefault('cart_stone_%d' % (i + 1), []).append((ch, P, uv, np.tile(q / np.linalg.norm(q), (3, 1))))
for i in range(12):                                                             # four to each, as in the hod
    for a in range(2):
        for b in range(2): box('cart_bricks_%d' % (i + 1), ((-.98 if i % 2 else .98) + (a - .5) * .9, BED + .25 + b * .52, 8. + (i // 2) * 1.85 + RC.uniform(-.04, .04)), (.84, .5, 1.74), rot('y', RC.uniform(-3, 3)), 'brick', 'brick_end')
for i in range(3):
    for j in range(3): box('cart_timber_%d' % (i + 1), ((2.1 - 2.1 * i) + RC.uniform(-.08, .08) + (j - 1) * .1, BED + .15 + .29 * j, 13. + RC.uniform(-.6, .6)), (1.9, .27, 17.5), rot('y', RC.uniform(-1, 1)))
# ---- out
os.makedirs(ART_OUT + 'LuaRules/Configs', exist_ok=True)
Image.fromarray(np.dstack([img.clip(0, 255), np.full((A, A), 255.)]).round().astype(np.uint8), 'RGBA').save(ART_TEX + 'carried.png')
def flat():
    """model: rows of place, normal, texture; three to a triangle"""
    out = {}
    for name, T in F.tris.items():
        rows = []
        for ch, P, uv, N in T:
            x, y, w, h = UV[ch]
            for p, t, n in zip(P, uv, N): rows.append((*p, *n, (x + 1 + np.clip(t[0], 0, 1) * (w - 2)) / A, (y + 1 + (1 - np.clip(t[1], 0, 1)) * (h - 2)) / A))
        out[name] = np.array(rows)
    return out
if __name__ == '__main__':
    M = flat(); g = lambda v, d: ('%.*f' % (d, v)).rstrip('0').rstrip('.') if '.' in '%.*f' % (d, v) else '%.*f' % (d, v)
    with open(ART_OUT + 'LuaRules/Configs/carried_models.lua', 'w') as f:
        f.write('-- Made by Tools/art/carried/build.py: change them there. Each is a list of corners, three to a triangle, and each\n-- corner is x, y, z, nx, ny, nz, s, t: where it is on the piece it is drawn at, which way it faces, and on carried.png.\nreturn {\n')
        for name, rows in M.items(): f.write('\t%s = {\n' % name + ''.join('\t\t' + ','.join(g(v, 2 if i < 6 else 4) for i, v in enumerate(r)) + ',\n' for r in rows) + '\t},\n')
        f.write('}\n')
    with open(ART_OUT + 'LuaRules/Configs/carts.lua', 'w') as f:
        f.write('-- Made by Tools/art/carried/build.py, from carts.py: change them there. What folk push, and where its parts are, in elmos, for\n-- someone who stands at 0, 0, 0 and faces z. body, wheel: shapes in carried_models.lua (the wheel about its own middle). hands: where\n-- theirs are. rest: how many degrees it is let down about its axle, to stand on its legs.\nreturn {\n')
        for name, c in CARTS.items(): f.write('\t%s = { body = "%s", wheel = "%swheel", axle = { y = %g, z = %g }, radius = %g, hands = { y = %g, z = %g }, rest = %.1f },\n' % (name, name, name, *c['axle'], c['radius'], *c['hands'], rest(c)))
        f.write('}\n')
    print({k: len(v) // 3 for k, v in M.items()}, os.path.getsize(ART_OUT + 'LuaRules/Configs/carried_models.lua'), 'bytes')
