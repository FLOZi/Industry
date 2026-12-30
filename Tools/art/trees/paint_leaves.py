"""The picture that all the trees share: trees.png (leaves and bark), trees2.png (its alpha cuts the leaves out) and trees_normal.png.
python3 trees/paint_leaves.py. Each kind has two sprays of leaves: one in the sun, and one from inside the tree, in its shade."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import cv2, numpy as np, paint as pt, material
from paint import noise
from PIL import Image
from species import *
rng = pt.rng = np.random.default_rng(1851); SS = 3; C = CELL * SS
img = np.zeros((A, A, 3), np.float32); img[:] = (70, 74, 44); alpha = np.full((A, A), 255., np.float32)
def outline(kind):
    """a leaf or leaflet, along +x from 0 to 1"""
    t = np.linspace(0, 1, 15)
    if kind == 'oak': r = .27 * np.sin(np.pi * t ** 1.35) ** .8 * (1 + .34 * np.cos(t * 2 * np.pi * 3.6))
    elif kind == 'birch': r = .36 * np.clip(np.minimum(t / .28, (1 - t) / .72), 0, 1) ** .85
    elif kind == 'alder': r = .42 * np.sin(np.pi * t ** .9) ** .62
    elif kind == 'hazel': r = .43 * np.sin(np.pi * t ** .82) ** .62
    else: r = .17 * np.sin(np.pi * t ** .9) ** .85                     # a leaflet
    return np.concatenate([np.stack([t, r], 1), np.stack([t, -r], 1)[::-1]])
#            colours of the leaves (light)                      size  how many
LEAF = dict(oak=([(112, 128, 52), (98, 118, 46), (124, 136, 60), (88, 106, 44)], 54, 150), birch=([(134, 150, 66), (118, 140, 58), (146, 158, 78)], 33, 300), ash=([(118, 142, 66), (106, 132, 58), (130, 150, 76)], 118, 60),
            alder=([(82, 108, 48), (72, 98, 44), (94, 116, 54)], 47, 170), rowan=([(114, 134, 62), (102, 122, 56), (126, 142, 70)], 88, 74), hazel=([(126, 142, 62), (112, 132, 56), (138, 150, 72)], 66, 115), pine=([(82, 106, 74), (72, 96, 68), (94, 116, 82)], 62, 120))
def poly(c, m, p, col): q = np.round(p * 16).astype(np.int32); cv2.fillPoly(c, [q], tuple(float(v) for v in col), cv2.LINE_AA, 4); cv2.fillPoly(m, [q], 255., cv2.LINE_AA, 4)
def line(c, m, a, b, w, col): a, b = [tuple(int(v * 16) for v in p) for p in (a, b)]; cv2.line(c, a, b, tuple(float(v) for v in col), max(int(w), 1), cv2.LINE_AA, 4); cv2.line(m, a, b, 255., max(int(w), 1), cv2.LINE_AA, 4)
def leaf(c, m, name, at, ang, size, col):
    u = np.array([np.cos(ang), np.sin(ang)]); v = np.array([-u[1], u[0]]); P = outline(name) * size
    if name in ('ash', 'rowan'):                                           # leaflets, in pairs along a stalk
        n = 5 if name == 'ash' else 7; line(c, m, at, at + u * size * .9, 3, col * .8)
        for k in range(n + 1):
            for s in ((-1, 1) if k < n else (0,)):
                a = ang + s * 1.0; q = at + u * size * (.18 + .72 * k / n); du = np.array([np.cos(a), np.sin(a)]); dv = np.array([-du[1], du[0]]); L = size * (.36 if name == 'ash' else .29) * (1 - .25 * abs(k / n - .5)); O = outline(name) * L; f = rng.uniform(.9, 1.1) * (1.06 if s > 0 else .94)
                O[:, 1] *= 1.18; poly(c, m, q + O[:, :1] * du + O[:, 1:] * dv, col * f)
    elif name == 'pine':                                                   # needles, in a brush
        for k in range(46): a = ang + rng.normal(0, .62); q = at + u * size * rng.uniform(0, .5); line(c, m, q, q + np.array([np.cos(a), np.sin(a)]) * size * rng.uniform(.55, .95), 4, col * rng.uniform(.75, 1.25))
    else:
        poly(c, m, at + P[:, :1] * u + P[:, 1:] * v, col); half = P[:15]; poly(c, m, at + np.concatenate([half, half[::-1] * [1, 0]])[:, :1] * u + np.concatenate([half, half[::-1] * [1, 0]])[:, 1:] * v, col * .87); line(c, m, at, at + u * size * .9, 2, col * 1.18)
for name in NAMES:
    cols, size, count = LEAF[name]
    for inner in (0, 1):
        c = np.empty((C, C, 3), np.float32); c[:] = np.mean(cols, 0) * (.62 if not inner else .4); m = np.zeros((C, C), np.float32); mid = np.array([C / 2, C / 2]); R = C * .47
        # a bough from the bottom, with twigs off it
        twigs = []
        for k in range(11): a = -np.pi / 2 + rng.normal(0, 1.15); s = mid + [rng.normal(0, C * .07), C * rng.uniform(-.1, .28)]; e = s + np.array([np.cos(a), np.sin(a)]) * R * rng.uniform(.35, .62); twigs.append((s, e)); line(c, m, s, e, 7, (74, 62, 46)); line(c, m, mid + [0, C * .3], s, 9, (70, 58, 44))
        n = int(count * (1.15 if not inner else .85)); order = []
        for k in range(n):                                                # those underneath first, and darker. An uneven edge: clumps, not a disc
            a = rng.uniform(0, 2 * np.pi); edge = R * (.76 + .13 * np.sin(3 * a + 1.3 * len(name)) + .11 * np.sin(5 * a + inner + len(name))); r = edge * np.sqrt(rng.uniform(0, 1)); order.append((mid + np.array([np.cos(a), np.sin(a)]) * r, a))
        for k, (p, a) in enumerate(order):
            deep = k / n; sc = size * SS / 3 * 2.05 * rng.uniform(.78, 1.12); ang = a + rng.normal(0, .8); d = np.array([np.cos(ang), np.sin(ang)]); p = p - d * sc * .5; end = p + d * sc
            if min(*p, *end) < 9 or max(*p, *end) > C - 9: continue
            col = np.float32(cols[rng.integers(len(cols))]) * rng.uniform(.88, 1.12) * (.52 + .52 * deep) * (.62 if inner else 1.); leaf(c, m, name, p, ang, sc, col)
        if name == 'rowan' and not inner:                                  # berries
            for k in range(13):
                p = mid + rng.normal(0, C * .15, 2).clip(-C * .27, C * .27)
                for _ in range(22): q = p + rng.normal(0, 13, 2); cv2.circle(c, tuple(int(v) for v in q), 7, tuple(float(v) for v in np.float32((190, 66, 30)) * rng.uniform(.7, 1.1)), -1, cv2.LINE_AA); cv2.circle(m, tuple(int(v) for v in q), 7, 255., -1, cv2.LINE_AA)
        # outside the leaves: their own colour, or far off a pale or dark edge would show
        w = m / 255; blur = lambda a, s: cv2.GaussianBlur(a, (0, 0), s); near = blur(c * w[..., None], 14) / (blur(w, 14) + 1e-3)[..., None]; far = np.mean(cols, 0) * (.8 if not inner else .5); near = near * np.clip(blur(w, 14) * 6, 0, 1)[..., None] + far * (1 - np.clip(blur(w, 14) * 6, 0, 1))[..., None]; c = c * w[..., None] + near * (1 - w[..., None])
        x, y, wd, hd = leaf_cell(name, inner); img[y:y + hd, x:x + wd] = cv2.resize(c, (wd, hd), interpolation=cv2.INTER_AREA); alpha[y - 2:y + hd + 3, x - 2:x + wd + 3] = 0; alpha[y:y + hd, x:x + wd] = np.clip((cv2.resize(m, (wd, hd), interpolation=cv2.INTER_AREA) - 40) * 1.35, 0, 255)
def bark(name):
    x, y, w, h = bark_cell(name); w, h = w * 2, h * 2; Y, X = np.mgrid[0:h, 0:w].astype(np.float32)
    # ridges that run up and part: they are the same at both edges, where they meet round the trunk
    def around(sx, sy): n = noise(h, w + 160, sx, sy); t = np.clip((X - (w - 80)) / 80, 0, 1); a = n[:, 80:80 + w]; return a * (1 - t) + np.roll(n, 0, 1)[:, :w][:, ::1] * 0 + t * n[:, 80 - w % 1:80 - w % 1 + w][:, ::-1][:, ::-1] * 0 + t * np.take_along_axis(n, (np.clip(X.astype(int) - w + 80, 0, 79)), 1)
    if name == 'birch':
        c = np.empty((h, w, 3), np.float32); c[:] = (206, 202, 190); c *= (1 + .035 * around(5, 60) + .05 * around(40, 26))[..., None]; m = around(26, 1.6); c = np.where((m > 1.75)[..., None], c * .42, c); low = np.clip((Y / h - .8) * 4 + .3 * around(9, 26), 0, 1)[..., None]; c = c * (1 - low) + np.float32((66, 60, 54)) * (1 + .3 * around(6, 30))[..., None] * low
        for _ in range(9): p = (int(rng.uniform(0, w)), int(rng.uniform(0, h * .85))); cv2.ellipse(c, p, (int(rng.uniform(14, 34)), 8), 0, 0, 360, (58, 54, 50), -1, cv2.LINE_AA)
    else:
        base, sx, sy, deep = dict(oak=((116, 106, 90), 5.5, 46, .3), ash=((138, 132, 116), 5., 36, .2), alder=((92, 84, 74), 7, 22, .24), rowan=((132, 126, 114), 16, 5, .1), hazel=((136, 114, 86), 18, 3.5, .1), pine=((108, 86, 70), 11, 30, .3))[name]; n = around(sx, sy); c = np.empty((h, w, 3), np.float32); c[:] = base; c *= (1 + deep * np.clip(n, -1.8, 1.1) + .06 * around(1.2, 3) + .06 * around(40, 60))[..., None]
        if name == 'pine': t = np.clip(1.15 - Y / h * 2.1 + .12 * around(20, 30), 0, 1)[..., None]; c = c * (1 - t) + np.float32((172, 108, 66)) * (1 + .12 * n + .05 * around(3, 3))[..., None] * t      # orange above
        g = np.clip(around(26, 40) * .5 + (Y / h - .62) * 1.5, 0, .55)[..., None]; c = c * (1 - g) + np.float32((92, 102, 58)) * (c.mean(2, keepdims=True) / 100) * g
    img[y:y + h // 2, x:x + w // 2] = cv2.resize(c, (w // 2, h // 2), interpolation=cv2.INTER_AREA); L, R = img[y:y + h // 2, x], img[y:y + h // 2, x + w // 2 - 1]; img[y:y + h // 2, x - 2:x] = L[:, None]; img[y:y + h // 2, x + w // 2:x + w // 2 + 3] = R[:, None]
for name in NAMES: bark(name)
x, y, w, h = CUT; Y, X = np.mgrid[0:h, 0:w]; r = np.hypot(X - w * .48, Y - h * .52) / (w / 2); c = np.empty((h, w, 3), np.float32); c[:] = (204, 172, 124); c *= (1 + .08 * np.sin(r * 44 + .9 * noise(h, w, 18)))[..., None]; an = np.arctan2(Y - h * .5, X - w * .5); c *= (1 - .4 * np.exp(-((np.abs((an * 1.4 + 2) % 2.2 - 1)) / .03) ** 2) * (r > .1) * (r < .85))[..., None]; c[r > .9] = (92, 78, 60); img[y:y + h, x:x + w] = pt.grain(c, .05)
x, y, w, h = MOSS; c = np.empty((h, w, 3), np.float32); c[:] = (98, 88, 70); c *= (1 + .24 * noise(h, w, 4, 7) + .1 * noise(h, w, 1.5))[..., None]; g = np.clip(noise(h, w, 13) * .6 + .3, 0, .85)[..., None]; img[y:y + h, x:x + w] = c * (1 - g) + np.float32((92, 108, 48)) * (1 + .2 * noise(h, w, 2.))[..., None] * g
Image.fromarray(np.dstack([img.clip(0, 255), np.zeros((A, A))]).round().astype(np.uint8), 'RGBA').save(ART_TEX + 'trees.png'); t2 = np.zeros((A, A, 4), np.uint8); t2[..., 3] = alpha.round(); Image.fromarray(t2, 'RGBA').save(ART_TEX + 'trees2.png')
material.make('trees', [(*leaf_cell(n, i), .35, 222, 0, 'soft') for n in NAMES for i in (0, 1)] + [(*bark_cell(n), 1.2 if n not in ('birch', 'hazel', 'rowan') else .5, 236, 0) for n in NAMES] + [(*CUT, .5, 230, 0), (*MOSS, 1., 240, 0)], glass=False)
