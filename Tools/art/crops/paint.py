"""UnitTextures/crops.png: standing corn for LuaRules/Gadgets/gfx_crops.lua. 2048 x 2048 in cells of 512, 12 elmos wide and high:
  row 0 wheat, row 1 barley: in leaf, in green ear, ripe, and (only the lowest quarter) stubble
  row 2: as seen from above: wheat green, wheat ripe, barley green, barley ripe.   Row 3 is for the next crops.
Long-strawed kinds, as before dwarf ones were bred: wheat to a man's chest, with ears that have next to no beard; barley shorter, and nodding, with long beards."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, cv2
from PIL import Image
C, S, E = 512, 3, 12.; R = np.random.default_rng(1852); K = C * S / E          # cell; drawn this many times as big; elmos across; pixels an elmo as drawn
class Cell:
    def __init__(s): s.c = np.zeros((C * S, C * S, 3), np.float32); s.a = np.zeros((C * S, C * S), np.float32)
    def fill(s, poly, col, top=None):
        """a shape in elmos (x from the left, y up), lit from the upper left"""
        q = np.array(poly, float); q = np.stack([q[:, 0] * K, C * S - q[:, 1] * K], 1); lo = np.maximum(np.floor(q.min(0)).astype(int) - 2, 0); hi = np.minimum(np.ceil(q.max(0)).astype(int) + 3, C * S)
        if (hi - lo).min() < 1: return
        m = np.zeros((hi[1] - lo[1], hi[0] - lo[0]), np.uint8); cv2.fillPoly(m, [np.round((q - lo) * 16).astype(np.int32)], 255, cv2.LINE_AA, 4); m = (m / 255.)[..., None]; sl = np.s_[lo[1]:hi[1], lo[0]:hi[0]]
        s.c[sl] = s.c[sl] * (1 - m) + np.float32(col) * m; s.a[sl] = np.maximum(s.a[sl], m[..., 0])
    def ribbon(s, pts, w, col, shade=.22):
        """a stalk or a leaf: a line and how wide it is along it; darker on its right half"""
        p = np.array(pts, float); d = np.gradient(p, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-9; n = np.stack([-d[:, 1], d[:, 0]], 1); w = np.broadcast_to(w, len(p))[:, None] / 2; l, r = p + n * w, p - n * w; col = np.float32(col)
        s.fill(np.vstack([l, r[::-1]]), col); right = np.where(n[:, :1] < 0, l, r); s.fill(np.vstack([p, right[::-1]]), col * (1 - shade))
    def done(s, name, x, y, sheet):
        a = cv2.resize(s.a, (C, C), interpolation=cv2.INTER_AREA); c = cv2.resize(s.c * s.a[..., None], (C, C), interpolation=cv2.INTER_AREA) / np.maximum(a, 1e-3)[..., None]
        w = (a > .15).astype(np.float32); f, g = np.zeros_like(c), np.zeros_like(a)                     # clear pixels take the colour of what is near, or it would have a dark edge from afar
        for k in (2, 6, 20, 90): b = cv2.GaussianBlur(w, (0, 0), k); q = cv2.GaussianBlur(c * w[..., None], (0, 0), k); t = np.clip(b * 400, 0, 1) * (1 - g); f += q / np.maximum(b, 1e-5)[..., None] * t[..., None]; g += t
        c = np.where(w[..., None] > 0, c, f); a[:3] = a[:, :1] = a[:, -1:] = 0; sheet[y:y + C, x:x + C] = np.dstack([c, a * 255])
def curve(x, y, lean, bend, h, n=12): t = np.linspace(0, 1, n); return np.stack([x + lean * t + bend * t ** 2.2, y + h * t], 1)
vary = lambda col, k=.09: np.float32(col) * R.uniform(1 - k, 1 + k) * R.uniform(.97, 1.03, 3)
def leaf(c, p, side, long, droop, w, col):
    t = np.linspace(0, 1, 11); q = np.stack([p[0] + side * long * (t * .55 + .2 * t ** 2), p[1] + long * (.95 * t - droop * t ** 2.4)], 1); c.ribbon(q, w * np.sin(np.pi * np.clip(t * .93 + .07, 0, 1)) ** .6 * (1 - t * .5) + .01, col)
def wheat_ear(c, p, a, col, long=1.08, w=.3, beard=.1):
    """a: which way it points (radians from upright); grains in two rows and one between"""
    u = np.array([np.sin(a), np.cos(a)]); v = np.array([u[1], -u[0]]); n = 9
    for i in range(n):
        t = i / (n - 1); q = p + u * long * t; k = w * (1 - .55 * abs(t - .4) ** 1.5 * 1.6)
        for s in (-1, 1): m = q + v * s * k * .28; d = u * .155 + v * s * .075; e = v * s * .072 * k / w * 1.1 - u * .0; c.fill([m - d * .75, m + e, m + d * 1.15, m - e * .6], vary(col, .07) * (1.06 if s * v[0] < 0 else .84)); c.ribbon([m + d, m + d * (1 + beard * 6)], .022, np.float32(col) * 1.05)
        c.fill([q - u * .12, q + v * .058, q + u * .15, q - v * .058], vary(col, .06) * 1.08)
def barley_ear(c, p, a, col, side, long=1.0):
    u = np.array([np.sin(a), np.cos(a)]); v = np.array([u[1], -u[0]])
    for i in range(10):
        t = i / 9; q = p + u * long * t; k = .15 * (1 - .5 * t)
        for s in (-1, 1): m = q + v * s * k * .6; d = u * .17 + v * s * .05; e = v * s * .07; L = 1.55 - .9 * t; f = R.uniform(-.03, .03); c.ribbon([m + d * .8, m + d + (u + v * (s * .045 + f)) * L * .55, m + d + (u + v * (s * .075 + f)) * L - np.array([0, .08])], [.03, .024, .012], np.float32(col) * R.uniform(.98, 1.16)); c.fill([m - d * .7, m + e, m + d, m - e * .6], vary(col, .06) * (1.05 if s * v[0] < 0 else .84))
def stand(kind, stage):
    """a clump from the side; the back ones first, and darker"""
    c = Cell(); w = kind == 'wheat'; H = dict(leaf=7.4 if w else 6.2, green=9.9 if w else 8.0, ripe=9.9 if w else 7.9)[stage]; n = 74 if stage != 'leaf' else 40; straw = dict(leaf=(92, 126, 52), green=(118, 142, 70) if w else (132, 152, 78), ripe=(198, 168, 108) if w else (212, 184, 122))[stage]; green = dict(leaf=(112, 148, 66), green=(98, 128, 58), ripe=(172, 148, 100))[stage]; ear = dict(leaf=None, green=(136, 152, 80) if w else (152, 164, 92), ripe=(204, 164, 102) if w else (220, 190, 124))[stage]
    for i in range(n):
        d = i / n; dark = .58 + .42 * d ** .7; h = H * R.uniform(.82, 1.05) * (.93 + .07 * (1 - d)); x = R.uniform(.5, E - .5); lean = R.normal(0, .35) + (6 - x) * .03
        if stage == 'leaf':
            for k in range(R.integers(3, 6)): s = R.choice([-1, 1]); leaf(c, (x + R.normal(0, .15), 0), s * R.uniform(.25, .9), h * R.uniform(.6, 1.0), R.uniform(.1, .45), .30, vary(green) * dark * R.uniform(.85, 1.15))
            continue
        bend = R.normal(0, .35); p = curve(x, 0, lean, bend, h); c.ribbon(p, np.linspace(.115, .075, len(p)), vary(straw) * dark)
        for y in (.33, .6): q = p[int(y * 11)]; c.ribbon([q - [0, .06], q + [0, .06]], .15, np.float32(straw) * dark * .72)
        for y in np.r_[R.uniform(.12, .4), R.uniform(.38, .62), R.uniform(.62, .8)][0 if stage == 'green' else 1:]:
            if stage == 'ripe' and R.random() < .35: continue
            leaf(c, p[int(y * 11)], R.choice([-1, 1]), R.uniform(1.6, 2.8) * (1 if stage == 'green' else .8), R.uniform(.5, .9) if stage == 'green' else R.uniform(.95, 1.5), .2 if stage == 'green' else .14, vary(green) * dark)
        a = np.arctan2(p[-1, 0] - p[-2, 0], p[-1, 1] - p[-2, 1])
        if w: wheat_ear(c, p[-1], a + R.normal(0, .14) + (np.sign(bend) * R.uniform(.1, .55) if stage == 'ripe' else 0), np.float32(ear) * dark)
        else:
            s = R.choice([-1, 1]); a = a + s * (R.uniform(1.7, 2.75) if stage == 'ripe' else R.uniform(.15, .8)); u = p[-1]; k = np.linspace(0, 1, 7)[:, None]; neck = u + np.array([[np.sin(t * a) * t * .55, np.cos(t * a * .8) * t * .5] for t in np.linspace(0, 1, 7)]); c.ribbon(neck, .08, np.float32(straw) * dark); barley_ear(c, neck[-1], a, np.float32(ear) * dark, s)
    return c
def above(kind, stage):
    """the heads from above: some point up at you, most lean over downwind; between them it is dark, and lower down there are leaves"""
    c = Cell(); w = kind == 'wheat'; ripe = stage == 'ripe'; ear = ((204, 164, 102) if w else (220, 190, 124)) if ripe else ((136, 152, 80) if w else (152, 164, 92)); low = (176, 144, 88) if ripe else (94, 122, 54); n = 420; nz = cv2.GaussianBlur(R.normal(size=(64, 64)).astype(np.float32), (0, 0), 3.); nz /= nz.std(); inside = lambda q: np.hypot(*(np.array(q) / E * 2 - 1)) + .13 * nz[int(np.clip(q[1] / E * 64, 0, 63)), int(np.clip(q[0] / E * 64, 0, 63))] < .8
    for i in range(620):
        x, y = R.uniform(.5, E - .5, 2)
        if not inside((x, y)): continue
        a = R.uniform(0, 6.28); l = R.uniform(.8, 2.); u = np.array([np.sin(a), np.cos(a)]); c.ribbon([(x, y), np.array([x, y]) + u * l * .5 + R.normal(0, .08, 2), np.array([x, y]) + u * l], [.08, .15, .02], vary(low, .14) * R.uniform(.45, .8))
    for i in range(n):
        d = i / n; p = R.uniform(.9, E - .9, 2); a = R.normal(1.3, .8); col = np.float32(ear) * (.62 + .4 * d)
        if not inside(p): continue
        if w: wheat_ear(c, p, a, col, 1.08 * R.uniform(.6, 1.), .31)
        else: barley_ear(c, p, a, col, 1)
    return c
def stubble(kind):
    c = Cell(); col = (196, 168, 110) if kind == 'wheat' else (208, 184, 130)
    for i in range(95): d = i / 95; x = R.uniform(.2, E - .2); h = R.uniform(1.1, 2.1); c.ribbon([(x, 0), (x + R.normal(0, .12), h)], .14, vary(col, .14) * (.7 + .3 * d)); R.random() < .3 and leaf(c, (x, h * .5), R.choice([-1, 1]), R.uniform(.5, 1.), 1.1, .12, vary(col) * .8)
    return c
if __name__ == '__main__':
    sheet = np.zeros((2048, 2048, 4), np.float32)
    for j, k in enumerate(('wheat', 'barley')):
        for i, s in enumerate(('leaf', 'green', 'ripe')): stand(k, s).done(k + s, i * C, j * C, sheet)
        stubble(k).done(k, 3 * C, j * C, sheet); above(k, 'green').done('', 2 * j * C, 2 * C, sheet); above(k, 'ripe').done('', (2 * j + 1) * C, 2 * C, sheet)
    Image.fromarray(sheet.clip(0, 255).round().astype(np.uint8), 'RGBA').save(ART_TEX + 'crops.png'); o = Image.new('RGBA', (2048, 1536), (112, 92, 66, 255)); o.alpha_composite(Image.open(ART_TEX + 'crops.png').crop((0, 0, 2048, 1536))); o.convert('RGB').save(ART_OUT + 'crops_flat.png')
