"""Ground plates for the woodman's shelter (9 x 5 squares) and the saw pit (7 x 5): trodden earth, bark, chips and sawdust.
Top of the picture is the back (-z). 12 pixels an elmo, painted at twice that."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, cv2
from PIL import Image
OUT, K = 12, 24
def smooth(x, a, b): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def plate(name, sx, sz, seed, ground, shade, litter, dust, ruts, tint=(202, 170, 118), chips=((206, 172, 120), (188, 152, 104), (170, 136, 92)), twigs=5200):
    """ground, shade: boxes (x0, z0, x1, z1) that are trodden bare, and that darken what is by them. litter, dust: (x, z, how far)"""
    rng = np.random.default_rng(seed); LX, LZ = sx * 16, sz * 16; W, H = LX * K, LZ * K; Z, X = np.mgrid[0:H, 0:W].astype(np.float32); X = (X + .5) / K - LX / 2; Z = (Z + .5) / K - LZ / 2
    def n(s):
        q = max(1, int(s * K / 5)); h, w = H // q + 2, W // q + 2; a = cv2.GaussianBlur(rng.normal(size=(h, w)).astype(np.float32), (0, 0), max(s * K / q, .01)); a = (a - a.mean()) / a.std(); return cv2.resize(a, (W, H), interpolation=cv2.INTER_CUBIC) if q > 1 else a[:H, :W]
    far = lambda b: np.hypot(np.maximum(np.maximum(b[0] - X, X - b[2]), 0), np.maximum(np.maximum(b[1] - Z, Z - b[3]), 0)); clod, crumb, fine = n(1.1), n(.32), n(.1)
    lit = lambda h, k: np.clip(1 + k * K * (.8 * cv2.Sobel(h, cv2.CV_32F, 0, 1) + .45 * cv2.Sobel(h, cv2.CV_32F, 1, 0)) / 8, .45, 1.6)
    col = np.float32([98, 83, 63]) * (1 + .08 * n(4) + .05 * clod + .05 * crumb + .05 * fine)[..., None]; rut = np.zeros((H, W), np.float32)
    for x0, z0, x1, z1 in ruts:                                                      # where the timber carriage goes
        d = np.array([x1 - x0, z1 - z0], float); L = np.hypot(*d); d /= L; a = (X - x0) * -d[1] + (Z - z0) * d[0] + .5 * n(9)
        for s in (-3.6, 3.6): rut += np.exp(-((a - s) / .75) ** 2)
    col *= lit(.5 * clod + .32 * crumb + .1 * fine - 1.1 * rut, .055)[..., None] * (1 - .16 * np.clip(rut, 0, 1))[..., None]
    def bits(many, where, size, pal, thin):                                          # chips, bark and twigs, each with its shadow
        nonlocal col
        for _ in range(many):
            x, z, r = where[rng.integers(len(where))]; p = np.array([x, z]) + rng.normal(0, r, 2) * (1.5, 1.); l = size * rng.uniform(.5, 1.4); w = l * thin * rng.uniform(.6, 1.4); a = rng.uniform(0, np.pi); u, v = np.array([np.cos(a), np.sin(a)]) * l / 2, np.array([-np.sin(a), np.cos(a)]) * w / 2
            q = (np.array([p - u - v, p + u - v * rng.uniform(.3, 1), p + u + v, p - u + v * rng.uniform(.3, 1)]) + [LX / 2, LZ / 2]) * K; lo = np.maximum(np.floor(q.min(0)).astype(int) - 6, 0); hi = np.minimum(np.ceil(q.max(0)).astype(int) + 9, [W, H])
            if (hi - lo).min() < 3: continue
            m = np.zeros((hi[1] - lo[1], hi[0] - lo[0]), np.uint8); cv2.fillPoly(m, [np.round((q - lo) * 16).astype(np.int32)], 255, cv2.LINE_AA, 4); m = m / 255.; s = np.s_[lo[1]:hi[1], lo[0]:hi[0]]; sh = np.roll(cv2.GaussianBlur(m, (0, 0), 2), (3, 2), (0, 1)); col[s] = col[s] * (1 - .45 * sh * (1 - m))[..., None] * (1 - m[..., None]) + np.float32(pal[rng.integers(len(pal))]) * rng.uniform(.8, 1.12) * m[..., None]
    bits(twigs, litter, .8, [(86, 68, 50), (104, 84, 62), (72, 58, 44), (120, 96, 70)], .45); bits(3400, litter, .55, chips, .5)
    for x, z, r in dust: k = np.clip(1.15 - np.hypot((X - x) / 1.5, Z - z) / r + .22 * n(1.6) + .12 * crumb, 0, 1) * .9; col = col * (1 - k[..., None]) + np.float32(tint) * (1 + .07 * crumb + .06 * fine)[..., None] * k[..., None]
    ao = np.ones((H, W), np.float32)
    for b in shade: ao = np.minimum(ao, .62 + .38 * (1 - np.exp(-far(b) / 5.)))
    col *= cv2.GaussianBlur(ao, (0, 0), 1.2 * K)[..., None]; dist = np.min([far(b) for b in ground], 0); fr = 2.4 * n(4) + 1.5 * n(1.2) + .8 * n(.4) + .45 * n(.14); edge = np.minimum(LX / 2 - abs(X), LZ / 2 - abs(Z)); a = .96 * smooth(-(dist + fr), -7.5, -1.5) * smooth(edge + .7 * n(1), .8, 4.5)
    blades, ba = np.zeros((H, W, 3), np.uint8), np.zeros((H, W), np.uint8)
    for _ in range(9000):                                                            # grass, where the earth gives out
        x, z = rng.uniform(-LX / 2 + 2, LX / 2 - 2), rng.uniform(-LZ / 2 + 2, LZ / 2 - 2); i = (int((z + LZ / 2) * K), int((x + LX / 2) * K))
        if rng.random() > .8 * np.exp(-((a[i] - .45) / .3) ** 2) * (edge[i] > 2.5) * (a[i] > .05) + .012: continue
        b = np.array([90, 103, 48.]) * rng.uniform(.82, 1.12) + rng.normal(0, 3, 3)
        for _ in range(rng.integers(5, 13)):
            t = rng.uniform(0, 6.28); l = rng.uniform(.4, 1.2); p = np.array([x, z]) + rng.normal(0, .3, 2); e = p + l * np.array([np.cos(t), np.sin(t) * .9 - .25]); q = np.round((np.array([p, (p + e) / 2 + rng.normal(0, .1, 2), e]) + [LX / 2, LZ / 2]) * K * 16).astype(np.int32); w = int(rng.integers(2, 5)); cv2.polylines(blades, [q], False, tuple(int(v) for v in np.clip(b * rng.uniform(.62, 1.35), 0, 255)), w, cv2.LINE_AA, 4); cv2.polylines(ba, [q], False, 255, w, cv2.LINE_AA, 4)
    g = (ba / 255.)[..., None].astype(np.float32); col = col * (1 - g) + blades.astype(np.float32); a = np.maximum(a, g[..., 0] * .95 * smooth(edge, .6, 2.5)); im = cv2.resize(np.dstack([col * a[..., None], a]).astype(np.float32), (LX * OUT, LZ * OUT), interpolation=cv2.INTER_AREA)
    al = im[..., 3]; c = im[..., :3] / np.maximum(al, 1e-3)[..., None]; w = (al > .02).astype(np.float32); d = cv2.GaussianBlur(w, (0, 0), 12)[..., None]; f = cv2.GaussianBlur(c * w[..., None], (0, 0), 12) / np.maximum(d, 1e-4); c = np.where(w[..., None] > 0, c, np.where(d < 1e-3, (92, 84, 62), f)); al[0] = al[-1] = 0; al[:, 0] = al[:, -1] = 0       # what clear pixels bleed
    Image.fromarray(np.dstack([c, al * 255]).round().clip(0, 255).astype(np.uint8), 'RGBA').save(ART_TEX + name + '_plate.png')
if __name__ == '__main__':
    plate('woodmans_shelter', 9, 5, 1855, [(-62, -30, 62, 8), (-26, 8, 46, 31), (-46, 8, -30, 20), (40, 8, 64, 28)], [(-62, -30, -31, 8), (-62, -31, 62, -27), (-20, 16, 38, 29), (42, 15.5, 63, 25.5)], [(-7, 3, 7), (28, -5, 9), (0, 14, 10), (40, 22, 9)], [(46, -5, 5)], [(-6, 12, 60, 12)])
    plate('saw_pit', 7, 5, 1856, [(-46, -20, -2, 24), (-18, -10, 47, 20), (-12, 20, 43, 31), (-6, -27, 36, -10)], [(-46, -20, -40, 24), (-46, -21, -4, -16), (-19, -3, 47, 15), (1, -26, 36, -16)], [(20, 24, 9), (0, 20, 8), (30, 18, 8)], [(27, 4, 11), (31, -7, 8), (20, 18, 7), (2, 17, 6)], [])
    plate('log_stack', 5, 3, 1857, [(-28, -13, 28, 16)], [(-26, -11, 26, 12)], [(-13, 15, 6), (14, 15, 6), (0, -12, 6)], [], [])
    plate('drying_shed', 7, 5, 1858, [(-44, -25, 44, 29)], [(-43, 3, 43, 21), (-43, -21, 43, -3)], [(0, 26, 12), (-38, 0, 8), (38, 4, 8)], [], [(-54, 33, 54, 34)])
    plate('wood_store', 5, 3, 1861, [(-30, -13, 30, 16)], [(-30, -14, 30, 3)], [(0, 8, 10), (22, 11, 5), (-17, 10, 7)], [(22, 11, 3)], [])
