"""Weavers' cottages: a row of three, two storeys, after Forest Farm, near where FLOZi's family lived. python3 weavers/build.py, then town/atlas.py,
then town/subdivide.py. 112 x 40 elmos in a footprint of 7 x 4: a porch has the rest of it, in front.
Pieces: 1 the ground floor, 2 the floor above it, 3 gables, stacks and timbers, 4 the slates, 5 windows, doors, gutters and pots; smoke1 to smoke6;
faggot1 to faggot16, its firewood, along the back; and its options (../town/options.py says how those are named).
Its textures are on two sheets, the bottom right quarter of town_stone.png (town_weavers) and the lower half of the options' (town_weavers_ends)."""
import os, sys, inspect; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../town', '../windmill', '../folk', '../artlib')]
import numpy as np, cv2
from PIL import Image
import options as O; from options import V, UV, PX, quad, tri, box, beam, patch, rot, weld, write, out, unmirror
from paths import *
from occlusion import occl
import paint, material

HX, HZ, FL, EA, SL = 56., 20., 19., 37., .66                                    # half the length and depth, the upper floor, the eaves, the roof's slope
CH = dict(wfront=(0, 0, 784, 259), wback=(0, 267, 784, 259), wroof=(0, 534, 784, 176), wrubble=(0, 718, 336, 120), wdressed=(344, 718, 336, 90), wshade=(344, 816, 336, 50),
          lights=(0, 846, 320, 110), pfront=(792, 0, 112, 126), pleft=(792, 134, 77, 154), pright=(877, 134, 77, 154))
ENDS = dict(wleft=(0, 0, 280, 354), wright=(288, 0, 280, 354)); ENDS_AT = (0, 1484)
UV.update({k: (1024 + x, 1024 + y, w, h) for k, (x, y, w, h) in CH.items()}); UV.update({k: (ENDS_AT[0] + x, ENDS_AT[1] + y, w, h) for k, (x, y, w, h) in ENDS.items()})
UV.update(door_green=(914, 268, 106, 160), pot=(684, 438, 160, 60)); O.R = np.random.default_rng(1851); R = O.R
PI, MU = 3.9, .8                                                            # a light and its mullion; the mullion
wide = lambda n: n * PI - MU
UP, DN = (23.5, 33.), (6.5, 15.2)
# windows (from the left, how many lights, foot, head) and doors (from, to, head, chart), as seen from outside
WIN = dict(F=[(-52, 8, *UP), (-12, 6, *UP), (27, 5, *UP), (-31.4, 3, *DN), (-1, 4, *DN), (36, 4, *DN)], B=[(-46, 3, *UP), (-6, 3, *UP), (31, 4, *UP), (-44, 2, *DN), (-13, 2, *DN), (24, 2, *DN)], L=[(6, 2, *UP)], R=[(-14, 1, *DN)], PF=[(-45.6, 2, 6.2, 13.4)])
COLOURS = ('green', 'red', 'blue', 'wood')
DOOR = dict(F=[(-44.5, -35.5, 0, 17., 'doorl'), (-15, -6, 0, 17., 'doorm'), (22, 31, 0, 17., 'doorr')], B=[(3, 12, 0, 17., 'door_wood')], L=[], R=[(-4.5, 4.5, FL + .8, 34.2, 'door_wood')], PF=[], PL=[], PR=[(-29.6, -22.4, 0, 14.2, 'door_red')])
SIDE = dict(F=lambda u, y, d: V(u, y, HZ - d), B=lambda u, y, d: V(-u, y, d - HZ), L=lambda u, y, d: V(d - HX, y, u), R=lambda u, y, d: V(HX - d, y, -u),
            PF=lambda u, y, d: V(u, y, 31 - d), PL=lambda u, y, d: V(-50 + d, y, u), PR=lambda u, y, d: V(-34 - d, y, -u))
OUT = dict(F=V(0, 0, 1), B=V(0, 0, -1), L=V(-1, 0, 0), R=V(1, 0, 0), PF=V(0, 0, 1), PL=V(-1, 0, 0), PR=V(1, 0, 0))
CHART = dict(F=('wfront', -56), B=('wback', -56), L=('wleft', -20), R=('wright', -20), PF=('pfront', -50), PL=('pleft', 20), PR=('pright', -31))
at = lambda ch, u, v: (UV[ch][0] + u * PX, UV[ch][1] + UV[ch][3] - v * PX)
gable = lambda z: EA + SL * (HZ - abs(z)); slate = lambda z: gable(z) + .6; lean = lambda z: 21.4 - (z - 20) * .43
TOP = dict(F=lambda u: EA, B=lambda u: EA, L=gable, R=gable, PF=lambda u: lean(31), PL=lean, PR=lambda u: lean(-u)); THICK = 1.8

def bx(n, side, u0, u1, y0, y1, d0, d1, ch, skip='k'):
    """a block on a wall: d0 is its face, d1 its back (inwards)"""
    P = lambda u, y, d: SIDE[side](u, y, d); w, h, t = u1 - u0, y1 - y0, d1 - d0
    for k, q, a, b in (('f', [(u0, y0, d0), (u1, y0, d0), (u1, y1, d0), (u0, y1, d0)], w, h), ('l', [(u0, y0, d1), (u0, y0, d0), (u0, y1, d0), (u0, y1, d1)], t, h), ('r', [(u1, y0, d0), (u1, y0, d1), (u1, y1, d1), (u1, y1, d0)], t, h),
                       ('t', [(u0, y1, d0), (u1, y1, d0), (u1, y1, d1), (u0, y1, d1)], w, t), ('b', [(u0, y0, d1), (u1, y0, d1), (u1, y0, d0), (u0, y0, d0)], w, t)):
        if k not in skip: quad(n, [P(*c) for c in q], patch(ch, a, b))
def wall(side, u0, u1, cuts):
    """a wall with its holes, inside and outside. cuts: heights at which a new stage begins"""
    holes = [(a, a + wide(n), b, c) for a, n, b, c in WIN.get(side, [])] + [d[:4] for d in DOOR[side]]; top, P = TOP[side], SIDE[side]; ch, o = CHART[side]
    us = sorted({u0, u1, *(q for h in holes for q in h[:2]), *([0.] if side in 'LR' else [])}); st = 1.
    inner = lambda u: min(max(u, u0 + (THICK if side[0] != 'P' else 0)), u1 - (THICK if side[0] != 'P' else 0))
    for a, b in zip(us, us[1:]):
        mine = sorted((h[2], h[3]) for h in holes if h[0] <= a + 1e-6 and h[1] >= b - 1e-6); ys = [0.]
        for y0, y1 in mine: ys += [y0, y1]
        ys.append(None)
        for lo, hi in zip(ys[::2], ys[1::2]):
            for k, (s0, s1) in enumerate(zip([0., *cuts], [*cuts, None])):
                f = lambda u: (min(max(lo, s0), top(u)), min(*(q for q in (hi, s1, top(u)) if q is not None), top(u))); (p0, p1), (q0, q1) = f(a), f(b)
                if p1 - p0 < 1e-4 and q1 - q0 < 1e-4: continue
                n = str(k + 1); quad(n, [P(a, p0, 0), P(b, q0, 0), P(b, q1, 0), P(a, p1, 0)], [at(ch, a - o, p0), at(ch, b - o, q0), at(ch, b - o, q1), at(ch, a - o, p1)])
                m = max(1, round((b - a) / 28)); g = np.linspace(a, b, m + 1)                               # the inside, in pieces that its texture has room for
                for i, j in zip(g, g[1:]):
                    (r0, r1), (t0, t1) = f(i), f(j); T = patch('inside', j - i, max(r1, t1) - min(r0, t0)); x, y = T[0]; s = (T[1][0] - x) / (j - i); y_ = min(r0, t0)
                    quad(n, [P(inner(j), t0, THICK), P(inner(i), r0, THICK), P(inner(i), r1, THICK), P(inner(j), t1, THICK)], [(x, y - (t0 - y_) * s), (x + (j - i) * s, y - (r0 - y_) * s), (x + (j - i) * s, y - (r1 - y_) * s), (x, y - (t1 - y_) * s)])
    for k, c in enumerate([*cuts, None]):                                       # the tops
        if c is not None and side[0] != 'P' or c is None and side in 'FB': quad(str(k + 1), [P(u0, c or EA, 0), P(u1, c or EA, 0), P(u1, c or EA, THICK), P(u0, c or EA, THICK)], patch('wshade', u1 - u0, THICK))
    if side in 'LR':
        for a, b in ((-HZ, 0.), (0., HZ)): quad('3', [P(a, top(a), 0), P(b, top(b), 0), P(b, top(b), THICK), P(a, top(a), THICK)], patch('wshade', 24, THICK))
    for a, b, y0, y1 in holes:                                                 # the sides, head and foot of each hole
        n = '1' if y0 < FL - 2 else '2'; e = 1.25
        quad(n, [P(a, y0, 0), P(a, y0, e), P(a, y1, e), P(a, y1, 0)], patch('wshade', e, y1 - y0)); quad(n, [P(b, y0, e), P(b, y0, 0), P(b, y1, 0), P(b, y1, e)], patch('wshade', e, y1 - y0))
        quad(n, [P(a, y1, e), P(b, y1, e), P(b, y1, 0), P(a, y1, 0)], patch('wshade', b - a, e))
    for a, k, y0, y1 in WIN.get(side, []):
        n = '1' if y0 < FL - 2 else '2'; b = a + wide(k); bx(n, side, a - .9, b + .9, y0 - 1., y0, -.55, 1.25, 'wdressed')
        for i in range(1, k): bx(n, side, a + i * PI - MU, a + i * PI, y0, y1, .12, 1.25, 'wdressed', 'ktb')
        x, y, w, h = UV['lights']; f = w / 8; s = R.integers(0, 9 - k)
        for i in range(k): u = a + i * PI; quad('5', [P(u, y0, .95), P(u + PI - MU, y0, .95), P(u + PI - MU, y1, .95), P(u, y1, .95)], [(x + (s + i) * f, y + h), (x + (s + i + 1) * f, y + h), (x + (s + i + 1) * f, y), (x + (s + i) * f, y)])
    for a, b, y0, y1, c in DOOR[side]:
        for n, ch in [('5', c)] if c in UV else [('option_%s_%s_5' % (c, q), 'door_' + q) for q in COLOURS]: x, y, w, h = UV[ch]; quad(n, [P(a, y0, 1.), P(b, y0, 1.), P(b, y1, 1.), P(a, y1, 1.)], [(x, y + h), (x + w, y + h), (x + w, y), (x, y)])
        bx('1' if y0 < 2 else '2', side, a - 1.2, b + 1.2, y0 - (.9 if y0 else 0), y0 + (.9 if not y0 else 0), -2.4 if not y0 else -.8, .9, 'wdressed')
def inside():
    """party walls and the upper floor, seen while it is being built"""
    for c in (-18.67, 18.67):
        for n, y0, y1 in (('1', 0, FL), ('2', FL, EA)):
            for a, b in ((-HZ + THICK, 0), (0, HZ - THICK)):
                quad(n, [V(c - .9, y0, a), V(c - .9, y0, b), V(c - .9, y1, b), V(c - .9, y1, a)], patch('inside', b - a, y1 - y0)); quad(n, [V(c + .9, y0, b), V(c + .9, y0, a), V(c + .9, y1, a), V(c + .9, y1, b)], patch('inside', b - a, y1 - y0))
            quad(n, [V(c - .9, y1, HZ - THICK), V(c + .9, y1, HZ - THICK), V(c + .9, y1, THICK - HZ), V(c - .9, y1, THICK - HZ)], patch('wshade', 1.8, 36))
        z = HZ - THICK; h = lambda z: gable(z) - 1.2
        for x, k in ((c - .9, 1), (c + .9, -1)): P = [V(x, EA, -z), V(x, EA, z), V(x, h(z), z), V(x, h(0), 0), V(x, h(z), -z)][::k]; x0, y0, w, H = UV['inside']; T = [(x0 + 4 + (p[2] * k + 20) * 5, y0 + H - 4 - (p[1] - EA) * 5) for p in P]; [tri('3', [P[0], P[i], P[i + 1]], [T[0], T[i], T[i + 1]]) for i in (1, 2, 3)]
    for a, b in ((-54.2, -19.6), (-17.7, 17.7), (19.6, 54.2)):
        for z in np.linspace(-18.2, 18.2, 5)[:-1]: quad('2', [V(a, FL + .1, z + 9.1), V(b, FL + .1, z + 9.1), V(b, FL + .1, z), V(a, FL + .1, z)], patch('plank', 30, 8))
def timbers():
    for x in (*np.linspace(-51, -22, 6), *np.linspace(-15, 15, 6), *np.linspace(22, 51, 6)):
        for t in (-1, 1): beam('3', (x, gable(19) - 2.4, t * 19), (x, gable(.4) - 2.4, t * .4), 1.2, 1.5)
    for y, z in ((gable(0) - 4.2, 0), (gable(11) - 5.2, 11), (gable(11) - 5.2, -11)): box('3', (0, y, z), (108, 2., 1.6), side='plank', skip='lr')
def stack(x, w, pots, foot=20.):
    """a stack w long, across the ridge; a string of dressed stone a little over the slates, and a cap"""
    top = 60.5; f = lambda n, y0, y1, a, b, ch, lid: [quad(n, q, patch(ch, p, y1 - y0)) for q, p in (([V(x - a, y0, b), V(x + a, y0, b), V(x + a, y1, b), V(x - a, y1, b)], 2 * a), ([V(x + a, y0, -b), V(x - a, y0, -b), V(x - a, y1, -b), V(x + a, y1, -b)], 2 * a),
        ([V(x - a, y0, -b), V(x - a, y0, b), V(x - a, y1, b), V(x - a, y1, -b)], 2 * b), ([V(x + a, y0, b), V(x + a, y0, -b), V(x + a, y1, -b), V(x + a, y1, b)], 2 * b))] + ([quad(n, [V(x - a, y1, b), V(x + a, y1, b), V(x + a, y1, -b), V(x - a, y1, -b)], patch(ch, 2 * a, 2 * b)), quad(n, [V(x - a, y0, -b), V(x + a, y0, -b), V(x + a, y0, b), V(x - a, y0, b)], patch('wshade', 2 * a, 2 * b))] if lid else [])
    a, b = 3.1, w / 2; f('3', foot, foot + 16, a, b, 'wrubble', False); f('3', foot + 16, top - 8, a, b, 'wrubble', False); f('3', top - 8, top, a, b, 'wrubble', False); f('3', top, top + 1.1, a + .7, b + .7, 'wdressed', True); f('3', top + 1.1, top + 2., a + .2, b + .2, 'wdressed', True)
    x_, y_, w_, h_ = UV['pot']; K = 8
    for z in pots:
        c = V(x, top + 2, z); p = [(1.15, 0.), (.95, 3.4)]
        for k in range(K):
            e = [V(np.cos(q), 0, -np.sin(q)) for q in ((k + .5) * 2 * np.pi / K, (k + 1.5) * 2 * np.pi / K)]; u = [x_ + 4 + (w_ - 8) * q / K for q in (k, k + 1)]
            quad('5', [c + e[0] * p[0][0], c + e[1] * p[0][0], c + e[1] * p[1][0] + V(0, 3.4, 0), c + e[0] * p[1][0] + V(0, 3.4, 0)], [(u[0], y_ + h_ - 3), (u[1], y_ + h_ - 3), (u[1], y_ + 3), (u[0], y_ + 3)], n=[e[0], e[1], e[1], e[0]])
        P = [c + V(np.cos((k + .5) * 2 * np.pi / K) * .95, 3.4, -np.sin((k + .5) * 2 * np.pi / K) * .95) for k in range(K)]; q = UV['dark']; T = [(q[0] + 20 + 4 * np.cos(k), q[1] + 14 - 4 * np.sin(k)) for k in range(K)]
        for k in range(1, K - 1): tri('5', [P[0], P[k], P[k + 1]], [T[0], T[k], T[k + 1]])
        SMOKE.append((x, top + 5.4, z))
SMOKE = []
def slates():
    x, y, w, h = UV['wroof']; X = HX + .8; e = HZ + 1.3; L = e * np.hypot(1, SL); t = lambda u, z: (x + 2 + (u + X) / (2 * X) * (w - 4), y + 1 + z / e * (h - 2)); r = slate(0); f = slate(HZ) - 1.3 * SL; th = 1.
    for s in (1, -1):
        g = np.linspace(-X, X, 5)
        for a, b in zip(g, g[1:]): quad('4', [V(s * a, f, s * e), V(s * b, f, s * e), V(s * b, r, 0), V(s * a, r, 0)], [t(a, e), t(b, e), t(b, 0), t(a, 0)]); quad('4', [V(s * a, f - th, s * e), V(s * b, f - th, s * e), V(s * b, f, s * e), V(s * a, f, s * e)], [(x + 4 + (a + X) * 6.8, y + h - 2), (x + 4 + (b + X) * 6.8, y + h - 2), (x + 4 + (b + X) * 6.8, y + h - 9), (x + 4 + (a + X) * 6.8, y + h - 9)])      # as thick as they are
        quad('4', [V(-s * X, f - th, s * e), V(-s * X, EA, s * HZ), V(s * X, EA, s * HZ), V(s * X, f - th, s * e)], patch('dark', 7, 3))
        for q in (1, -1): P = [V(s * X, f - th, q * e), V(s * X, r - th, 0), V(s * X, r, 0), V(s * X, f, q * e)]; T = patch('wdressed', L, th); quad('4', P if s * q > 0 else P[::-1], T if s * q > 0 else T[::-1]); P = [V(s * X, f - th, q * e), V(s * X, r - th, 0), V(s * HX, r - th, 0), V(s * HX, f - th, q * e)]; quad('4', P[::-1] if s * q > 0 else P, patch('wshade', L, .8))
    for k in range(16):                                                        # ridge stones, from one end stack to the other
        a, b = -50 + 6.25 * k, -50 + 6.25 * (k + 1) - .12; y0, y1, l = r - 1.1, r + .75, 6.25
        for q in (1, -1): P = [V(a, y0 + .55, q * 1.7), V(b, y0 + .55, q * 1.7), V(b, y1, 0), V(a, y1, 0)]; T = patch('wdressed', l, 2.4); quad('4', P[::q], T[::q]); P = [V(a, y0 - .2, q * 1.7), V(b, y0 - .2, q * 1.7), V(b, y0 + .55, q * 1.7), V(a, y0 + .55, q * 1.7)]; T = patch('wshade', l, .8); quad('4', P[::q], T[::q])
def eaves():
    for s, side in ((1, 'F'), (-1, 'B')):
        for u in np.linspace(-53.5, 53.5, 13): bx('2', side, u - .5, u + .5, EA - 1.9, EA - .5, -1.5, 0, 'wdressed')                                        # corbels
        bx('5', side, -HX - .6, HX + .6, EA - .5, EA + .2, -2.6, -1.4, 'iron', 'b'); bx('5', side, 17.2 if s > 0 else -55, 18.0 if s > 0 else -54.2, 0, EA - .5, -.8, 0, 'iron')
def porch():
    wall('PF', -50, -34, []); wall('PL', 20, 31, []); wall('PR', -31, -20, []); a, b, zf = -51., -33., 32.; h = lambda z: lean(z) + .15; th = .9; T = lambda: patch('slates', 18, 13)
    quad('4', [V(a, h(zf) + th, zf), V(b, h(zf) + th, zf), V(b, h(20) + th, 20), V(a, h(20) + th, 20)], T()); quad('4', [V(a, h(zf), zf), V(b, h(zf), zf), V(b, h(zf) + th, zf), V(a, h(zf) + th, zf)], patch('wshade', 18, th))
    for x, k in ((a, 1), (b, -1)): P = [V(x, h(20), 20), V(x, h(zf), zf), V(x, h(zf) + th, zf), V(x, h(20) + th, 20)]; Q = patch('wshade', 13, th); quad('4', P[::k], Q[::k])
    quad('4', [V(b, h(zf), zf), V(a, h(zf), zf), V(a, h(20), 20), V(b, h(20), 20)], patch('dark', 6, 3))
def loft():
    """the door upstairs that wool and cloth went through, and the beam to lift them by"""
    box('3', (HX + 1.6, 37.6, 0), (9.6, 1.8, 1.6), side='plank', skip=''); beam('5', (HX + 5.4, 34.6, 0), (HX + 5.4, 37.6, 0), .7, ch='iron')
    bx('2', 'R', -6.1, -4.5, FL + .8, 34.2, -.2, 1.2, 'wdressed'); bx('2', 'R', 4.5, 6.1, FL + .8, 34.2, -.2, 1.2, 'wdressed')

def option(name, make):
    """what make() adds to the stages is made pieces of an option's instead"""
    had = {n: len(t) for n, t in out.items()}; make()
    for n in list(out):
        if n.isdigit() and len(out[n]) > had.get(n, 0): out.setdefault('option_%s_%s' % (name, n), []).extend(out[n][had.get(n, 0):]); del out[n][had.get(n, 0):]
def hoods():
    for a, b in ((-15, -6), (22, 31)):
        n = 'option_hoods_yes_5'; c = (a + b) / 2; box(n, (c, 18.6, HZ + 2.3), (13.4, 1.0, 5.4), rot('x', .10), side='wdressed', skip='')
        for q in (-5.3, 5.3): beam(n, (c + q, 15.6, HZ + .1), (c + q, 18.4, HZ + 3.4), 1.1, 1.3, 'wdressed', True)
def coping():
    n = 'option_gable_coped_4'
    for sx in (-1, 1):
        for t in (-1, 1):
            x = sx * (HX - .7); p, q = V(x, slate(HZ + 1.6) + .7, t * (HZ + 1.6)), V(x, slate(4.) + .7, t * 4.); N = 4
            for k in range(N): v = R.uniform(-.12, .12); beam(n, p + (q - p) * k / N, p + (q - p) * (k + .985) / N, 3.6 + v, 2.3 + v, 'wdressed', True)
            box(n, (x, EA - 3.2, t * (HZ + 1.1)), (3.8, 3.0, 3.0), side='wdressed', skip=''); box(n, (x, EA - 4.9, t * (HZ + .5)), (3.4, 1.8, 1.8), side='wdressed', skip='')
def bare_end():
    """where there is no stack at the right hand end: the last of the ridge stones, and a saddle stone on the gable's peak"""
    n = 'option_endstack_no_4'; r = slate(0); a, b, y0, y1 = 50., HX + .6, r - 1.1, r + .75
    for q in (1, -1):
        P = [V(a, y0 + .55, q * 1.7), V(b, y0 + .55, q * 1.7), V(b, y1, 0), V(a, y1, 0)]; T = patch('wdressed', b - a, 2.4); quad(n, P[::q], T[::q]); P = [V(a, y0 - .2, q * 1.7), V(b, y0 - .2, q * 1.7), V(b, y0 + .55, q * 1.7), V(a, y0 + .55, q * 1.7)]; T = patch('wshade', b - a, .8); quad(n, P[::q], T[::q])
        x = HX - .7; beam(n, V(x, slate(4.2) + .7, q * 4.2), V(x, slate(-.2 * q) + .7, -.2 * q), 3.7, 2.4, 'wdressed', True)
def moved(name, make, d):
    """one of the cottage's options, put where it goes here"""
    was = {n: out.pop(n) for n in list(out) if n.startswith('option_' + name)}; make()
    for n in [n for n in out if n.startswith('option_' + name)]: out[n[:-1] + '5'] = [(p + V(*d), uv, m) for p, uv, m in out.pop(n)]
    out.update(was)
def firewood():
    """faggot1 to faggot16: the size of the cottage's, and lying along the back wall in two stacks, four high"""
    r, i = 1.22, 0
    for x in (25.2, 14.9): 
        for s in (-3.4, 3.4): O.log('5', (x + s, -.5, -HZ - 5.6), (x + s, 10.2 + R.uniform(-.5, .5), -HZ - 5.3), .45, .36)
    for y in range(4):
        for x in (25.2, 14.9):
            for z in range(2):
                i += 1; n = 'faggot%d' % i; c = V(x + R.uniform(-.2, .2), .15 + r + y * 2.3, -HZ - 1.35 - z * 2.55); t0 = R.uniform(0, 6.3); w_ = R.uniform(-.03, .03); a = V(np.cos(w_), R.uniform(-.012, .012), np.sin(w_)); side = V(-np.sin(w_), 0, np.cos(w_))
                for d, t, w in [(0., 0., .5)] + [(r * .66, t0 + q * 2 * np.pi / 7 + R.uniform(-.14, .14), R.uniform(.34, .5)) for q in range(7)]:
                    p = c + side * np.cos(t) * d + V(0, 1, 0) * np.sin(t) * d; e, f = R.uniform(4.3, 5.0, 2); O.log(n, p + a * e, p - a * f, w, w * R.uniform(.75, .95))
                for q in (-2.5, 2.5): O.round_(n, c + a * (q - .2), c + a * (q + .2), r * .98, r * .98, 7, 'sawn')

def coursed(f):
    """paint.wall with bigger blocks in evener courses, as they are here, and paint.roof with thicker slates"""
    s = inspect.getsource(f)
    for a, b in ((('rng.uniform(.13,.235)', 'rng.uniform(.18,.26)'), ('rng.uniform(.18,.50)', 'rng.uniform(.30,.72)'), ('rng.random()<.2:', 'rng.random()<.05:')) if f is paint.wall else (('[.17,.33]', '[.24,.44]'), ('1-.42*np.exp', '1-.55*np.exp'))): assert a in s; s = s.replace(a, b)
    d = dict(vars(paint)); exec(s, d); return d[f.__name__]
def sheets(T):
    paint.rng = rng = np.random.default_rng(1851); wall_, roof_ = coursed(paint.wall), coursed(paint.roof); im, ends = [np.full((1024, 1024, 3), (112, 106, 94), np.float32) for _ in range(2)]; A = {**{k: (im, v) for k, v in CH.items()}, **{k: (ends, v) for k, v in ENDS.items()}}
    put = lambda k, a: paint.put(A[k][0], a, *A[k][1]); size = lambda k: (A[k][1][2] / 56, A[k][1][3] / 56)
    def sooty(a, k=.74):                                                       # a century of smoke, less under the eaves and by the ground
        h, w = a.shape[:2]; g = a.mean(-1, keepdims=True); n = np.clip(.5 + .25 * paint.noise(h, w, 60) + .12 * paint.noise(h, w, 8), 0, 1)[..., None]; return (a * .62 + g * .38 * np.float32([1.02, 1., .95])) * (k + (1 - k) * .55 * (1 - n))
    for side, (c, o) in CHART.items():
        holes = [((a - o) / 8, (a - o + wide(n)) / 8, y0 / 8, y1 / 8) for a, n, y0, y1 in WIN.get(side, [])] + [((d[0] - o) / 8, (d[1] - o) / 8, d[2] / 8, d[3] / 8) for d in DOOR[side]]
        put(c, sooty(wall_(*size(c), holes, quoins=(side not in ('PL',), side not in ('PR',))), .92 if side[0] == 'P' else .74))
    put('wroof', roof_(*size('wroof')) * np.float32([.93, .92, .92])); put('wrubble', sooty(wall_(*size('wrubble'), quoins=(False, False)), .7)); put('wdressed', sooty(paint.dressed_strip(*size('wdressed')), .86)); put('wshade', sooty(paint.dressed_strip(*size('wshade'), .6), .85))
    x, y, w, h = CH['lights']; s = 4; f = w // 8                                 # casements of small panes, each with its own gleam
    for k in range(8):
        W, H = f * s, h * s; Y, X = np.mgrid[0:H, 0:W] / np.float32([H, W])[:, None, None]; g = np.float32([40, 48, 53]) * (1.1 - .55 * Y)[..., None] + (np.exp(-((X + Y * .5 - rng.uniform(.3, 1.2)) / .16) ** 2) * rng.uniform(6, 20))[..., None]
        if k in (2, 5): cu = (X < .30 + .04 * np.sin(Y * 9))[..., None] if k == 2 else (Y > .52)[..., None]; g = np.where(cu, np.float32([136, 128, 112] if k == 2 else [120, 112, 98]) * (.6 + .06 * np.sin(X * 60))[..., None], g)
        ip = lambda v, n: np.abs((v * n) % 1 - .5) * 2; bar = np.maximum(ip(X, 2) > .90, ip(Y, 4) > .945); edge = (np.minimum(X, 1 - X) < .085) | (np.minimum(Y, 1 - Y) < .035); c = np.float32([150, 146, 130]); g = np.where((bar | edge)[..., None], c * (.92 + .1 * (X < .08))[..., None], g); g *= (1 - .45 * np.exp(-Y / .05) - .25 * np.exp(-X / .06))[..., None]
        im[y:y + h, x + k * f:x + (k + 1) * f] = cv2.resize(g.astype(np.float32), (f, h), interpolation=cv2.INTER_AREA)
    S = np.stack([T[..., 0], -T[..., 2], T[..., 1]], -1) / 8; st = 4; z3 = lambda P: np.stack([P[..., 0], -P[..., 2], P[..., 1]], -1)
    for c, p, n in [(c, (lambda u, v, side=side, o=o: SIDE[side](u + o, v, 0)), OUT[side]) for side, (c, o) in CHART.items()] + [('wroof', lambda u, v: V(u - 56, slate(0) + .05 - (21.3 * (1 - v / 25.1)) * SL, 21.3 * (1 - v / 25.1)), V(0, 1, SL) / np.hypot(1, SL))]:
        img, (x, y, w, h) = A[c]; gx, gy = np.meshgrid(np.arange(st / 2, w + st / 2, st), np.arange(st / 2, h + st / 2, st)); P = np.array([p(a / PX, (h - b) / PX) for a, b in zip(gx.reshape(-1), gy.reshape(-1))]); q = occl(S, z3(P) / 8, z3(np.tile(n, (len(P), 1))), 200, 1).reshape(gx.shape); q = cv2.GaussianBlur(q, (0, 0), 1.1); q = np.clip(q / np.percentile(q, 90), 0, 1)
        img[y:y + h, x:x + w] *= (1 - .6 * (1 - np.clip(cv2.resize(q.astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC), 0, 1)))[..., None]
    x, y, w, h = CH['lights']; glass = np.zeros((1024, 1024), bool); glass[y:y + h, x:x + w] = im[y:y + h, x:x + w].mean(-1) < 78
    for name, a, C, g in (('town_weavers', im, CH, glass), ('town_weavers_ends', ends[:380], ENDS, None)):
        Image.fromarray(np.dstack([a.clip(0, 255), np.zeros(a.shape[:2])]).round().astype(np.uint8), 'RGBA').save(ART_TEX + name + '.png'); t = np.zeros((*a.shape[:2], 4), np.uint8); t[..., 3] = 255; t[..., 1] = 6
        if g is not None: t[g, 1] = 110
        Image.fromarray(t, 'RGBA').save(ART_TEX + name + '2.png'); material.make(name, [(*v, *((.8, 228, 0) if k in ('wdressed', 'wshade') else (.5, 190, 0) if k == 'lights' else (1.7, 226, 0, 'soft'))) for k, v in C.items()])

if __name__ == '__main__':
    for side, a in (('F', HX), ('B', HX), ('L', HZ), ('R', HZ)): wall(side, -a, a, [FL] if a == HX else [FL, EA])
    inside(); timbers(); stack(-52.6, 8.6, (-1.9, 1.9)); stack(18.67, 11.6, (-3.4, 0, 3.4)); option('endstack_yes', lambda: stack(52.6, 6.8, (0,), 35.6)); slates(); eaves(); option('porch_leanto', porch); loft()
    bare_end(); hoods(); coping(); moved('butt', O.butt, (62.0, 0, 0)); moved('bench', O.bench, (-14.1, 0, 0)); firewood()
    print('turned round:', unmirror()); sheets(np.array([t[0] for n in out if n.isdigit() for t in out[n]]))
    none = (np.zeros((0, 8), '<f4'), np.zeros(0, '<i4')); kids = [(n, weld(out[n]), (0., 0., 0.)) for n in [*'12345', *sorted(n for n in out if not n.isdigit())]] + [('smoke%d' % (i + 1), none, p) for i, p in enumerate(sorted(SMOKE))]
    write(ART_OBJ + 'res_weavers.s3o', ('town_stone.png', 'town_stone2.png'), none, kids, (72., 66., 0., 26., 0.)); print({n: len(g[1]) // 3 for n, g, _ in kids})
