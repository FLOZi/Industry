"""The shapes of the man and the woman, in elmos (8 to a metre), facing +z with their left at +x.

A figure is a skeleton of empty pieces (JOINTS), and what is seen hangs from
it in pieces named <what>_<look>. A script shows one look of each kind: see looks.py, and in the game
LuaRules/Configs/folk_looks.lua."""
import numpy as np

def ring(y, rx, rz, x=0., z=0., back=None):
    """one hoop of a loft. rz is its reach forward, back its reach behind (the same if not given)"""
    return dict(y=y, rx=rx, rz=rz, bk=rz if back is None else back, x=x, z=z)

class Figure:
    def __init__(self, joints):
        self.joints = joints            # name: (parent, place)
        self.tris = {}                  # piece: [(points, uvs, normals)]
        self.on = {}                    # piece: joint it hangs from
    def loft(self, piece, joint, chart, rings, n=8, span=(0., 1.), v=(0., 1.), u=(0., 1.), by_y=False, square=1., turn=None, two=False, drop=None, wave=0.):
        """A skin over a row of hoops, from the bottom up. On the chart, u goes round from the back (0) by the
        right side (.25), the front (.5) and the left (.75). span: only that part of the way round.
        turn: a matrix and a point, to lay it along something other than y. drop(u): added to the lowest hoop's y"""
        self.on[piece] = joint; whole = span == (0., 1.); a = np.linspace(*span, n + 1); s, c = np.sin(2 * np.pi * a), np.cos(2 * np.pi * a)
        sg = lambda t: np.sign(t) * np.abs(t) ** square; P = []
        for i, r in enumerate(rings):
            w = 1 + wave * (1 - i / (len(rings) - 1)) * np.where(np.arange(n + 1) % 2, 1, -1)
            y = np.full(n + 1, float(r['y'])) + (drop(a) if drop and i == 0 else 0)
            P.append(np.stack([r['x'] - sg(s) * r['rx'] * w, y, r['z'] - sg(c) * np.where(c < 0, r['rz'], r['bk']) * w], -1))
        P = np.array(P); m = len(rings)
        if by_y: t = np.array([r['y'] for r in rings], float)
        else: t = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P.mean(1), axis=0), axis=1) + np.abs(np.diff([r['rx'] for r in rings])) * .7)]
        t = (t - t[0]) / (t[-1] - t[0]); T = np.stack([np.tile(u[0] + (a - span[0]) / (span[1] - span[0]) * (u[1] - u[0]), (m, 1)), np.tile((v[0] + t * (v[1] - v[0]))[:, None], (1, n + 1))], -1)
        if turn is not None: P = P @ np.array(turn[0], float).T + turn[1]
        N = np.zeros_like(P); F = []
        for i in range(m - 1):
            for k in range(n):
                for q in (((i, k), (i, k + 1), (i + 1, k + 1)), ((i, k), (i + 1, k + 1), (i + 1, k))):
                    p = [P[j] for j in q]; f = np.cross(p[1] - p[0], p[2] - p[0])
                    if np.linalg.norm(f) < 1e-4: continue
                    F.append(q)
                    for j in q: N[j] += f
        if whole: e = N[:, 0] + N[:, -1]; N[:, 0] = N[:, -1] = e
        for i in (0, m - 1):                                                     # a hoop drawn in to a point has one normal
            if rings[i]['rx'] < .05: N[i] = N[i].sum(0)
        N /= np.linalg.norm(N, axis=2, keepdims=True) + 1e-9; o = self.tris.setdefault(piece, [])
        for q in F:
            o.append((chart, np.array([P[j] for j in q]), np.array([T[j] for j in q]), np.array([N[j] for j in q])))
            if two: q = q[::-1]; o.append((chart, np.array([P[j] for j in q]), np.array([T[j] for j in q]), -np.array([N[j] for j in q])))
    def count(self, pieces): return sum(len(self.tris[p]) for p in pieces)

ALONG_Z = [[-1, 0, 0], [0, 0, 1], [0, 1, 0]]     # a loft laid forward: its front is on top

def both(f):
    for s, side in ((1, 'l'), (-1, 'r')): f(s, side)

def boots(F, ankle, hipx, k=1.):
    def one(s, side):
        x = s * hipx; j = side + 'foot'
        F.loft(j + '_boot', j, 'boot', [ring(-.98 * k, .02, .02, 0, -.2), ring(-.92 * k, .46, .54, 0, 0, .5), ring(.15, .56, .5, 0, 0, .5), ring(1.1 * k, .6, .1, 0, 0, .5), ring(1.75 * k, .02, .02, 0, -.3)], 6, square=.7, v=(0, .62), turn=(ALONG_Z, (x, .5, -.1)))
        F.loft(j + '_boot', j, 'boot', [ring(.5, .48, .52, x, -.3), ring(1.1, .34, .32, x, -.12)], 5, v=(.64, 1))
    both(one)

def hand(F, piece, joint, s, wrist, k=1.):
    x, y, z = wrist
    F.loft(piece, joint, 'hand', [ring(y - 1.1 * k, .02, .02, x, z + .16), ring(y - .86 * k, .19, .36, x, z + .13), ring(y - .35 * k, .23, .42, x, z + .06), ring(y + .06, .25, .29, x, z)], 5)
    F.loft(piece, joint, 'hand', [ring(y - .82 * k, .02, .02, x - s * .12, z + .56), ring(y - .28 * k, .15, .17, x - s * .04, z + .3)], 4)

def man():
    H, K, A, S, E, W = 6.75, 3.75, .75, (1.62, 11.0, -.05), (2.02, 8.75, -.18), (2.08, 6.65, .3)
    J = dict(ground=(None, (0, 0, 0)), pelvis=('ground', (0, H, 0)), torso=('pelvis', (0, 7.6, 0)), head=('torso', (0, 11.55, .05)), carry=('torso', (0, 9.2, 1.9)), back=('torso', (0, 10.4, -1.2)))
    def j(s, d):
        J.update({d + 'thigh': ('pelvis', (s * .8, H, 0)), d + 'leg': (d + 'thigh', (s * .82, K, .1)), d + 'foot': (d + 'leg', (s * .85, A, -.1)),
                  d + 'uparm': ('torso', (s * S[0], S[1], S[2])), d + 'loarm': (d + 'uparm', (s * E[0], E[1], E[2])), d + 'hand': (d + 'loarm', (s * W[0], W[1] - .6, W[2] + .15)), d + 'shoulder': ('torso', (s * 1.3, 11.45, 0))})
    both(j); F = Figure(J)
    # ---- head: neck, jaw, brow, crown. Its front is a little flatter than round
    F.loft('head_man', 'head', 'headM', [ring(11.15, .52, .47, 0, -.1), ring(11.75, .48, .43, 0, -.05), ring(11.79, .5, .7, 0, .1, .55), ring(12.1, .65, .8, 0, .05, .72), ring(12.95, .72, .8, 0, 0, .86), ring(13.52, .02, .02, 0, -.05)], 8, by_y=True, square=.92)
    nose(F, 'head_man', 'headM', 12.28, .8, 1.)
    for i in range(1, 5):
        c = 'hair%d' % i
        F.loft('hair_%d' % i, 'head', c, [ring(11.85, .5, -.1, 0, 0, .7), ring(12.4, .78, -.05, 0, 0, .94), ring(12.86, .83, .45, 0, 0, 1.), ring(13.12, .8, .86, 0, 0, .96), ring(13.45, .6, .66, 0, -.03, .74), ring(13.68, .02, .02, 0, -.08)], 8)
        F.loft('beard_%d' % i, 'head', c, [ring(11.2, .16, .2, 0, .72), ring(11.55, .5, .52, 0, .44), ring(12.02, .7, .6, 0, .3, .2), ring(12.42, .74, .12, 0, .1, .1)], 6, v=(0, .5), span=(.2, .8))
    # ---- hats
    F.loft('hat_cap', 'head', 'cap', [ring(12.78, .84, .9, 0, -.02, 1.), ring(13.02, .88, .94, 0, -.02, 1.04), ring(13.36, 1.1, 1.14, 0, 0, 1.24), ring(13.66, .92, .88, 0, -.02, 1.02), ring(13.8, .02, .02, 0, -.05)], 9, v=(.2, 1))
    F.loft('hat_cap', 'head', 'cap', [ring(12.68, .72, 1.42, 0, .02, -.3), ring(12.92, .84, .86, 0, .02, -.3)], 5, span=(.29, .71), v=(0, .16), two=True)
    F.loft('hat_felt', 'head', 'felt', [ring(12.86, .74, .84, 0, -.02, .92), ring(12.8, 1.42, 1.5, 0, -.02, 1.58), ring(12.98, .84, .92, 0, -.02, 1.02), ring(13.72, .78, .86, 0, -.02, .96), ring(14.02, .02, .02, 0, -.02)], 9)
    # ---- body
    for look in ('waistcoat1', 'waistcoat2'):
        F.loft('torso_' + look, 'torso', look, [ring(7.25, 1.52, 1.12), ring(8.3, 1.38, 1.01, 0, 0, .93), ring(9.5, 1.56, 1.14, 0, 0, 1.), ring(10.5, 1.66, 1.12, 0, -.02, 1.1), ring(11.08, 1.55, .84, 0, -.06, .9), ring(11.42, .96, .6, 0, -.08, .68), ring(11.62, .56, .54, 0, -.05)], 10, by_y=True, square=.88)
        shirt = 'shirt' + look[-1]
        def arm(s, d):
            F.loft(d + 'uparm_' + look, d + 'uparm', shirt, [ring(E[1] - .1, .5, .52, s * E[0], E[2]), ring(10.35, .58, .68, s * 1.78, -.08), ring(11.08, .54, .64, s * 1.56, -.06), ring(11.42, .02, .02, s * 1.32, -.06)], 6, v=(.3, 1))
            F.loft(d + 'loarm_' + look, d + 'loarm', shirt, [ring(E[1] - .72, .55, .56, s * (E[0] + .02), E[2] + .1), ring(E[1] - .05, .54, .55, s * E[0], E[2] + .02), ring(E[1] + .42, .02, .02, s * E[0], E[2])], 6, v=(0, .28))
            F.loft(d + 'loarm_' + look, d + 'loarm', 'fore', [ring(W[1], .27, .3, s * W[0], W[2]), ring(E[1] - .65, .43, .46, s * E[0], E[2] + .08)], 6)
            hand(F, d + 'loarm_' + look, d + 'loarm', s, (s * W[0], W[1], W[2]))
        both(arm)
    F.loft('torso_jacket', 'torso', 'jacket', [ring(5.95, 1.72, 1.34, 0, -.02, 1.4), ring(8.0, 1.5, 1.13, 0, 0, 1.05), ring(9.6, 1.68, 1.22, 0, 0, 1.1), ring(10.5, 1.76, 1.18, 0, -.02, 1.18), ring(11.12, 1.64, .9, 0, -.06, .98), ring(11.48, 1.02, .66, 0, -.08, .76), ring(11.75, .6, .58, 0, -.05, .66)], 10, by_y=True, square=.88)
    def jarm(s, d):
        F.loft(d + 'uparm_jacket', d + 'uparm', 'jsleeve', [ring(E[1] - .15, .56, .58, s * E[0], E[2]), ring(10.35, .64, .74, s * 1.8, -.08), ring(11.12, .6, .7, s * 1.58, -.06), ring(11.5, .02, .02, s * 1.32, -.06)], 6, v=(.5, 1))
        F.loft(d + 'loarm_jacket', d + 'loarm', 'jsleeve', [ring(W[1] - .12, .42, .44, s * W[0], W[2]), ring(E[1] - .1, .57, .59, s * E[0], E[2] + .02), ring(E[1] + .45, .02, .02, s * E[0], E[2])], 6, v=(0, .48))
        hand(F, d + 'loarm_jacket', d + 'loarm', s, (s * W[0], W[1], W[2]))
    both(jarm)
    # ---- legs
    for look in ('trousers1', 'trousers2'):
        F.loft('pelvis_' + look, 'pelvis', look, [ring(5.75, .02, .02), ring(6.3, 1.0, .72, 0, 0, .86), ring(6.95, 1.46, 1.02, 0, 0, 1.1), ring(7.7, 1.3, .92, 0, 0, .86)], 8, v=(.78, 1), square=.88)
        def leg(s, d):
            F.loft(d + 'thigh_' + look, d + 'thigh', look, [ring(3.5, .62, .66, s * .83, .08), ring(5.6, .74, .88, s * .79, .02), ring(6.65, .74, .96, s * .75, -.02), ring(7.25, .02, .02, s * .7, 0)], 7, v=(.36, .78), u=(0, 1))
            F.loft(d + 'leg_' + look, d + 'leg', look, [ring(.8, .64, .76, s * .85, -.08, .7), ring(2.4, .64, .72, s * .84, -.08), ring(3.65, .61, .66, s * .83, .08), ring(4.2, .02, .02, s * .82, .1)], 7, v=(0, .36))
        both(leg)
    boots(F, A, .85)
    # ---- the flat cap, last so that it moves nothing else: a soft crown pulled forward on to a small stiff peak
    c, q = np.cos(np.radians(10)), np.sin(np.radians(10)); turn = ([[1, 0, 0], [0, c, -q], [0, q, c]], (0, 13.08, 0))    # tipped, so that it is highest behind
    for i in range(1, 4):
        p, chart = 'hat_flat%d' % i, 'flat%d' % i
        F.loft(p, 'head', chart, [ring(-.2, .89, .92, 0, 0, 1.08), ring(.0, 1.17, 1.38, 0, 0, 1.2), ring(.36, 1.02, .92, 0, -.02, 1.06), ring(.58, 0, 0, 0, -.2)], 12, turn=turn, drop=lambda a: -.16 * (1 + np.cos(2 * np.pi * a)))
        F.tris[p] = [(C, P, flat(uv, F.tris[p][0][2][2, 1], k < 24), N) for k, (C, P, uv, N) in enumerate(F.tris[p])]
        F.loft(p, 'head', chart, [ring(-.19, .92, 1.68, 0, 0), ring(-.02, 1.0, 1.0, 0, 0)], 4, span=(.32, .68), u=(.52, .98), v=(.01, FLAT - .02), turn=turn, two=True)
    for i in range(1, 5):                                                        # with it, only the hair below it: the rest can't be seen
        F.on['sides_%d' % i] = 'head'; F.tris['sides_%d' % i] = [t for t in F.tris['hair_%d' % i] if t[1][:, 1].max() < 12.9]
    return F

FLAT = 18 / 126     # the part of a flat cap's chart below the crown: what is under it (left), and the peak (right)
def flat(uv, rim, under):
    """The crown is on its chart as seen from above, front down, so that the weave runs straight over it. rim: where v is widest"""
    a, t = 2 * np.pi * uv[:, 0], uv[:, 1]
    if under: return np.stack([uv[:, 0] * .47, t / rim * (FLAT - .02)], -1)
    r = (1 - t) / (1 - rim) * .49; return np.stack([.5 - np.sin(a) * r, FLAT + (1 - FLAT) * (.5 + np.cos(a) * r)], -1)

def nose(F, piece, chart, y, z, k):
    P = np.array([[-.12 * k, y - .12, z - .03], [.12 * k, y - .12, z - .03], [0, y - .1, z + .16 * k], [0, y + .34, z - .0]]); uv = np.array([[.47, 0], [.53, 0], [.5, 0], [.5, 0]]); lo, hi = 11.15, 13.52
    if chart == 'headW': lo, hi = 10.45, 12.7
    uv[:, 1] = (P[:, 1] + .03 - lo) / (hi - lo)
    for q in ((0, 2, 3), (2, 1, 3), (0, 1, 2)):
        p = P[list(q)]; n = np.cross(p[1] - p[0], p[2] - p[0]); n /= np.linalg.norm(n); F.tris[piece].append((chart, p, uv[list(q)], np.tile(n * .6 + [0, 0, .6], (3, 1))))

def woman():
    H, K, A, S, E, W = 6.5, 3.55, .7, (1.3, 10.25, -.08), (1.62, 8.2, -.2), (1.62, 6.4, .55)
    J = dict(ground=(None, (0, 0, 0)), pelvis=('ground', (0, H, 0)), torso=('pelvis', (0, 7.5, 0)), skirt=('pelvis', (0, 7.4, 0)), head=('torso', (0, 10.85, 0)), carry=('torso', (0, 8.6, 1.9)), back=('torso', (0, 9.8, -1.1)))
    def j(s, d):
        J.update({d + 'thigh': ('pelvis', (s * .7, H, 0)), d + 'leg': (d + 'thigh', (s * .7, K, .1)), d + 'foot': (d + 'leg', (s * .7, A, -.1)),
                  d + 'uparm': ('torso', (s * S[0], S[1], S[2])), d + 'loarm': (d + 'uparm', (s * E[0], E[1], E[2])), d + 'hand': (d + 'loarm', (s * W[0], W[1] - .5, W[2] + .15)), d + 'shoulder': ('torso', (s * 1.05, 10.65, 0))})
    both(j); F = Figure(J)
    F.loft('head_woman', 'head', 'headW', [ring(10.45, .42, .4, 0, -.12), ring(11.02, .38, .36, 0, -.06), ring(11.05, .4, .62, 0, .1, .5), ring(11.34, .57, .74, 0, .05, .68), ring(12.18, .67, .76, 0, 0, .82), ring(12.7, .02, .02, 0, -.05)], 8, by_y=True, square=.92)
    nose(F, 'head_woman', 'headW', 11.52, .74, .85)
    for i in range(1, 5):
        c = 'hair%d' % i     # parted in the middle, smooth over the ears, and a bun
        F.loft('hair_%d' % i, 'head', c, [ring(11.12, .42, -.1, 0, -.05, .62), ring(11.5, .75, .04, 0, 0, .86), ring(12.1, .8, .5, 0, 0, .96), ring(12.36, .74, .82, 0, 0, .9), ring(12.82, .02, .02, 0, -.06)], 8)
        F.loft('hair_%d' % i, 'head', c, [ring(11.38, .02, .02, 0, -.95), ring(11.75, .46, .36, 0, -.98), ring(12.18, .02, .02, 0, -.92)], 6, v=(.1, .5))
    # ---- cotton bonnet: a hood, with a deep brim round the face and a frill on the neck; and a linen cap
    F.loft('hat_bonnet', 'head', 'bonnet', [ring(-1.52, .02, .02, 0, .06), ring(-1.3, .7, .7, 0, .04), ring(-.5, .94, .96, 0, .02, .92), ring(.1, .92, .98, 0, 0, .96)], 9, v=(.36, 1), turn=(ALONG_Z, (0, 11.92, 0)))
    F.loft('hat_bonnet', 'head', 'bonnet', [ring(.1, .92, .98, 0, 0, .8), ring(1.25, 1.06, 1.16, 0, .04, .86)], 8, span=(.13, .87), v=(.36, 0), turn=(ALONG_Z, (0, 11.92, 0)), two=True)
    F.loft('hat_bonnet', 'head', 'bonnet', [ring(10.35, 1.25, 0, 0, -.1, 1.45), ring(11.2, .74, 0, 0, -.1, .95)], 5, span=(-.28, .28), v=(0, .3), two=True)
    F.loft('hat_cap', 'head', 'linen', [ring(11.35, .84, .1, 0, -.02, 1.42), ring(11.8, .9, .2, 0, 0, 1.56), ring(12.3, .93, .92, 0, 0, 1.42), ring(12.76, .7, .74, 0, -.06, 1.0), ring(12.98, .02, .02, 0, -.15)], 8, v=(.16, 1))
    F.loft('hat_cap', 'head', 'linen', [ring(12.12, 1.04, 1.08, 0, 0, 1.4), ring(12.44, .98, .98, 0, 0, 1.36)], 8, v=(0, .16), span=(.2, .8))
    for look in ('bodice1', 'bodice2'):
        F.loft('torso_' + look, 'torso', look, [ring(7.2, 1.16, .96), ring(7.8, 1.04, .87), ring(9.25, 1.32, 1.22, 0, .04, .92), ring(9.95, 1.34, .98, 0, -.02, .96), ring(10.35, 1.2, .72, 0, -.08, .78), ring(10.66, .78, .52, 0, -.1, .6), ring(10.88, .46, .46, 0, -.08)], 10, by_y=True, square=.92)
        sl = 'sleeve' + look[-1]
        def arm(s, d):
            F.loft(d + 'uparm_' + look, d + 'uparm', sl, [ring(E[1] - .1, .47, .49, s * E[0], E[2]), ring(9.6, .54, .6, s * 1.44, -.1), ring(10.28, .46, .54, s * 1.24, -.08), ring(10.6, .02, .02, s * 1.02, -.08)], 6, v=(.5, 1))
            F.loft(d + 'loarm_' + look, d + 'loarm', sl, [ring(W[1] + .2, .31, .33, s * W[0], W[2] - .05), ring(E[1] - .05, .48, .5, s * E[0], E[2] + .02), ring(E[1] + .4, .02, .02, s * E[0], E[2])], 6, v=(0, .48))
            hand(F, d + 'loarm_' + look, d + 'loarm', s, (s * W[0], W[1] + .1, W[2]), .88)
        both(arm)
    tri = lambda a: 1.1 * (1 - np.cos(4 * np.pi * a)) * .5 - 1.0 * np.exp(-(np.minimum(a, 1 - a) / .1) ** 2)       # high over the arms, a point behind
    for look in ('shawl1', 'shawl2'):
        F.loft('shawl_' + look[-1], 'torso', look, [ring(8.05, 2.36, 1.5, 0, 0, 1.55), ring(9.6, 2.2, 1.42, 0, 0, 1.26), ring(10.4, 1.76, 1.04, 0, -.04, 1.08), ring(11.0, .62, .64, 0, -.06, .68)], 12, drop=tri)
    for look in ('skirt1', 'skirt2', 'skirt3'):
        F.loft('skirt_' + look[-1], 'skirt', look, [ring(.75, 2.8, 3.15, 0, -.1, 3.0), ring(4.6, 2.24, 2.5, 0, -.06, 2.4), ring(6.95, 1.56, 1.42, 0, -.02, 1.55), ring(7.85, 1.08, .9, 0, 0, .9)], 14, wave=.045)
    for look in ('apron1', 'apron2'):
        F.loft('apron_' + look[-1], 'skirt', look, [ring(2., 2.84, 3.18, 0, -.1), ring(4.6, 2.4, 2.66, 0, -.06), ring(6.95, 1.68, 1.54, 0, -.02), ring(7.75, 1.16, 1., 0, 0)], 6, span=(4 / 14, 10 / 14))   # (its corners are in line with the skirt's)
        F.loft('apron_' + look[-1], 'skirt', look, [ring(7.45, 1.42, 1.27, 0, 0, 1.26), ring(7.88, 1.18, 1., 0, 0, 1.)], 8, v=(.94, 1.), u=(.2, .8))
    def leg(s, d): F.loft(d + 'leg_stocking', d + 'leg', 'stocking', [ring(.8, .34, .36, s * .7, -.16), ring(2.7, .42, .36, s * .7, -.2)], 5)
    both(leg); boots(F, A, .7, .86); return F
