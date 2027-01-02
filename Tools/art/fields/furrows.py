"""The furrows: furrow.png, ploughed and harrowed soil, and stubble.png, what is left where the corn was cut, and for each a _normal.png, which the engine finds
by its name and lights by the sun. python3 Tools/art/fields/furrows.py

A row is 16 elmos wide and its picture 18: an elmo of the next row is on each side, fading out at the last. Rows are drawn that much too wide and lie over each
other, because the engine fades every decal to nothing at its very edge, and where two only met the grass showed between them. The pattern repeats every 64 elmos,
and is there six times over (repeats.py says why). gfx_fields.lua has these numbers too: WIDE, EDGE, WRAP, LONG and SPARE."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, cv2
from PIL import Image
PX, S, WRAP, WIDE, EDGE, SPARE, TIMES = 10, 3, 64, 16, 1, 4, 6; K = PX * S; W, H = WRAP * K, WIDE * K; R = np.random.default_rng(1853); V = np.float32
RIDGES = 6                                                                      # slices of the plough in a row, and two drills of corn on each
def noise(cell, seed, stretch=1.):
    """smooth, about -1 to 1, and it repeats both ways. cell: elmos"""
    r = np.random.default_rng(seed); nx, ny = max(round(WRAP / (cell * stretch)), 2), max(round(WIDE / cell), 2); g = np.pad(r.normal(size=(ny, nx)).astype(V), 3, mode='wrap'); big = cv2.resize(g, ((nx + 6) * 24, (ny + 6) * 24), interpolation=cv2.INTER_CUBIC)[72:-72, 72:-72]; return cv2.resize(big, (W, H), interpolation=cv2.INTER_LINEAR if nx * 24 < W else cv2.INTER_AREA) / 1.1
def stamp(A, x, y, a, how):
    """puts a small array on a big one that repeats. x, y: its middle"""
    h, w = a.shape[:2]; ix = (np.arange(w) + int(x) - w // 2) % W; iy = (np.arange(h) + int(y) - h // 2) % H; A[np.ix_(iy, ix)] = how(A[np.ix_(iy, ix)], a)
def ridges(x, y):
    """how the slices lie: each leans on the last. Between two rows is the open furrow that the plough leaves"""
    wander = .16 * noise(7, 5, 2.) + .05 * noise(1.6, 6); p = ((y / K + wander) / WIDE * RIDGES) % 1.; slice_ = np.where(p < .68, p / .68, (1 - p) / .32); slice_ = np.sin(slice_ * np.pi / 2) ** 1.4
    t = np.abs(((y / K + .5 * wander) / WIDE) % 1. - .5) * 2; return .62 * slice_ + .30 * (1 - t ** 3) - .30 * np.exp(-((1 - t) / .055) ** 2)
def clods(Hh, n, lo, hi, tall, where=None):
    lump = np.zeros((H, W), V)                                                   # how much of a clod is here, for its colour
    for _ in range(n):
        x, y, r = R.uniform(0, W), R.uniform(0, H), R.uniform(lo, hi) * K / 2
        if where is not None and R.random() > where[int(y), int(x)]: continue
        m = int(r * 1.7) + 2; Y, X = np.mgrid[-m:m + 1, -m:m + 1]; a = np.arctan2(Y, X); f = R.uniform(0, 6.3, 3); q = R.uniform(.65, 1.); b = R.uniform(0, 3.2); u, v = X * np.cos(b) + Y * np.sin(b), (Y * np.cos(b) - X * np.sin(b)) / q
        d = np.hypot(u, v) / (r * (1 + .13 * np.sin(2 * a + f[0]) + .09 * np.sin(3 * a + f[1]) + .06 * np.sin(5 * a + f[2]))); dome = np.clip(1 - d ** 3.2, 0, 1) ** .7 * (1 + .22 * (u * np.cos(f[0]) + v * np.sin(f[0])) / max(r, 1))
        stamp(Hh, x, y, V(dome * r / K * tall), lambda A, B: A + B * (B > 0)); stamp(lump, x, y, V(np.clip(dome, 0, 1) * R.uniform(.5, 1.)), np.maximum)
    return lump
def light(Hh, r):
    """how open to the sky it is: dark in the hollows, pale on what stands out"""
    f = lambda s: cv2.GaussianBlur(np.pad(Hh, 60, mode='wrap'), (0, 0), s)[60:-60, 60:-60]; return np.clip((Hh - f(r * K)) * 1.6, -1, 1)
def normals(Hh, strong=1.):
    """of a height in elmos. Green is up in the picture"""
    P = cv2.GaussianBlur(np.pad(Hh, 20, mode='wrap'), (0, 0), S * .5); dx = (np.roll(P, -1, 1) - np.roll(P, 1, 1)) * K / 2 * strong; dy = (np.roll(P, -1, 0) - np.roll(P, 1, 0)) * K / 2 * strong; n = np.dstack([-dx, dy, np.ones_like(P)])[20:-20, 20:-20]; return n / np.linalg.norm(n, axis=2, keepdims=True)
def tile(a): return cv2.resize(V(a), (WRAP * PX, WIDE * PX), interpolation=cv2.INTER_AREA)
def whole(a, alpha):
    """the picture of a row, from one length of the pattern"""
    e, s = EDGE * PX, SPARE * PX; a = np.concatenate([a[-e:], a, a[:e]], 0); a = np.concatenate([a[:, -s:]] + [a] * TIMES + [a[:, :s]], 1); n = a.shape[1]; h = a.shape[0]
    if alpha is None: return Image.fromarray(np.dstack([a, np.zeros((h, n))]).round().clip(0, 255).astype(np.uint8), 'RGBA')
    ragged = tile(.22 * noise(.8, 31))[:1].repeat(1, 0)[0]; low = tile(.22 * noise(.8, 32))[0]; long = lambda r: np.concatenate([r[-s:]] + [r] * TIMES + [r[:s]]); y = (np.arange(h) + .5)[:, None] / PX; out = np.maximum(EDGE - y - long(ragged)[None], y - EDGE - WIDE - long(low)[None]); A = np.clip((.88 - out) / .33, 0, 1); A[[0, -1]] = 0
    return Image.fromarray(np.dstack([a, A * 255]).round().clip(0, 255).astype(np.uint8), 'RGBA')
Y, X = np.mgrid[0:H, 0:W].astype(V)
def soil():
    Hh = V(ridges(X, Y)); low = np.clip(1.15 - Hh, .25, 1.); big = clods(Hh, 520, .55, 1.25, .5, low); mid = clods(Hh, 3000, .24, .6, .62); clods(Hh, 9000, .10, .24, .55); Hh += .035 * noise(.16, 9) + .05 * noise(.5, 10); l = light(Hh, .5); wide = light(Hh, 2.2)
    dry = np.clip(.5 + .55 * wide + .25 * noise(3.5, 11) + .22 * l, 0, 1)[..., None]; c = V((66, 49, 34)) * (1 - dry) + V((143, 113, 80)) * dry                     # damp in the bottoms, dry on top
    c *= (1 + .30 * l + .05 * noise(.2, 12) + .06 * noise(1.1, 13))[..., None]; t = np.clip(big + .5 * mid, 0, 1)[..., None] * .16; c = c * (1 - t) + V((150, 122, 90)) * t
    for _ in range(150):                                                         # stones: there is always grit in it
        x, y, r = R.uniform(0, W), R.uniform(0, H), R.uniform(.07, .19) * K; m = int(r * 1.6) + 2; yy, xx = np.mgrid[-m:m + 1, -m:m + 1]; b = R.uniform(0, 3.1); u, v = xx * np.cos(b) + yy * np.sin(b), (yy * np.cos(b) - xx * np.sin(b)) / R.uniform(.5, .9); d = np.hypot(u, v) / r; a = np.clip((1.1 - d) * 4, 0, 1)
        col = V([(158, 148, 126), (132, 124, 108), (170, 158, 130)][R.integers(3)]) * R.uniform(.8, 1.05); stamp(c, x, y, np.dstack([V(a), V(1 - .35 * (v / r))]), lambda A, B: A * (1 - B[..., :1]) + col * B[..., 1:] * B[..., :1]); stamp(Hh, x, y, V(np.clip(1 - d * d, 0, 1) * r / K * .8), lambda A, B: A + B)
    return c * V((.75, .755, .765)), Hh
def strokes(c, Hh, lines):
    """lines: (x, y, angle, length, width, colour, how high), elmos. Each has a shadow beside it"""
    big = 90; C = np.pad(c, ((big, big), (big, big), (0, 0)), mode='wrap'); Q = np.pad(Hh, big, mode='wrap').copy()
    for x, y, a, l, w, col, up in lines:
        dx, dy = np.cos(a) * l * K / 2, np.sin(a) * l * K / 2
        for ox in (-W, 0, W):
            for oy in (-H, 0, H):
                px, py = x * K + ox + big, y * K + oy + big
                if not (-big < px < W + 3 * big and -big < py < H + 3 * big): continue
                p, q = ((int((px - dx) * 16), int((py - dy) * 16)), (int((px + dx) * 16), int((py + dy) * 16))); sh = int(.07 * K * 16); t = max(round(w * K), 1)
                cv2.line(C, (p[0] + sh, p[1] + sh), (q[0] + sh, q[1] + sh), tuple(float(v) for v in col * .36), t, cv2.LINE_AA, 4); cv2.line(C, p, q, tuple(float(v) for v in col), t, cv2.LINE_AA, 4); cv2.line(Q, p, q, float(Q[min(max(int(py), 0), Q.shape[0] - 1), min(max(int(px), 0), Q.shape[1] - 1)] + up), t, cv2.LINE_AA, 4)
    return C[big:-big, big:-big], Q[big:-big, big:-big]
STRAW = [V(k) for k in ((206, 178, 118), (188, 160, 104), (222, 198, 142), (168, 142, 94), (196, 174, 128))]
def stubble(c, Hh):
    Hh = cv2.GaussianBlur(np.pad(Hh, 40, mode='wrap'), (0, 0), .12 * K)[40:-40, 40:-40] * .62; c = cv2.GaussianBlur(np.pad(c, ((40, 40), (40, 40), (0, 0)), mode='wrap'), (0, 0), .07 * K)[40:-40, 40:-40] * 1.32 + 7        # a summer's rain has settled it
    bits = lambda: STRAW[R.integers(5)] * R.uniform(.78, 1.06); L = []; thin = noise(4, 21); green = noise(3.2, 22) + .5 * noise(1.1, 23)
    at = lambda f, x, y: f[int(y * K) % H, int(x * K) % W]
    for _ in range(900): x, y = R.uniform(0, WRAP), R.uniform(0, WIDE); L.append((x, y, R.uniform(0, 3.14), R.uniform(.3, 1.1), .045, bits() * .78, .03))                                                             # chaff and broken straw, trodden in
    for k in range(2 * RIDGES):                                                  # what stands: in the drills it was sown in, seven inches apart
        y0 = (k + .5) * WIDE / (2 * RIDGES); x = 0.
        while x < WRAP:
            x += R.uniform(.16, .46) * (2.2 if at(thin, x, y0) > 1. else 1.); y = y0 + R.normal(0, .09) + .10 * np.sin(x / WRAP * 6.283 * 3 + k)
            for _ in range(R.integers(3, 7)): a = R.uniform(0, 6.28); l = R.uniform(.16, .42); ox, oy = R.normal(0, .07, 2); L.append((x + ox + np.cos(a) * l / 2, y + oy + np.sin(a) * l / 2, a, l, .07, bits(), .14))
    for _ in range(520): L.append((R.uniform(0, WRAP), R.uniform(0, WIDE), R.normal(0, .7), R.uniform(.8, 2.6), .06, bits(), .07))                                                                                       # and what the rake left
    for _ in range(5200):                                                        # weeds and grass that were under the corn
        x, y = R.uniform(0, WRAP), R.uniform(0, WIDE); g = at(green, x, y)
        if g > .75 or R.random() < .035: L.append((x, y, R.uniform(0, 6.28), R.uniform(.2, .6), .055, V([(92, 112, 48), (112, 126, 58), (78, 98, 44)][R.integers(3)]) * R.uniform(.85, 1.15), .09))
    return strokes(c, Hh, L)
if __name__ == '__main__':
    c, Hh = soil(); s, Sh = stubble(c, Hh)
    for name, c_, h, strong in (('furrow', c, Hh, .62), ('stubble', s, Sh, .5)):
        t = tile(c_); print(name, 'mean', t.mean((0, 1)).round(1)); whole(t, True).save(ART_TEX + name + '.png'); n = tile(normals(h, strong)); n /= np.linalg.norm(n, axis=2, keepdims=True); whole((n + 1) * 127.5, None).save(ART_TEX + name + '_normal.png')
