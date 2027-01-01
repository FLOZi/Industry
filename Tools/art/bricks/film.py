"""The brick press with its three at work: out/brick_press.mp4. With --stills, out/brick_press_stills.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
from sheet import *
import shape, walk
from walk import LEVER, PUSH, KEYS
FIG = {'man': shape.man(), 'woman': shape.woman()}; PATH = find('Objects3d/Building/', 'brick_press.s3o'); SPIN = 24.        # degrees a second
WORK = {k: walk.work(F) for k, F in FIG.items()}; PUSHES = {k: walk.push(k, F, 1) for k, F in FIG.items()}
def posed(ps, f):
    """turns at frame f of a list of (frames, x, y), straight from each to the next"""
    full, x, y = [], {}, {}
    for n, a, b in ps: x, y = {**x, **a}, {**y, **b}; full.append((n, x, y))
    f %= sum(p[0] for p in full); i = 0
    while f >= full[i][0]: f -= full[i][0]; i += 1
    a, b, k = full[i - 1], full[i], f / full[i][0]; m = lambda p, q: {n: p.get(n, 0) * (1 - k) + v * k for n, v in q.items()}; X, Y = m(a[1], b[1]), m(a[2], b[2]); return {n: turn('y', Y.get(n, 0)) @ turn('x', X.get(n, 0)) for n in {*X, *Y}}
def worker(kind, i, at, yaw, pose, drop=0.): T, tex, x, z = person(kind, pose, at[0], at[2], yaw, **(MEN if kind == 'man' else WOMEN)[i]); T = T.copy(); T[..., 1] += at[1] + drop; return T, tex, x, z
def places():
    import struct; d = open(PATH, 'rb').read(); got = {}
    def piece(o, at): q = struct.unpack('<10i3f', d[o:o + 52]); n = d[q[0]:d.index(b'\0', q[0])].decode(); at = at + np.array(q[10:]); got[n] = at; [piece(struct.unpack('<i', d[q[2] + 4 * k:q[2] + 4 * k + 4])[0], at) for k in range(q[1])]
    piece(struct.unpack('<i', d[36:40])[0], np.zeros(3)); return got
AT = places()
def scene(f, kinds=('man', 'woman', 'man'), roof=True, clay=8, formed=12):
    c = f % (LEVER['frames'] * len(LEVER['steps'])) / LEVER['frames']; i = int(c); down = LEVER['steps'][i - 1] * (1 - c + i) + LEVER['steps'][i] * (c - i); a = SPIN * f / 30
    hide = lambda p: (p.startswith('clay') and int(p[4:]) > clay) or (p.startswith('formed') and int(p[6:]) > formed) or (not roof and p in ('2', '3', '4')) or p in ('sweep', 'lever', 'plunger'); moved = {'sweep': turn('y', a), 'lever': turn('z', -down)}
    T, t, _ = model(PATH, lambda p: not hide(p)); tex = textures(*t); P, _, _ = model(PATH, lambda p: p == 'plunger'); P = P.copy(); P[..., 1] -= 3.2 * np.sin(np.radians(down)); s = [(*ground_plate('brick_press_plate.png', 9, 6), 0, 0), (T, tex, 0, 0), (P, tex, 0, 0)]
    for p in ('sweep', 'lever'): Q, _, _ = model(PATH, lambda q: q == p, moved); s.append((Q, tex, 0, 0))
    if not roof: Q, _, _ = model(PATH, lambda q: q == '4'); s.append((Q[Q[..., 0].min(1) > 20], tex, 0, 0))
    M = turn('y', a); r = M @ (AT['pugman'] - AT['sweep']); k = kinds[2]; g = f / 30 * np.radians(SPIN) * np.hypot(r[0], r[2]) / PUSH[k]['cycle'] % 1 * KEYS; i = int(g); (x0, d0), (x1, d1) = PUSHES[k][i], PUSHES[k][(i + 1) % KEYS]; pose = {n: turn('x', x0[n] * (1 - g + i) + x1[n] * (g - i)) for n in x0}
    return s + [worker(kinds[0], 1, AT['moulder'], 0, posed(WORK[kinds[0]]['mould'], f)), worker(kinds[1], 2 if kinds[1] == 'woman' else 0, AT['presser'], -90, posed(WORK[kinds[1]]['lever'], f)), worker(k, 3, AT['sweep'] + r, a + 170, pose, d0 * (1 - g + i) + d1 * (g - i))]
if __name__ == '__main__':
    if '--stills' in sys.argv:
        o = Image.new('RGB', (2100, 1900), GROUND); o.paste(draw(scene(30), -.3, .85, 10.5, 1400, 800, 700, 400), (0, 0)); o.paste(draw(works('brick_clamp', burning=1, fire=1, faggot=6) + [man(2, 27, 20, 20)], -.42, .42, 12.5, 700, 800, 340, 500), (1400, 0))
        o.paste(draw(works('brick_clamp', burning=1, faggot=12, pile=6), 2.5, .6, 9., 700, 550, 350, 300), (0, 800)); o.paste(draw(works('brick_clamp', red=14, pile=3, faggot=2), -.42, .42, 9., 700, 550, 330, 330), (700, 800)); o.paste(draw(works('brick_kiln', burning=1, fire=1, faggot=8, pile=18), -.3, .75, 7., 700, 550, 360, 330), (1400, 800))
        for i, f in enumerate((6, 30)): o.paste(draw(scene(f, roof=False, kinds=('woman', 'man', 'man') if i else ('man', 'woman', 'woman')), -.25, .35, 10.5, 1050, 540, 560, 310), (1050 * i, 1360))
        o.save(ART_OUT + 'brick_press_stills.png'); sys.exit()
    import subprocess; from multiprocessing import Pool; N = 200; S = '/tmp/press/'; os.makedirs(S, exist_ok=True)
    def frame(k): draw(scene(k), -.3, .8, 7.6, 960, 600, 480, 300).save(S + '%03d.png' % k)
    with Pool() as p: p.map(frame, range(N))
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', '30', '-i', S + '%03d.png', '-c:v', 'libx264', '-crf', '19', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', ART_OUT + 'brick_press.mp4'], check=True)
