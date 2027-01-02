"""The footpath and the road as the game lays them (pieces along a curve, and round ends), with folk and carts: out/roads_sheet.png"""
import os, sys; HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [os.path.join(HERE, p) for p in ('../quarry', '../bricks', '../carried', '../folk', '../artlib')]
import importlib.util as iu
s = iu.spec_from_file_location('quarry_sheet', os.path.join(HERE, '../quarry/sheet.py')); Q = iu.module_from_spec(s); s.loader.exec_module(Q)
from folk_sheet import *; from paths import *; from PIL import ImageDraw; import cv2
SP = 12                                                                         # pixels an elmo on the flat
def flat(w, h, roads, K=SP, seed=1, grass=(86, 96, 46), dry=(150, 128, 72)):
    """grass w x h elmos, with the roads laid on it: (kind, points, are its first and last ends joined to another)"""
    r = np.random.default_rng(seed); W, H = w * K, h * K; n = lambda s: cv2.resize(cv2.GaussianBlur(r.normal(size=(H // 4, W // 4)).astype(np.float32), (0, 0), s * K / 4), (W, H)); f = lambda a: (a / a.std())[..., None]
    q = np.clip(.5 + .3 * f(n(14)) + .2 * f(n(3)), 0, 1); img = (np.float32(grass) * (1 - q) + np.float32(dry) * q) * (1 + .09 * f(n(6)) + .09 * f(n(.5)) + .1 * r.normal(size=(H, W, 1))); Z, X = np.mgrid[0:H, 0:W].astype(np.float32); X = (X + .5) / K; Z = (Z + .5) / K
    for pic, kind, half in (('road_verge', 'road', 48), ('footpath', 'footpath', 16), ('road_stone', 'road', 32)):     # as gfx_roads.lua has it: each picture's ends first, and the oldest road last
        T, E = (cv2.cvtColor(cv2.imread(ART_TEX + pic + e + '.png', -1), cv2.COLOR_BGRA2RGBA).astype(np.float32) for e in ('', '_fade')); tk = T.shape[0] / (2 * half); mine = []
        for k, pts, j0, j1 in roads[::-1]:
            if k != kind: continue
            out = {'footpath': (36, 24), 'road_verge': (30, 54), 'road_stone': (40, 24)}[pic]; p = np.float32(pts); un = lambda v: v / np.hypot(*v); p = np.vstack(([] if j0 else [p[:1] + un(p[0] - p[1]) * out[1]]) + [p] + ([] if j1 else [p[-1:] + un(p[-1] - p[-2]) * out[1]])); d = np.diff(p, axis=0); L = np.hypot(*d.T); S = np.concatenate([[0], np.cumsum(L)]); best = np.full((H, W), 1e9, np.float32); U = np.zeros((H, W), np.float32); V = np.zeros((H, W), np.float32)
            for i in range(len(d)):
                t = d[i] / L[i]; a = (X - p[i, 0]) * t[0] + (Z - p[i, 1]) * t[1]; b = (X - p[i, 0]) * -t[1] + (Z - p[i, 1]) * t[0]; q = np.hypot(a - a.clip(0, L[i]), b); m = q < best; best[m] = q[m]; U[m] = (S[i] + a)[m]; V[m] = b[m]
            mine.append((U, V, S[-1], j0, j1, sum(out)))
        def lay(m, pic, u, v):                                                  # (each picture has 4 elmos to spare at each end)
            nonlocal img
            C = np.zeros((H, W, 4), np.float32); C[m] = pic[((v[m] + half) * tk).astype(int).clip(0, pic.shape[0] - 1), ((u[m] % 128 + 4) * tk).astype(int)]; a = C[..., 3:] / 255; img = img * (1 - a) + C[..., :3] * a
        for U, V, n, j0, j1, f in mine: lay((U >= (0 if j0 else f - 7)) & (U <= (n if j1 else n - f + 7)) & (abs(V) < half), T, U, V)
        for U, V, n, j0, j1, f in mine:
            if not j0: lay((U >= 0) & (U < f) & (abs(V) < half), E, f - U, -V)
            if not j1: lay((U <= n) & (U > n - f) & (abs(V) < half), E, U - n + f, V)
    return img.clip(0, 255).astype(np.uint8)
def curve(*c):
    """a smooth line through the points"""
    c = np.float32(c); c = np.vstack([2 * c[0] - c[1], c, 2 * c[-1] - c[-2]]); o = []
    for i in range(1, len(c) - 2):
        for t in np.linspace(0, 1, 24, endpoint=False): o.append(.5 * (2 * c[i] + (c[i + 1] - c[i - 1]) * t + (2 * c[i - 1] - 5 * c[i] + 4 * c[i + 1] - c[i + 2]) * t ** 2 + (3 * c[i] - c[i - 1] - 3 * c[i + 1] + c[i + 2]) * t ** 3))
    return np.vstack([o, c[-2]])
def ground(R, x0=0., z0=0., K=SP):
    """that ground as a thing to draw, its middle at x0, z0"""
    x, z = R.shape[1] / K / 2, R.shape[0] / K / 2; g = np.zeros((4, 8)); g[:, :3] = [(-x, .02, z), (x, .02, z), (x, .02, -z), (-x, .02, -z)]; g[:, 4] = 1; g[:, 6:] = [(.001, .999), (.999, .999), (.999, .001), (.001, .001)]; c = np.dstack([R, np.full(R.shape[:2], 255)]).astype(np.float32); flat = lambda *v: np.tile(np.float32(v), (*c.shape[:2], 1))
    return g[[[0, 1, 2], [0, 2, 3]]], (c, flat(127.5, 127.5, 255, 255), flat(0, 0, 255, 255)), x0, z0
if __name__ == '__main__':
    R = flat(320, 190, [('road', curve((-60, 130), (60, 120), (150, 80), (250, 70), (400, 110)), 1, 1), ('footpath', curve((70, 240), (95, 160), (140, 90)), 1, 1), ('footpath', curve((30, 30), (60, 45), (90, 20), (150, 30)), 0, 0), ('road', curve((232, 72), (250, 130), (248, 300)), 1, 1)]); Image.fromarray(R).resize((1920, 1140), Image.LANCZOS).save(ART_OUT + 'roads_flat.png')
    at = lambda x, z: (x - 160, z - 95); C = Q.CS; BR = ['cart_stone_1', 'cart_stone_2', 'cart_stone_3']; M, W = MEN, WOMEN
    folk = C.pushing('man', M[0], 'handcart', BR, *at(120, 104), 66, 2.) + Q.barrow(1, ['clayheap'], *at(206, 64), -82, 3.) + [person('woman', x=at(98, 168)[0], z=at(98, 168)[1], yaw=200, **W[0]), person('man', x=at(252, 128)[0], z=at(252, 128)[1], yaw=10, **M[1]), person('man', x=at(72, 36)[0], z=at(72, 36)[1], yaw=100, **M[3])]
    o = Image.new('RGB', (1920, 2000), GROUND); o.paste(draw([ground(R)] + folk, -.25, .85, 6.4, 1920, 1000, 960, 520), (0, 0)); o.paste(draw([ground(R)] + folk, -.1, .6, 15, 1120, 1000, 1120, 600 - 40), (0, 1000)); o.paste(draw([ground(R)] + folk, .3, .6, 15, 800, 1000, 1250, 50), (1120, 1000)); o.save(ART_OUT + 'roads_sheet.png')
    R = flat(260, 170, [('road', curve((-90, 60), (60, 70), (150, 60)), 1, 0), ('footpath', curve((-60, 140), (60, 145), (190, 135)), 1, 0)], seed=4); Image.fromarray(R).resize((1560, 1020), Image.LANCZOS).save(ART_OUT + 'roads_ends.png')
