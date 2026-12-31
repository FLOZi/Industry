"""The cottage's options: things that some cottages have and some do not. python3 town/options.py, then town/atlas.py

Pieces are option_<slot>_<choice>_<stage>: of each slot one choice is seen (or none), from that stage of the building on.
LuaRules/Configs/building_looks.lua has the odds. The model starts as cottage_plain.s3o, which is what
../cottage/build.py and chimneys.py made (so no Rhino file is needed): the green door and the middle stack are cut out of the stages
they were in, and the rest is made here. The new textures are a sheet of their own,
town_options.png, which goes in the bottom left quarter of town_stone.png."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../windmill', '../folk', '../artlib')]
import struct
import numpy as np, cv2
from PIL import Image
from paths import *
from pushers import pieces
from render import find

SIZE = 2048.; PX = 7.; R = np.random.default_rng(1861); V = lambda *a: np.array(a, float); out = {}
OPT = dict(door_red=(0, 0, 106, 160), door_blue=(114, 0, 106, 160), door_wood=(228, 0, 106, 160), barrel=(342, 0, 240, 64), hoop=(342, 72, 240, 12), water=(342, 92, 64, 64),
           bark=(0, 170, 330, 82), logend=(340, 170, 82, 82), sawn=(430, 170, 516, 56),
           backroof=(0, 262, 672, 82), backwall=(0, 352, 672, 98), backl=(684, 262, 70, 140), backr=(764, 262, 70, 140))   # on the options' own sheet
UV = dict(rubble=(684, 0, 336, 78), dressed=(684, 88, 336, 100), shade=(684, 198, 336, 60), iron=(684, 508, 160, 30), dark=(684, 546, 60, 30))                                    # the cottage's
UV.update(plank=(1368, 824, 216, 60), slates=(1030, 540, 548, 200), stone=(1024, 10, 200, 120), inside=(30, 712, 220, 250), win1=(684, 268, 106, 160))                                                      # the bakehouse's
UV.update({k: (x, 1024 + y, w, h) for k, (x, y, w, h) in OPT.items()})
exec(open(ART_DIR + 'artlib/shapes.py').read())
HOLE = (3.2, 3.911); EA, RI, S = 20., 39.2, .96; WALL = 20.                                        # eaves, ridge, slope of the roof; the front wall's z

def door(piece, ch):
    x, y, w, h = UV[ch]; quad(piece, [V(-5.6, 1.6, 18.4), V(5.6, 1.6, 18.4), V(5.6, 18.4, 18.4), V(-5.6, 18.4, 18.4)], [(x, y + h), (x + w, y + h), (x + w, y), (x, y)])
def leanto():
    """a porch: a small lean-to of the walls' stone, open at the front, its roof tucked in under the gutter"""
    a, b, X, W = 'option_porch_leanto_1', 'option_porch_leanto_3', 8.6, 1.7; z1 = 28.2; yb, yf = 18.9, 15.7; k = (yb - yf) / (z1 - WALL); top = lambda z: yb - (z - WALL) * k
    for s in (-1, 1):
        o, i = s * X, s * (X - W); P = [V(o, 0, WALL), V(o, 0, z1), V(o, yf, z1), V(o, yb, WALL)]; T = patch('rubble', 8.2, 18.6, .55); quad(a, P if s < 0 else P[::-1], T if s < 0 else T[::-1])
        P = [V(i, 0, z1), V(i, 0, WALL), V(i, yb, WALL), V(i, yf, z1)]; T = patch('shade', 8.2, 18.6, .45); quad(a, P if s < 0 else P[::-1], T if s < 0 else T[::-1])
        l, r = min(o, i), max(o, i); quad(a, [V(l, 0, z1), V(r, 0, z1), V(r, yf, z1), V(l, yf, z1)], patch('dressed', W, 14.6, .9))
    box(a, (0, 13.8, z1 - .8), (2 * X + .5, 2.1, 1.9), side='dressed', skip='')                                 # the lintel
    box(a, (0, 0, z1 + .9), (12.6, .8, 2.6), side='dressed')                                                   # and a step
    e, t = 1.1, .8; xo = X + e; zf = z1 + 1.5; yo = top(zf) + .1; P = [V(-xo, yo + t, zf), V(xo, yo + t, zf), V(xo, yb + t + .1, WALL - .1), V(-xo, yb + t + .1, WALL - .1)]; quad(b, P, patch('slates', 2 * xo, 10.6))
    quad(b, [V(-xo, yo, zf), V(xo, yo, zf), V(xo, yo + t, zf), V(-xo, yo + t, zf)], patch('shade', 2 * xo, t)); quad(b, [V(xo, yo, zf), V(-xo, yo, zf), V(-xo, yb, WALL), V(xo, yb, WALL)], patch('dark', 6, 3))
    for s in (-1, 1): P = [V(s * xo, yb + .1, WALL), V(s * xo, yo, zf), V(s * xo, yo + t, zf), V(s * xo, yb + t + .1, WALL)]; quad(b, P if s < 0 else P[::-1], patch('shade', 10, t))
def hood():
    """a slab of stone over the door, on two brackets"""
    n = 'option_porch_hood_4'; M = rot('x', .10); box(n, (0, 18.0, WALL + 2.2), (15.6, 1.0, 5.2), M, side='dressed', skip='')
    for s in (-1, 1): beam(n, (s * 6.5, 14.8, WALL + .1), (s * 6.5, 17.7, WALL + 3.4), 1.1, 1.3, 'dressed', True); box(n, (s * 6.5, 13.9, WALL + .4), (1.3, 4.1, .9), side='dressed', skip='')
def coping():
    """raised copings on the gables, with a kneeler at the foot of each"""
    n = 'option_gable_coped_3'
    for sx in (-1, 1):
        for s in (-1, 1):
            x = sx * 47.3; foot, head = V(x, RI - S * 21.6 + 1.4, s * 21.6), V(x, RI - S * 3.7 + 1.4, s * 3.7); L = np.linalg.norm(head - foot); N = 4
            for k in range(N): p, q = foot + (head - foot) * k / N, foot + (head - foot) * (k + .985) / N; w = R.uniform(-.12, .12); beam(n, p, q, 3.6 + w, 2.3 + w, 'dressed', True)
            box(n, (x, 16.7, s * 21.1), (3.8, 3.0, 3.0), side='dressed', skip=''); box(n, (x, 15.0, s * 20.5), (3.4, 1.8, 1.8), side='dressed', skip='')
def ridge():
    """the roof where there is no middle stack: it was made with a hole there"""
    for s, y in ((1, 296), (-1, 499)):                                        # (slates of the same courses, but from further along: there is shade painted round the stack)
        p = lambda x, z: V(s * x, RI - S * z, s * z); t = lambda x, z: ((x + 48 + 17) * PX, y + 195 - (WALL - z) * np.hypot(1, S) * PX); c = [(-HOLE[0], HOLE[1]), (HOLE[0], HOLE[1]), (HOLE[0], 0), (-HOLE[0], 0)]; quad('option_stack_none_3', [p(*q) for q in c], [t(*q) for q in c])
def butt():
    n = 'option_butt_yes_4'; c = V(-44.4, 0, 23.); box(n, c, (5.4, 1.0, 5.4), side='dressed'); prof = [(1.0, 2.15), (3.0, 2.6), (6.0, 2.6), (8.2, 2.2)]; K = 9
    for (y0, r0), (y1, r1) in zip(prof, prof[1:]):
        x, y, w, h = UV['barrel']; f = lambda q: y + h - 2 - (q - 1.) / 7.2 * (h - 4)
        for k in range(K):
            a = [(k + d) * 2 * np.pi / K for d in (0, 1)]; e = [V(np.sin(t), 0, np.cos(t)) for t in a]; u = [x + 2 + (w - 4) * (k + d) / K for d in (0, 1)]
            quad(n, [c + e[0] * r0 + V(0, y0, 0), c + e[1] * r0 + V(0, y0, 0), c + e[1] * r1 + V(0, y1, 0), c + e[0] * r1 + V(0, y1, 0)], [(u[0], f(y0)), (u[1], f(y0)), (u[1], f(y1)), (u[0], f(y1))], n=[e[0], e[1], e[1], e[0]])
    x, y, w, h = UV['water']; p = [(np.sin(k * 2 * np.pi / K), np.cos(k * 2 * np.pi / K)) for k in range(K)]
    for k in range(1, K - 1): tri(n, [c + V(p[i][0] * 2.2, 8.2, p[i][1] * 2.2) for i in (0, k, k + 1)], [(x + w / 2 + p[i][0] * w * .48, y + h / 2 + p[i][1] * h * .48) for i in (0, k, k + 1)])
    beam(n, (-47.4, 11.2, 20.7), (-45.0, 9.0, 22.6), .7, ch='iron')                                              # a spout from the downpipe
def bench():
    n = 'option_bench_yes_4'; box(n, (20.6, 3.8, WALL + 2.0), (13.2, .7, 2.8), side='plank', skip='')
    for x in (15.6, 25.6): box(n, (x, 0, WALL + 2.0), (1.3, 3.8, 2.3), side='dressed')
def log(st, p, q, r0, r1, n=5): round_(st, p, q, r0, r1, n, 'bark', 'logend')
def firewood():
    """not an option: faggot1 to faggot8, a bundle for each that the cottage holds, along the front wall. The size of those at the
    woodman's shelter, and made in the same way (faggot() in ../timber/model.py), but lying along the wall"""
    r, i = 1.22, 0
    for x in (-24.6, -17.4): log('stakes', (x, -.5, WALL + 5.6), (x, 10.2 + R.uniform(-.5, .5), WALL + 5.3), .45, .36)         # (they go with stage 4)
    for y in range(4):
        for x in (-21.,):
            for z in range(2):
                i += 1; n = 'faggot%d' % i; c = V(x + R.uniform(-.3, .3), .15 + r + y * 2.3, WALL + 1.35 + z * 2.55); t0 = R.uniform(0, 6.3); w_ = R.uniform(-.03, .03); a = V(np.cos(w_), R.uniform(-.012, .012), np.sin(w_)); side = V(-np.sin(w_), 0, np.cos(w_))
                for d, t, w in [(0., 0., .5)] + [(r * .66, t0 + q * 2 * np.pi / 7 + R.uniform(-.14, .14), R.uniform(.34, .5)) for q in range(7)]:
                    p = c + side * np.cos(t) * d + V(0, 1, 0) * np.sin(t) * d; e, f = R.uniform(4.4, 5.3, 2); log(n, p + a * e, p - a * f, w, w * R.uniform(.75, .95))
                for q in (-2.5, 2.5): round_(n, c + a * (q - .2), c + a * (q + .2), r * .98, r * .98, 7, 'sawn')

def breast(s):
    """the chimney breast at one end, for stage 2"""
    n = 'to2'; y = lambda z, d=0.: RI - S * abs(z) - d
    x0, x1, w = s * 42.4, s * 46.4, 3.911; face = lambda P, T, inner=True: quad(n, P if s < 0 else P[::-1], T if s < 0 else T[::-1])
    f = 4.6                                                              # the fireplace: how high; it is 5 wide
    for z0, z1, a, b in ((-w, -2.5, 0, f), (2.5, w, 0, f), (-w, w, f, 13.), (-w, w, 13., 24.5), (-w, w, 24.5, y(w))): face([V(x0, a, z1), V(x0, a, z0), V(x0, b, z0), V(x0, b, z1)], patch('rubble', z1 - z0, b - a))
    P, T = [V(x0, y(w), w), V(x0, y(w), -w), V(x0, y(0), 0)], patch('rubble', 7.8, 3.8)[:3]; tri(n, P if s < 0 else P[::-1], T if s < 0 else T[::-1])
    for z in (-w, w):                                                      # its sides
        for a, b in ((0, 12.), (12., 24.), (24., y(w))): P, T = [V(min(x0, x1), a, z), V(max(x0, x1), a, z), V(max(x0, x1), b, z), V(min(x0, x1), b, z)], patch('rubble', 4, b - a); quad(n, P if z > 0 else P[::-1], T if z > 0 else T[::-1])
    box(n, (s * 44.4, f, 0), (7.4, 1.5, 4.6), rot('y', np.pi / 2), side='dressed', skip='')                                       # a lintel, and soot
    xb = s * 45.6; P = [V(xb, 0, 2.5), V(xb, 0, -2.5), V(xb, f, -2.5), V(xb, f, 2.5)]; T = patch('dark', 5, 4); quad(n, P if s < 0 else P[::-1], T)
    for z in (-2.5, 2.5): quad(n, [V(x0, 0, z), V(xb, 0, z), V(xb, f, z), V(x0, f, z)], patch('shade', 3, f), True)
BK, YK = -30., 14.                                                          # the lean-to at the back: its wall, and how high its roof is there
SMALL = [(-36.5, -29.5, 5., 11.4), (-3.5, 3.5, 5., 11.4), (29.5, 36.5, 5., 11.4)]; SIDE = (-28., -21.2, 12.4)          # its windows (x, y), and side door (z, height)
def outshut():
    """a lean-to along the back, its roof running on down from the cottage's: walls, timbers, slates, then windows, side door and gutter.
    With none ("plain") there is the cottage's own back gutter. It is outside the first cottage's walls, so nothing else has to change"""
    N = ['', *('option_back_leanto_%d' % k for k in (1, 2, 3, 4))]; top = lambda z: YK + (z - BK) * (20 - YK) / (-20 - BK); at = lambda ch, u, v: (UV[ch][0] + u * PX, UV[ch][1] + UV[ch][3] - v * PX); T_ = 1.6
    def face(n, P, T, flip): quad(n, P[::-1] if flip else P, T[::-1] if flip else T)
    xs = [-48.] + [q for w in SMALL for q in w[:2]] + [48.]
    for a, b in zip(xs, xs[1:]):                                               # the back wall, and its inside
        w = [w for w in SMALL if w[0] == a]
        for y0, y1 in [(0, w[0][2]), (w[0][3], YK)] if w else [(0, YK)]:
            quad(N[1], [V(b, y0, BK), V(a, y0, BK), V(a, y1, BK), V(b, y1, BK)], [at('backwall', 48 - x, y) for x, y in ((b, y0), (a, y0), (a, y1), (b, y1))]); i, j = max(a, -46.4), min(b, 46.4)
            for l, m in ((i, (i + j) / 2), ((i + j) / 2, j)): quad(N[1], [V(l, y0, BK + T_), V(m, y0, BK + T_), V(m, y1, BK + T_), V(l, y1, BK + T_)], patch('inside', m - l, y1 - y0))
    quad(N[1], [V(-48, YK, BK + T_), V(48, YK, BK + T_), V(48, YK, BK), V(-48, YK, BK)], patch('shade', 96, T_, .5))
    for a, b, c, d in SMALL:
        i = BK + 1.2; x, y, w, h = UV['win1']; quad(N[4], [V(b, c, i), V(a, c, i), V(a, d, i), V(b, d, i)], [(x, y + h), (x + w, y + h), (x + w, y), (x, y)])
        for s, q in ((1, a), (-1, b)): face(N[1], [V(q, c, i), V(q, c, BK), V(q, d, BK), V(q, d, i)], patch('shade', T_, d - c), s < 0)
        quad(N[1], [V(a, d, BK), V(b, d, BK), V(b, d, i), V(a, d, i)], patch('shade', b - a, T_)); box(N[1], ((a + b) / 2, c - .9, BK + .3), (b - a + 1.6, 1., 1.8), side='dressed', skip='')
    zs = [BK, SIDE[0], SIDE[1], -20.]
    for s in (-1, 1):                                                         # the ends
        for a, b in zip(zs, zs[1:]):
            foot = SIDE[2] if s < 0 and a == SIDE[0] else 0.; P = [(a, foot), (b, foot), (b, top(b)), (a, top(a))]
            face(N[1], [V(s * 48, y, z) for z, y in P], [at('backl', z - BK, y) if s < 0 else at('backr', -20 - z, y) for z, y in P], s > 0)
            I = [(max(z, BK + T_), y) for z, y in P]; T = patch('inside', b - a, top(b)); u, v = T[0]; k = (T[1][0] - T[0][0]) / (b - a); face(N[1], [V(s * 46.4, y, z) for z, y in I], [(u + (z - a) * k, v - y * k) for z, y in I], s < 0)
            face(N[1], [V(s * 46.4, top(a), a), V(s * 46.4, top(b), b), V(s * 48, top(b), b), V(s * 48, top(a), a)], patch('shade', b - a, T_, .7), s > 0)
    a, b, h = SIDE; x, y, w, h_ = UV['door_wood']; i = -46.9; quad(N[4], [V(i, 0, a), V(i, 0, b), V(i, h, b), V(i, h, a)], [(x, y + h_), (x + w, y + h_), (x + w, y), (x, y)])
    for z, s in ((a, 1), (b, -1)): face(N[1], [V(-48, 0, z), V(i, 0, z), V(i, h, z), V(-48, h, z)], patch('shade', 1.1, h), s < 0); box(N[1], (-47.7, 0, z - s * .55), (1.1, h, 1.), rot('y', np.pi / 2), side='dressed')
    box(N[1], (-47.7, h, (a + b) / 2), (b - a + 2.2, 1.6, 1.), rot('y', np.pi / 2), side='dressed', skip=''); box(N[1], (-48.6, 0, (a + b) / 2), (b - a + 1, .7, 2.4), rot('y', np.pi / 2), side='dressed')
    for x in np.linspace(-37.6, 37.6, 9): beam(N[2], (x, top(-20.4) - 2.7, -20.4), (x, top(BK + 1) - 2.7, BK + 1), 1.2, 1.5)
    box(N[2], (0, top(-21) - 5.4, -21), (92.8, 1.6, 1.2), side='plank', skip='lr')
    L = np.hypot(-20 - BK, 20 - YK); quad(N[3], [V(48, YK, BK), V(-48, YK, BK), V(-48, 20, -20), V(48, 20, -20)], [at('backroof', *q) for q in ((0, 0), (96, 0), (96, L), (0, L))])
    for s in (-1, 1): beam(N[3], (s * 47.5, 20.15, -20), (s * 47.5, YK + .05, BK - .2), 1.5, .8, 'dressed', True)
    y, z = YK - .9, BK - .9                                                  # gutter and downpipe
    quad(N[4], [V(48, y, z - .75), V(-48, y, z - .75), V(-48, y + .8, z - .75), V(48, y + .8, z - .75)], patch('iron', 96, .8)); quad(N[4], [V(-48, y, z + .8), V(-48, y, z - .75), V(48, y, z - .75), V(48, y, z + .8)], patch('iron', 1.5, 1.5)); quad(N[4], [V(-48, y + .7, z + .8), V(48, y + .7, z + .8), V(48, y + .7, z - .75), V(-48, y + .7, z - .75)], patch('dark', 7, 3))
    for s in (-1, 1): face(N[4], [V(s * 48, y, z - .75), V(s * 48, y, z + .8), V(s * 48, y + .8, z + .8), V(s * 48, y + .8, z - .75)], patch('iron', 1.5, .8), s > 0)
    beam(N[4], (47.5, 0, BK - .3), (47.5, y, BK - .3), .6, ch='iron')

def unmirror():
    """turns round what has its texture back to front, as normal maps are lit from the wrong side there"""
    c = 0
    for n, T in out.items():
        for i, (p, uv, m) in enumerate(T):
            uv = np.asarray(uv, float); a, b = uv[1] - uv[0], uv[2] - uv[0]; area = a[1] * b[0] - a[0] * b[1]
            if abs(area) < 1e-6 or area * (np.cross(p[1] - p[0], p[2] - p[0]) @ np.sum(m, 0)) > 0: continue
            k = [k for k, (x, y, w, h) in UV.items() if x - 1 <= uv[:, 0].min() and uv[:, 0].max() <= x + w + 1 and y - 1 <= uv[:, 1].min() and uv[:, 1].max() <= y + h + 1]; k = min(k, key=lambda k: UV[k][2] * UV[k][3]); assert k[:4] != 'back' and k not in ('wfront', 'wback', 'wleft', 'wright', 'wroof', 'lights'), k
            x, y, w, h = UV[k]; T[i] = (p, np.stack([2 * x + w - uv[:, 0], uv[:, 1]], 1), m); c += 1
    return c

def frame():
    """for stage 2, before there is a roof: a chimney breast under each of the end stacks, tops for the gables, and the roof's timbers.
    It is all hidden once the slates are on (and well below them, as the shader bends the roof)"""
    n = 'to2'; y = lambda z, d=0.: RI - S * abs(z) - d
    for s in (-1, 1):
        breast(s)
        for t in (-1, 1):                                                      # the tops of the gables, a hair under where the slates will be
            a, b = s * 46.4, s * 48.; P = [V(a, y(20, .5), t * 20.), V(b, y(20, .5), t * 20.), V(b, y(0, .5), 0), V(a, y(0, .5), 0)]; k = (b > a) == (t > 0); T = patch('shade', 27, 1.6); T = [T[1], T[2], T[3], T[0]]; quad(n, P if k else P[::-1], T if k else T[::-1])
    for x in np.linspace(-37.6, 37.6, 9):                                      # rafters, a ridge board and a purlin to each slope
        for t in (-1, 1): beam(n, (x, y(19.4, 2.7), t * 19.4), (x, y(.3, 2.7), t * .3), 1.2, 1.5, caps=False)
    box(n, (0, RI - 4.4, 0), (84.8, 2.4, .8), side='plank', skip='lr')
    for t in (-1, 1): box(n, (0, y(10, 5.4), t * 10.), (92.8, 1.6, 1.4), side='plank', skip='lr')

def paint_back(im, solid):
    """the lean-to's own slates and walls, with their shade. solid: the triangles that shade them"""
    import paint; from occlusion import occl
    paint.rng = np.random.default_rng(1847); img = np.empty((1024, 1024, 3), np.float32); img[:] = im[600, 600]; put = lambda k, a: paint.put(img, a, *OPT[k]); w, h = OPT['backroof'][2] / 56, OPT['backroof'][3] / 56
    a = paint.roof(w, h + 3.5); put('backroof', a[-int(round(a.shape[0] * h / (h + 3.5))):])                                    # the lowest of a longer roof: the big slates
    put('backwall', paint.wall(12, 98 / 56, [((48 - b) / 8, (48 - a) / 8, c / 8, d / 8) for a, b, c, d in SMALL], tone=.97))
    for k, q in (('backl', (True, False)), ('backr', (False, True))): put(k, paint.wall(70 / 56, 140 / 56, quoins=q, tone=.95))
    T = np.stack([solid[..., 0], -solid[..., 2], solid[..., 1]], -1) / 8; st = 2; k = (20 - YK) / (-20 - BK); l = np.hypot(k, 1)
    for c in ('backroof', 'backwall', 'backl', 'backr'):
        x, y, w, h = OPT[c]; gx, gy = np.meshgrid(np.arange(st / 2, w + st / 2, st), np.arange(st / 2, h + st / 2, st)); u, v = gx.reshape(-1) / PX, (h - gy.reshape(-1)) / PX; o, i = np.zeros_like(u), np.ones_like(u)
        P, n = {'backroof': ((48 - u, YK + v * k / l, BK + v / l), (o, i / l, -i * k / l)), 'backwall': ((48 - u, v, o + BK), (o, o, -i)), 'backl': ((o - 48, v, BK + u), (-i, o, o)), 'backr': ((o + 48, v, -20 - u), (i, o, o))}[c]
        q = occl(T, np.stack([P[0], -P[2], P[1]], -1) / 8, np.stack([n[0], -n[2], n[1]], -1), 220, 1).reshape(gx.shape); q = cv2.GaussianBlur(q, (0, 0), 2.2); q = np.clip(q / np.percentile(q, 90), 0, 1)
        if c in ('backl', 'backr'): q = np.maximum(q, .75)
        img[y:y + h, x:x + w] *= (1 - .62 * (1 - np.clip(cv2.resize(q.astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC), 0, 1)))[..., None]
    im[258:456] = img[258:456]

def paint_sheet(solid):
    """town_options.png, its normals and roughness"""
    import material
    game = find('UnitTextures/', 'town_stone.png'); src = np.asarray(Image.open(game).convert('RGB')).astype(np.float32); d = src[268:428, 914:1020]
    im = np.empty((1024, 1024, 3), np.float32); im[:] = (128, 122, 110); put = lambda k, a: im.__setitem__(np.s_[OPT[k][1]:OPT[k][1] + OPT[k][3], OPT[k][0]:OPT[k][0] + OPT[k][2]], a)
    r, g, b = d[..., 0], d[..., 1], d[..., 2]; green = np.clip((g - r) / 22., 0, 1)[..., None]; L = d.mean(-1, keepdims=True); mid = np.median(L[green[..., 0] > .9])
    fine = cv2.resize(R.normal(size=(20, 106)).astype(np.float32), (106, 160), interpolation=cv2.INTER_CUBIC)[..., None]
    for k, c, grain in (('door_red', (92, 40, 34), .03), ('door_blue', (52, 68, 84), .03), ('door_wood', (118, 94, 70), .13)): put(k, d * (1 - green) + np.float32(c) * (L / mid) ** 1.05 * (1 + grain * fine) * green)
    x, y, w, h = OPT['barrel']; n = 22; X = np.arange(w) / w * n; tone = R.uniform(.8, 1.1, n)[X.astype(int)]; e = np.minimum(X % 1, 1 - X % 1) * w / n; s = np.float32([104, 84, 62]) * (tone * (1 - .6 * np.exp(-e / .8)))[None, :, None] * (1 + .08 * cv2.GaussianBlur(R.normal(size=(h, w)).astype(np.float32), (0, 0), sigmaX=.8, sigmaY=9)[..., None] * 3)
    for v in (.10, .30, .70, .90): a = int(v * h); s[a - 2:a + 3] = np.float32([58, 54, 50]) * (1 + .1 * R.normal(size=(5, w, 1))); s[a + 3:a + 4] *= .6
    s *= (1 - .25 * (np.arange(h) / h) ** 3)[:, None, None]; put('barrel', s); put('hoop', np.float32([58, 54, 50]))
    x, y, w, h = OPT['water']; Y, X = np.mgrid[0:h, 0:w]; q = np.hypot(X - w / 2 + .5, Y - h / 2 + .5) / (w / 2); c = np.empty((h, w, 3), np.float32); c[:] = (38, 46, 46); c[q > .84] = (112, 92, 70); c[(q > .78) & (q < .84)] = (22, 24, 24); put('water', c)
    tw = np.asarray(Image.open(find('UnitTextures/', 'timber_works.png')).convert('RGB')).astype(np.float32)                                          # what faggots are made of is on the timber yard's sheet
    for k, (x, y, w, h) in dict(bark=(508, 550, 330, 82), logend=(846, 550, 82, 82), sawn=(508, 486, 516, 56)).items(): put(k, tw[y:y + h, x:x + w])
    paint_back(im, solid)
    Image.fromarray(np.dstack([im.clip(0, 255), np.zeros((1024, 1024))]).round().astype(np.uint8), 'RGBA').save(ART_TEX + 'town_options.png'); t2 = np.zeros((1024, 1024, 4), np.uint8); t2[..., 3] = 255; t2[..., 1] = 5; Image.fromarray(t2, 'RGBA').save(ART_TEX + 'town_options2.png')
    material.make('town_options', [(*OPT[k], *v) for k, v in dict(door_red=(.8, 190, 0), door_blue=(.8, 190, 0), door_wood=(.9, 222, 0), barrel=(.9, 215, 0), hoop=(.4, 150, 90), water=(.2, 60, 0), bark=(1.4, 238, 0, 'soft'), logend=(.9, 235, 0), sawn=(.8, 232, 0), backroof=(1.6, 218, 0, 'soft'), backwall=(1.6, 232, 0, 'soft'), backl=(1.6, 232, 0, 'soft'), backr=(1.6, 232, 0, 'soft')).items()])

def weld(L_):
    v, i, seen = [], [], {}
    for p, uv, n in L_:
        for k in range(3):
            key = (*np.round(p[k], 3), *np.round(n[k], 3), *np.round(np.asarray(uv[k]) / SIZE, 6))
            if key not in seen: seen[key] = len(v); v.append(key)
            i.append(seen[key])
    return np.array(v, '<f4').reshape(-1, 8), np.array(i, '<i4')
from subdivide import write

if __name__ == '__main__':
    old = open(ART_DIR + 'town/cottage_plain.s3o', 'rb').read(); was = pieces(old); head = struct.unpack('<5f', old[16:36])
    geo = {n: (np.frombuffer(q[4], '<f4').reshape(-1, 8), np.frombuffer(q[5], '<i4').reshape(-1, 3), q[3]) for n, q in was.items()}
    def cut(n, pick):
        """takes the triangles that pick(corners) says out of a piece"""
        v, f, at = geo[n]; k = np.array([bool(pick(v[t])) for t in f]); part = lambda f: (lambda u, i: (v[u], i.reshape(-1).astype('<i4')))(*np.unique(f, return_inverse=True)); a, b = part(f[~k]), part(f[k]); geo[n] = (a[0], a[1].reshape(-1, 3), at); return b
    kept = {}
    kept['option_door_green_4'] = cut('4', lambda t: abs(t[:, 0]).max() < 5.7 and t[:, 2].min() > 18 and t[:, 1].max() < 19)
    kept['option_stack_mid_3'] = cut('3', lambda t: abs(t[:, 0]).max() < 4.9 and abs(t[:, 2]).max() < 4.9)
    kept['option_stack_mid_4'] = cut('4', lambda t: abs(t[:, 0]).max() < 1.3 and abs(t[:, 2]).max() < 3 and t[:, 1].min() > 45)
    kept['option_back_plain_4'] = cut('4', lambda t: t[:, 2].max() < -19.9); assert len(kept['option_back_plain_4'][1]) == 18 * 3
    assert len(kept['option_door_green_4'][1]) == 6 and len(kept['option_stack_mid_4'][1]) == 44 * 3, {k: len(v[1]) // 3 for k, v in kept.items()}
    for c in ('red', 'blue', 'wood'): door('option_door_%s_4' % c, 'door_' + c)
    leanto(); hood(); coping(); ridge(); butt(); bench(); firewood(); frame(); outshut(); print('turned round:', unmirror())
    solid = [geo[n][0][geo[n][1]][..., :3] for n in '1234'] + [np.array([t[0] for t in T]) for n, T in out.items() if n.startswith('option_back')]; paint_sheet(np.concatenate(solid))
    kids = [(n, (geo[n][0], geo[n][1].reshape(-1)), (0., 0., 0.)) for n in '1234'] + [(n, (np.zeros((0, 8), '<f4'), np.zeros(0, '<i4')), geo[n][2]) for n in ('smoke1', 'smoke2', 'smoke3', 'smoke4')]
    kids += [(n, g, (0., 0., 0.)) for n, g in kept.items()] + [(n, weld(t), (0., 0., 0.)) for n, t in out.items()]
    for part, stage in (('stakes', '4'), ('to2', '2')):                        # (these are not options, but parts of a stage)
        v, i = weld(out[part]); kids = [k for k in kids if k[0] != part]; at = [k[0] for k in kids].index(stage); (a, b), p = kids[at][1:]; kids[at] = (stage, (np.concatenate([a, v]), np.concatenate([b, i + len(a)])), p)
    write(ART_OBJ + 'res_cottage.s3o', ('town_stone.png', 'town_stone2.png'), (np.zeros((0, 8), '<f4'), np.zeros(0, '<i4')), kids, head); print({n: len(g[1]) // 3 for n, g, _ in kids})
