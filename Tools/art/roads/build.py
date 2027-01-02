"""The ground of the footpath and the road, for LuaRules/Gadgets/gfx_roads.lua: footpath.png (trodden earth), road_verge.png (the road's bed of bare
earth, as wide as all of it, whose edges are its verge) and road_stone.png (macadam: small broken stone laid on that and rolled in by the traffic, and
no tar, which is of the next century); the round end of each, *_end.png, for where one meets another; and *_fade.png, where one peters out in the open. After a painting of a macadam road being laid (FLOZi's reference).
Along the picture is along the road, and it repeats every LONG elmos. Across it is the whole width of the layer. python3 roads/build.py"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, cv2
from PIL import Image
K, LONG, SPARE = 12, 128, 4                                                    # pixels an elmo; elmos to a length of the picture, and how much more of it there is at each end, never drawn (gfx_roads.lua says why)
PETER = {'footpath': 60, 'road_verge': 84, 'road_stone': 64}                     # elmos over which each peters out: `back` and `reach` in gfx_roads.lua
step = lambda x, a, b: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
class Ground:
    def __init__(s, long, wide, seed, end=False, tail=False):
        """end: not a length that repeats, but the last of it, round: from the middle line's end at the left to `long` beyond it. tail: with it, not round but petering out"""
        s.L, s.B, s.end, s.tail, s.round = long, wide, end, tail, end and not tail; s.W, s.H = int(long * K), int(wide * K); s.rng = np.random.default_rng(seed); y, x = np.mgrid[0:s.H, 0:s.W].astype(np.float32); s.x, s.z = (x + .5) / K - (SPARE if end else 0), (y + .5) / K - wide / 2
        s.out = np.hypot(np.maximum(s.x, 0), s.z) if s.round else np.abs(s.z)   # how far out from the middle line
    def noise(s, su, sv=None):
        """smooth noise, su elmos along and sv across, that repeats along the road"""
        sv = sv or su; P, Q = s.H + int(6 * sv * K) // 2 * 2, s.W + (int(6 * su * K) if s.end else 0); q = max(int(min(su, sv) * K / 3), 1); h, w = P // q + 1, max(Q // q, 2); f = np.fft.rfft2(s.rng.normal(size=(h, w))); fy, fx = np.fft.fftfreq(h)[:, None], np.fft.rfftfreq(w)[None]
        n = np.fft.irfft2(f * np.exp(-2 * np.pi ** 2 * ((fx * su * K / q) ** 2 + (fy * sv * K / q) ** 2)), s=(h, w)); n = ((n - n.mean()) / n.std()).astype(np.float32); n = np.hstack([n, n[:, :4]]); n = cv2.resize(n, ((w + 4) * q, h * q), interpolation=cv2.INTER_CUBIC)
        if w * q != Q: n = cv2.resize(n[:, :w * q + 1], (Q + 1, h * q), interpolation=cv2.INTER_LINEAR)
        return n[:s.H, :s.W]
    def light(s, h, k): gx = np.roll(h, -1, 1) - np.roll(h, 1, 1); gy = np.vstack([h[1:], h[-1:]]) - np.vstack([h[:1], h[:-1]]); return np.clip(1 + k * (gy * .8 + gx * .45) * K / 12, .5, 1.5)[..., None]
    def earth(s, col, pale, rut=0.):
        a, b, c = s.noise(1.3), s.noise(.35), s.noise(.11); q = np.clip(.5 + .28 * s.noise(9, 5) + .2 * s.noise(2.2), 0, 1)[..., None]; o = np.float32(col) * (1 - q) + np.float32(pale) * q
        return o * (1 + .06 * a + .05 * b + .05 * c)[..., None] * s.light(.5 * a + .3 * b + .1 * c - rut, .55)
    def bits(s, img, many, size, where, pal, alpha=None, flat=.6):
        """loose stones, each with its shadow. where(rng, n): their places (x, z)"""
        for x, z in where(s.rng, many):
            l = size * s.rng.uniform(.5, 1.5); n = s.rng.integers(5, 8); a = np.sort(s.rng.uniform(0, 2 * np.pi, n)); r = l / 2 * s.rng.uniform(.75, 1.1, n); p = np.stack([np.cos(a) * r, np.sin(a) * r * s.rng.uniform(flat, 1)], 1); t = s.rng.uniform(0, np.pi); p = p @ np.array([[np.cos(t), np.sin(t)], [-np.sin(t), np.cos(t)]]); c = np.float32(pal[s.rng.integers(len(pal))]) * s.rng.uniform(.82, 1.12)
            for dx in ((0,) if s.end else (-s.L, 0, s.L)):
                q = (p + [x + dx + (SPARE if s.end else 0), z + s.B / 2]) * K; lo, hi = np.floor(q.min(0)).astype(int) - 4, np.ceil(q.max(0)).astype(int) + 6
                if lo[0] < 0 and hi[0] < 0 or lo[0] > s.W or hi[1] < 0 or lo[1] > s.H: continue
                lo, hi = np.maximum(lo, 0), np.minimum(hi, [s.W, s.H]); 
                if (hi - lo).min() < 2: continue
                m = np.zeros((hi[1] - lo[1], hi[0] - lo[0]), np.uint8); cv2.fillPoly(m, [np.round((q - lo) * 16).astype(np.int32)], 255, cv2.LINE_AA, 4); m = m / 255.; sh = cv2.GaussianBlur(np.roll(m, (2, 1), (0, 1)), (0, 0), 1.3) * .5; e = cv2.erode(m, np.ones((3, 3))); sl = np.s_[lo[1]:hi[1], lo[0]:hi[0]]
                top = np.clip(m - np.roll(m, 1, 0), 0, 1); img[sl] = img[sl] * (1 - (sh * (1 - m))[..., None]); img[sl] = img[sl] * (1 - m[..., None]) + c * (1 + .18 * top - .16 * (1 - e))[..., None] * m[..., None]
                if alpha is not None: alpha[sl] = np.maximum(alpha[sl], m)
    def grass(s, img, alpha, many, where, long=1.5):
        """blades in tufts, over the earth and past its edge"""
        pal = [(92, 96, 46), (112, 110, 56), (134, 124, 68), (80, 84, 42), (152, 138, 84)]; lay = np.zeros((s.H, s.W, 3), np.uint8); la = np.zeros((s.H, s.W), np.uint8)
        thick = s.noise(4, 4) + .6 * s.noise(1.5)
        for x, z in where(s.rng, many):
            if thick[int((z + s.B / 2) * K) % s.H, int((x + (SPARE if s.end else 0)) * K) % s.W] < s.rng.normal(-.1, .5): continue
            lean = s.rng.uniform(0, 2 * np.pi)
            for _ in range(s.rng.integers(7, 18)):
                t = lean + s.rng.normal(0, 1.1); l = long * s.rng.uniform(.4, 1.2); x0, z0 = np.array([x, z]) + s.rng.normal(0, .35, 2); m = (x0 + np.cos(t) * l * .5 + s.rng.normal(0, .1), z0 + np.sin(t) * l * .5); e = (x0 + np.cos(t) * l, z0 + np.sin(t) * l); c = tuple(int(v) for v in np.float32(pal[s.rng.integers(5)]) * s.rng.uniform(.8, 1.15)); w = 1 if s.rng.random() < .6 else 2
                for dx in ((0,) if s.end else (-s.L, 0, s.L)):
                    P = [np.round(np.array([[a + dx + (SPARE if s.end else 0), b + s.B / 2]]) * K * 16).astype(np.int32) for a, b in ((x0, z0), m, e)]; P = np.concatenate(P)
                    if P[:, 0].max() < 0 or P[:, 0].min() > s.W * 16: continue
                    cv2.polylines(lay, [P], False, c, w, cv2.LINE_AA, 4); cv2.polylines(la, [P], False, 255, w, cv2.LINE_AA, 4)
        a = la.astype(np.float32)[..., None] / 255; sh = cv2.GaussianBlur(np.roll(a[..., 0], (2, 1), (0, 1)), (0, 0), 1.6)[..., None] * .4; c = lay / np.maximum(a, 1e-3); img[:] = img * (1 - sh); img[:] = img * (1 - a) + np.clip(c, 0, 255) * a; alpha[:] = np.maximum(alpha, a[..., 0] * .8)
    def fray(s, out, inner, outer):
        """how solid the earth is towards its edge: thinner and thinner, worn through to the grass in flecks and patches, and none at `outer`"""
        t = (out - inner) / (outer - inner) + .16 * s.noise(3.2) + .10 * s.noise(1.) ; fleck = .5 + .2 * s.noise(.45, .3) + .16 * s.noise(.16, .12); return np.clip(.5 + (fleck - t) / .55, 0, 1) * step(t, 1.25, .75) * step(out, outer, outer - 1.2)
    def thin(s):
        """of a tail: how far gone it is, 0 to 1 and over: the sides first, and in patches"""
        p = np.clip(s.x / (s.L - 2 * SPARE), 0, 1); return 1.12 * p ** .9 + .5 * p * (2 * s.out / s.B) ** 2 + np.minimum(3 * p, 1) * ((.27 * s.noise(8, 3.2) if s.B < 40 else .22 * s.noise(7, 3.5)) + .09 * s.noise(1.8, 1.2)) - .12
    def peter(s, alpha, thin):
        """what is left of it, and its start, that comes in over the band"""
        fleck = .5 + .2 * s.noise(.45, .3) + .16 * s.noise(.16, .12); p = np.clip(s.x / (s.L - 2 * SPARE), 0, 1); return alpha * np.clip(.5 + (fleck - thin) / .45, 0, 1) * step(p, 1, .88) * step(s.x + 1.1 * s.noise(1.5), .8, 5.5)
    def places(s, inner, outer):
        """places between so far and so far out from the middle line"""
        def f(r, n):
            got = []
            while len(got) < n: x, z = r.uniform(0, s.L) - (SPARE if s.end else 0), r.uniform(-s.B / 2, s.B / 2); o = np.hypot(max(x, 0), z) if s.round else abs(z); (inner <= o <= outer) and got.append((x, z))
            return got
        return f
    def save(s, name, img, alpha):
        alpha = s.peter(alpha, s.thin()) if s.tail and name != 'road_stone_fade' else alpha.copy(); alpha[0] = alpha[-1] = 0
        if s.end: alpha[:, -1] = 0
        if not s.end: img, alpha = (np.concatenate([a[:, -SPARE * K:], a, a[:, :SPARE * K]], 1) for a in (img, alpha))
        Image.fromarray(np.dstack([img.clip(0, 255), alpha.clip(0, 1) * 255]).round().astype(np.uint8), 'RGBA').save(ART_TEX + name + '.png'); print(name, s.W, s.H, img.reshape(-1, 3).mean(0).round())
GRIT = [(150, 146, 134), (164, 158, 142), (138, 134, 124), (174, 168, 152), (126, 124, 118), (158, 146, 122), (146, 148, 146)]
def footpath(g, name):
    """earth trodden hard and pale down the middle, in a hollow, softer and darker at the sides, where the grass comes in"""
    wander = (1.6 * g.noise(14, 30) if not g.round else 0) * step(g.out, 20, 0); mid = np.abs(g.z + wander) if not g.round else g.out; worn = step(mid + 1.2 * g.noise(3), 11.5, 4.)[..., None]; img = g.earth((108, 90, 64), (126, 106, 77), .5 * worn[..., 0]); img = img * (1 - worn * .75) + g.earth((142, 122, 92), (160, 140, 108)) * worn * .75
    feet = np.clip(g.noise(.9, .5) - 1.5, 0, 1)[..., None] * worn; img *= 1 - .22 * feet; al = g.fray(g.out, 9.5, 15.9)
    g.bits(img, int(g.L * g.B * .30), .32, g.places(0, 14), GRIT); g.bits(img, int(g.L * .5), .8, g.places(4, 14), GRIT); g.grass(img, al, int(g.L * 5.), g.places(10.5, 15.2)); g.grass(img, al, int(g.L * .5), g.places(7.5, 12), 1.1); g.save(name, img, al)
def verge(g, name):
    """the bed: earth cut and levelled, with its edges left bare; grass has begun to take the outside of it, and stones have got out onto it"""
    img = g.earth((106, 82, 58), (130, 104, 74)); damp = np.clip(g.noise(7, 2.5) - .3, 0, 1)[..., None] * .25; img *= 1 - damp; ditch = np.exp(-((g.out - 42.5 + .5 * g.noise(6)) / 1.5) ** 2)[..., None]; img *= 1 - .24 * ditch
    al = g.fray(g.out, 41., 47.9); g.bits(img, int(g.L * 9), .55, g.places(31, 37), GRIT); g.bits(img, int(g.L * 2.6), .6, g.places(35, 45), GRIT); g.bits(img, int(g.L * 3), .3, g.places(33, 46), [(96, 72, 50), (84, 62, 44)])
    g.grass(img, al, int(g.L * 8.), g.places(42.4, 47.)); g.grass(img, al, int(g.L * 1.1), g.places(38.5, 43.5), 1.2); g.save(name, img, al)
PALE = [(206, 206, 200), (190, 194, 196), (216, 212, 200), (178, 184, 190), (198, 192, 176), (168, 172, 176), (222, 220, 212), (186, 178, 160)]
def stone(g, name):
    """stone broken to less than two inches, as McAdam had it: pale, sharp and loose at the sides, and rolled in where the wheels go, with its own dust between"""
    still = 0 if g.end else 1; lane = np.zeros_like(g.z)
    for c in (-20.5, -8.5, 8.5, 20.5): np.maximum(lane, np.exp(-((g.z - c + .8 * still * g.noise(20, 60)) / 2.1) ** 2), out=lane)  # two carts can pass
    if g.round: lane *= step(g.x, 20, 2)
    img = g.earth((138, 132, 118), (158, 151, 136)) * .86; al = np.zeros_like(g.z); wob = lambda r, n: [(x, z) for x, z in g.places(0, 31.4)(r, n) if (np.hypot(max(x, 0), z) if g.round else abs(z)) < 30. + r.normal(0, .6)]
    thin = g.thin() if g.tail else None; every = wob
    if g.tail: wob = lambda r, n: [(x, z) for x, z in every(r, n) if thin[int(np.clip((z + g.B / 2) * K, 0, g.H - 1)), int(np.clip((x + SPARE) * K, 0, g.W - 1))] < r.normal(.62, .17)]
    g.bits(img, int(g.L * g.B * 5.), .62, wob, PALE, al, .7); g.bits(img, int(g.L * g.B * 1.2), .85, wob, PALE, al, .7)
    dust = np.clip(.10 + .62 * lane + .09 * g.noise(5, 2.5) + .08 * g.noise(.9), 0, .8)[..., None] * step(g.out, 30.5, 26)[..., None]; fines = g.earth((176, 168, 150), (194, 187, 170)); img = img * (1 - dust) + fines * dust
    few = [(x, z) for x, z in (wob if g.tail else g.places(0, 27))(g.rng, int(g.L * 9)) if abs(z) < 27]; g.bits(img, 1, .6, lambda r, n: few, PALE, None, .7)
    img *= (1 - .05 * lane - .035 * np.clip(g.noise(12, 6), -1, 2))[..., None]; g.save(name, img * np.float32([.95, .95, .93]), (np.maximum(al, step(g.out + .5 * g.noise(1.2), 30., 28.5) * (np.clip(1.6 - 2.6 * thin, 0, 1) if g.tail else 1))) * (step(g.x + 1.1 * g.noise(1.5), .8, 5.5) if g.tail else 1))
if __name__ == '__main__':
    for name, make, wide, seed in (('footpath', footpath, 32, 1), ('road_verge', verge, 96, 2), ('road_stone', stone, 64, 3)): make(Ground(LONG, wide, seed), name); make(Ground(wide / 2 + 2 * SPARE, wide, seed + 10, True), name + '_end'); make(Ground(PETER[name] + 2 * SPARE, wide, seed + 20, True, True), name + '_fade')
