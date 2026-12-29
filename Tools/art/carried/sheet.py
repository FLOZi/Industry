"""Folk with what they carry: out/carried_sheet.png, and with --film out/carried_walk.mp4"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
import build, walk, shape
from folk_sheet import *
SHAPES = build.flat(); FIG = {'man': shape.man(), 'woman': shape.woman()}; KEYS = {k: walk.keys(k, F) for k, F in FIG.items()}; CT = textures('carried.png')
THINGS = dict(bricks=('hod', 'rshoulder', ['hod']), timber=('shoulder', 'rshoulder', ['planks']), logs=('shoulder', 'rshoulder', ['log']), flour=('sack', 'rshoulder', ['sack']), wheat=('arms', 'carry', ['sheaf']), bread=('arms', 'carry', ['basket'] + ['loaf_%d' % i for i in range(1, 6)]))
def laden(kind, look, thing, t=None, x=0., z=0., yaw=0.):
    F = FIG[kind]; tu, drop = walk.between(KEYS[kind], t) if t is not None else ({}, 0.); tu = dict(tu); pose, at, names = THINGS[thing]
    for n, a in walk.hold(F, pose).items(): tu[n] = ('x', a)
    M = {n: turn(a, v) for n, (a, v) in tu.items()}; body = person(kind, M, x, z, yaw, **look); body[0][..., 1] += drop
    m, p, chain = np.eye(3), np.zeros(3), [at]
    while F.joints[chain[-1]][0]: chain.append(F.joints[chain[-1]][0])
    up = np.zeros(3)
    for n in chain[::-1]: here = np.array(F.joints[n][1], float); p = p + m @ (here - up); m = m @ M.get(n, np.eye(3)); up = here
    T = np.concatenate([SHAPES[n] for n in names]).reshape(-1, 3, 8).copy(); Y = turn('y', yaw); T[..., :3] = (T[..., :3] @ m.T + p + [0, drop, 0]) @ Y.T; T[..., 3:6] = T[..., 3:6] @ m.T @ Y.T; return [body, (T, CT, x, z)]
if __name__ == '__main__':
    o = Image.new('RGB', (1980, 1500), GROUND); L = {'man': MEN, 'woman': WOMEN}
    for i, thing in enumerate(THINGS):
        for r, (kind, yaw) in enumerate((('man', 32), ('woman', -32), ('man', 200))): o.paste(draw(laden(kind, L[kind][(i + r) % 4], thing, .12 * i if r else None, yaw=-yaw), 0, .28, 25, 330, 500, 165, 440), (330 * i, 500 * r))
    o.save(ART_OUT + 'carried_sheet.png')
    if '--film' in sys.argv:
        import subprocess; from multiprocessing import Pool
        def frame(k):
            f = Image.new('RGB', (1380, 520), GROUND)
            for i, thing in enumerate(THINGS): kind = ('man', 'woman')[i % 2]; f.paste(draw(laden(kind, L[kind][i % 4], thing, .6 * k / walk.GAIT[kind]['cycle']), -.7, .3, 19, 230, 520, 105, 420), (230 * i, 0))
            f.save('/tmp/laden/%04d.png' % k)
        os.makedirs('/tmp/laden', exist_ok=True)
        with Pool() as p: p.map(frame, range(116))
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', '30', '-i', '/tmp/laden/%04d.png', '-c:v', 'libx264', '-crf', '18', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', ART_OUT + 'carried_walk.mp4'], check=True)
