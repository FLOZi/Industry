"""Grows the trees: y up, in elmos. A tree of one kind and seed has the same limbs at every age, only more of them and longer, so
each stage looks like the one before it grown older. Every model is one piece of a few hundred triangles.
    python3 trees/grow.py       makes all the .s3o files in out/Objects3d/trees/"""
import os, sys, struct; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, zlib
from species import *
V = lambda *a: np.array(a, float)
unit = lambda v: v / (np.linalg.norm(v) + 1e-9)
#            height girth crown base limbs lobes cards
AGES = dict(sapling=(.21, .17, .24, .42, .45, .56, .75), young=(.46, .34, .46, .75, .56, .68, .85), pole=(.76, .62, .72, 1., .8, .86, 1.), mature=(1., 1., 1., 1., 1., 1., 1.))
#            height of the stems, their girth, how many of them, lobes
COPPICE = dict(stool=(0, 0, 0, 0), shoots=(.3, .3, 1., .5), regrown=(.64, .62, .8, .78), coppice=(1., 1., .66, 1.))
class Model:
    def __init__(self, name, seed): self.name, self.T, self.sp = name, [], SPECIES[name]; self.seed = zlib.crc32(('%s %s' % (name, seed)).encode())
    def rng(self, *key): return np.random.default_rng([self.seed, *key])                # the same for the same part, whatever else there is
    def tri(self, p, n, uv): self.T.append(np.concatenate([np.array(p, float), np.array(n, float), np.array(uv, float) / A], 1))
    def tube(self, P, R, sides, v0=0., v1=1., cap=None):
        """bark round the points P, radii R; v0 to v1: how much of the strip of bark, from its foot, it uses"""
        x, y, w, h = bark_cell(self.name); P = np.array(P, float); L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; D = [unit(P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]) for i in range(len(P))]; s = unit(np.cross(D[0], V(.13, .1, 1.))); rings = []
        for p, r, d in zip(P, R, D): s = unit(s - d * (s @ d)); t = np.cross(d, s); a = np.arange(sides + 1) * 2 * np.pi / sides; N = np.cos(a)[:, None] * s + np.sin(a)[:, None] * t; rings.append((p + N * r, N))
        U = x + .5 + np.arange(sides + 1) / sides * (w - 1); W = y + h - 1 - (v0 + (v1 - v0) * L / L[-1]) * (h - 2)
        for i in range(len(P) - 1):
            for k in range(sides):
                q = [(i, k), (i, k + 1), (i + 1, k + 1), (i + 1, k)]; f = lambda ix: ([rings[a][0][b] for a, b in ix], [rings[a][1][b] for a, b in ix], [(U[b], W[a]) for a, b in ix])
                self.tri(*f([q[0], q[2], q[1]])) if False else self.tri(*f([q[0], q[1], q[2]])); self.tri(*f([q[0], q[2], q[3]])) if R[i + 1] > .02 else None
        if cap is not None:
            x, y, w, h = cap; r, d = rings[-1][0], D[-1]; a = np.arange(sides) * 2 * np.pi / sides; uv = [(x + w / 2 + np.cos(t) * w * .47, y + h / 2 + np.sin(t) * h * .47) for t in a]
            for k in range(1, sides - 1): self.tri([r[0], r[k], r[k + 1]], [d] * 3, [uv[0], uv[k], uv[k + 1]])
    def spray(self, at, n, size, spin, lobe, crown, inner):
        """a flat spray of leaves, seen from both sides. Its light is that of the round clump it is part of, and of the whole crown"""
        n = unit(n); s = unit(np.cross(n, V(0, 1, .02))); t = np.cross(s, n); s, t = s * np.cos(spin) + t * np.sin(spin), t * np.cos(spin) - s * np.sin(spin); x, y, w, h = leaf_cell(self.name, inner)
        P = [at + (s * a + t * b) * size / 2 for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]; uv = [(x + 1, y + h - 1), (x + w - 1, y + h - 1), (x + w - 1, y + 1), (x + 1, y + 1)]; N = [unit(unit(p - lobe) * .6 + unit(p - crown) * .7 + V(0, .22, 0)) for p in P]
        for ix in ((0, 1, 2), (0, 2, 3), (0, 2, 1), (0, 3, 2)): self.tri([P[i] for i in ix], [N[i] for i in ix], [uv[i] for i in ix])
    def lobe(self, c, r, cards, size, crown, key):
        g = self.rng(7, *key); out = unit((c - crown) * [1, .5, 1])
        for j in range(cards):
            z = 1 - 2 * (j + .5) / cards; a = j * 2.4 + g.uniform(0, 1.2); d = V(np.sqrt(1 - z * z) * np.cos(a), z, np.sqrt(1 - z * z) * np.sin(a)) + out * .45 + V(0, .3, 0) + g.normal(0, .16, 3); d = unit(d); at = c + d * r * [.62, .52, .62]
            self.spray(at, d + g.normal(0, .28, 3) + V(0, .25, 0), size * g.uniform(.88, 1.14), g.uniform(0, 6.3), c, crown, int(d[1] < .02 or (d @ out < -.25 and d[1] < .5)))
def curve(a, b, up, n):
    """from a to b, leaving a in the direction up"""
    m = a + up; t = np.linspace(0, 1, n + 1)[:, None]; return a * (1 - t) ** 2 + 2 * m * t * (1 - t) + b * t * t
def van_der_corput(i): r, f = 0., .5; i += 1; return sum(((i >> k) & 1) * .5 ** (k + 1) for k in range(8))
def tree(name, age, seed=0):
    M = Model(name, seed); s = M.sp; fh, fg, fc, fb, fl, fo, fk = AGES[age]; g = M.rng(1); H = s['height'] * fh * (1 + g.uniform(-.06, .06)); G = s['girth'] * fg; W = s['crown'] * fc; base = s['base'] * fb; lean = g.normal(0, .03, 2); wig = g.normal(0, 1, (6, 2)) * s['bend'] * s['girth'] * .55
    def trunk(h): i = h * 5; k = min(int(i), 4); w = wig[k] * (1 - i + k) + wig[k + 1] * (i - k); return V(*(lean * h * H + w * fc * min(h * 5, 1)), 0)[[0, 2, 1]] + V(0, h * H, 0)
    top = s['forks'] if s['forks'] < 1 else .97; hs = np.array([0, .06, .22, .42, .7, 1.]) * top if age != 'sapling' else np.array([0, .4, 1.]) * top; taper = lambda h: G * (1 - (.93 if s['forks'] == 1 else .5) * (h / top) ** 1.1)
    P = [trunk(h) for h in hs]; R = [taper(h) for h in hs]; P[0][1] = -1.5; R[0] *= 1.45; sides = dict(sapling=3, young=5, pole=6, mature=7)[age]; M.tube(P, R, sides, 0, .75)
    crown = trunk(min(base + (1 - base) * .42, top)); n = max(int(round(s['limbs'] * fl)), 3); lobe = s['lobe'] * fo * (fc / fo) ** .55; size = s['spray'] * fo * (fc / fo) ** .4; cards = max(int(round(s['cards'] * fk)), 4)
    for i in range(n):
        g = M.rng(2, i); q = van_der_corput(i) * .9 + .02; a = i * 2.4 + g.normal(0, .22); d = V(np.cos(a), 0, np.sin(a)); reach = max(W * np.interp(q, np.linspace(0, 1, 5), s['shape']) * g.uniform(.86, 1.08) - lobe * .62, W * .12); y = H * (base + (1 - base) * q * .93); rise = np.radians(np.interp(q, (0, 1), s['rise']))
        h0 = np.clip((y - reach * np.tan(rise)) / H, base * .72, top * .985); A_ = trunk(h0); tip = V(A_[0], 0, A_[2]) + d * reach + V(0, max(y, h0 * H + 1), 0); r = taper(h0) * .52; ln = np.linalg.norm(tip - A_); up = d * ln * .34 + V(0, ln * .16, 0) + g.normal(0, 1, 3) * ln * s['bend'] * .3
        path = curve(A_, tip, up, 2 if age != 'mature' or ln < 14 else 3)
        if age != 'sapling' and ln > 3: M.tube(path, np.linspace(max(r, .3), max(r * .3, .14), len(path)), 4 if age == 'mature' and r > 1.2 else 3, .45, .95)
        M.lobe(tip, lobe * g.uniform(.9, 1.12), cards, size, crown, (i, 0))
        if ln > lobe * 1.75: M.lobe(path[len(path) // 2] + V(0, lobe * .34, 0) + d * lobe * .1, lobe * .82, max(cards - 2, 3), size * .92, crown, (i, 1))
    if age != 'sapling':                                                   # leaves in the shade round the trunk, or one would see through the middle of it
        g = M.rng(6); m = 2 if age == 'young' else 3 if W < 26 else 4
        for j in range(m): y = base + (1 - base) * (.16 + .62 * j / (m - 1)); a = g.uniform(0, 6.3); d = V(np.cos(a), .5, np.sin(a)); M.spray(trunk(min(y, top)) * [1, 0, 1] + V(0, y * H, 0) + d * [1, 0, 1] * W * .1, d, size * 1.45, g.uniform(0, 6.3), crown, crown - V(0, H * .3, 0), 1)
    M.lobe(V(trunk(top)[0], H - lobe * .55, trunk(top)[2]), lobe * .95, cards, size, crown, (99, 0))
    return M
def stool_(M, r, h, cut=True):
    """the low mossy lump that is left, and grows wider each time it is cut"""
    g = M.rng(3); x, y, w, hh = MOSS; n = 8; a = np.arange(n) * 2 * np.pi / n; f = 1 + g.uniform(-.2, .2, n); ring = [np.stack([np.cos(a) * r * k * f, np.full(n, yy) + (g.uniform(-.12, .12, n) * h if yy > 0 else 0), np.sin(a) * r * k * f], 1) for k, yy in ((1.35, -1.), (1.02, h * .55), (.62, h))]; c = V(0, h * .92, 0)
    U = lambda i, k: (x + 4 + (w - 8) * (i / n), y + hh - 4 - (hh - 8) * k / 3); N = lambda p, u: unit(V(p[0], 0, p[2]) / r + V(0, u, 0))
    for k in range(2):
        for i in range(n):
            j = (i + 1) % n; p, q, s, t = ring[k][i], ring[k][j], ring[k + 1][j], ring[k + 1][i]; u0, u1 = .25 + .8 * k, 1.05 + 1. * k
            M.tri([p, t, s], [N(p, u0), N(t, u1), N(s, u1)], [U(i, k), U(i, k + 1), U(i + 1, k + 1)]); M.tri([p, s, q], [N(p, u0), N(s, u1), N(q, u0)], [U(i, k), U(i + 1, k + 1), U(i + 1, k)])
    for i in range(n): j = (i + 1) % n; M.tri([ring[2][i], c, ring[2][j]], [N(ring[2][i], 2), V(0, 1, 0), N(ring[2][j], 2)], [U(i, 2), U(i + .5, 3), U(i + 1, 2)])
def coppice(name, stage, seed=0):
    M = Model(name, seed); s = M.sp; n, Hs, spread = s['stems']; fh, fg, fn, fo = COPPICE[stage]; r = 2.2 + s['girth'] * .95; h = 2.3; stool_(M, r, h); crown = V(0, Hs * max(fh, .2) * .52, 0)
    for i in range(n):
        g = M.rng(4, i); a = i * 2.4 + g.normal(0, .2); d = V(np.cos(a), 0, np.sin(a)); k = np.sqrt((i + .6) / n); foot = d * r * .8 * k + V(0, h * (.95 - .35 * k), 0); th = g.uniform(.55, .85)
        if stage == 'stool' or (i >= n * fn):                              # cut, sloping, so that the rain runs off
            if stage in ('stool', 'shoots'): e = foot + d * .5 * k + V(0, g.uniform(1., 2.), 0); M.tube([foot - V(0, .8, 0), e], [th * 1.05, th], 5, 0, .1, CUT)
            continue
        H = Hs * fh * g.uniform(.82, 1.06) * (1.08 - .3 * k); tip = foot + d * spread * (.32 + .68 * fh) * k * g.uniform(.85, 1.1) + V(0, H, 0); path = curve(foot - V(0, .6, 0), tip, V(0, H * .5, 0) + d * spread * .12, 3 if stage == 'coppice' else 2); w = (.35 + .8 * fg) * th * 1.25
        M.tube(path, np.linspace(w, w * .35, len(path)), 4 if stage == 'coppice' else 3, .3, .9); lb = s['lobe'] * fo * .74; sz = s['spray'] * fo * (.86 if fh > .4 else .78)
        M.lobe(tip - V(0, lb * .35, 0), lb, 5 if fh > .4 else 4, sz, crown, (i, 5))
        if fh > .4: q = path[-2]; M.lobe(q + d * lb * .4 + V(0, H * .05, 0), lb * .85, 3 if stage == 'coppice' else 3, sz * .95, crown, (i, 6))
        elif i % 2 == 0: M.lobe(path[1] + d * lb * .4, lb * .8, 3, sz * .85, crown, (i, 6))
    return M
def stump(name, seed=0):
    """where a tree has been felled for its logs"""
    M = Model(name, seed); G = M.sp['girth']; h = 3.2; M.tube([(0, -1.5, 0), (0, .9, 0), (0, h, 0)], [G * 1.6, G * 1.14, G * 1.02], 9, 0, .07, CUT); return M
def aside(name): return SPECIES[name]['girth'] * 1.7 + 2.4                    # how far from the middle of its stump the next tree comes up
def regrowth(name, seed=0):
    """a sapling beside the stump of the one before it, along +z"""
    M, N = stump(name, seed), tree(name, 'sapling', seed)
    for t in N.T: t = t.copy(); t[:, 2] += aside(name); M.T.append(t)
    return M
def felled(name, seed=0):
    """on the ground with its limbs lopped, ready to be cut up: it lies along +x from the stump"""
    M = Model(name, seed); s = M.sp; G = s['girth']; L = s['height'] * .68; stump_ = stump(name, seed); M.T += stump_.T; g = M.rng(5); x0 = G * 2.2; ts = np.array([0, .3, .65, 1.]); path = [V(x0 + t * L, G * (1 - .55 * t) * .96, (t * t) * g.uniform(-3, 3)) for t in ts]; R = [G * (1 - .55 * t) for t in ts]
    M.tube(path[::-1], R[::-1], 8, .7, .02, CUT); e = path[-1]; M.tube([path[-1] - V(.1, 0, 0), path[-1]], [R[-1], R[-1]], 8, .7, .71, CUT)
    for i in range(6):                                                    # stubs of the limbs
        t = .3 + .11 * i; a = i * 2.1; d = V(.55, abs(np.sin(a)) * .8 + .15, np.cos(a)); r = G * (1 - .55 * t); p = V(*[np.interp(t, ts, [q[k] for q in path]) for k in range(3)]); M.tube([p, p + unit(d) * r * 2.3], [r * .42, r * .36], 4, .5, .56, CUT)
    for i in range(3 if name != 'pine' else 2):                              # and the lop and top, still green
        c = e + V(g.uniform(-4, 14), 2.6, g.uniform(-11, 11)); M.lobe(c, s['lobe'] * .62, 4, s['spray'] * .8, c - V(0, 6, 0), (i, 8))
    return M
def write(M, name):
    T = np.array(M.T); idx = {}; vs = []; I = []
    for t in T:
        for v in t:
            k = tuple(np.round(v, 4)); idx.setdefault(k, len(vs))
            if idx[k] == len(vs): vs.append(v)
            I.append(idx[k])
    vs = np.array(vs); y = vs[:, 1].max(); R = np.linalg.norm(vs[:, :3] - [0, y / 2, 0], axis=1).max(); b = bytearray(52); add = lambda x: (len(b), b.extend(x))[0]; o = add(bytes(52)); s = add(b'base\0' + bytes(3)); v = add(vs.astype('<f4').tobytes()); i = add(np.array(I, '<i4').tobytes()); t1, t2 = add(b'trees.png\0'), add(b'trees2.png\0')
    b[o:o + 52] = struct.pack('<10i3f', s, 0, 0, len(vs), v, 0, 0, len(I), i, 0, 0, 0, 0); b[:52] = struct.pack('<12si5f4i', b'Spring unit\0', 0, R, y, 0., y / 2, 0., o, 0, t1, t2); open(OUT + name + '.s3o', 'wb').write(b); return len(T)
OUT = ART_OUT + 'Objects3d/trees/'
SEEDS = 2                                                                  # how many of each kind of tree there are, not counting the turn and size each one gets
def everything():
    for n in NAMES:
        for k in range(SEEDS):
            for a in AGES: yield '%s_%s_%d' % (n, a, k + 1), tree(n, a, k)
            if SPECIES[n]['stems']:
                for a in COPPICE: yield '%s_%s_%d' % (n, a if a == 'stool' else 'coppice_' + dict(shoots='1', regrown='2', coppice='3')[a], k + 1), coppice(n, a, k)
        yield n + '_felled', felled(n)
        for k in range(SEEDS): yield '%s_regrowth_%d' % (n, k + 1), regrowth(n, k)
if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True); c = {name: write(M, name) for name, M in everything()}
    for n in NAMES: print(n, {k[len(n) + 1:]: v for k, v in c.items() if k.startswith(n + '_') and not k.endswith('_2')})
    with open(ART_OUT + 'LuaRules/Configs/trees.lua', 'w') as f:
        f.write('-- Made by Tools/art/trees/grow.py: change it there. For each kind of tree:\n--   trunk   its radius at the ground, full grown\n--   height  the same\n--   aside   how far from the middle of a stump the next one comes up, in elmos\n--   poles   the height of its poles when it is coppiced. None: it does not grow again from the stool\nreturn {\n')
        for n in NAMES: f.write('\t%s = { trunk = %.1f, height = %d, aside = %.1f%s },\n' % (n, SPECIES[n]['girth'], SPECIES[n]['height'], aside(n), ', poles = %d' % SPECIES[n]['stems'][1] if SPECIES[n]['stems'] else ''))
        f.write('}\n')
    print(len(c), 'models', sum(os.path.getsize(OUT + k + '.s3o') for k in c) // 1024, 'KB')
