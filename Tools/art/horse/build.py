"""The horse: Objects3d/Folk/horse.s3o and its texture, horse.png. python3 horse/build.py"""
import os, sys, struct; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np, cv2
from PIL import Image
import shape, material
from occlusion import occl
A, NAME = 2048, 'horse'; R = np.random.default_rng(1851); H = shape.horse()
G = lambda a, s, t=None: cv2.GaussianBlur(a.astype(np.float32), (0, 0), s, sigmaY=t or s, borderType=cv2.BORDER_REFLECT)
def noise(h, w, sx, sy=None): n = G(R.normal(size=(h, w)), sx, sy); return (n - n.mean()) / n.std()
rgb = lambda *c: np.array(c, np.float32); step = lambda x, a, b: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
mix = lambda a, b, m: a * (1 - np.clip(m, 0, 1)[..., None]) + b * np.clip(m, 0, 1)[..., None]
# ---- where each part goes on the texture (pixels)
SIZE = dict(body=(1020, 860), neck=(620, 460), head=(760, 600), arm=(420, 350), thigh=(480, 360), gaskin=(440, 300), shin=(260, 250), hock=(260, 250), feather=(440, 320), hoof=(300, 110), pastern=(260, 90), ear=(150, 150), mane=(560, 260), mane2=(430, 130), forelock=(130, 190), tail=(330, 520),
            collar=(200, 620), hame=(50, 300), iron=(40, 40), strap=(40, 620), strap2=(30, 420), pad=(90, 240), blinker=(110, 110), rope=(30, 420), wood=(70, 180))
UV = {}; x = y = h = 0
for c, (w, k) in sorted(SIZE.items(), key=lambda i: (-i[1][1], -i[1][0])):
    if x + w > A: x, y, h = 0, y + h + 6, 0
    UV[c] = (x, y, w, k); x += w + 6; h = max(h, k)
assert y + h <= A, y + h
# ---- v up each patch, by how far it is; and every patch's place and normal at each pixel
def along(P): L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=2).mean(1))]; return L / L[-1]
def spread(M, t, w, h):
    v = 1 - (np.arange(h) + .5) / h; i = np.clip(np.searchsorted(t, v) - 1, 0, len(t) - 2); f = ((v - t[i]) / (t[i + 1] - t[i] + 1e-9))[:, None, None]; r = M[i] * (1 - f) + M[i + 1] * f; u = (np.arange(w) + .5) / w * (M.shape[1] - 1); k = np.minimum(u.astype(int), M.shape[1] - 2); g = (u - k)[None, :, None]; return r[:, k] * (1 - g) + r[:, k + 1] * g
tri = []
for piece, j, c, P, N, two in H.patches:
    if c not in ('forelock', 'mane', 'mane2') and piece not in ('bridle', 'harness', 'traces'):   # (the harness can be off)
        for i in range(P.shape[0] - 1):
            for k in range(P.shape[1] - 1): tri += [[P[i, k], P[i, k + 1], P[i + 1, k + 1]], [P[i, k], P[i + 1, k + 1], P[i + 1, k]]]
tri = np.array(tri)[:, :, [0, 2, 1]] * [1, -1, 1]
img = np.zeros((A, A, 3), np.float32); solid = np.ones((A, A), np.float32); ao = np.ones((A, A), np.float32)
BAY, DARK, BLACK, WHITE = rgb(128, 72, 38), rgb(74, 40, 24), rgb(36, 29, 27), rgb(226, 217, 198)
def coat(P, N, h, w, fur=(1.0, 5)):
    """bay: red-brown, darker along the back, lighter below and between the legs; short hair; black from above the knees and hocks; white below them"""
    y, z, x = P[..., 1], P[..., 2], P[..., 0]; n = .07 * noise(h, w, *fur) + .045 * noise(h, w, 2.2, 9) + .05 * noise(h, w, 40); up = N[..., 1]; a = mix(np.ones((h, w, 1)) * BAY, DARK, .55 * step(up, .25, 1.) + .25 * step(-up, .5, 1) * 0); a = mix(a, rgb(150, 98, 60), .5 * step(-up, .2, .9))
    dap = noise(h, w, 9); a = a * (1 + .05 * np.clip(dap, -1, 1.5) * step(y, 9, 11))[..., None]; return a * np.exp(n)[..., None]
def legs(a, P, h, w, white, black):
    """white: how high the stocking comes; black: how high the dark comes"""
    y = P[..., 1]; s = noise(h, w, 2.2, 22); rag = .32 * noise(h, w, 26, 60) + .2 * s + .1 * noise(h, w, 1., 9); a = mix(a, BLACK * np.exp(.1 * noise(h, w, 1, 6))[..., None], step(y + 1.2 * rag, black + .9, black - .7) * .92)
    l = WHITE * np.exp(.07 * noise(h, w, 1.1, 10) + .05 * noise(h, w, 6, 30))[..., None]; return mix(a, l, step(y + rag, white + .09, white - .09))
def strands(h, w, col, s=(1.3, 40), k=.3): return rgb(*col) * np.exp(k * noise(h, w, *s) + .45 * k * noise(h, w, 4, 60) + .05 * noise(h, w, 1, 4))[..., None]
def fray(h, w, foot, top=0.):
    """locks: cut to points at the foot (v = 0), over that part of the height; and, if asked, run out into the skin at the top"""
    v = (1 - (np.arange(h) + .5) / h)[:, None] * np.ones((1, w)); n = (G(R.normal(size=(1, w)), 2.2) / .32 * .5 + G(R.normal(size=(1, w)), 7) / .18 * .6)[0]; n = n / 2.2; n = n - n.min(); n = n / n.max(); m = v - foot * (n + .08 * noise(h, w, 1, 30)); o = step(m, -.006, .006)
    if top: t = (G(R.normal(size=(1, w)), 1.6) / .38)[0]; t = (t - t.min()) / np.ptp(t); o = o * step(1 - v - top * t, -.006, .006)
    return o
leather = lambda h, w, c=(62, 42, 30): rgb(*c) * np.exp(.08 * noise(h, w, 1) + .12 * noise(h, w, 9) + .04 * noise(h, w, 2, 12))[..., None]
SKIN = ('body', 'neck', 'arm', 'thigh', 'gaskin', 'shin', 'hock', 'pastern', 'ear', 'head')
for c in UV:
    X, Y, w, h = UV[c]; s = np.s_[Y:Y + h, X:X + w]; of = [q for q in H.patches if q[2] == c]; P0, N0 = of[0][3], of[0][4]; t = along(P0); P, N = spread(P0, t, w, h), spread(N0, t, w, h); N /= np.linalg.norm(N, axis=-1, keepdims=True) + 1e-9; u, v = np.meshgrid((np.arange(w) + .5) / w, 1 - (np.arange(h) + .5) / h); x, y, z = P[..., 0], P[..., 1], P[..., 2]; al = None
    if c in SKIN:
        a = coat(P, N, h, w, (1., 5) if c not in ('body', 'neck') else (1., 6))
        if c in ('arm', 'shin'): a = legs(a, P, h, w, 5.05, 6.7)
        if c in ('thigh', 'gaskin', 'hock'): a = legs(a, P, h, w, 5.1 if c == 'hock' else 3, 6.9)
        if c == 'pastern': a = strands(h, w, WHITE, (1.2, 12), .12)
        if c == 'ear': a = mix(a, BLACK, .9 * step(y, 17.9, 18.6)); a = mix(a, rgb(66, 46, 38), 1.0 * step(abs(u - .5), .2, .12) * step(y, 17., 17.3) * step(y, 18.5, 18.1))
        if c == 'neck': a = mix(a, BLACK, .5 * step(N[..., 1] - .6 * N[..., 2], .9, 1.5))
        if c == 'head':
            f = N @ rgb(0, .64, .77); ax = np.abs(x); q = (16.6 - y) / 4.2; wide = np.interp(q, [-.2, 0, .12, .3, .6, .8, 1.1], [0, .1, .5, .42, .3, .46, .8]) + .05 * noise(h, w, 30, 60) + .025 * noise(h, w, 2, 12)
            a = mix(a, BLACK, .55 * step(y, 14., 12.9)); a = mix(a, WHITE * np.exp(.05 * noise(h, w, 1, 7))[..., None], step(ax - wide, .035, -.035) * step(f, .15, .35)); nose = step(y + .12 * noise(h, w, 20), 13.15, 12.75); a = mix(a, rgb(92, 76, 72) * (1 + .08 * noise(h, w, 1.5))[..., None], nose * .85 * step(f, -.9, -.4)); a = mix(a, rgb(198, 150, 138), .7 * nose * step(ax - wide, .03, -.03) * step(f, .2, .4))
            def spot(py, pz, ry, rz, t): c_, s_ = np.cos(t), np.sin(t); dy, dz = y - py, z - pz; return np.hypot((dy * c_ + dz * s_) / ry, (-dy * s_ + dz * c_) / rz)
            sidew = step(np.abs(N[..., 0]), .25, .5); e = spot(15.98, 9.28, .2, .33, -.75); a = mix(a, a * .45, step(e, 1.9, 1.1) * sidew); a = mix(a, rgb(30, 20, 17), step(e, 1.05, .9) * sidew); g = np.hypot(y - 16.07, z - 9.33); a = mix(a, rgb(225, 225, 225), step(g, .07, .04) * sidew); a = mix(a, a * 1.35, .6 * step(abs(e - 1.5), .25, .05) * step(y, 16., 16.25) * sidew)
            n_ = spot(13.05, 11.62, .2, .13, -.5); a = mix(a, rgb(26, 18, 18), step(n_, 1.15, .75) * step(np.abs(x), .2, .3)); m_ = np.abs((y - 12.72) + .45 * (z - 11.3)); a = a * (1 - .55 * step(m_, .06, .02) * step(z, 10.5, 10.7) * step(np.abs(x), .15, .3))[..., None]
    elif c == 'hoof': a = np.ones((h, w, 1)) * rgb(140, 120, 96) * np.exp(.07 * noise(h, w, 30, 1.6) + .06 * noise(h, w, 1.5, 9))[..., None]; a = mix(a, rgb(66, 62, 60), step(y, .16, .1)); a = mix(a, rgb(96, 78, 58), .5 * step(y + .1 * noise(h, w, 6), .7, .1))
    elif c == 'feather': a = strands(h, w, WHITE, (1.5, 34), .17); a = mix(a, rgb(142, 116, 84), .55 * step(y + .25 * noise(h, w, 9, 30), 1.7, .5)); al = fray(h, w, .17, .3)
    elif c in ('mane', 'mane2', 'forelock'): a = strands(h, w, (46, 36, 31), (1.5, 40), .32); al = fray(h, w, .34 if c != 'forelock' else .3)
    elif c == 'tail': a = strands(h, w, (42, 33, 29), (1.6, 60), .34); a = mix(a, coat(P, N, h, w), .7 * step(z, -7.6, -7.2)); al = fray(h, w, .2)
    elif c == 'collar': a = leather(h, w, (58, 38, 26)); q = np.abs((u + .0) % 1 - .5); cl = rgb(150, 132, 96) * (1 + .14 * np.sign(np.sin(u * 2 * np.pi * 16)) * .5 + .14 * np.sign(np.sin(v * 2 * np.pi * 52)) * .5 + .06 * noise(h, w, 1))[..., None]; a = mix(a, cl, step(np.abs(u - .25), .17, .16) * 0 + step(np.minimum(np.abs(u - .0), np.abs(u - 1)), .2, .19)); a = a * (1 - .4 * step(np.abs(np.minimum(u, 1 - u) - .2), .012, .004))[..., None]; a = mix(a, rgb(196, 176, 130), .7 * step(np.abs(np.minimum(u, 1 - u) - .235), .008, .004) * (np.sin(v * 420) > 0))
    elif c == 'hame': a = rgb(112, 46, 34) * np.exp(.07 * noise(h, w, 1, 12) + .1 * noise(h, w, 5, 20))[..., None]; a = mix(a, rgb(186, 150, 78), step(v, .93, .935)); a = mix(a, rgb(84, 80, 76), sum(step(np.abs(v - q), .02, .016) for q in (.3, .62)))
    elif c == 'iron': a = np.ones((h, w, 1)) * rgb(98, 92, 86) * np.exp(.12 * noise(h, w, 2))[..., None]
    elif c == 'rope': a = rgb(132, 108, 76) * np.exp(.25 * np.sin((u * 2 + v * 70) * 2 * np.pi) + .08 * noise(h, w, 1))[..., None]
    elif c == 'wood': a = rgb(126, 98, 66) * np.exp(.14 * noise(h, w, 1.2, 30))[..., None]; a = mix(a, rgb(70, 66, 62), step(np.abs(np.abs(v - .5) - .44), .025, .018))
    else:
        a = leather(h, w); e = np.minimum(u, 1 - u)
        if c != 'blinker': a = mix(a, rgb(178, 156, 112), .55 * step(np.abs(e - .2), .05, .02) * (np.sin(v * h * .8) > 0)); a = a * (1 - .35 * step(e, .1, .03))[..., None]
        else: q = np.hypot(u - .5, v - .5); a = mix(a, rgb(190, 156, 84), step(q, .1, .07)); a = a * (1 - .35 * step(np.minimum(e, np.minimum(v, 1 - v)), .07, .03))[..., None]
    if c not in ('rope', 'iron', 'blinker', 'strap', 'strap2', 'pad'):                    # shade: of every patch that has this chart, together
        S = 5; o = []; pp = spread(P0, t, w // S, h // S); nn = spread(N0, t, w // S, h // S); nn /= np.linalg.norm(nn, axis=-1, keepdims=True) + 1e-9; q = (pp + nn * .12).reshape(-1, 3)[:, [0, 2, 1]] * [1, -1, 1]; d = nn.reshape(-1, 3)[:, [0, 2, 1]] * [1, -1, 1]; o = occl(tri, q, d, 96, 1).reshape(h // S, w // S); o = G(o, 1.6); o = o / (.8 if c in SKIN else max(np.percentile(o, 88), .35)); a = a * (1 - .62 * (1 - np.clip(cv2.resize(o, (w, h), interpolation=cv2.INTER_CUBIC), 0, 1.04)))[..., None]
    img[s] = a
    if al is not None: solid[s] = al
Image.fromarray(np.dstack([img.clip(0, 255), np.zeros((A, A))]).round().astype(np.uint8), 'RGBA').save(ART_TEX + NAME + '.png'); t2 = np.zeros((A, A, 4), np.uint8); t2[..., 3] = (solid * 255).round(); Image.fromarray(t2, 'RGBA').save(ART_TEX + NAME + '2.png')
HARD = dict(hoof=(.8, 150, 0), iron=(.4, 120, 170), strap=(.7, 150, 0), strap2=(.7, 150, 0), pad=(.7, 150, 0), blinker=(.6, 140, 0), collar=(.9, 165, 0), hame=(.5, 150, 0), rope=(1.1, 230, 0), wood=(.8, 220, 0))
material.make(NAME, [(*UV[c], *HARD.get(c, (.45, 178, 0)), 'soft') for c in UV], glass=False)
# ---- the model
def geo(ps):
    V, I = [], []
    for c, P, N, two in ps:
        x, y, w, h = UV[c]; t = along(P); n, m = P.shape[:2]; u = np.linspace(0, 1, m); uv = np.stack([np.tile((x + 1 + u * (w - 2)) / A, (n, 1)), np.tile(((y + 1 + (1 - t) * (h - 2)) / A)[:, None], (1, m))], -1)
        for side in ((1, -1) if two else (1,)):
            b = len(V); V += np.concatenate([P, N * side, uv], -1).reshape(-1, 8).tolist()
            for i in range(n - 1):
                for k in range(m - 1):
                    for q in (((i, k), (i, k + 1), (i + 1, k + 1)), ((i, k), (i + 1, k + 1), (i + 1, k))):
                        p = [P[a] for a in q]
                        if np.linalg.norm(np.cross(p[1] - p[0], p[2] - p[0])) > 1e-5: I += [b + a * m + e for a, e in q][::side]
    return np.array(V, '<f4').reshape(-1, 8), np.array(I, '<i4')
os.makedirs(ART_OUT + 'Objects3d/Folk', exist_ok=True); b = bytearray(52); add = lambda x: (len(b), b.extend(x))[0]; total = {}
def node(n, kids, at, up, ps):
    o = add(bytes(52)); s = add(n.encode() + b'\0'); b.extend(bytes(-len(b) % 4)); V, I = geo(ps); total[n] = len(I) // 3
    if len(V): V[:, :3] -= np.float32(at)
    v = add(V.tobytes()) if len(V) else 0; i = add(I.tobytes()) if len(I) else 0; ks = [node(*k) for k in kids]; c = add(struct.pack('<%di' % len(ks), *ks)) if ks else 0
    b[o:o + 52] = struct.pack('<10i3f', s, len(ks), c, len(V), v, 0, 0, len(I), i, 0, *(np.array(at, float) - up)); return o
# what hangs from a joint: its own skin is in the joint's piece, and what can be hidden (hair of the head and harness) in pieces of its own
mine = {}
for p, j, c, P, N, two in H.patches: mine.setdefault((p if p in ('harness', 'bridle', 'traces') else j, j), []).append((c, P, N, two))
def tree(j, up): at = H.joints[j][1]; return (j, [tree(k, at) for k, (p, _) in H.joints.items() if p == j] + [(p, [], at, at, q) for (p, q_), q in mine.items() if q_ == j and p != j], at, up, mine.get((j, j), []))
r = node(*tree('ground', (0, 0, 0))); t1 = add(NAME.encode() + b'.png\0'); t2_ = add(NAME.encode() + b'2.png\0')
b[:52] = struct.pack('<12si5f4i', b'Spring unit\0', 0, 12., 19., 0., 9., 0., r, 0, t1, t2_); open(ART_OUT + 'Objects3d/Folk/horse.s3o', 'wb').write(b); print(len(b), 'bytes', sum(total.values()), 'triangles', total)
