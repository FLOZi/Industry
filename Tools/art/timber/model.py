"""The shapes of the woodman's shelter and the saw pit, in elmos: x to the right, y up, z to the front. They, and any
later part of the timber yard, share one picture (UV). Used by build.py."""
import os, numpy as np
A = 1024; PX = 7.; R = np.random.default_rng(1852)
UV = dict(roof=(0, 0, 1024, 280), board=(0, 288, 620, 126), inside=(628, 288, 396, 126), rafter=(0, 422, 500, 210), plank=(508, 422, 516, 56), sawn=(508, 486, 516, 56), bark=(508, 550, 330, 82), logend=(846, 550, 82, 82), sawnend=(936, 550, 82, 82),
          rubble=(0, 640, 500, 44), cord=(508, 640, 200, 112), door=(716, 640, 84, 112), steel=(808, 640, 210, 30), dark=(808, 678, 60, 60), dust=(876, 678, 140, 74), ridge=(0, 692, 500, 26))
V = lambda *a: np.array(a, float)
MODELS = {}
out = {}
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../artlib/shapes.py')).read())
def face(st, P, ch, o, U, W, two=False, s=1.):
    """a flat face (corners anticlockwise from outside), its picture laid along U and W from the point o"""
    x, y, w, h = UV[ch]; o, U, W = V(*o), V(*U), V(*W); uv = [(np.clip(x + 1 + (V(*p) - o) @ U * PX * s, x + 1, x + w - 1), np.clip(y + h - 1 - (V(*p) - o) @ W * PX * s, y + 1, y + h - 1)) for p in P]
    for k in range(1, len(P) - 1):
        tri(st, [P[0], P[k], P[k + 1]], [uv[0], uv[k], uv[k + 1]])
        if two: tri(st, [P[0], P[k + 1], P[k]], [uv[0], uv[k + 1], uv[k]])
def wall(st, a, b, y0, y1, ch='board', back='inside', top=None):
    """boards from a to b (x, z), seen from outside with a on the left; top(t): a gable's height, t from 0 to 1"""
    a, b = V(a[0], 0, a[1]), V(b[0], 0, b[1]); d = b - a; L = np.linalg.norm(d); d /= L; up = V(0, 1, 0); n = np.cross(d, up); w = UV[ch][2] / PX; q = R.uniform(0, max(w - L - 1, 0))
    pts = [a + up * y0, b + up * y0, b + up * y1, a + up * y1]
    if top: pts = [a + up * y0, b + up * y0, (a + b) / 2 + up * top]
    face(st, pts, ch, a + up * (y0 if not top else y0) - d * q, d, up)
    if back: r = [p - n * .5 for p in pts][::-1]; wb = UV[back][2] / PX; face(st, r, back, b + up * y0 - n * .5 + d * R.uniform(0, max(wb - L - 1, 0)), -d, up)
def slope(st, eave, up_, ridge, shift=0., under='rafter', thick=.9):
    """a side of a roof: its two corners at the eaves (left, right from outside), and one or two at the top (right, left)"""
    a, b = V(*eave[0]), V(*eave[1]); U = (b - a) / np.linalg.norm(b - a); W = V(*up_); W /= np.linalg.norm(W); P = [a, b] + [V(*p) for p in ridge]; n = np.cross(U, W)
    face(st, P, 'roof', a - U * (shift + 4), U, W); D = [p - n * thick for p in P]; face(st, D[::-1], under, D[1] + U * 1, -U, W); face(st, [D[0], D[1], b, a], 'ridge', D[0] - U * R.uniform(0, 5), U, n)      # its underside, and the edge
def cap(st, p, q, r=1.0):
    """stones along a ridge or a hip"""
    p, q = V(*p), V(*q); d = (q - p) / np.linalg.norm(q - p); s = np.cross(d, [0, 1., 0]); s /= np.linalg.norm(s); u = np.cross(s, d)
    for a in (-1, 1): e = [p + s * a * 1.35 * r - u * .55, q + s * a * 1.35 * r - u * .55, q + u * .6 * r, p + u * .6 * r]; e = e if a > 0 else [e[1], e[0], e[3], e[2]]; face(st, e, 'ridge', e[0], (e[1] - e[0]) / np.linalg.norm(e[1] - e[0]), (u * 1. + -s * a) / np.sqrt(2))
def post(st, x, z, h, w=2.1, y=0.): box(st, (x, y, z), (w, h, w), R_y(R.uniform(-.03, .03)), end='plank', skip='bt')
R_y = lambda a: rot('y', a)
def log(st, p, q, r0, r1=None, side='bark', end='logend', n=7): round_(st, p, q, r0, r1 or r0 * R.uniform(.82, .96), n, side, end)

# ------------------------------------------------------------------ the woodman's shelter: 8 x 4 squares, 128 x 64
def shelter():
    global out
    out = {}; X0, X1, Z0, Z1 = -62., 62., -30., 8.; zm = (Z0 + Z1) / 2; E = 18.; K = .74; ov = 3.4; half = (Z1 - Z0) / 2; ridge = E + half * K; bays = np.linspace(X0 + 1, X1 - 1, 5)
    # 1: the posts, on their stones, and what they carry
    for x in bays:
        for z in (Z0 + 1, Z1 - 1): post('1', x, z, E - 1.6); box('1', (x, 0, z), (3.6, 1.1, 3.6), R_y(R.uniform(-.2, .2)), side='rubble', top='rubble')
    for z in (Z0 + 1, Z1 - 1): box('1', (0, E - 1.9, z), (X1 - X0, 2., 1.9), end='plank', skip='')
    for x in bays: beam('1', (x, E - 1., Z0), (x, E - 1., Z1), 1.7, 1.9, caps=True)
    for i, x in enumerate(bays):                                                    # curved braces, in two straight pieces
        for s in (-1, 1):
            if 0 <= i + s < 5: m = V(x + s * 3.3, E - 5.4, Z1 - 1); beam('1', (x + s * .8, E - 9., Z1 - 1), m, 1.1, 1.3); beam('1', m, (x + s * 7.4, E - 1.6, Z1 - 1), 1.1, 1.3)
    # 2: the roof timbers
    for x in bays:
        beam('2', (x, E - .4, Z0 + 1), (x, ridge - .9, zm), 1.3); beam('2', (x, E - .4, Z1 - 1), (x, ridge - .9, zm), 1.3)
    beam('2', (X0, ridge - 1.4, zm), (X1, ridge - 1.4, zm), 1.2)
    # 3: slates
    xa, xb = X0 - 2.2, X1 + 2.2; ye = E - ov * K + .7; yr = ridge + .7
    slope('3', ((xa, ye, Z1 + ov), (xb, ye, Z1 + ov)), (0, K, -1), ((xb, yr, zm), (xa, yr, zm)), 3); slope('3', ((xb, ye, Z0 - ov), (xa, ye, Z0 - ov)), (0, K, 1), ((xa, yr, zm), (xb, yr, zm)), 9); cap('3', (xa - .1, yr, zm), (xb + .1, yr, zm))
    # 4: boards at the back, the ends and round the hut, and a door in it
    hx = bays[1]; pl = 3.2
    for a, b in (((X1, Z0), (X0, Z0)), ((X0, Z0), (X0, Z1)), ((X1, zm), (X1, Z0))): wall('4', a, b, pl, E - 1.); wall('4', a, b, 0, pl, 'rubble', 'rubble')
    for s, a, b in ((-1, (X0, Z0), (X0, Z1)), (1, (X1, Z1), (X1, Z0))): wall('4', a, b, E - 1., E, top=ridge)
    wall('4', (X0, Z1), (hx, Z1), 0, E - 1.9); wall('4', (hx, Z1), (hx, Z0), 0, E - 1.)
    q = Z1 + .35; dx = X0 + 19.; x, y, w, h = UV['door']; quad('4', [(dx, .4, q), (dx + 9.4, .4, q), (dx + 9.4, 14.2, q), (dx, 14.2, q)], [(x + 1, y + h - 1), (x + w - 1, y + h - 1), (x + w - 1, y + 1), (x + 1, y + 1)]); box('4', (dx + 4.7, 0, q + 1.3), (12, .9, 3.4), side='rubble', top='rubble')
    beam('4', (X0 + 5, 11.2, q), (X0 + 15.4, 11.2, q), .7, 5.6, 'dark'); [beam('4', a, b, .9, .8) for a, b in (((X0 + 4.6, 8.4, q + .2), (X0 + 15.8, 8.4, q + .2)), ((X0 + 4.6, 14.2, q + .2), (X0 + 15.8, 14.2, q + .2)), ((X0 + 10.2, 8.6, q + .2), (X0 + 10.2, 14, q + .2)))]; box('4', (X0 + 18.5 - 1.7, 8.2, q + .4), (.0 + 2.4, 6.2, .5))
    # in the open bays: cordwood along the back, a horse for sawing on, a block with an axe in it, a pair of wheels
    b1, b2, b3, b4 = bays[1:]; x, y, w, h = UV['cord']
    for a, b, t in ((b1 + 2, b2 - 2, 10.), (b2 + 2, b3 - 4, 7.)):
        z = Z0 + 9.; u = (b - a) * PX; quad('4', [(a, 0, z), (b, 0, z), (b, t, z), (a, t, z)], [(x + 1, y + h - 1), (min(x + 1 + u, x + w - 1), y + h - 1), (min(x + 1 + u, x + w - 1), y + h - 1 - t * PX), (x + 1, y + h - 1 - t * PX)]); face('4', [(a, t, z), (b, t, z), (b, t + .6, Z0 + 1), (a, t + .6, Z0 + 1)], 'bark', (a, t, z), (0, 0, -1), (1, 0, 0), s=.5)
    c = (b3 + b4) / 2 - 1; z = -6.
    for s in (-1, 1):
        for k in (-1, 1): beam('4', (c + s * 5, 0, z - k * 3.), (c + s * 5, 8.4, z + k * 2.2), .9)
    beam('4', (c - 6, 3, z), (c + 6, 3, z), .8); log('4', (c - 9, 6.6, z), (c + 9, 6.8, z), 1.2, 1.1, n=6)
    log('4', (b2 + 6, 0, 2), (b2 + 6, 5, 2), 2.3, 2.2, end='logend'); beam('4', (b2 + 6.4, 5.6, 2.2), (b2 + 11.5, 9.6, 3.4), .45, .5, 'sawn'); box('4', (b2 + 6.2, 4.6, 2.1), (1.9, 1.5, .4), rot('z', -.8), 'steel', skip='')
    wheel('4', (b3 + .6, 6.2, Z1 + 2.2), 6.2, .17)
    for p, q_ in (((X1 - 30, 7.4, Z1 - .6), (X1 - 1, 6.9, Z1 - .6)), ((X1 - 30.4, 3.6, Z1 - .5), (X1 - 1, 4.2, Z1 - .5))): beam('4', p, q_, .9, 1.2, 'bark')                    # cleft rails across the end bay
    # what is in store: logs in front, between stakes, and more on top
    x0 = -20.; rr = [2.3, 2.1, 2.4, 2.2, 2.0, 2.25]; L = 27.
    for x in (x0 + 5, x0 + L - 5, x0 + 36, x0 + 36 + L - 10):
        for z in (14.8, 30.6): log('4', (x, 0, z), (x, 7 + R.uniform(-1, 1), z), .6, .5, n=5)
    def row(name, x, y, z, k, r=2.3):
        for i in range(k): d = R.uniform(-1.4, 1.4); log(name, (x + d, y + r, z + i * 4.55 + R.uniform(-.2, .2)), (x + L + d + R.uniform(-2, 1), y + r, z + i * 4.55 + R.uniform(-.3, .3)), r * R.uniform(.9, 1.02))
    row('log1', x0, 0, 18.2, 3); row('log2', x0, 3.9, 20.5, 2); row('log3', x0 + 31, 0, 18.2, 3); row('log4', x0 + 31, 3.9, 20.5, 2); row('log5', x0 + .5, 7.7, 22.8, 1); row('log5', x0 + 31.5, 7.7, 22.8, 1)
    return out

def wheel(st, c, r, lean):
    """a cart wheel, leaning back against something"""
    c = V(*c); M = rot('x', -lean); n = 12; f = lambda a, q, z: c + M @ V(np.cos(a) * q, np.sin(a) * q, z); w = .45
    for k in range(n):
        a, b = 2 * np.pi * k / n, 2 * np.pi * (k + 1) / n
        for (q0, z0), (q1, z1), ch in (((r, w), (r - 1., w), 'plank'), ((r - 1., -w), (r, -w), 'plank'), ((r, -w), (r, w), 'steel')): uv = patch(ch, 3.2, .9); quad(st, [f(a, q1, z1), f(a, q0, z0), f(b, q0, z0), f(b, q1, z1)], uv)
        if k % 2 == 0: beam(st, f(a + .26, .9, 0), f(a + .26, r - .9, 0), .5, .6)
    round_(st, c + M @ V(0, 0, -1), c + M @ V(0, 0, 1.4), 1.2, 1., 6, 'bark', 'sawnend')

# ------------------------------------------------------------------ the saw pit: 6 x 4 squares, 96 x 64
PIT = dict(z=6., x0=-14., x1=42., half=5.4, sill=4.4)                         # the ground can't have a hole in it: the pit has sides, and its floor is dark
SAW = dict(x=27., top=11.6)                                                 # where the saw is, and the top of what it cuts
def sawpit():
    global out
    out = {}; X0, X1, Z0, Z1 = -46., -4., -20., 24.; xm, zm = (X0 + X1) / 2, (Z0 + Z1) / 2; E = 19.; K = .82; ov = 3.4; hz = (Z1 - Z0) / 2; hx = (X1 - X0) / 2; z, h, y = PIT['z'], PIT['half'], PIT['sill']; px0, px1 = PIT['x0'], PIT['x1']
    # 1: the pit: planks and posts inside, a bank of stone outside, and sills on top
    for a, b, inner in (((px0, z + h), (px1, z + h), 0), ((px1, z - h), (px0, z - h), 0), ((px1, z + h), (px1, z - h), 0), ((px0, z - h), (px0, z + h), 0)):
        a_, b_ = V(a[0], 0, a[1]), V(b[0], 0, b[1]); d = (b_ - a_) / np.linalg.norm(b_ - a_); n = np.cross(d, [0, 1., 0]); o = 2.2
        foot = [a_ + n * (o + 2.2) - d * (o + 2.2), b_ + n * (o + 2.2) + d * (o + 2.2)]; head = [b_ + n * o + d * o + V(0, y - 1.4, 0), a_ + n * o - d * o + V(0, y - 1.4, 0)]; face('1', foot + head, 'rubble', foot[0], d, V(0, 1, 0) * .8 - n * .6); face('1', [b_, a_, a_ + V(0, y, 0), b_ + V(0, y, 0)], 'inside', b_, -d, (0, 1, 0))
    face('1', [(px0, .25, z + h), (px1, .25, z + h), (px1, .25, z - h), (px0, .25, z - h)], 'dark', (px0, 0, z + h), (.12, 0, 0), (0, 0, -.5))
    for s in (-1, 1): box('1', ((px0 + px1) / 2, y - 1.8, z + s * (h + 1.)), (px1 - px0 + 7, 1.9, 2.3), end='plank', skip='')
    for x in (px0 - 1., px1 + 1.): box('1', (x, y - 2.1, z), (2.2, 1.9, 2 * h), end='plank', skip='')
    # 2: the shed's posts and beams
    P = [(X0 + 1, Z0 + 1), (xm, Z0 + 1), (X1 - 1, Z0 + 1), (X1 - 1, Z1 - 1), (xm, Z1 - 1), (X0 + 1, Z1 - 1)]
    for x, q in P: post('2', x, q, E - 1.6); box('2', (x, 0, q), (3.6, 1.1, 3.6), R_y(R.uniform(-.2, .2)), side='rubble', top='rubble')
    for q in (Z0 + 1, Z1 - 1): box('2', (xm, E - 1.9, q), (X1 - X0, 2., 1.9), end='plank', skip='')
    for x in (X0 + 1, X1 - 1): beam('2', (x, E - .95, Z0), (x, E - .95, Z1), 1.8, 1.9, caps=True)
    def brace(c, d): c, d = V(*c), V(*d); m = c + d * 3.4 - V(0, 5.4, 0); beam('2', c + d * .8 - V(0, 9., 0), m, 1.1, 1.3); beam('2', m, c + d * 7.6 - V(0, 1.6, 0), 1.1, 1.3)
    brace((X1 - 1, E, Z0 + 1), (0, 0, 1)); brace((X1 - 1, E, Z1 - 1), (0, 0, -1)); brace((X1 - 1, E, Z1 - 1), (-1, 0, 0)); brace((xm, E, Z1 - 1), (1, 0, 0)); brace((xm, E, Z1 - 1), (-1, 0, 0)); brace((X0 + 1, E, Z1 - 1), (1, 0, 0))
    # 3: a hipped roof
    a, b, c, d = X0 - ov, X1 + ov, Z0 - ov, Z1 + ov; ye = E - ov * K + .7; yr = E + hx * K + .7; r0, r1 = (xm, yr, Z0 + hx), (xm, yr, Z1 - hx)
    slope('3', ((a, ye, d), (b, ye, d)), (0, K, -1), (r1,), 2); slope('3', ((b, ye, c), (a, ye, c)), (0, K, 1), (r0,), 60); slope('3', ((b, ye, d), (b, ye, c)), (-1, K, 0), (r0, r1), 24); slope('3', ((a, ye, c), (a, ye, d)), (1, K, 0), (r1, r0), 85)
    for p, q in (((a, ye, d), r1), ((b, ye, d), r1), ((b, ye, c), r0), ((a, ye, c), r0)): cap('3', p, q, .85)
    cap('3', V(*r0) - (0, 0, .6), V(*r1) + (0, 0, .6))
    # 4: boards at the back and the far end, bearers over the pit, and what is lying about
    pl = 2.6
    for p, q in (((X1, Z0), (X0, Z0)), ((X0, Z0), (X0, Z1))): wall('4', p, q, pl, E - 1.); wall('4', p, q, 0, pl, 'rubble', 'rubble')
    for x in (-9., 7., 23., 36.): box('4', (x, y, z + R.uniform(-.6, .6)), (2.5, 2.3, 2 * h + 9), R_y(R.uniform(-.04, .04)), side='plank', end='plank', skip='')
    top = SAW['top']; lz = 5.; by = y + 2.3
    box('4', (9., by, z), (38.6, top - by, lz), side='sawn', end='sawnend', skip='')                                                       # the baulk, and the cuts already made in it
    for q in (-1.2, .15, 1.4): box('4', (16.6 + (0 if q == .15 else -7.2), top + .02, z + q), (26. if q != .15 else 5.2, .03, .16), side='dark', top='dark')
    for x in (-7., 5.5): beam('4', (x, top + .3, z + 1.6), (x, by + .4, z + lz / 2 + 2.6), .35, .35, 'steel'); beam('4', (x, top + .3, z - 1.6), (x, by + .4, z - lz / 2 - 2.6), .35, .35, 'steel')     # iron dogs
    for s in (-1, 1): beam('4', (px1 - 5., .4, z + s * 1.6), (px1 + 1.4, y + 5.4, z + s * 1.6), .6, .8)                                                         # the ladder down
    for k in range(5): p = V(px1 - 4.2 + k * 1.2, 1.5 + k * 1.75, z); beam('4', p - (0, 0, 1.6), p + (0, 0, 1.6), .5)
    M = 9
    for hx_, hz_, r, t in ((33., -7.2, 5.2, 2.6), (21., 18.2, 5.8, 2.0)):                                                                      # sawdust
        ring = [V(hx_ + np.cos(q) * r * R.uniform(.8, 1.15) * 1.3, .1, hz_ + np.sin(q) * r * R.uniform(.7, 1.)) for q in -np.arange(M) * 2 * np.pi / M]
        for k in range(M): p, q = ring[k], ring[(k + 1) % M]; m = V(hx_, t, hz_); m1, m2 = p * .5 + V(hx_, t * 1.5, hz_) * .5, q * .5 + V(hx_, t * 1.5, hz_) * .5; quad('4', [p, q, m2, m1], patch('dust', 4, 3)); tri('4', [m1, m2, m], patch('dust', 3, 3)[:3])
    # the rails along the front of the shed, as cleft
    for p, q in (((X0 + 1, 7.6, Z1 - .4), (xm, 7., Z1 - .4)), ((X0 + 1, 3.8, Z1 - .4), (xm, 4.3, Z1 - .4))): beam('4', p, q, .9, 1.2, 'bark')
    # in store: logs to be sawn along the front, and timber under the roof and behind the pit, on sticks
    def lg(n, x, yy, q, r=2.2, L=27.): log(n, (x, yy + r, q), (x + L, yy + r, q + R.uniform(-.4, .4)), r)
    lg('log1', 14, 0, 21.8); lg('log1', 15.5, 0, 26.2, 2.1); lg('log2', 14.6, 3.8, 24., 2.1); lg('log2', -13.5 + 1, 0, 27.6, 1.9, 24.); lg('log3', 16, 0, 30., 1.5, 24.)
    def pile(n, x, q, y0, L, W, k, s=1.):
        for i in range(k):
            yy = y0 + i * 1.75
            for u in (-.36, 0, .36): box(n, (x + u * L, yy, q), (.8, .55, W + .6), side='sawn', end='sawnend', skip='b')
            m = 4
            for j in range(m): w = W / m - .25; box(n, (x + R.uniform(-.5, .5), yy + .55, q - W / 2 + (j + .5) * W / m), (L + R.uniform(-1.6, .6), 1.2, w), side='sawn', end='sawnend', skip='b' if i else '')
    pile('timber1', -25, -12.6, 0, 30, 9.6, 2); pile('timber2', -25, -12.6, 3.5, 30, 9.6, 3); pile('timber3', 18, -21., 0, 34, 10, 3); pile('timber4', 18, -21., 5.25, 34, 10, 2)
    # the saw, by itself: 0 is the middle of its stroke. A long blade, a tiller on top and a box handle below
    s = 'saw'; x = SAW['x']; t = 21.2; bt = 1.6
    P = [(x - .9, t - 1.2), (x + .95, t - 1.2), (x + .75, bt + 1), (x - .35, bt + 1)]; u, v, w, h_ = UV['steel']; T = [(u + w - 1, v + 1), (u + w - 1, v + h_ - 1), (u + 1, v + h_ - 1), (u + 1, v + 1)]
    for e in (1, -1): Q = [(p[0], p[1], z + .15 + e * .09) for p in P]; o = (0, 3, 2, 1) if e > 0 else (0, 1, 2, 3); quad(s, [Q[i] for i in o], [T[i] for i in o])
    beam(s, (x, t - 2.4, z + .15), (x, t, z + .15), .45, .45, 'steel'); beam(s, (x, t, z - 3.4), (x, t, z + 3.7), .75, .75, 'sawn', caps=True); box(s, (x + .2, bt - .4, z + .15), (1.7, 1.7, 1.3), side='sawn', end='sawnend', skip=''); beam(s, (x + .2, bt + .4, z - 2.4), (x + .2, bt + .4, z + 2.7), .6, .6, 'sawn', caps=True)
    return out
# ------------------------------------------------------------------ the log stack: 4 x 2 squares, 64 x 32
ROWS = (15, 14, 13, 10, 8)                                                   # sixty logs, as many as it holds, and a piece for each: log1 to log60
def log_stack():
    """logs across two bearers, their ends to the front, between stakes. They are of a size between those folk carry (which are
    small, to be carried) and those at the shelter and the pit (where one stands for several)"""
    global out
    out = {}; r, step = 1.6, 3.3; y0 = 1.9; hw = ROWS[0] * step / 2; bz = 6.5
    # 1: the bearers, on stones
    for z in (-bz, bz):
        for x in np.linspace(-hw + 2, hw - 2, 4): box('1', (x, 0, z), (3., .7, 3.2), R_y(R.uniform(-.3, .3)), side='rubble', top='rubble')
        for a, b in ((-hw - 1.8, .5), (-.5, hw + 1.8)): beam('1', (a, 1.2, z + R.uniform(-.2, .2)), (b, 1.2, z + R.uniform(-.2, .2)), 1.7, 1.4, caps=True)
    # 2: stakes at the ends, with a prop to each; two poles to roll the logs up, and what is lying about
    for s in (-1, 1):
        for z in (-bz, bz): x = s * (hw + .8); log('2', (x, -1, z), (x + s * .9, 14.5 + R.uniform(-1, 1), z + R.uniform(-.3, .3)), .75, .6, n=6); log('2', (x + s * .3, 8.5, z), (x + s * 2.6, 0, z + 1.2), .48, .44, n=5)
    for x in (-13., -6.): log('2', (x, .4, 16.4), (x + R.uniform(-.8, .8), 2.5, 8.), .55, .45, n=5)
    log('2', (9., .6, 14.6), (18., .6, 15.4), .8, .7, n=6); beam('2', (20.5, .3, 12.6), (22.5, .4, 15.8), .4, .3, 'sawn')
    i = 0
    for k, n in enumerate(ROWS):                                            # each row in the hollows of the one below. Those short of a whole row keep to one end
        for j in range(n):
            x = -hw + step / 2 + k * step / 2 + j * step; y = y0 + r + k * step * .84; L = R.uniform(22, 25.5); zz = R.uniform(-1.1, 1.1); rr = r * R.uniform(.88, 1.03); d = R.uniform(-.25, .25)
            a, b = (x - d, y, zz - L / 2), (x + d, y, zz + L / 2)
            if R.random() < .5: a, b = b, a
            log('log%d' % (i + 1), a, b, rr, rr * R.uniform(.88, .97), n=6); i += 1
    return out

# ------------------------------------------------------------------ the drying shed: 6 x 4 squares, 96 x 64
def drying_shed():
    """open on all sides, for the wind to blow through the boards. Six stacks of them, each in two halves: timber1 to timber12"""
    global out
    out = {}; X0, X1, Z0, Z1 = -44., 44., -25., 25.; E = 21.; K = .62; ov = 3.4; half = Z1; ridge = E + half * K; bays = np.linspace(X0 + 1, X1 - 1, 4)
    for x in bays:                                                          # 1: posts, and the beams on them
        for z in (Z0 + 1, Z1 - 1): post('1', x, z, E - 1.6); box('1', (x, 0, z), (3.6, 1.1, 3.6), R_y(R.uniform(-.2, .2)), side='rubble', top='rubble')
        beam('1', (x, E - 1., Z0), (x, E - 1., Z1), 1.8, 2., caps=True)
    for z in (Z0 + 1, Z1 - 1): box('1', (0, E - 1.9, z), (X1 - X0, 2., 1.9), end='plank', skip='')
    for x in bays:                                                          # 2: the roof timbers, and braces
        beam('2', (x, E - .4, Z0 + 1), (x, ridge - .9, 0), 1.3); beam('2', (x, E - .4, Z1 - 1), (x, ridge - .9, 0), 1.3); beam('2', (x, E, 0), (x, ridge - 1.6, 0), 1.3)
    beam('2', (X0, ridge - 1.4, 0), (X1, ridge - 1.4, 0), 1.2)
    for i, x in enumerate(bays):
        for z in (Z0 + 1, Z1 - 1):
            for s in (-1, 1):
                if 0 <= i + s < 4: m = V(x + s * 3.3, E - 5.4, z); beam('2', (x + s * .8, E - 9., z), m, 1.1, 1.3); beam('2', m, (x + s * 7.4, E - 1.6, z), 1.1, 1.3)
    xa, xb = X0 - 2.4, X1 + 2.4; ye = E - ov * K + .7; yr = ridge + .7           # 3: slates
    slope('3', ((xa, ye, Z1 + ov), (xb, ye, Z1 + ov)), (0, K, -1), ((xb, yr, 0), (xa, yr, 0)), 14); slope('3', ((xb, ye, Z0 - ov), (xa, ye, Z0 - ov)), (0, K, 1), ((xa, yr, 0), (xb, yr, 0)), 40); cap('3', (xa - .1, yr, 0), (xb + .1, yr, 0))
    for a, b in (((X0, Z0), (X0, Z1)), ((X1, Z1), (X1, Z0))): wall('4', a, b, E - 1., E, top=ridge)                       # 4: boards in the gables only, and bearers for the stacks
    mid = [(bays[i] + bays[i + 1]) / 2 for i in range(3)]; places = [(x, z) for x in mid for z in (12.3, -12.3)]; places = [places[i] for i in (0, 2, 4, 1, 3, 5)]; y0 = 2.7; W, L = 17.6, 24.6
    for x, z in places:
        for s in (-9., 0, 9.): box('4', (x + s, .9, z), (1.8, 1.8, W + 1.6), side='plank', end='plank', skip='b'); [box('4', (x + s, 0, z + q), (2.8, .9, 2.8), R_y(R.uniform(-.3, .3)), side='rubble', top='rubble') for q in (-6.5, 6.5)] if s else None
    log('4', (-13., .9, 28.8), (4., .9, 29.8), .9, .8, n=5); beam('4', (12., .4, 28.6), (32., .4, 29.6), 2., .55, 'sawn', True); beam('4', (14., .95, 29.9), (33., .95, 28.7), 2., .55, 'sawn', True)
    TH, GAP, N, B = 1.05, .5, 4, 4                                            # a board, the stick under it, layers to a half, boards to a layer
    for p, (x, z) in enumerate(places):
        y = y0
        for part in range(2):
            n = 'timber%d' % (p + 1 + 6 * part)
            for k in range(N):
                x0, x1 = x - L / 2 + R.uniform(-.8, .5), x + L / 2 + R.uniform(-.5, .8); w = W / B
                for s in (-9., 0, 9.):                                          # sticks: only their ends are seen
                    for e in (-1, 1): a, b = (x + s - e * .45, x + s + e * .45); q = z + e * (W / 2 + .35); quad(n, [(a, y, q), (b, y, q), (b, y + GAP, q), (a, y + GAP, q)], patch('sawn', .9, GAP))
                y1 = y + GAP; y2 = y1 + TH
                for e in (-1, 1): q = z + e * W / 2; a, b = (x0, x1) if e > 0 else (x1, x0); quad(n, [(a, y1, q), (b, y1, q), (b, y2, q), (a, y2, q)], patch('sawn', L, TH))
                for j in range(B):                                             # the ends of the boards, not quite in line
                    a, b = z - W / 2 + j * w + .12, z - W / 2 + (j + 1) * w - .12
                    for e, X in ((-1, x0 + R.uniform(-.3, .3)), (1, x1 + R.uniform(-.3, .3))): f, g = (b, a) if e > 0 else (a, b); quad(n, [(X, y1, f), (X, y1, g), (X, y2, g), (X, y2, f)], patch('sawnend', w * .9, TH, .8))
                    if k == N - 1: quad(n, [(x0, y2, b), (x1, y2, b), (x1, y2, a), (x0, y2, a)], patch('sawn', L, w))
                y = y2
    return out
# ------------------------------------------------------------------ firewood at the shelter: thirty faggots, as many as it holds, and a piece for each
FAGGOTS = (8, 7, 6, 5, 4); FAGGOT, STEP = 1.22, 2.62                          # half as thick as one is, and how far apart they lie
def faggot(name, c, turn, yaw, tilt):
    """a bundle of coppice poles, tied twice with a twisted hazel rod, its ends to the front. A little bigger than the one folk carry"""
    r = FAGGOT; a = V(np.sin(yaw), tilt, np.cos(yaw)); side = V(np.cos(yaw), 0, -np.sin(yaw))
    sticks = [(0., 0., .5)] + [(r * .66, turn + q * 2 * np.pi / 7 + R.uniform(-.14, .14), R.uniform(.34, .5)) for q in range(7)]
    for d, t, w in sticks:
        p = c + side * np.cos(t) * d + V(0, 1, 0) * np.sin(t) * d; splay = (side * np.cos(t) + V(0, 1, 0) * np.sin(t)) * R.uniform(-.05, .14); f, b = R.uniform(4.3, 5.5, 2)
        log(name, p + a * f + splay, p - a * b + splay, w, w * R.uniform(.75, .95), n=5)
    for q in (-2.5, 2.5): round_(name, c + a * (q - .2), c + a * (q + .2), r * .98, r * .98, 7, 'sawn')
def faggots(parts):
    """adds faggot1 to faggot30 to the shelter, to the right of the logs. (Own dice, so that nothing else changes)"""
    global out, R
    out, kept, R = parts, R, np.random.default_rng(1855); r, step = FAGGOT, STEP; x0, z = 42.2, 20.6; i = 0
    for x in (x0 - .4, x0 + FAGGOTS[0] * step + .2):                          # stakes to hold the ends in, always there
        for q in (-3.6, 3.6): log('4', (x, -.5, z + q), (x + R.uniform(-.2, .2), 6.4 + R.uniform(-.7, .7), z + q), .42, .34, n=5)
    for k, n in enumerate(FAGGOTS):
        for j in range(n): i += 1; c = V(x0 + (j + .5 + k / 2) * step, r + .15 + k * step * .84, z + R.uniform(-.5, .5)); turn = R.uniform(0, 6.3); yaw = R.uniform(-.04, .04); faggot('faggot%d' % i, c, turn, yaw, R.uniform(-.015, .015))
    R = kept; return out
# ------------------------------------------------------------------ the wood store: 4 x 2 squares, 64 x 32
def wood_store():
    """a lean-to for ninety faggots, high and open at the front so that they are seen, with slatted ends for the wind. A piece for
    each, faggot1 to faggot90: two bays, nine to a layer and five layers, filled a layer at a time"""
    global out, R
    out, kept, R = {}, R, np.random.default_rng(1859); X0, X1, Z0, Z1 = -29.5, 29.5, -13., 2.4; hb, hf = 14.6, 21.6; K = (hf - hb) / (Z1 - Z0); bays = np.linspace(X0 + 1, X1 - 1, 3); hi = lambda z: hb + (z - Z0) * K
    for x in bays:                                                          # 1: posts on stones, and the beams along
        for z in (Z0 + 1, Z1 - 1): post('1', x, z, hi(z) - 1.6); box('1', (x, 0, z), (3.4, 1.1, 3.4), R_y(R.uniform(-.2, .2)), side='rubble', top='rubble')
    for z in (Z0 + 1, Z1 - 1): box('1', (0, hi(z) - 1.9, z), (X1 - X0, 2., 1.9), end='plank', skip='')
    for x in bays: beam('2', (x, hi(Z0 - 1.6) - .1, Z0 - 1.6), (x, hi(Z1 + 1.6) - .1, Z1 + 1.6), 1.4, 1.6, caps=True)     # 2: rafters and braces
    for x in (bays[:-1] + bays[1:]) / 2: beam('2', (x, hi(Z0 - 1.6) + .2, Z0 - 1.6), (x, hi(Z1 + 1.6) + .2, Z1 + 1.6), 1., 1.1, caps=True)
    for i, x in enumerate(bays):
        for s in (-1, 1):
            if 0 <= i + s < 3: E = hi(Z1 - 1); m = V(x + s * 2.6, E - 4.4, Z1 - 1); beam('2', (x + s * .8, E - 7.4, Z1 - 1), m, 1., 1.2); beam('2', m, (x + s * 6., E - 1.6, Z1 - 1), 1., 1.2)
    xa, xb, za, zb = X0 - 2.2, X1 + 2.2, Z0 - 2.8, Z1 + 2.8; up = 1.7            # 3: slates, all falling to the back
    slope('3', ((xb, hi(za) + up, za), (xa, hi(za) + up, za)), (0, K, 1), ((xa, hi(zb) + up, zb), (xb, hi(zb) + up, zb)), 21)
    box('3', ((xa + xb) / 2, hi(zb) - .3, zb + .3), (xb - xa, 2.2, .7), end='plank', skip='')
    for x in (xa + .2, xb - .2): beam('3', (x, hi(za) + .55, za), (x, hi(zb) + .55, zb), .7, 2., caps=True)
    pl = 2.2; wall('4', (X1, Z0), (X0, Z0), pl, hb - .6); wall('4', (X1, Z0), (X0, Z0), 0, pl, 'rubble', 'rubble')              # 4: the back, the slats, and what the wood lies on
    for x in (X0 + .1, X1 - .1):
        for y in np.arange(1.6, 17., 3.3): z0 = max(Z0 + .4, Z0 + (y + 3.2 - hb) / K); w = y + 1.1 + R.uniform(-.2, .2); beam('4', (x, w, z0), (x, w, Z1 - .4), .7, 2.1, caps=True)
    for z in (-9.2, -2.2):
        for a, b in ((X0 + 1, -.4), (.4, X1 - 1)): beam('4', (a, .7, z), (b, .7, z), 1.6, 1.3, caps=True)
    log('4', (22, 0, 10.6), (22, 4.6, 10.6), 2.2, 2., end='logend', n=9)                                                                  # a block, an axe, and poles still to be tied
    beam('4', (22.4, 5.2, 10.8), (26.9, 9., 11.8), .42, .46, 'sawn'); box('4', (22.2, 4.2, 10.7), (1.7, 1.4, .36), rot('z', -.8), 'steel', skip='')
    for k in range(7): x, z, t = -17 + R.uniform(-1.5, 1.5), 10.6 + k * .55 - 1.6, R.uniform(-.13, .13); d = V(np.cos(t), 0, np.sin(t)) * R.uniform(5.5, 7.5); w = R.uniform(.34, .5); log('4', V(x, w + (.7 if k % 3 == 1 else 0), z) - d, V(x, w * .9 + (.7 if k % 3 == 1 else 0), z) + d, w, w * .75, n=5)
    i = 0
    for k in range(5):
        for b in range(2):
            mid = (bays[b] + bays[b + 1]) / 2
            for j in range(9): i += 1; faggot('faggot%d' % i, V(mid + (j - 4 + (.25 if k % 2 else -.25)) * STEP, 1.35 + FAGGOT + k * STEP * .86, -5.7 + R.uniform(-.5, .5)), R.uniform(0, 6.3), R.uniform(-.04, .04), R.uniform(-.015, .015))
    R = kept; return out
MODELS = dict(woodmans_shelter=(shelter(), 72., 40., {}), saw_pit=(sawpit(), 58., 40., dict(sawyer=(SAW['x'] - 3.2, SAW['top'], PIT['z'] + .15), pitman=(SAW["x"] + 3.4, -8.9, PIT['z'] + .15))),
              log_stack=(log_stack(), 36., 18., {}), drying_shed=(drying_shed(), 60., 40., {}))
faggots(MODELS['woodmans_shelter'][0]); MODELS['wood_store'] = (wood_store(), 40., 23., {})
