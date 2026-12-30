"""Pushing the mill round, to look at before it goes in the game: out/tailpole_sheet.png, and with --film out/tailpole.mp4
(a man one way and a woman the other). It goes by the numbers in Scripts/Post_Mill.lua and by the poses, as the game does."""
import os, re, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
import walk, shape
from folk_sheet import *
SCRIPT = open(GAME_DIR + 'Scripts/Post_Mill.lua').read(); number = lambda name: float(re.search(r'local %s = math.rad\((.+?)\)' % name, SCRIPT).group(1))
SPEED, ARC, LEAN = number('TURN_SPEED'), number('ARC'), number('LEAN') # degrees a second, degrees
FIG = {'man': shape.man(), 'woman': shape.woman()}; MILL = find('Objects3d/Building/', 'post_mill.s3o'); TEX_MILL = textures('post_mill.png', 'post_mill2.png'); PLATE = (*ground_plate('post_mill_plate.png', 9, 14), 0., 0.)
WAYS = {(k, left): walk.push(k, F, left) for k, F in FIG.items() for left in (1, -1)}; ELMOS = np.radians(SPEED) / 30 * walk.POLE['out'] # a frame
def pusher(kind, look, angle, way, gone):
    """whoever pushes, with the body turned to this angle, on their way to more of it (way 1) or less, after walking so many elmos"""
    ps = WAYS[kind, way]; t = gone / walk.PUSH[kind]['cycle'] * len(ps); i = int(t); f = t - i; (a, da), (b, db) = ps[i % len(ps)], ps[(i + 1) % len(ps)]
    M = turn('y', angle); at = M @ [way * walk.POLE['ahead'], 0, -walk.POLE['out']] + [0, 0, 40]
    T, tex, x, z = person(kind, {n: turn('x', a[n] * (1 - f) + b[n] * f) for n in a}, at[0], at[2], angle - 90 * way, **look); T[..., 1] += da * (1 - f) + db * f; return T, tex, x, z
def scene(angle, way, gone, kind='man', look=0, sails=0.):
    T, _, _ = model(MILL, None, {'buck': turn('y', angle), 'shaft': turn('x', -LEAN), '5': turn('z', sails)}); return [PLATE, (T, TEX_MILL, 0., 0.), pusher(kind, (MEN if kind == 'man' else WOMEN)[look], angle, way, gone)]
def view(items, yaw, pitch, scale, w, h, at): # with this place on the ground (or above it) in the middle
    c, s, cp, sp = np.cos(yaw), np.sin(yaw), np.cos(pitch), np.sin(pitch); return draw(items, yaw, pitch, scale, w, h, w / 2 - (at[0] * c - at[2] * s) * scale, h / 2 + (at[1] * cp - (at[0] * s + at[2] * c) * sp) * scale)
def man_at(items): return (items[2][2], 6., items[2][3])
if __name__ == '__main__':
    o = Image.new('RGB', (1800, 1500), GROUND)
    for r, (kind, way) in enumerate((('man', 1), ('woman', -1), ('man', -1))):
        for c, (gone, yaw) in enumerate(((0., np.pi), (1.6, np.pi), (3.2, np.pi + way * .5), (4.6, np.pi + way * np.pi / 2), (5., 0.6))):
            s = scene(0, way, gone, kind, r); o.paste(view(s, yaw, .12 if c < 4 else 1.2, 24, 360, 500, man_at(s)), (360 * c, 500 * r))
    o.save(ART_OUT + 'tailpole_sheet.png')
    if '--film' in sys.argv:
        import subprocess, shutil; from multiprocessing import Pool
        N = int(2 * ARC / SPEED * 30); STEP = 2 # from one end to the other and back, at 15 pictures a second
        def frame(k):
            f = k * STEP; way = 1 if f < N else -1; done = (f % N) * SPEED / 30; angle = way * (done - ARC); s = scene(angle, way, (f % N) * ELMOS, 'man' if way > 0 else 'woman', 0, f * 2.)
            p = Image.new('RGB', (1160, 480), GROUND); p.paste(view(s, 2.5, .42, 3.1, 520, 480, (0, 38, 0)), (0, 0)); p.paste(view(s, np.pi, .16, 17, 640, 480, man_at(s)), (520, 0)); p.save('/tmp/tail/%04d.png' % k)
        shutil.rmtree('/tmp/tail', ignore_errors=True); os.makedirs('/tmp/tail')
        with Pool() as p: p.map(frame, range(2 * N // STEP))
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', '15', '-i', '/tmp/tail/%04d.png', '-c:v', 'libx264', '-crf', '20', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', ART_OUT + 'tailpole.mp4'], check=True)
