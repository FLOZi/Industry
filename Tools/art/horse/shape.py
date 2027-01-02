"""The shape of the horse, in elmos (8 to a metre), facing +z with its left at +x: a Clydesdale of 17 hands, and its harness.

Its flesh is one smooth shape (FLESH: fat lines run into each other), and every piece is a tube wrapped on to that from a line down its own middle. So
pieces are separate, and can turn, but are lit as one skin: their normals are those of the whole."""
import numpy as np
V = lambda *a: np.array(a, float)
# ---- flesh: part: [(from (x, y, z), to, thick there, and there, how wide for its height)]. Those with an x are on both sides
FLESH = dict(
    body=[((0, 10.45, 2.8), (0, 10.2, .6), 2.8, 3.0, 1.0), ((0, 10.2, .6), (0, 10.75, -2.9), 3.0, 2.72, 1.02), ((0, 12.35, 2.0), (0, 11.9, -1.4), 1.35, 1.0, .7), ((0, 11.0, -3.6), (0, 10.85, -5.1), 2.85, 2.6, 1.02), ((1.2, 10.9, -5.2), (1.35, 9.2, -5.7), 2.0, 1.75, .95), ((0, 12.0, -5.6), (0, 11.6, -6.9), 1.35, .9, .9),
          ((0, 10.4, 3.4), (0, 10.0, 4.3), 2.5, 2.05, 1.1), ((1.45, 12.1, 2.1), (1.6, 9.6, 4.3), 1.2, 1.4, .95), ((.85, 9.5, 4.9), (.9, 8.9, 4.6), 1.15, 1.05, 1.)],
    neck=[((0, 10.9, 3.3), (0, 13.6, 5.9), 2.75, 1.85, .66), ((0, 13.6, 5.9), (0, 16.1, 7.9), 1.85, 1.2, .62), ((0, 13.3, 3.3), (0, 16.9, 7.15), .6, .6, .8)],
    head=[((0, 16.45, 7.75), (0, 15.5, 9.25), 1.16, 1.0, .82), ((0, 15.5, 9.25), (0, 13.5, 10.95), .95, .6, .8), ((0, 15.15, 8.55), (0, 14.45, 9.35), 1.08, .72, .66), ((0, 14.45, 9.35), (0, 13.0, 10.6), .62, .4, .8), ((0, 13.3, 11.0), (0, 12.75, 11.25), .74, .66, .95), ((0, 12.6, 10.9), (0, 12.45, 11.0), .4, .36, 1.1),
          ((.62, 16.0, 9.1), (.56, 15.6, 9.45), .3, .28, 1.), ((.42, 13.25, 11.5), (.44, 12.95, 11.6), .24, .24, 1.)],
    arm=[((1.6, 9.9, 3.9), (1.55, 8.4, 3.9), 1.6, 1.32, .85), ((1.55, 8.4, 3.9), (1.5, 6.4, 4.05), 1.25, .82, .92), ((1.5, 5.95, 4.15), (1.5, 5.6, 4.15), .84, .8, .95)],
    shin=[((1.5, 5.85, 4.13), (1.5, 5.45, 4.13), .83, .78, .94), ((1.5, 5.3, 4.1), (1.5, 2.2, 3.95), .66, .62, .88), ((1.5, 1.95, 3.85), (1.5, 1.7, 3.9), .78, .76, .95)],
    thigh=[((1.5, 10.4, -5.0), (1.68, 8.6, -4.2), 2.15, 1.55, .78), ((1.65, 8.6, -4.3), (1.58, 7.2, -5.5), 1.5, .95, .82)],
    gaskin=[((1.6, 8.4, -4.55), (1.5, 6.4, -6.4), 1.46, .84, .82), ((1.5, 6.25, -6.6), (1.5, 5.7, -6.75), .92, .86, .82), ((1.5, 6.75, -7.15), (1.5, 6.2, -7.25), .42, .48, .8)],
    hock=[((1.5, 5.95, -6.72), (1.5, 5.5, -6.74), .88, .8, .82), ((1.5, 5.4, -6.74), (1.5, 2.2, -6.55), .74, .66, .86), ((1.5, 1.95, -6.65), (1.5, 1.7, -6.55), .82, .8, .95)],
    foot=[((1.5, 1.75, 3.95), (1.5, 1.0, 4.35), .7, .72, .98)], toe=[((1.5, 1.75, -6.5), (1.5, 1.0, -6.1), .74, .74, .98)])
def sdf(P, parts, k=.55, side=0):
    """how far outside the flesh each point is. side: of parts in pairs only that one (1, -1), or both (0)"""
    d = None
    for p in parts:
        for a, b, ra, rb, w in FLESH[p]:
            for s in ((1, -1) if a[0] and not side else (side or 1,)):
                A, B = V(a[0] * s, *a[1:]), V(b[0] * s, *b[1:]); ab = B - A; t = np.clip(((P - A) @ ab) / (ab @ ab), 0, 1); q = P - A - t[..., None] * ab; e = (np.sqrt((q[..., 0] / w) ** 2 + q[..., 1] ** 2 + q[..., 2] ** 2) - ra - (rb - ra) * t) * min(w, 1)
                if d is None: d = e
                else: h = np.clip(.5 + .5 * (e - d) / k, 0, 1); d = e * (1 - h) + d * h - k * h * (1 - h)
    return d
ALL = list(FLESH)
def normal(P, parts=None, k=.55):
    e = .05; f = lambda Q: sdf(Q, parts or ALL, k); N = np.stack([f(P + e * np.eye(3)[i]) - f(P - e * np.eye(3)[i]) for i in range(3)], -1); return N / (np.linalg.norm(N, axis=-1, keepdims=True) + 1e-9)
# ---- the joints: name: (parent, place)
def joints():
    J = dict(ground=(None, (0, 0, 0)), body=('ground', (0, 10.5, -.5)), neck=('body', (0, 12.0, 3.6)), head=('neck', (0, 16.3, 7.9)), tail=('body', (0, 12.3, -7.3)))
    for s, d in ((1, 'l'), (-1, 'r')):
        J.update({d + 'arm': ('body', (s * 1.55, 11.4, 3.0)), d + 'shin': (d + 'arm', (s * 1.5, 5.65, 4.12)), d + 'foot': (d + 'shin', (s * 1.5, 1.85, 3.9)),
                  d + 'thigh': ('body', (s * 1.5, 11.2, -5.0)), d + 'gaskin': (d + 'thigh', (s * 1.6, 8.5, -4.5)), d + 'hock': (d + 'gaskin', (s * 1.5, 5.9, -6.75)), d + 'toe': (d + 'hock', (s * 1.5, 1.85, -6.6))})
    return J
class Horse:
    def __init__(s): s.joints = joints(); s.patches = []                         # (piece, joint, chart, points, normals, two-sided): points on a grid, rows along, columns round
    def add(s, piece, joint, chart, P, N=None, two=False, close=True):
        """P[i, k]: rows from its foot up. Anticlockwise from outside, k goes to the right of i"""
        P = np.asarray(P, float)
        if N is None:
            du = np.gradient(P, axis=1); dv = np.gradient(P, axis=0)
            if close: du[:, 0] = du[:, -1] = (P[:, 1] - P[:, -2]) / 2
            N = np.cross(du, dv); l = np.linalg.norm(N, axis=-1, keepdims=True); N = np.where(l > 1e-6, N / np.maximum(l, 1e-6), 0)
            for i in (0, -1):
                if np.ptp(P[i], axis=0).max() < 1e-6: j = 1 if i == 0 else -2; n = N[j].mean(0) + (P[i, 0] - P[j].mean(0)); N[i] = n / (np.linalg.norm(n) + 1e-9)
        if close and not two and np.sum(N * (P - P[:, :-1].mean(1, keepdims=True))) < 0: P, N = P[:, ::-1], -N[:, ::-1]
        s.patches.append((piece, joint, chart, P, N, two))
    def wrap(s, piece, joint, chart, parts, line, n, side=0, x=0., k=.55, tips=(1, 1), grow=0., light=None, reach=5.):
        """a tube on the flesh of `parts`: line: [(y, z)] down its middle, or (y, z, angle) where the cut is not square to the line (degrees: 0 is level)"""
        L = np.array([q[:2] for q in line], float); D = np.gradient(L, axis=0); D /= np.linalg.norm(D, axis=1, keepdims=True); rows = []; a = np.linspace(0, 2 * np.pi, n + 1)
        for i, q in enumerate(line):
            t = D[i] if len(q) < 3 else V(np.cos(np.radians(q[2])), np.sin(np.radians(q[2]))); u = V(0, -t[1], t[0]); o = V(x, *L[i]); d = -np.cos(a)[:, None] * u + np.sin(a)[:, None] * V(-1, 0, 0)      # (from behind and below, by its right)
            r = np.linspace(0, reach, 160); F = sdf(o + d[:, None] * r[None, :, None], parts, k, side); inn = F < 0; j = inn.shape[1] - 1 - np.argmax(inn[:, ::-1], 1); j = np.where(inn.any(1), np.minimum(j, 158), 0); m = np.arange(n + 1); f0, f1 = F[m, j], F[m, j + 1]; w = np.where(inn.any(1), f0 / (f0 - f1 + 1e-9), 0)
            rows.append(o + d * ((r[j] + w * (r[1] - r[0])) * inn.any(1) + grow)[:, None])
        P = np.array(rows); P[:, -1] = P[:, 0]; N = normal(P, light, k)
        for i, on in ((0, tips[0]), (-1, tips[1])):
            if on: P[i] = P[i].mean(0); g = P[i, 0] - P[1 if i == 0 else -2].mean(0); N[i] = g / (np.linalg.norm(g) + 1e-9)
        s.add(piece, joint, chart, P, N); return P
def tube(line, r, n=5, flat=1., up=(0, 1, 0)):
    """a rope, a bar: its points"""
    L = np.array(line, float); D = np.gradient(L, axis=0); D /= np.linalg.norm(D, axis=1, keepdims=True); R = np.broadcast_to(r, len(L)); a = np.linspace(0, 2 * np.pi, n + 1); out = []
    for p, d, q in zip(L, D, R): A = np.cross(d, up); A /= np.linalg.norm(A) + 1e-9; B = np.cross(A, d); out.append(p + q * (np.cos(a)[:, None] * A * flat + np.sin(a)[:, None] * B))
    return np.array(out)
def ribbon(H, piece, joint, chart, pts, w, out, parts=None, off=.15, n=None, loop=False):
    """a strap laid on the flesh: pts: where it goes, out(p): which way is off it there. Its foot is at its first point"""
    L = smooth(pts, n or len(pts)); rows = []; T = np.gradient(L, axis=0)
    if loop: L[-1] = L[0]; T[0] = T[-1] = T[0] + T[-1]
    for p, t in zip(L, T):
        o = V(*out(p)); o /= np.linalg.norm(o); t = t / np.linalg.norm(t)
        if parts: r = np.linspace(4, 0, 240); F = sdf(p - o * (sum(p * o) - 0) * 0 + (r - 2)[:, None] * o, parts, .9 if 'body' in parts else .3); i = np.argmax(F < 0); p = p + o * (r[i] - 2 + off)
        b = np.cross(t, o); b /= np.linalg.norm(b); rows.append([p - b * w / 2 - o * off * .8, p - b * w / 2.3 + o * .03, p + b * w / 2.3 + o * .03, p + b * w / 2 - o * off * .8])
    rows = np.array(rows); H.add(piece, joint, chart, rows if np.dot(np.cross(rows[0, 2] - rows[0, 1], rows[1, 1] - rows[0, 1]), V(*out(L[0]))) > 0 else rows[:, ::-1], close=False)
    return L
def smooth(pts, n):
    """a curve through the points"""
    p = np.array(pts, float); p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); m = len(p) - 3; o = []
    for u in np.linspace(0, m, n): i = min(int(u), m - 1); t = u - i; a, b, c, d = p[i:i + 4]; o.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(o)
HAME = (10.3, 5.5)                                                             # y, z of the hooks that the traces pull on
TREE = (7.3, -11.2)                                                           # and of the bar behind, that they pull
def harness(H):
    """collar and hames, back band and belly band, breeching strap to the tail; a bridle with blinkers; traces and their bar"""
    c, u = V(0, 11.35, 5.15), V(0, .86, -.51); a = np.linspace(0, 2 * np.pi, 21); loop = []
    for q in a:                                                                # the collar lies round the foot of the neck, on the shoulders
        d = np.cos(q) * u + np.sin(q) * V(1, 0, 0); r = np.linspace(.5, 4, 200); F = sdf(c + d * r[:, None], ['neck'], .6); i = np.argmax(F > .5) if F.max() > .5 else 199; loop.append(c + d * np.clip(r[i], 2.1 if abs(d[0]) > .5 else 0, 2.75))
    loop = np.array(loop); loop = (loop + np.roll(loop[:-1], 1, 0)[np.r_[0:20, 0]] + np.roll(loop[:-1], -1, 0)[np.r_[0:20, 0]]) / 3; n = np.cross(V(1, 0, 0), u); n = n if n[2] > 0 else -n; b = np.linspace(0, 2 * np.pi, 9); rows = []
    for p, q in zip(loop, a): d = p - c; d /= np.linalg.norm(d); R = .46 + .24 * (1 - np.cos(q)) / 2; rows.append(p + np.cos(b)[:, None] * d * R * .9 + np.sin(b)[:, None] * n * R)
    H.add('harness', 'body', 'collar', np.array(rows)[:, ::-1] if True else 0)
    for s in (1, -1):
        h = np.array([p for p, q in zip(loop, a) if (.12 < np.sin(q) * s)]); h = h if h[0, 1] < h[-1, 1] else h[::-1]; d = h - c; d /= np.linalg.norm(d, axis=1, keepdims=True); h = h + n * .42 + d * .42; top = h[-1] + V(s * .3, 1.05, -.1); h = smooth(np.vstack([h, top]), 9)
        H.add('harness', 'body', 'hame', tube(h, np.array([.12, .16, .18, .18, .18, .18, .17, .15, .2]), 5, 1.))
        k = V(s * 2.85, *HAME); H.add('harness', 'body', 'iron', tube([k + V(-s * .25, .3, 0), k, k + V(s * .1, -.05, -.45)], .1, 4))
    side = lambda p: (p[0], p[1] - 10.4, 0); t = np.linspace(0, 2 * np.pi, 19)
    ribbon(H, 'harness', 'body', 'strap', [(np.sin(q) * 3, 10.4 - np.cos(q) * 3, .6) for q in t], .5, side, ['body'], loop=True)
    for q in (0,): ribbon(H, 'harness', 'body', 'pad', [(np.sin(q) * 2.9, 10.4 + np.cos(q) * 2.9, .6) for q in np.linspace(-.75, .75, 9)], 1.15, side, ['body'], .2)
    ribbon(H, 'harness', 'body', 'strap2', [(0, 13, z) for z in np.linspace(.2, -7., 15)], .3, lambda p: (0, 1, 0), ['body'], .08)
    # ---- bridle
    f = V(0, -.64, .77); across = lambda p: (p[0], .5 * (p[1] - 15.), .5 * (p[2] - 9.6))
    def band(at, w, chart='strap2', tilt=0.):
        o = V(0, *at); e = np.array([[1, 0, 0], [0, .77, .64]]); m = np.linspace(0, 2 * np.pi, 13); ribbon(H, 'bridle', 'head', chart, [o + np.sin(q) * e[0] - np.cos(q) * e[1] + np.cos(q) * f * tilt for q in m], w, lambda p: p - o - f * ((p - o) @ f), ['head'], .08, loop=True)
    band((13.95, 10.25), .26); band((16.2, 8.35), .24, tilt=-.35)
    for s in (1, -1):
        ribbon(H, 'bridle', 'head', 'strap2', [(s * .9, 13.1, 10.75), (s * .95, 13.9, 10.05), (s * 1., 15., 9.0), (s * 1., 16., 8.15), (s * .8, 16.9, 7.5)], .24, lambda p: (s, 0, 0), ['head'], .1, 8)
        ring = V(s * .92, 12.98, 10.85); q = np.linspace(0, 2 * np.pi, 9); H.add('bridle', 'head', 'iron', tube([ring + V(0, np.cos(t) * .24, np.sin(t) * .24) for t in q], .06, 4, up=(1, 0, 0)))
        bl = lambda y, z, o: V(s * (1.0 + o), y, z); H.add('bridle', 'head', 'blinker', np.array([[bl(15.3, 8.75, .02), bl(15.0, 9.3, .2), bl(15.05, 9.85, .42)], [bl(15.9, 8.35, .04), bl(15.75, 9.05, .24), bl(15.75, 9.65, .5)], [bl(16.45, 7.95, .02), bl(16.45, 8.6, .2), bl(16.3, 9.2, .42)]])[:, ::s], two=True, close=False)
        H.add('bridle', 'head', 'rope', tube(smooth([ring, ring + V(s * .6, -.7, -1.6), V(s * 1.9, 12.1, 6.9), V(s * 2.15, 13.1, 5.1)], 7), .07, 4))
        # ---- traces, and the bar they pull
        k = V(s * 2.95, HAME[0], HAME[1] - .45); H.add('traces', 'body', 'rope', tube(smooth([k, V(s * 3.3, 10.1, 3.2), V(s * 3.3, 9.8, .6), V(s * 3.25, 9.0, -5.), V(s * 2.5, *TREE)], 10), .12, 4))
    H.add('traces', 'body', 'wood', tube([(-2.75, *TREE), (-1.2, *TREE), (1.2, *TREE), (2.75, *TREE)], [.14, .24, .24, .14], 6, up=(0, 1, 0))); H.add('traces', 'body', 'iron', tube([(0, TREE[0], TREE[1] + .2), (0, TREE[0], TREE[1] - .75)], .12, 4))
def horse():
    H = Horse(); W = H.wrap
    Z = [-7.95, -7.75, -7.35, -6.7, -5.9, -5.0, -4.0, -2.9, -1.6, -.2, 1.2, 2.5, 3.6, 4.6, 5.4, 5.95, 6.25]; y = np.interp(Z, [-7.95, -5, 0, 4, 6.25], [10.3, 10.6, 10.4, 10.2, 9.7])
    H.barrel = W('body', 'body', 'body', ['body'], [(b, a, 90) for a, b in zip(Z, y)], 20, k=.9)
    H.crest = W('neck', 'neck', 'neck', ['neck'], [(10.1, 3.6), (11.2, 4.2), (12.2, 5.0), (13.2, 5.75), (14.3, 6.55), (15.3, 7.2), (16.2, 7.75), (16.8, 8.2)], 14, k=.8)
    H.face = W('head', 'head', 'head', ['head'], [(16.9, 7.3), (16.55, 7.75), (16.05, 8.3), (15.5, 8.9), (14.9, 9.45), (14.35, 9.95), (13.85, 10.4), (13.4, 10.8), (13.0, 11.1), (12.6, 11.4), (12.25, 11.62)], 16, k=.3, light=['head'])
    for s, d in ((1, 'l'), (-1, 'r')):
        x = 1.5 * s
        W(d + 'arm', d + 'arm', 'arm', ['arm'], [(11.0, 3.6, 0), (10.2, 3.8, 0), (9.2, 3.9, 0), (8.1, 3.93, 0), (7.1, 4.0, 0), (6.35, 4.1, 0), (5.75, 4.15, 0), (5.1, 4.14, 0)][::-1], 10, s, x, k=.4)
        W(d + 'shin', d + 'shin', 'shin', ['shin'], [(1.0, 3.9, 0), (1.5, 3.9, 0), (2.0, 3.9, 0), (2.7, 3.96, 0), (4.0, 4.03, 0), (5.0, 4.1, 0), (5.5, 4.12, 0), (6.3, 4.13, 0)], 8, s, x, k=.3)
        W(d + 'thigh', d + 'thigh', 'thigh', ['thigh'], [(6.5, -5.7, 0), (7.1, -5.4, 0), (7.8, -4.95, 0), (8.6, -4.6, 0), (9.5, -4.7, 0), (10.6, -4.9, 0), (11.8, -5.0, 0)], 10, s, x, k=.6)
        W(d + 'gaskin', d + 'gaskin', 'gaskin', ['gaskin'], [(5.1, -6.75, 0), (5.6, -6.75, 0), (6.2, -6.7, 0), (6.8, -6.15, 0), (7.6, -5.4, 0), (8.5, -4.7, 0), (9.4, -4.4, 0)], 10, s, x, k=.35)
        W(d + 'hock', d + 'hock', 'hock', ['hock'], [(1.0, -6.6, 0), (1.5, -6.6, 0), (2.0, -6.6, 0), (2.7, -6.58, 0), (4.0, -6.62, 0), (5.1, -6.72, 0), (5.6, -6.74, 0), (6.5, -6.72, 0)], 8, s, x, k=.3)
        for j, z0, k in ((d + 'foot', 3.9, 1.), (d + 'toe', -6.6, .96)):
            a = np.linspace(0, 2 * np.pi, 11); c, q = -np.cos(a), -np.sin(a); ring = lambda y, r, z, back=1.: np.stack([x + q * r * k, np.full(11, y), z0 + z + c * np.where(c < 0, r * back, r) * k], -1)
            hoof = np.array([ring(0, .02, .55), ring(0, 1.1, .55, .9), ring(.12, 1.12, .53, .9), ring(.95, .84, .3, .9), ring(1.05, .78, .28, .9)]); H.add(j, j, 'hoof', hoof)
            H.add(j, j, 'pastern', np.array([ring(.85, .78, .28), ring(1.35, .78, .18), ring(1.9, .8, .02), ring(2.4, .02, 0)]))
            # the feather: long hair from below the knee, spreading over the hoof and longest behind
            jj = d + ('shin' if j.endswith('foot') else 'hock'); z1 = z0 + .03; b = np.clip(-c, 0, 1)
            def skirt(y, r, z, tail, drop): p = ring(y, r, z); p[:, 2] -= b ** 1.5 * tail; p[:, 1] -= drop * (.25 + .75 * b); return p
            H.add(jj, jj, 'feather', np.array([skirt(.85, .98, .2, .75, .6), skirt(1.35, .96, .1, .72, .25), skirt(1.95, .9, .02, .52, .05), skirt(2.8, .76, .06, .36, 0), skirt(3.8, .7, .1, .24, 0), skirt(4.9, .6, .1, .1, 0)]), two=True)
        # ears
        e = smooth([(.52 * s, 16.95, 7.7), (.62 * s, 17.55, 7.72), (.68 * s, 18.15, 7.82), (.6 * s, 18.7, 8.02)], 4); a = np.linspace(0, 2 * np.pi, 6); f = lambda p, r: p + np.stack([np.sin(a) * r * .95 * -1, 0 * a, -np.cos(a) * r * .6], -1); H.add('head', 'head', 'ear', np.array([f(p, r) for p, r in zip(e, (.3, .4, .3, .01))]))
    # ---- mane: two sheets of hair from the crest, the near one long; forelock; tail
    top = smooth([(0, 13.75, 3.0), (0, 14.55, 4.1), (0, 15.6, 5.4), (0, 16.65, 6.5), (0, 17.3, 7.3)], 12)
    for i, c in enumerate(top): r = np.linspace(3, -2, 400); top[i, 1] += r[np.argmax(sdf(c + np.stack([0 * r, r, 0 * r], -1), ['neck', 'body', 'head'], .8) < 0)] + .1       # on the crest
    for s, long, m in ((1, 2.9, 6), (-1, 1.5, 4)):
        rows = []
        for t in np.linspace(1, 0, m):                                               # down the side of the neck
            p = top; o = V(s * 3., 0, 0); ln = long * np.interp(np.arange(12), [0, 3, 11], [.25, 1, .8])[:, None]; q = p + V(0, -1, .1) * ln * t; w = np.zeros(len(top))
            for i, c in enumerate(q):                                                # out from the middle until it is clear of the flesh
                xs = np.linspace(0, 3, 120); F = sdf(c + np.stack([s * xs, 0 * xs, 0 * xs], -1), ['neck', 'body'], .8); w[i] = xs[np.argmax(F > .07 + .16 * t)] if t > 0 else .0; w[i] = max(w[i], .3) if t > 0 else 0
            rows.append(q + np.stack([s * w, 0 * w, 0 * w], -1))
        P = np.array(rows); P = P if s > 0 else P[:, ::-1]; H.add('mane', 'neck', 'mane' if s > 0 else 'mane2', P[:, ::-1], two=True, close=False)
    lock = lambda y, z, w, b: np.stack([np.linspace(-w, w, 5), np.full(5, y), z - b * np.linspace(-1, 1, 5) ** 2], -1)
    H.add('mane', 'head', 'forelock', np.array([lock(15.5, 9.86, .5, .42), lock(16.3, 9.45, .62, .5), lock(17.1, 8.85, .58, .4), lock(17.55, 8.1, .4, .1)]), two=True, close=False)
    c = smooth([(0, 12.35, -7.0), (0, 12.35, -7.9), (0, 11.5, -8.5), (0, 9.6, -8.65), (0, 7.4, -8.6), (0, 4.6, -8.45)], 10)[::-1]; r = np.array([.55, .85, 1.0, 1.05, .98, .85, .7, .55, .42, .3]); H.add('tail', 'tail', 'tail', tube(c, r, 8, .8, (1, 0, 0)), two=True)
    harness(H); return H
def count(H): return {p: sum(2 * (P.shape[0] - 1) * (P.shape[1] - 1) for q, _, _, P, _, _ in H.patches if q == p) for p in dict.fromkeys(q[0] for q in H.patches)}
if __name__ == '__main__': c = count(horse()); print(c, sum(c.values()))
