"""What marks a building site until the first delivery: LuaRules/Configs/site_marks.lua (the shapes) and
UnitTextures/site_marks.png, which they share. LuaRules/Gadgets/gfx_sites.lua draws them.
  rod   a surveyor's ranging rod, 2 m tall, banded red, white and black
  flag  the small flag on it, flying east. The game bends it in a vertex shader (FLAG_MOVES in gfx_sites.lua)
        that takes no notice of z here: the still wave in it is for when there is no shader
  peg   a wooden peg, for the corners
x is east, y up, z south, in elmos (8 to a metre), and 0 is the ground where it stands.
With --sheet it draws them as well: out/site_marks_sheet.png, and with --film the flag in a light wind, a fair
one and a strong one: out/flag.mp4 (as the shader does it: fly() is the same sums, so change both together)"""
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
put('flag', colours, .05 * noise(h, w, 9, 14)) # (no folds painted on: they would stand still while the waves run)
x, y, w, h = UV['wood']; put('wood', (172, 140, 98), .10 * noise(h, w, 1, 20) + .05 * noise(h, w, 9, 9))
x, y, w, h = UV['iron']; put('iron', (78, 74, 72), .10 * noise(h, w, 4, 4))

# ---- shapes: a list of triangles for each, of three corners (place, normal, u, v); v is up the picture
shapes = {'rod': [], 'flag': [], 'peg': []}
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
POLE, LENGTH, LOW, HIGH = .25, 4.95, 13., 16.2; COLS, ROWS = 14, 2 # the flag: where the cloth begins, how far it reaches, and its squares
def fly(x, y, phase, breeze, sag=None):
    """where the shader puts the cloth's (x, y), and the normal of its front"""
    along = x - POLE; u = along / LENGTH; a = 1.5 * along + .25 * y - phase; b = 2.6 * along - .45 * y - 1.7 * phase
    wave = np.sin(a) + .35 * np.sin(b); wave_along = 1.5 * np.cos(a) + .91 * np.cos(b); wave_up = .25 * np.cos(a) - .1575 * np.cos(b)
    size = .2 + .3 * breeze; grow = size * u * (1.5 - .5 * u); grow_along = size * (1.5 - u) / LENGTH
    if sag is None: sag = .5 - .42 * breeze
    place = np.stack([x - .6667 * sag ** 2 * u ** 3 * LENGTH, y - sag * u ** 2 * LENGTH, grow * wave], -1)
    n = np.cross(np.stack([1 - 2 * sag ** 2 * u ** 2, -2 * sag * u, grow_along * wave + grow * wave_along], -1), np.stack([0 * u, 0 * u + 1, grow * wave_up], -1))
    return place, n / np.linalg.norm(n, axis=-1, keepdims=True)
def cloth(phase, breeze, sag=None):
    """both sides of it, as triangles"""
    X, Y, W, H = UV['flag']; out = []
    def corner(i, j, side):
        u, v = i / COLS, j / ROWS; place, n = fly(np.float64(POLE + u * LENGTH), np.float64(LOW + v * (HIGH - LOW)), phase, breeze, sag)
        return (*place, *(n * side), (X + 1 + u * (W - 2)) / SIZE, (Y + 1 + (1 - v) * (H - 2)) / SIZE)
    for i in range(COLS):
        for j in range(ROWS):
            for t in (((0, 0), (1, 0), (1, 1)), ((0, 0), (1, 1), (0, 1))):
                out.append([corner(i + a, j + b, 1) for a, b in t]); out.append([corner(i + a, j + b, -1) for a, b in t[::-1]])
    return out
shapes['flag'] = cloth(0., .5, 0.) # (no sag: the shader wants to know where on the cloth each corner is)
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
    items = [(S['peg'], T, x, z) for x, z in corners[1:]] + [(S['rod'], T, -24, 24), (np.array(cloth(1., .5)), T, -24, 24), folk(0, 0)]
    draw(items, .5, .55, 12, 900, 600, 450, 380).save(ART_OUT + 'site_marks_sheet.png')

if '--film' in sys.argv:
    import subprocess, tempfile; from multiprocessing import Pool; from render import *
    T = textures('site_marks.png'); ROD = np.array(shapes['rod']); FRAMES = 150; WINDS = (.1, .5, 1.) # five seconds, at 30 a second
    def frame(k):
        views = [draw([(ROD, T, 0, 0), (np.array(cloth(1 + k * (.09 + .24 * b), b)), T, 0, 0)], yaw, .5, 40, 300, 300, 60 if yaw < 1 else 240, 610) for yaw in (.35, np.pi + .35) for b in WINDS]
        o = Image.new('RGB', (900, 600)); [o.paste(v, (300 * (i % 3), 300 * (i // 3))) for i, v in enumerate(views)]; o.save(folder + '/%03d.png' % k)
    with tempfile.TemporaryDirectory() as folder:
        with Pool() as p: p.map(frame, range(FRAMES))
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', '30', '-i', folder + '/%03d.png', '-c:v', 'libx264', '-crf', '18', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', ART_OUT + 'flag.mp4'], check=True)
