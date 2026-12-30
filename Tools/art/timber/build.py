"""The woodman's shelter, the saw pit, the log stack and the drying shed, and the picture they share: timber_works.png. python3 timber/build.py
A later part of the timber yard goes on the same picture: there is room from y = 772 down."""
import os, sys, struct; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import paint, cv2, numpy as np; from paint import noise, smooth, relief, draw, grain, roof, put
import paint as pt
from PIL import Image
from model import MODELS, UV, PX, A
import material
pt.rng = rng = np.random.default_rng(1854); N = 'timber_works'; S = 3; E = PX * S
img = np.empty((A, A, 3), np.float32); img[:] = (104, 94, 78)
def new(ch): x, y, w, h = UV[ch]; return w * S, h * S
def place(ch, c): put(img, c, *UV[ch])
def grainy(w, h, k=1.): return (1 + k * (.09 * noise(h, w, 60, 1.6) + .06 * noise(h, w, 24, .9) + .05 * noise(h, w, 40, 9)))[..., None]
def green(c, m): m = np.clip(m, 0, 1)[..., None]; return c * (1 - m) + np.float32((94, 104, 62)) * (.5 + .5 * c.mean(2, keepdims=True) / 110) * m
place('roof', roof(UV['roof'][2] / 56, UV['roof'][3] / 56))
# weatherboards, lapped, gone silver; the inside of them, with the studs
w, h = new('board'); c = np.empty((h, w, 3), np.float32); y = h; OAK = [(142, 138, 126), (128, 124, 114), (150, 146, 132), (134, 134, 126), (120, 114, 102), (146, 138, 122)]
while y > 0:
    bh = int(rng.uniform(1.75, 2.15) * E); a = max(y - bh, 0); x = -rng.uniform(0, 30) * E
    while x < w:
        l = rng.uniform(24, 50) * E; p, q = int(max(x, 0)), int(min(x + l, w))
        if q > p: c[a:y, p:q] = np.float32(OAK[rng.integers(6)]) * rng.uniform(.92, 1.08); c[a:y, max(q - 3, 0):q] *= .4
        x += l
    t = np.arange(y - a) / max(y - a, 1); c[a:y] *= (.84 + .22 * t)[:, None, None]; c[a:a + 7] *= .5; c[max(y - 4, 0):y] *= .72; y -= bh
c *= grainy(w, h); Y = (h - np.arange(h))[:, None] / E; c *= (1 - .22 * np.clip(noise(h, w, 4, 50) - .8, 0, 1))[..., None]; place('board', green(c, .42 * (1 - smooth(Y + 1.5 * noise(h, w, 30), 0, 6)) + .22 * np.clip(noise(h, w, 34) - .7, 0, 1)))
w, h = new('inside'); c = np.empty((h, w, 3), np.float32); c[:] = (72, 60, 48); c *= grainy(w, h); Y = np.arange(h) / E; c *= (1 - .5 * np.exp(-(Y % 1.95) / .16))[:, None, None]; x = 1.
while x * E < w: a, b = int(x * E), int((x + 1.1) * E); c[:, a:b] = np.float32((112, 92, 70)) * rng.uniform(.9, 1.05); c[:, b:b + 14] *= .5; x += rng.uniform(4.2, 5.)
place('inside', grain(c, .05))
# rafters under the slates, with laths across
w, h = new('rafter'); c = np.empty((h, w, 3), np.float32); c[:] = (50, 43, 36); Y, X = np.arange(h) / E, np.arange(w) / E; c = np.where(((Y % 1.35) < .42)[:, None, None], np.float32((88, 72, 54)), c); r = (X % 4.) < 1.; c[:, r] = (110, 90, 66); c[:, (X % 4. > 1.) & (X % 4. < 1.5)] *= .6; place('rafter', c * grainy(w, h, .7))
def timbers(ch, pal, deep, k=1.):
    w, h = new(ch); c = np.empty((h, w, 3), np.float32); y = 0; i = 0
    while y < h: b = min(y + int(deep * E), h); c[y:b] = np.float32(pal[i % len(pal)]) * rng.uniform(.94, 1.08); i += 1; y = b
    c *= grainy(w, h, k); place(ch, c * (1 - .45 * np.clip(noise(h, w, 80, 1.) - 1.7, 0, 1))[..., None])
timbers('plank', [(136, 124, 104), (122, 110, 92), (146, 134, 114), (128, 118, 102)], 2.); timbers('sawn', [(198, 164, 114), (186, 150, 104), (206, 174, 126), (178, 146, 102)], 1.6, .7)
w, h = new('bark'); c = np.empty((h, w, 3), np.float32); c[:] = (98, 84, 68); c *= (1 + .2 * noise(h, w, 34, 3) + .13 * noise(h, w, 9, 3) - .3 * np.clip(noise(h, w, 26, 2) - 1.1, 0, 1))[..., None]; place('bark', green(c, .5 * np.clip(noise(h, w, 34, 16) - .6, 0, .8)))
for ch, bark in (('logend', True), ('sawnend', False)):
    w, h = new(ch); Y, X = np.mgrid[0:h, 0:w]; r = np.hypot(X - w * (.48 if bark else .2), Y - h * (.52 if bark else 1.1)) / (w / 2); c = np.empty((h, w, 3), np.float32); c[:] = (198, 162, 114); c *= (1 + .09 * np.sin(r * (40 if bark else 34) + .8 * noise(h, w, 16)))[..., None]; an = np.arctan2(Y - h * .5, X - w * .5)
    if bark: c *= (1 - .35 * np.exp(-((np.abs((an * 1.3 + 2) % 2.1 - 1)) / .035) ** 2) * (r > .15) * (r < .8))[..., None]; c[r > .89] = (84, 68, 52)
    place(ch, grain(c, .05))
w, h = new('rubble'); c = pt.wall(UV['rubble'][2] / 56, UV['rubble'][3] / 56, quoins=(False, False)); place('rubble', c)
# cordwood, end on
w, h = new('cord'); c = np.empty((h, w, 3), np.float32); c[:] = (30, 25, 21); pts = []
for _ in range(7000):
    p = rng.uniform((0, 0), (w, h)); q = rng.uniform(.42, .95) * E
    if all(np.hypot(*(p - o)) > .8 * (q + z) for o, z in pts): pts.append((p, q))
for p, q in pts: col = np.float32([(188, 152, 106), (170, 134, 92), (198, 166, 120), (150, 122, 90)][rng.integers(4)]) * rng.uniform(.8, 1.05); C = tuple(int(v) for v in p); cv2.circle(c, C, int(q), (74, 60, 47), -1, cv2.LINE_AA); cv2.circle(c, C, int(q * .85), tuple(float(v) for v in col), -1, cv2.LINE_AA); cv2.circle(c, C, int(q * .45), tuple(float(v) * .86 for v in col), 2, cv2.LINE_AA)
place('cord', grain(c, .06))
w, h = new('door'); X, Y = np.arange(w), np.arange(h); c = np.empty((h, w, 3), np.float32); c[:] = (92, 82, 68); t = X / w * 5; c *= (np.float32([1, .9, 1.06, .95, 1.03])[t.astype(int).clip(0, 4)] * (1 - .6 * np.exp(-np.minimum(t % 1, 1 - t % 1) * w / 5 / 2)))[None, :, None]; c *= (1 + .1 * noise(h, w, 1.3, 50))[..., None]
for v in (.16, .8): a = int(v * h); c[a:a + 9, 12:int(w * .82)] = (40, 38, 36); c[a + 9:a + 14, 12:int(w * .82)] *= .6
fr = int(.07 * w); c[:, :fr] = c[:, -fr:] = (126, 114, 96); c[:fr] = (120, 108, 90); c[fr:fr + 6, fr:-fr] *= .45; c[fr:, fr:fr + 4] *= .5; cv2.rectangle(c, (int(w * .74), int(h * .46)), (int(w * .84), int(h * .49)), (44, 42, 40), -1); wear = np.clip((Y / h - .84) * 4, 0, .6)[:, None, None]; place('door', grain(c * (1 - wear) + np.float32((112, 98, 76)) * wear, .04))
w, h = new('steel'); c = np.empty((h, w, 3), np.float32); c[:] = (134, 136, 138); c *= (1 + .05 * noise(h, w, 40, 1.) + .06 * noise(h, w, 12))[..., None]; c[-int(.2 * h):] *= 1.25; place('steel', c)
w, h = new('dark'); c = np.empty((h, w, 3), np.float32); c[:] = (26, 22, 18); place('dark', grain(c, .1))
w, h = new('dust'); c = np.empty((h, w, 3), np.float32); c[:] = (206, 174, 122); place('dust', c * (1 + .09 * noise(h, w, 1.2) + .08 * noise(h, w, 14))[..., None])
place('ridge', pt.dressed_strip(UV['ridge'][2] / 56, UV['ridge'][3] / 56, .82))
Image.fromarray(np.dstack([img.clip(0, 255), np.zeros((A, A))]).round().astype(np.uint8), 'RGBA').save(ART_TEX + N + '.png'); t2 = np.zeros((A, A, 4), np.uint8); t2[..., 3] = 255; Image.fromarray(t2, 'RGBA').save(ART_TEX + N + '2.png')
K = dict(roof=(1.6, 218, 0, 'soft'), rubble=(1.6, 232, 0, 'soft'), board=(1.2, 228, 0, 'soft'), inside=(.8, 235, 0, 'soft'), rafter=(.9, 238, 0, 'soft'), bark=(1.4, 238, 0, 'soft'), cord=(1.1, 234, 0, 'soft'), door=(.8, 218, 0), steel=(.2, 105, 170), dark=(.1, 250, 0), dust=(.6, 245, 0))
material.make(N, [(*UV[c], *K.get(c, (.7, 228, 0))) for c in UV], glass=False)
# ---- the models
def geo(L):
    V_, I, sn = [], [], {}
    for p, uv, n in L:
        for k in range(3):
            key = (*np.round(p[k], 3), *np.round(n[k], 3), *np.round(np.asarray(uv[k]) / A, 5))
            if key not in sn: sn[key] = len(V_); V_.append(key)
            I.append(sn[key])
    return np.array(V_, '<f4').reshape(-1, 8), np.array(I, '<i4')
if __name__ == '__main__':
    for name, (parts, radius, height, places) in MODELS.items():
        b = bytearray(52); add = lambda x: (len(b), b.extend(x))[0]
        def node(n, g, kids, off=(0., 0., 0.)):
            V_, I = g; o = add(bytes(52)); s = add(n.encode() + b'\0'); b.extend(bytes(-len(b) % 4)); v = add(V_.tobytes()) if len(V_) else 0; i = add(I.tobytes()) if len(I) else 0; ks = [node(*k) for k in kids]; c = add(struct.pack('<%di' % len(ks), *ks)) if ks else 0
            b[o:o + 52] = struct.pack('<10i3f', s, len(ks), c, len(V_), v, 0, 0, len(I), i, 0, *off); return o
        r = node('base', geo([]), [(k, geo(parts[k]), []) for k in sorted(parts)] + [(k, geo([]), [], v) for k, v in places.items()]); t1, t2_ = add(N.encode() + b'.png\0'), add(N.encode() + b'2.png\0')
        b[:52] = struct.pack('<12si5f4i', b'Spring unit\0', 0, radius, height, 0., height / 3, 0., r, 0, t1, t2_); open(ART_OBJ + name + '.s3o', 'wb').write(b); print(name, {k: len(v) for k, v in sorted(parts.items())}, 'in all', sum(map(len, parts.values())))
