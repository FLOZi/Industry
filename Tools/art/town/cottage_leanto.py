"""A variation of the cottage: one with a lean-to along the back, under the same roof. python3 town/cottage_leanto.py, then atlas.py, then
subdivide.py. It covers the same ground and its front is the first cottage's, so that all the options fit it: only the ridge is further
forward and lower. Its back, gables and roof have textures of their own, on town_variations.png (the bottom right of town_stone.png)."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../windmill', '../folk', '../artlib')]
import struct
import numpy as np, cv2
from PIL import Image
import options as O; from options import V, UV, PX, quad, tri, box, beam, patch, rot, pieces, weld, write
from paths import *
from occlusion import occl
import paint, material

ZR, YR = 4.5, 34.88; DZ, DY = ZR, YR - O.RI                                   # the ridge, and how far that is from the first cottage's
BACK, BEND, YB, YE = -21.5, -9., 21.92, 14.2                                   # the back wall; where the old back wall was, and the slope eases; how high the roof is at each
PROF = [(20., 20.), (ZR, YR), (BEND, YB), (BACK, YE)]
top = lambda z: float(np.interp(z, [p[0] for p in PROF[::-1]], [p[1] for p in PROF[::-1]]))
CH = dict(vfront=(0, 0, 672, 151), vback=(0, 159, 672, 234), vrear=(0, 401, 672, 99), vgable=(680, 0, 291, 280), vgabr=(680, 288, 291, 280))      # on the variations' own sheet
UV.update({k: (1024 + x, 1024 + y, w, h) for k, (x, y, w, h) in CH.items()}); R = O.R
UV.update(inside=(30, 712, 220, 250), win1=(684, 268, 106, 160)); out = O.out
at = lambda ch, u, v: (UV[ch][0] + u * PX, UV[ch][1] + UV[ch][3] - v * PX)      # elmos from the chart's lower left
WIN = [(-36.5, -29.5, 5., 11.4), (-3.5, 3.5, 5., 11.4), (29.5, 36.5, 5., 11.4)]; DOOR = (-19., -11., 0., 13.6)            # x or z, and y
MID = (7., 7.)                                                               # the part of the roof that goes with the middle stack, or with there being none

def face(n, P, T, flip): quad(n, P[::-1] if flip else P, T[::-1] if flip else T)
def rear():
    """the back wall, with three small windows"""
    xs = [-48.] + [q for w in WIN for q in w[:2]] + [48.]
    for a, b in zip(xs, xs[1:]):
        w = [w for w in WIN if w[0] == a]; spans = [(0, w[0][2]), (w[0][3], YE)] if w else [(0, YE)]
        for y0, y1 in spans:
            quad('1', [V(b, y0, BACK), V(a, y0, BACK), V(a, y1, BACK), V(b, y1, BACK)], [at('vrear', 48 - x, y) for x, y in ((b, y0), (a, y0), (a, y1), (b, y1))])
            for k, z in enumerate(np.linspace(max(a, -46.4), min(b, 46.4), 3)[:-1]):                                        # and its inside
                l = (min(b, 46.4) - max(a, -46.4)) / 2; quad('1', [V(z, y0, BACK + 1.6), V(z + l, y0, BACK + 1.6), V(z + l, y1, BACK + 1.6), V(z, y1, BACK + 1.6)], patch('inside', l, y1 - y0))
    quad('1', [V(-48, YE, BACK + 1.6), V(48, YE, BACK + 1.6), V(48, YE, BACK), V(-48, YE, BACK)], patch('shade', 96, 1.6, .5))
    for a, b, c, d in WIN:
        i = BACK + 1.2; x, y, w, h = UV['win1']; quad('4', [V(b, c, i), V(a, c, i), V(a, d, i), V(b, d, i)], [(x, y + h), (x + w, y + h), (x + w, y), (x, y)])
        for s, x_ in ((1, a), (-1, b)): face('1', [V(x_, c, i), V(x_, c, BACK), V(x_, d, BACK), V(x_, d, i)], patch('shade', 1.6, d - c), s < 0)
        quad('1', [V(a, d, BACK), V(b, d, BACK), V(b, d, i), V(a, d, i)], patch('shade', b - a, 1.6)); box('1', ((a + b) / 2, c - .9, BACK + .3), (b - a + 1.6, 1., 1.8), side='dressed', skip='')
def gables():
    w = 3.911; zs = [BACK, DOOR[0], DOOR[1], BEND, ZR - w, ZR, ZR + w, 11.5, 20.]
    for s in (-1, 1):
        t = (lambda z, y: at('vgable', z - BACK, y)) if s < 0 else (lambda z, y: at('vgabr', 20 - z, y))
        for a, b in zip(zs, zs[1:]):
            foot = DOOR[3] if s < 0 and a == DOOR[0] else 0.
            for n, lo, hi in (('1', lambda z: foot, lambda z: min(20., top(z))), ('2', lambda z: min(20., top(z)), top)):
                if n == '1' and top(a) < 20 < top(b): m = (20 - YE) / (YB - YE) * (BEND - BACK) + BACK; cuts = [a, m, b]
                else: cuts = [a, b]
                for p, q in zip(cuts, cuts[1:]):
                    if hi(p) - lo(p) < 1e-4 and hi(q) - lo(q) < 1e-4: continue
                    P = [(p, lo(p)), (q, lo(q)), (q, hi(q)), (p, hi(p))]; face(n, [V(s * 48, y, z) for z, y in P], [t(*c) for c in P], s > 0)
                    I = [(max(z, BACK + 1.6) if z < 0 else min(z, 18.4), y) for z, y in P]; T = patch('inside', q - p, max(c[1] for c in P) - min(lo(p), lo(q))); u0, v0 = T[0]; k = (T[1][0] - T[0][0]) / (q - p); y0 = min(c[1] for c in P)
                    face(n, [V(s * 46.4, y, z) for z, y in I], [(u0 + (z - p) * k, v0 - (y - y0) * k) for z, y in I], s < 0)
        # the end stack: its outer face goes up from the gable
        a, b, c = ZR - w, ZR + w, 44 + DY; P = [(a, top(a)), (b, top(b)), (b, c), (ZR, c), (a, c)]; X = lambda z, y: V(s * 48, y, z)
        for tr in ([(a, top(a)), (ZR, YR), (ZR, c)], [(a, top(a)), (ZR, c), (a, c)], [(ZR, YR), (b, top(b)), (b, c)], [(ZR, YR), (b, c), (ZR, c)]): u = [t(z, min(y, 39.7)) for z, y in tr]; q = [X(*g) for g in tr]; tri('2', q if s < 0 else q[::-1], u if s < 0 else u[::-1])
        i = s * 42.4; T = patch('rubble', 2 * w, c - top(a)); u0, v0 = T[0]; L = [(a, top(a) - .3), (b, top(b) - .3), (b, c), (a, c)]; k = min(PX, 70 / (c - top(a) + .3)); face('2', [V(i, y, z) for z, y in L], [(u0 + (z - a) * k, UV['rubble'][1] + 74 - (y - top(a) + .3) * k) for z, y in L], s < 0)
        for z, up in ((a, -1), (b, 1)):
            x0, x1 = min(i, s * 48), max(i, s * 48); L = [(x0, top(z) - .3), (x1, top(z) - .3), (x1, c), (x0, c)]; u0 = UV['rubble'][0] + 4 + R.uniform(0, 250); face('2', [V(x, y, z) for x, y in L], [(u0 + (x - x0) * k, UV['rubble'][1] + 74 - (y - top(z) + .3) * k) for x, y in L], up < 0)
    # the side door of the lean-to, at the left hand end: a surround of dressed stone, and boards
    a, b, _, h = DOOR; x, y, w_, h_ = UV['door_wood']; i = -46.9; quad('4', [V(i, 0, a), V(i, 0, b), V(i, h, b), V(i, h, a)], [(x, y + h_), (x + w_, y + h_), (x + w_, y), (x, y)])
    for z, s in ((a, 1), (b, -1)): face('1', [V(-48, 0, z), V(i, 0, z), V(i, h, z), V(-48, h, z)], patch('shade', 1.1, h), s < 0); box('1', (-47.7, 0, z - s * .75), (1.5, h, 1.), rot('y', np.pi / 2), side='dressed')
    box('1', (-47.7, h, (a + b) / 2), (b - a + 3.6, 1.9, 1.), rot('y', np.pi / 2), side='dressed', skip=''); box('1', (-48.6, 0, (a + b) / 2), (b - a + 1, .7, 2.4), rot('y', np.pi / 2), side='dressed')
def inner():
    """the old back wall, inside: seen while it is being built. A doorway through to the lean-to"""
    for a, b, y0 in ((-46.4, -20, 0), (-20, -12, 15), (-12, 16, 0), (16, 46.4, 0)):
        for z, f in ((BEND + 1.6, False), (BEND, True)): T = patch('inside', b - a, 20 - y0); face('1', [V(a, y0, z), V(b, y0, z), V(b, 20, z), V(a, 20, z)], T, f)
        quad('1', [V(a, 20, BEND + 1.6), V(b, 20, BEND + 1.6), V(b, 20, BEND), V(a, 20, BEND)], patch('shade', b - a, 1.6, .7))
    for x, f in ((-20, False), (-12, True)): face('1', [V(x, 0, BEND + 1.6), V(x, 0, BEND), V(x, 15, BEND), V(x, 15, BEND + 1.6)], patch('shade', 1.6, 15), f)
def run(z):                                                                   # up the slope from the eaves, elmos
    P = PROF[:2] if z >= ZR else PROF[:0:-1]; l = 0.
    for (a, ya), (b, yb) in zip(P, P[1:]):
        k = np.clip((z - a) / (b - a), 0, 1); l += k * np.hypot(b - a, yb - ya)
    return l
def slates():
    mx, mz = MID
    def part(n, x0, x1, z0, z1, off=0.):                                          # z0 is the lower
        front = z1 > ZR or z0 > ZR; ch = 'vfront' if front else 'vback'; P = [(x0, z0), (x1, z0), (x1, z1), (x0, z1)] if front else [(x1, z0), (x0, z0), (x0, z1), (x1, z1)]
        quad(n, [V(x, top(z), z) for x, z in P], [at(ch, (x + 48 if front else 48 - x) + off, run(z) if z != ZR else (run(ZR + 1e-9) if front else run(ZR - 1e-9))) for x, z in P])
    for a, b in ((-48, -mx), (-mx, mx), (mx, 48)):
        for z0, z1 in ((20, ZR + mz), (ZR + mz, ZR), (BACK, BEND), (BEND, ZR - mz), (ZR - mz, ZR)):
            hole = a == -mx and z1 == ZR
            if hole: part('option_stack_mid_3', a, b, z0, z1); part('option_stack_none_3', a, b, z0, z1, 17.)
            else: part('3', a, b, z0, z1)
    P = [(20.2, 20.), (ZR + 3.9, top(ZR + 3.9)), None, (ZR - 3.9, top(ZR - 3.9)), (BEND, YB), (BACK - .2, YE - .1)]                                  # the verges
    for s in (-1, 1):
        for p, q in zip(P, P[1:]):
            if p and q: beam('3', (s * 47.5, p[1] + .15, p[0]), (s * 47.5, q[1] + .15, q[0]), 1.5, .8, 'dressed', True)
def coping():
    n = 'option_gable_coped_3'; w = 3.7
    for s in (-1, 1):
        x = s * 47.3
        for run_ in ([(21.6, 18.46), (ZR + w, top(ZR + w))], [(BACK - 1.6, YE - 1.), (BEND, YB), (ZR - w, top(ZR - w))]):
            for (z0, y0), (z1, y1) in zip(run_, run_[1:]):
                a, b = V(x, y0 + 1.4, z0), V(x, y1 + 1.4, z1); N = 3 if z0 > 0 else 2
                for k in range(N): v = R.uniform(-.12, .12); beam(n, a + (b - a) * k / N, a + (b - a) * (k + .985) / N, 3.6 + v, 2.3 + v, 'dressed', True)
        for z, y, d in ((21.1, 20., 1), (BACK - 1.1, YE + .3, -1)): box(n, (x, y - 3.3, z), (3.8, 3.0, 3.0), side='dressed', skip=''); box(n, (x, y - 5., z - .6 * d), (3.4, 1.8, 1.8), side='dressed', skip='')
def frame():
    n = 'to2'
    for s in (-1, 1): O.breast(s)
    out[n] = [(np.where(p[:, 1:2] > 13.5, p + V(0, DY, DZ), p + V(0, 0, DZ)), uv, m) for p, uv, m in out[n]]
    for x in np.linspace(-37.6, 37.6, 9):
        for (a, ya), (b, yb) in (((19.4, 20.58), (ZR + .3, YR - .3)), ((ZR - .3, YR - .3), (BEND, YB)), ((BEND, YB), (BACK + .8, YE + .5))): beam(n, (x, ya - 2.7, a), (x, yb - 2.7, b), 1.2, 1.5)
    box(n, (0, YR - 4.4, ZR), (84.8, 2.4, .8), side='plank', skip='lr')
    for z in (12.2, -2.2): box(n, (0, top(z) - 5.4, z), (92.8, 1.6, 1.4), side='plank', skip='lr')
def unmirror():
    """turns round what has its texture back to front, as normal maps are lit from the wrong side there"""
    c = {}
    for n, T in out.items():
        for i, (p, uv, m) in enumerate(T):
            g = np.cross(p[1] - p[0], p[2] - p[0]); uv = np.asarray(uv, float); a, b = uv[1] - uv[0], uv[2] - uv[0]; area = a[0] * -b[1] + a[1] * b[0]
            if abs(area) < 1e-6 or area * (g @ np.sum(m, 0)) > 0: continue
            k = [k for k, (x, y, w, h) in UV.items() if x - 1 <= uv[:, 0].min() and uv[:, 0].max() <= x + w + 1 and y - 1 <= uv[:, 1].min() and uv[:, 1].max() <= y + h + 1]; assert k, (n, uv); k = min(k, key=lambda k: UV[k][2] * UV[k][3]); assert not k.startswith('v'), k
            x, y, w, h = UV[k]; T[i] = (p, np.stack([2 * x + w - uv[:, 0], uv[:, 1]], 1), m); c[k] = c.get(k, 0) + 1
    return c
def sheet(solid):
    """town_variations.png, its normals and roughness. solid: all its triangles"""
    paint.rng = np.random.default_rng(1847); img = np.empty((1024, 1024, 3), np.float32); img[:] = (128, 122, 110); m = lambda a: a / 8.; put = lambda k, a: paint.put(img, a, *CH[k]); px = lambda k: (CH[k][2] / 56, CH[k][3] / 56)
    put('vfront', paint.roof(*px('vfront'))); put('vback', paint.roof(*px('vback'))); put('vrear', paint.wall(*px('vrear'), [(m(48 - b), m(48 - a), m(c), m(d)) for a, b, c, d in WIN], tone=.97))
    w, h = px('vgable'); cut = m(BEND - BACK)
    for k, left in (('vgable', True), ('vgabr', False)): a, b = paint.wall(cut, h, quoins=(left, not left), tone=.93), paint.wall(w - cut, h); H = min(a.shape[0], b.shape[0]); put(k, np.concatenate([a[-H:], b[-H:]] if left else [b[-H:], a[-H:]], 1))      # built on: the old corner is still to be seen
    T = np.stack([solid[..., 0], -solid[..., 2], solid[..., 1]], -1) / 8; st = 4; s1, s2 = run(ZR + 1e-9), run(BEND)
    def up(L_, front):                                                         # the place and normal this far up a slope
        P = PROF[:2] if front else PROF[:0:-1]
        z = np.interp(L_, [run(p[0]) if p[0] != ZR else (s1 if front else run(ZR - 1e-9)) for p in P], [p[0] for p in P]); y = np.interp(z, [p[0] for p in PROF[::-1]], [p[1] for p in PROF[::-1]]); k = np.where(z >= ZR if front else z < -99, -.96, np.where(L_ < s2, .618, .96)); l = np.hypot(k, 1); return z, y, 1 / l, -k / l
    for c, (x, y, w, h) in CH.items():
        gx, gy = np.meshgrid(np.arange(st / 2, w + st / 2, st), np.arange(st / 2, h + st / 2, st)); shape = gx.shape; u, v = gx.reshape(-1) / PX, (h - gy.reshape(-1)) / PX; o, i = np.zeros_like(u), np.ones_like(u)
        if c == 'vrear': P, N = (48 - u, v, o + BACK), (o, o, -i)
        elif c == 'vgable': P, N = (o - 48, v, u + BACK), (-i, o, o)
        elif c == 'vgabr': P, N = (o + 48, v, 20 - u), (i, o, o)
        else: z, y_, ny, nz = up(v, c == 'vfront'); P, N = (u - 48 if c == 'vfront' else 48 - u, y_, z), (o, ny, nz)
        P, N = np.stack([P[0], -P[2], P[1]], -1) / 8, np.stack([N[0], -N[2], N[1]], -1); q = occl(T, P, N, 220, 1).reshape(shape); q = cv2.GaussianBlur(q, (0, 0), 1.1); q = np.clip(q / np.percentile(q, 90), 0, 1)
        if c.startswith('vga'): yy, zz = (h - gy) / PX, gx / PX + BACK if c == 'vgable' else 20 - gx / PX; q = np.where(yy > np.interp(zz, [p[0] for p in PROF[::-1]], [p[1] for p in PROF[::-1]]) + .6, np.maximum(q, .8), q)      # (what is above the roof is only seen on the stack)
        img[y:y + h, x:x + w] *= (1 - .62 * (1 - np.clip(cv2.resize(q.astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC), 0, 1)))[..., None]
    Image.fromarray(np.dstack([img.clip(0, 255), np.zeros((1024, 1024))]).round().astype(np.uint8), 'RGBA').save(ART_TEX + 'town_variations.png'); t = np.zeros((1024, 1024, 4), np.uint8); t[..., 3] = 255; t[..., 1] = 6; Image.fromarray(t, 'RGBA').save(ART_TEX + 'town_variations2.png')
    material.make('town_variations', [(*CH[k], 1.6, 218 if k in ('vfront', 'vback') else 232, 0, 'soft') for k in CH])

if __name__ == '__main__':
    d = open(ART_DIR + 'town/cottage_plain.s3o', 'rb').read(); was = pieces(d); geo = {n: (np.frombuffer(q[4], '<f4').reshape(-1, 8), np.frombuffer(q[5], '<i4').reshape(-1, 3)) for n, q in was.items()}
    def take(n, pick, to=None, move=lambda p: p):
        """copies the triangles that pick(corners) says from the first cottage. Its textures are in the top left quarter of the sheet"""
        v, f = geo[n]; c = 0
        for t in f:
            q = v[t]
            if pick(q): out.setdefault(to or n, []).append((move(q[:, :3].astype(float)), q[:, 6:] * O.SIZE, q[:, 3:6].astype(float))); c += 1
        return c
    up = lambda p: p + V(0, DY, DZ); lo, hi = lambda q, k: q[:, k].min(), lambda q, k: q[:, k].max()
    print('front', take('1', lambda q: lo(q, 2) > 18.3 and abs(q[:, 3]).max() < .9 or lo(q, 2) > 18.3 and hi(q, 0) < 46 and lo(q, 0) > -46))
    print('caps', take('2', lambda q: lo(q, 1) > 43.9, None, up)); mid = lambda q: abs(q[:, 0]).max() < 4.9 and abs(q[:, 2]).max() < 4.9
    print('middle stack', take('3', lambda q: mid(q) and abs(q[:, 4]).max() < .6 or lo(q, 1) > 43.9, 'option_stack_mid_3', up), take('4', lambda q: mid(q) and lo(q, 1) > 45, 'option_stack_mid_4', up))
    door = lambda q: abs(q[:, 0]).max() < 5.7 and lo(q, 2) > 18 and hi(q, 1) < 19
    print('pots', take('4', lambda q: not mid(q) and lo(q, 1) > 45, None, up)); print('door', take('4', door, 'option_door_green_4'), 'the front', take('4', lambda q: lo(q, 2) > 18 and not door(q) and hi(q, 1) < 21))
    def drop(p): p = p.copy(); p[:, 1] = np.where(p[:, 1] > 19, p[:, 1] - 20 + YE, p[:, 1] * (YE - .9) / 19.1); p[:, 2] += BACK + 20; return p
    print('the back gutter', take('4', lambda q: hi(q, 2) < -19.9, None, drop))
    for c in ('red', 'blue', 'wood'): O.door('option_door_%s_4' % c, 'door_' + c)
    rear(); gables(); inner(); slates()
    O.leanto(); O.hood(); coping(); O.butt(); O.bench(); O.firewood(); frame()
    print('turned round:', unmirror())
    sheet(np.array([t[0] for n, T in out.items() if n in '1234' or n.startswith('option_stack_mid') for t in T]))
    for part, stage in (('stakes', '4'), ('to2', '2')): out[stage] += out.pop(part)
    none = (np.zeros((0, 8), '<f4'), np.zeros(0, '<i4')); order = list('1234') + sorted(n for n in out if n not in '1234'); kids = [(n, weld(out[n]), (0., 0., 0.)) for n in order]
    kids += [('smoke%d' % k, none, tuple(np.array(was['smoke%d' % k][3]) + (0, DY, DZ))) for k in (1, 2, 3, 4)]; r = struct.unpack('<5f', d[16:36])
    write(ART_OBJ + 'res_cottage_leanto.s3o', ('town_stone.png', 'town_stone2.png'), none, kids, (r[0], r[1] + DY, *r[2:])); print({n: len(g[1]) // 3 for n, g, _ in kids})
