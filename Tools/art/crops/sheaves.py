"""Stooks: stook_wheat_2.s3o to stook_wheat_10.s3o, with so many sheaves, and sheaf_wheat.s3o, one that lies where it was bound. They share stook_wheat.png.
python3 Tools/art/crops/sheaves.py   (and sheaves_sheet.py to look at them)
A sheaf is long straw cut close to the ground, 9.6 elmos or four feet, tied with a band of its own straw a little above the middle. Ten of them are set up in two
rows that lean on each other, ears up, to dry before they are carted. Another crop: another KIND, with ears from paint.py."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('../town', '../artlib')]
import importlib.util as iu, numpy as np, cv2
from PIL import Image
from paths import *
import material
from subdivide import write
_s = iu.spec_from_file_location('corn', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'paint.py')); corn = iu.module_from_spec(_s); _s.loader.exec_module(corn)
A, SIZE, PX = 1024, 1024., 40.; R = np.random.default_rng(1850); V = lambda *a: np.array(a, float); out = {}
LONG, ROUND, BAND = 9.6, 8., 5.4                                                # elmos: how long a sheaf is, how far round its picture goes, and where it is tied
UV = dict(wrap=(0, 0, 512, 768), tuft0=(520, 0, 250, 300), tuft1=(772, 0, 250, 300), butt=(520, 310, 230, 230), top=(760, 310, 230, 230))
exec(open(ART_DIR + 'artlib/shapes.py').read())
KIND = dict(wheat=dict(straw=(203, 174, 116), ear=(204, 164, 102), leaf=(172, 148, 100), head=corn.wheat_ear))
def shrink(c, x0, x1, h, size):
    """part of a cell, from its foot up: colour and how much is there"""
    k = corn.K; n = c.a.shape[0]; s = np.s_[int(n - h * k):n, int(x0 * k):int(x1 * k)]; a = cv2.resize(c.a[s], size, interpolation=cv2.INTER_AREA); p = cv2.resize(c.c[s] * c.a[s][..., None], size, interpolation=cv2.INTER_AREA) / np.maximum(a, 1e-3)[..., None]; return p, a
def wrap(k):
    """the side of a sheaf, opened out. It joins up with itself"""
    c = corn.Cell(); rng = corn.R; c.a[:] = 1.; c.c[:] = (74, 56, 32); around = lambda x, draw: [draw(x + d) for d in (-ROUND, 0, ROUND) if -1.2 < x + d < ROUND + 1.2]
    for i in range(1500):
        d = i / 1500; x = rng.uniform(0, ROUND); foot = rng.uniform(0, .5) * (1.2 - d); top = rng.uniform(7.4, 9.4); w = rng.uniform(.075, .13); col = corn.vary(k['straw'], .15) * (.50 + .55 * d ** .8); lean = rng.normal(0, .30); bow = rng.normal(0, .25)
        t = np.linspace(0, 1, 12); sway = lean * (t - BAND / LONG) + bow * np.sin(np.pi * t) * .3                                                              # (they all go through the band)
        around(x, lambda X: (c.ribbon(np.stack([X + sway + .0, foot + (top - foot) * t], 1), w, col), c.fill([(X + sway[0] - w / 2, foot), (X + sway[0] + w / 2, foot), (X + sway[0] + w / 2, foot + .07), (X + sway[0] - w / 2, foot + .07)], col * 1.18)))
        if i % 6 == 0: p = (x + rng.normal(0, .2), rng.uniform(1.5, 8)); s = rng.choice([-1, 1]); l = rng.uniform(.8, 2.); around(p[0], lambda X: corn.leaf(c, (X, p[1]), s, l, 1.25, .11, corn.vary(k['leaf'], .1) * (.55 + .4 * d)))
    for i in range(210):
        d = i / 210; x, y, a = rng.uniform(0, ROUND), rng.uniform(7.3, 9.0), rng.normal(0, .38); col = np.float32(k['ear']) * (.55 + .5 * d); l = rng.uniform(.95, 1.25); st = corn.R.bit_generator.state
        for X in (x - ROUND, x, x + ROUND):
            if -1.5 < X < ROUND + 1.5: corn.R.bit_generator.state = st; k['head'](c, np.array([X, y]), a, col, l, .36)
    n = c.a.shape[0]; y = (n - np.arange(n) - .5) / corn.K; c.c *= (1 - .36 * np.exp(-((y - BAND - .52) / .34) ** 2) - .42 * np.exp(-((y - BAND + .5) / .30) ** 2))[:, None, None]; c.c *= np.clip(.62 + y / 3.2, 0, 1)[:, None, None]
    for i in range(70):                                                         # the band: a twist of straw
        x = ROUND * i / 70; around(x, lambda X: c.ribbon(np.array([(X - .28, BAND - .30), (X - .1, BAND - .16), (X + .1, BAND + .16), (X + .28, BAND + .30)]), [.03, .15, .15, .03], corn.vary(k['straw'], .14) * rng.uniform(.72, 1.12)))
    return shrink(c, 0, ROUND, LONG, UV['wrap'][2:])[0]
def tuft(k, turn):
    """a spray of ears, to stand out round the head of it"""
    c = corn.Cell(); rng = corn.R; n = 34
    for i in range(n):
        d = i / n; x = rng.uniform(.9, 4.1); a = (x - 2.5) * .22 + rng.normal(0, .16); top = np.array([x + np.sin(a) * 2.2, rng.uniform(1.6, 4.3) - .25 * abs(x - 2.5) ** 1.6]); foot = np.array([2.5 + (x - 2.5) * .75, 0]); dark = .6 + .42 * d; c.ribbon([foot, foot * .45 + top * .55 + [(x - 2.5) * .02, 0], top], [.1, .09, .07], corn.vary(k['straw'], .1) * dark); k['head'](c, top, a + rng.normal(0, .3) + turn * .15, np.float32(k['ear']) * dark, rng.uniform(1., 1.25), .36)
    return shrink(c, 0, 5, 6, UV['tuft0'][2:])
def picture(name, k):
    img = np.zeros((A, A, 3), np.float32); img[:] = np.float32(k['straw']) * .6; cut = np.full((A, A), 255, np.uint8)
    x, y, w, h = UV['wrap']; img[y:y + h, x:x + w] = wrap(k)
    for i in (0, 1):
        x, y, w, h = UV['tuft%d' % i]; p, a = tuft(k, i * 2 - 1); on = a > .15; f = cv2.GaussianBlur(p * on[..., None].astype(np.float32), (0, 0), 9) / np.maximum(cv2.GaussianBlur(on.astype(np.float32), (0, 0), 9), 1e-4)[..., None]; p = np.where(on[..., None], p, np.where(f > 1, f, np.float32(k['straw']) * .7)); a[:2] = a[:, :2] = a[:, -2:] = 0; img[y:y + h, x:x + w] = p; cut[y:y + h, x:x + w] = (a * 255).round()
    x, y, w, h = UV['butt']; b = np.zeros((h * 3, w * 3, 3), np.float32); b[:] = (58, 44, 26)
    for i in range(1500): cx, cy = R.uniform(0, w * 3, 2); r = R.uniform(8, 13); col = corn.vary(k['straw'], .14) * (.55 + .5 * i / 1500); cv2.circle(b, (int(cx), int(cy)), int(r), tuple(float(v) for v in col), -1, cv2.LINE_AA); cv2.circle(b, (int(cx), int(cy)), int(r * .5), tuple(float(v) for v in col * .45), -1, cv2.LINE_AA)
    img[y:y + h, x:x + w] = cv2.resize(b, (w, h), interpolation=cv2.INTER_AREA)
    c = corn.above(name.rsplit('_', 1)[1], 'ripe'); k_ = corn.K; n = c.a.shape[0]; s = np.s_[int(n - 7.9 * k_):int(n - 4.1 * k_), int(4.1 * k_):int(7.9 * k_)]; a = c.a[s][..., None]; x, y, w, h = UV['top']; img[y:y + h, x:x + w] = cv2.resize(c.c[s] * a + np.float32((70, 52, 30)) * (1 - a), (w, h), interpolation=cv2.INTER_AREA)
    Image.fromarray(np.dstack([img.clip(0, 255), np.zeros((A, A))]).round().astype(np.uint8), 'RGBA').save(ART_TEX + name + '.png'); t2 = np.zeros((A, A, 4), np.uint8); t2[..., 3] = cut; Image.fromarray(t2, 'RGBA').save(ART_TEX + name + '2.png')
    material.make(name, [(*UV[q], .9, 236, 0) for q in UV], glass=False)
# ---- shapes
RINGS = [(0., 1.55), (1.7, 1.38), (4.3, 1.12), (BAND, .92), (6.7, 1.25), (8.3, 1.72), (9.3, 1.35)]; N = 8
def sheaf(st, foot, head, spin=0., flat=1., tufts=5, butt=False):
    """from the middle of its foot to its head. flat: how far it is squashed from above, lying"""
    foot, head = V(*foot), V(*head); d = (head - foot) / np.linalg.norm(head - foot); a = np.cross(d, V(0, 0, 1)) if abs(d[2]) < .8 else np.cross(d, V(0, 1, 0)); a /= np.linalg.norm(a); b = np.cross(d, a); x, y, w, h = UV['wrap']; cut = R.uniform(0, 1); rr = 1 + R.uniform(-.09, .09, (len(RINGS), N)); e = lambda k: a * np.cos(spin + k * 2 * np.pi / N) + b * np.sin(spin + k * 2 * np.pi / N)
    def P(i, k): y_, r = RINGS[i]; o = e(k) * r * rr[i][k % N]; o = o * V(1, flat, 1); return foot + d * y_ + o
    def M(i, k): (y0, r0), (y1, r1) = RINGS[max(i - 1, 0)], RINGS[min(i + 1, len(RINGS) - 1)]; n = e(k) * (y1 - y0) - d * (r1 - r0) * .8; return n / np.linalg.norm(n)
    off = R.integers(N); T = lambda i, k: (x + (w - 1) * k / N + .5, y + h - 1 - (h - 2) * RINGS[i][0] / LONG)
    for i in range(len(RINGS) - 1):
        for k in range(N): j = (k + off) % N; q = [(i, k), (i, k + 1), (i + 1, k + 1), (i + 1, k)]; u = [T(i, j), T(i, j + 1), T(i + 1, j + 1), T(i + 1, j)]; p = [P(*c) for c in q]; turned = np.cross(p[1] - p[0], p[2] - p[0]) @ (e(k) + e(k + 1)) < 0; o = [1, 0, 3, 2] if turned else [0, 1, 2, 3]; quad(st, [p[c] for c in o], [u[c] for c in o], n=[M(*q[c]) for c in o])
    for c, r, s, ch in ((foot, 0, -1, 'butt'), (foot + d * 9.9, len(RINGS) - 1, 1, 'top')):
        if s < 0 and not butt: continue
        X, Y, W, H = UV[ch]; m = (X + W / 2, Y + H / 2)
        for k in range(N):
            p = [c, P(r, k), P(r, k + 1)]; u = [m] + [(m[0] + np.cos(j * 2 * np.pi / N) * W * .45, m[1] + np.sin(j * 2 * np.pi / N) * H * .45) for j in (k, k + 1)]
            if np.cross(p[1] - p[0], p[2] - p[0]) @ (d * s) < 0: p, u = [p[0], p[2], p[1]], [u[0], u[2], u[1]]
            tri(st, p, u)
    for j in range(tufts):                                                      # ears that stand out round its head
        q = spin + (j + R.uniform(-.25, .25)) * 2 * np.pi / tufts; o = a * np.cos(q) + b * np.sin(q); s = np.cross(d, o); lean = R.uniform(.30, .55); up = d * np.cos(lean) + o * np.sin(lean); c = foot + d * 6.9 + o * .75; W_, H_ = 3.5, 4.2; n = o * .5 + V(0, .9, 0); n /= np.linalg.norm(n); X, Y, W, H = UV['tuft%d' % (j % 2)]; p = [c - s * W_ / 2, c + s * W_ / 2, c + s * W_ / 2 + up * H_, c - s * W_ / 2 + up * H_]; u = [(X, Y + H), (X + W, Y + H), (X + W, Y), (X, Y)]
        if flat < 1 and o[1] < -.3: continue
        for r, sg in (((0, 1, 2, 3), 1), ((1, 0, 3, 2), 1)): quad(st, [p[i] for i in r], [u[i] for i in r], n=[n * sg] * 4)
def stook(st, many):
    """the pairs have their own places, from the middle outwards, so that a stook grows as more are set against it"""
    global R
    for k in range(many // 2):
        R = np.random.default_rng(40 + k); at_ = (k + 1) // 2 * (1 if k % 2 else -1); z = at_ * 2.75 + R.uniform(-.15, .15); lean = R.normal(0, .25) - at_ * .14
        for s in (-1, 1): sheaf(st, (s * (3.75 + R.uniform(-.2, .25)), -1.1, z + R.uniform(-.2, .2)), (s * .95 + lean * .4, 8.4, z + lean), R.uniform(0, 6))
def weld(L_):
    v, i, seen = [], [], {}
    for p, uv, n in L_:
        for k in range(3):
            key = (*np.round(p[k], 3), *np.round(n[k], 3), *np.round(np.asarray(uv[k]) / SIZE, 6))
            if key not in seen: seen[key] = len(v); v.append(key)
            i.append(seen[key])
    return np.array(v, '<f4').reshape(-1, 8), np.array(i, '<i4')
if __name__ == '__main__':
    for kind, k in KIND.items():
        name = 'stook_' + kind; picture(name, k); none = (np.zeros((0, 8), '<f4'), np.zeros(0, '<i4'))
        for many in (1, 2, 4, 6, 8, 10):
            out.clear()
            if many == 1: sheaf('s', (-4.6, 1.05, 0), (4.6, 1.0, 0), .2, .8, 5, True)
            else: stook('s', many)
            write(ART_OBJ + ('sheaf_' + kind if many == 1 else '%s_%d' % (name, many)) + '.s3o', (name + '.png', name + '2.png'), weld(out['s']), [], (10., 11., 0., 5., 0.)); print(name, many, len(out['s']))
