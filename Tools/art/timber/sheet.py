"""The timber yard with its folk, to look at before it goes in the game: out/timber_sheet.png, and with --film out/sawing.mp4"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
import walk, shape
from folk_sheet import *
from model import MODELS
FIG = {'man': shape.man(), 'woman': shape.woman()}; STROKE = 2.3
def reach(F, up, fwd, lean):
    """arms to a handle at this height and distance, with the body bent forward by lean degrees"""
    M = turn('x', lean); T, S = np.array(F.joints['torso'][1], float), np.array(F.joints['back'][1], float); g = M.T @ (np.array([0, up, fwd]) - T) + T; c = np.array(F.joints['carry'][1], float); return walk.reach(F, 'carry', 'lr', g[1] - c[1], g[2] - c[2])
def sawyer(kind, look, place, t, below):
    F = FIG[kind]; lift = STROKE * np.sin(t); lean = (4 - 4 * lift) if not below else 0; h = (21.2 if not below else 2.) + lift - place[1]; a = reach(F, h, 3.2 if not below else 3.4, lean); pose = {n: turn('x', v) for n, v in a.items()}; pose['torso'] = turn('x', lean); pose['head'] = turn('x', -lean * .4 if not below else -22)
    T, tex, x, z = person(kind, pose, place[0], place[2], 90 if not below else -90, **look); T = T.copy(); T[..., 1] += place[1]; return T, tex, x, z
def scene(t, men=((0, 'man'), (2, 'man')), hide=()):
    p = MODELS['saw_pit'][3]; path = find('Objects3d/Building/', 'saw_pit.s3o'); up = STROKE * np.sin(t); T, tex, _ = model(path, lambda n: n != 'saw' and n not in hide); B, _, _ = model(path, lambda n: n == 'saw'); B = B.copy(); B[..., 1] += up; tex = textures(*tex)
    s = [(T, tex, 0, 0), (B, tex, 0, 0)] + [sawyer(k, (MEN if k == 'man' else WOMEN)[i], p[w], t, w == 'pitman') for (i, k), w in zip(men, ('sawyer', 'pitman'))]
    # there is ground in the game, and nothing under it is seen: so cut away here what is below
    for i in range(2, 4): q = s[i][0]; s[i] = (q[q[..., 1].max(1) > .3], *s[i][1:])
    return s
if __name__ == '__main__':
    pit, shed = (*ground_plate('saw_pit_plate.png', 7, 5), 0., 0.), (*ground_plate('woodmans_shelter_plate.png', 9, 5), 0., 0.); t, tex, _ = model(find('Objects3d/Building/', 'woodmans_shelter.s3o')); S = (t, textures(*tex), 0, 0); o = Image.new('RGB', (2000, 2050), GROUND); w = lambda k, i, x, z, y=0.: person(k, yaw=y, x=x, z=z, **(MEN if k == 'man' else WOMEN)[i])
    o.paste(draw([shed, S, w('man', 1, -26, 22, 20), w('woman', 2, 50, 24, -30)], -.42, .42, 8.6, 1240, 660, 610, 430), (0, 0)); o.paste(draw([shed, S], .5, .3, 6.2, 760, 660, 390, 410), (1240, 0))
    o.paste(draw([pit] + scene(1.2), -.35, .5, 11.2, 1240, 760, 600, 470), (0, 660)); o.paste(draw([pit] + scene(-1.2, ((1, 'man'), (0, 'man'))), 1.05, .42, 13, 760, 760, 300, 480), (1240, 660))
    o.paste(draw([pit] + scene(.5), 2.8, .45, 9.6, 1000, 630, 500, 390), (0, 1420)); far = [shed, S, w('man', 1, -26, 22, 20)] + [(a, b, x + 135, z + 10) for a, b, x, z in [pit] + scene(1.)]; o.paste(draw(far, -.3, .8, 3.9, 1000, 630, 270, 330), (1000, 1420)); o.save(ART_OUT + 'timber_sheet.png')
    if '--film' in sys.argv:
        import subprocess; from multiprocessing import Pool; N = 48
        def frame(k): draw([pit] + scene(2 * np.pi * k / N), -.3 + .0, .46, 13, 900, 640, 330, 400).save('/tmp/saw/%03d.png' % k)
        os.makedirs('/tmp/saw', exist_ok=True)
        with Pool() as p: p.map(frame, range(N))
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-stream_loop', '3', '-framerate', '30', '-i', '/tmp/saw/%03d.png', '-c:v', 'libx264', '-crf', '18', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', ART_OUT + 'sawing.mp4'], check=True)
