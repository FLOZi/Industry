"""What marks a building site until the first delivery: LuaRules/Configs/site_marks.lua (the shapes) and
UnitTextures/site_marks.png, which they share. LuaRules/Gadgets/gfx_sites.lua draws them.
  rod   a surveyor's ranging rod, 2 m tall, banded red, white and black, with a small flag
  peg   a wooden peg, for the corners
x is east, y up, z south, in elmos (8 to a metre), and 0 is the ground where it stands.
With --sheet it draws them as well: out/site_marks_sheet.png"""
import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '../artlib'))
from paths import *
import numpy as np, cv2
from PIL import Image

SIZE = 128
R = np.random.default_rng(1850)
UV = dict(bands=(0, 0, 32, 128), flag=(32, 0, 96, 64), wood=(32, 64, 64, 64), iron=(96, 64, 32, 64)) # x, y, w, h
RED, WHITE, BLACK = (150, 44, 36), (214, 206, 188), (44, 42, 42)

# ---- paint
def noise(h, w, sx, sy):
    n = cv2.GaussianBlur(R.normal(size=(h, w)).astype(np.float32), (0, 0), sx, sigmaY=sy, borderType=cv2.BORDER_REFLECT)
    return (n - n.mean()) / n.std()
img = np.zeros((SIZE, SIZE, 3), np.float32)
def put(name, colour, shade):
    x, y, w, h = UV[name]
    img[y:y + h, x:x + w] = np.float32(colour) * np.exp(shade)[..., None]
x, y, w, h = UV['bands']
colours = np.float32([(RED, WHITE, BLACK, WHITE)[int(row * 8 / h) % 4] for row in range(h)])[:, None]
put('bands', colours, .06 * noise(h, w, 2, 8) - .25 * np.clip(noise(h, w, 2, 3) - 1.6, 0, 1)) # (chipped)
x, y, w, h = UV['flag']
colours = np.float32([[RED if row < h / 2 else WHITE] * w for row in range(h)])
put('flag', colours, .05 * noise(h, w, 9, 14) + .10 * np.cos(np.arange(w) / w * 9)[None])
x, y, w, h = UV['wood']; put('wood', (172, 140, 98), .10 * noise(h, w, 1, 20) + .05 * noise(h, w, 9, 9))
x, y, w, h = UV['iron']; put('iron', (78, 74, 72), .10 * noise(h, w, 4, 4))

# ---- shapes: a list of triangles for each, of three corners (place, normal, u, v); v is up the picture
shapes = {'rod': [], 'peg': []}
def quad(shape, name, points, uvs):
    """points go round anticlockwise as seen from in front"""
    X, Y, W, H = UV[name]; P = np.array(points, float); n = np.cross(P[1] - P[0], P[2] - P[0]); n /= np.linalg.norm(n)
    corner = lambda i: (*P[i], *n, (X + 1 + uvs[i][0] * (W - 2)) / SIZE, (Y + 1 + (1 - uvs[i][1]) * (H - 2)) / SIZE)
    for t in ((0, 1, 2), (0, 2, 3)): shapes[shape].append([corner(i) for i in t])
def post(shape, name, y0, y1, r0, r1, sides, cap=True):
    """an upright post, narrowing from r0 to r1"""
    ring = [(np.sin(a), np.cos(a)) for a in (np.arange(sides) + .5) * 2 * np.pi / sides]
    for i, (a, b) in enumerate(zip(ring, ring[1:] + ring[:1])):
        u, v = i / sides, (i + 1) / sides
        quad(shape, name, [(a[0] * r0, y0, a[1] * r0), (b[0] * r0, y0, b[1] * r0), (b[0] * r1, y1, b[1] * r1), (a[0] * r1, y1, a[1] * r1)], [(u, 0), (v, 0), (v, 1), (u, 1)])
    if cap and sides == 4: quad(shape, name, [(x * r1, y1, z * r1) for x, z in ring], [(0, 0), (1, 0), (1, 1), (0, 1)])
# thicker than a real one (3 cm), or it would hardly be seen
post('rod', 'iron', -1.5, 1, .30, .30, 4, cap=False) # its shoe, and more of it for ground that slopes
post('rod', 'bands', 1, 16.5, .30, .30, 4)
wave = [(.25, 0), (1.9, .35), (3.6, -.15), (5.2, .3)] # x and z along the flag
for (xa, za), (xb, zb) in zip(wave, wave[1:]):
    ua, ub = [(x - .25) / 4.95 for x in (xa, xb)]; low, high = 13., 16.2
    front = [(xa, low, za), (xb, low, zb), (xb, high, zb), (xa, high, za)]; uvs = [(ua, 0), (ub, 0), (ub, 1), (ua, 1)]
    quad('rod', 'flag', front, uvs); quad('rod', 'flag', front[::-1], uvs[::-1])
post('peg', 'wood', -1.5, 3.2, .55, .5, 4)

# ---- out
Image.fromarray(np.dstack([img.clip(0, 255), np.full((SIZE, SIZE), 255.)]).round().astype(np.uint8), 'RGBA').save(ART_TEX + 'site_marks.png')
def number(v, places): s = '%.*f' % (places, v); s = s.rstrip('0').rstrip('.') if '.' in s else s; return '0' if s == '-0' else s
with open(ART_OUT + 'LuaRules/Configs/site_marks.lua', 'w') as f:
    f.write('-- Made by Tools/art/sitemarks/build.py: change them there. Each is a list of corners, three to a triangle, and each\n'
            '-- corner is x, y, z, nx, ny, nz, s, t: where it is, which way it faces, and on site_marks.png.\nreturn {\n')
    for name, triangles in shapes.items():
        f.write('\t%s = {\n' % name)
        for t in triangles:
            for c in t: f.write('\t\t' + ','.join(number(v, 2 if i < 6 else 4) for i, v in enumerate(c)) + ',\n')
        f.write('\t},\n')
    f.write('}\n')
print({name: len(t) for name, t in shapes.items()}, 'triangles')

if '--sheet' in sys.argv:
    from render import *
    T = textures('site_marks.png'); S = {k: np.array(v, float) for k, v in shapes.items()}
    corners = [(-24, 24), (24, 24), (24, -24), (-24, -24)]
    items = [(S['peg'], T, x, z) for x, z in corners] + [(S['rod'], T, -24, 24), folk(0, 0)]
    draw(items, .5, .55, 12, 900, 600, 450, 380).save(ART_OUT + 'site_marks_sheet.png')
