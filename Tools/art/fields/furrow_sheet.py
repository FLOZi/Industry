"""Rows of furrows as the engine's decal shader draws them: laid over each other, tinted, and lit by way of the normal map. out/furrow_sheet.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, cv2
from PIL import Image
EDGE, WIDE, WRAP, SPARE, LONG, EPS = 1, 16, 64, 4, 384, 3e-3
SUN, AMBIENT, DIFFUSE = np.array((.42, .72, .55)) / np.linalg.norm((.42, .72, .55)), np.array((.48, .49, .53)), np.array((.86, .82, .74))
def load(n): f = ART_TEX + n; return np.asarray(Image.open(f if os.path.exists(f) else GAME_TEX + n)).astype(np.float32)
def ground(w, h, k, rows, angle=0., grass=(84, 98, 52)):
    """w x h elmos at k pixels each. rows: (picture, tint, alpha, where it changes, picture, tint, alpha) from the back, and the last three are of the part past there"""
    X, Z = np.meshgrid((np.arange(w * k) + .5) / k - w / 2, (np.arange(h * k) + .5) / k - h / 2); ca, sa = np.cos(angle), np.sin(angle); u, v = X * ca + Z * sa, Z * ca - X * sa; r = np.random.default_rng(1); g = cv2.resize(r.normal(size=(h * 2, w * 2)).astype(np.float32), (w * k, h * k), interpolation=cv2.INTER_CUBIC)[..., None]
    o = np.float32(grass) * (1 + .12 * g); o = o * (AMBIENT + DIFFUSE * SUN[1])
    for i, (p0, t0, a0, change, p1, t1, a1) in enumerate(rows):
        top = (i - len(rows) / 2) * WIDE - EDGE; y = (v - top) / (WIDE + 2 * EDGE)
        for p, t, a, where in ((p0, t0, a0, u < change), (p1, t1, a1, u >= change)):
            if p is None: continue
            C, N = load(p + '.png'), load(p + '_normal.png'); H_, W_ = C.shape[:2]; mx = np.float32((SPARE + (u + 1000 + i * 37) % WRAP) / (LONG + 2 * SPARE) * W_ - .5); my = np.float32(y * H_ - .5); c, n = (cv2.remap(q, mx, my, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE) for q in (C, N)); ss = lambda q: np.clip(q / EPS, 0, 1) ** 2 * (3 - 2 * np.clip(q / EPS, 0, 1))
            n = n[..., :3] / 127.5 - 1; T, B = np.array((ca, 0, sa)), np.array((sa, 0, -ca)); world = n[..., :1] * T + n[..., 1:2] * B + n[..., 2:] * np.array((0, 1, 0)); L = np.clip((world / np.linalg.norm(world, axis=2, keepdims=True)) @ SUN, 0, None)[..., None]
            A = (c[..., 3] / 255 * a * ss(y) * ss(1 - y) * where * (y > 0) * (y < 1))[..., None]; o = o * (1 - A) + A * np.clip(c[..., :3] * 2 * np.array(t), 0, 255) * (AMBIENT + DIFFUSE * L)
    return o.clip(0, 255).astype(np.uint8)
def tilt(im, W, H, at=(.5, .62), far=.38, zoom=1.):
    """seen from in front, and above"""
    h, w = im.shape[:2]; src = np.float32([(0, 0), (w, 0), (w, h), (0, h)]); m = W / 2; half = W * .5 * zoom; dst = np.float32([(m - half * far * 2, 0), (m + half * far * 2, 0), (m + half * 2.1, H), (m - half * 2.1, H)]); return cv2.warpPerspective(im, cv2.getPerspectiveTransform(src, dst), (W, H), flags=cv2.INTER_AREA)
if __name__ == '__main__':
    even = (.5, .5, .5); S, T = ('furrow', even, 1.), ('stubble', even, 1.); o = Image.new('RGB', (1900, 1960)); put = lambda a, x, y: o.paste(Image.fromarray(a), (x, y))
    put(ground(38, 26, 25, [(*S, 99, *S)] * 2), 0, 0); put(ground(38, 26, 25, [(*T, 99, *T)] * 2), 950, 0)
    put(tilt(ground(190, 190, 10, [(*S, 6 * i - 20, *T) for i in range(9)], .35), 1900, 650), 0, 650); put(ground(190, 66, 10, [(*T, -99, *S), (*T, 10, *S), (*T, 30, *S)], -.06), 0, 1300)
    o.save(ART_OUT + 'furrow_sheet.png')
