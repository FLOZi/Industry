"""The horse's walk, worked out from the ground up, as the folk's is (../folk/walk.py): a hoof that is down goes back exactly as fast as the horse goes
forward. Four beats: near hind, near fore, off hind, off fore. Writes out/LuaRules/Configs/horse_walk.lua, and with --film out/horse_walk.mp4"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
import numpy as np, shape
KEYS = 8
GAIT = dict(cycle=12.4, down=.62, lift=dict(f=1.25, h=1.0))                    # elmos in a whole stride; the part of it that a hoof is down; how high it is lifted
PHASE = dict(lh=0., lf=.25, rh=.5, rf=.75); J = {k: np.array(v[1], float)[1:] for k, v in shape.joints().items()}
LEG = dict(f=('arm', 'shin', 'foot'), h=('thigh', 'gaskin', 'hock', 'toe'))
rot = lambda v, a: np.array([np.cos(a) * v[0] - np.sin(a) * v[1], np.sin(a) * v[0] + np.cos(a) * v[1]])   # (y, z) turned about x
def put(kind, goal):
    """turns about x (radians) that put the fetlock there, from the top joint. Behind, stifle and hock bend together, as a horse's must"""
    n = ['l' + p for p in LEG[kind]]; p = [J[k] for k in n]; best = None; b = np.linspace(-.1 if kind == 'f' else -.45, 2.0, 500)
    def end(q): # where the fetlock is for a bend q, with the top joint unturned
        if kind == 'f': return p[1] - p[0] + np.stack(rot(p[2] - p[1], q), -1)
        return p[1] - p[0] + np.stack(rot(p[2] - p[1], q), -1) + np.stack(rot(p[3] - p[2], q - q * 1.0), -1) * 1.
    E = end(b) if kind == 'f' else np.array([p[1] - p[0] + rot(p[2] - p[1], q) + (p[3] - p[2]) for q in b]); d = np.hypot(*E.T); w = np.hypot(*goal); i = np.argmin(np.abs(d - w) + 1e-3 * np.abs(b)); q = b[i]; e = E[i]; t = np.arctan2(goal[1], goal[0]) - np.arctan2(e[1], e[0]); t = (t + np.pi) % (2 * np.pi) - np.pi
    return (t, q) if kind == 'f' else (t, q, -q)
def pose(t):
    """(turns {piece: (axis, degrees)}, how far the body drops) at t, 0 to 1, of the stride"""
    g = GAIT; T = {}; drop = -0.6 - 0.2 * np.cos(4 * np.pi * (t + 0.25)); half = g['cycle'] * g['down'] / 2
    for leg, ph in PHASE.items():
        side, kind = leg; p = (t + ph) % 1; top, low = J[side + LEG[kind][0]], J[side + LEG[kind][-1]]; back = -.2 if kind == 'f' else .2
        if p < g['down']: z = half * (1 - 2 * p / g['down']); y = 0.; f = np.clip((p / g['down'] - .78) / .22, 0, 1); flex = 24 * f; y += .55 * f ** 1.5                            # the heel comes up before the toe leaves
        else: q = (p - g['down']) / (1 - g['down']); z = half * -np.cos(np.pi * q) - .35 * np.sin(2 * np.pi * q); y = g['lift'][kind] * np.sin(np.pi * q) ** .8 * (1.2 - .4 * q) + .55 * (1 - q) ** 2.5; flex = 24 + 32 * np.sin(np.pi * min(q * 1.25, 1)) - 24 * min(q * 1.25, 1) - 6 * max(q - .8, 0) / .2 * (q < .999)
        a = put(kind, low - top + [y - drop, z + back]); a = np.degrees(a)
        for n, d in zip(LEG[kind], a): T[side + n] = ('x', d)
        T[side + LEG[kind][-1]] = ('x', flex - a.sum())
    c = np.cos(4 * np.pi * (t - .06)); T['neck'] = ('x', 9 + 3.5 * c); T['head'] = ('x', -3 - 2. * c); T['body'] = ('z', 1.1 * np.sin(2 * np.pi * t)); T['tail'] = ('z', 5 * np.sin(2 * np.pi * (t - .1))); return T, drop
def between(t):
    """as a script does it: straight from key to key"""
    k = t % 1 * KEYS; i = int(k); a, b = pose(i / KEYS), pose((i + 1) / KEYS); f = k - i; return {n: (x, d + (b[0][n][1] - d) * f) for n, (x, d) in a[0].items()}, a[1] + (b[1] - a[1]) * f
if __name__ == '__main__':
    from paths import *
    slide = []
    for k in range(64):                                                        # how far a hoof that is down strays from the ground under it
        T, drop = between(k / 64)
        for leg, ph in PHASE.items():
            p = (k / 64 + ph) % 1
            if p > GAIT['down'] * .75: continue
            side, kind = leg; at = np.array(J[side + LEG[kind][0]]); a = 0.
            for n, m in zip(LEG[kind], LEG[kind][1:]): a += np.radians(T[side + n][1]); at = at + rot(J[side + m] - J[side + n], a)
            slide.append((at[0] + drop - J[side + LEG[kind][-1]][0], at[1] + GAIT['cycle'] * p))
    print('hooves: off the ground by', np.abs(np.array(slide)[:, 0]).max().round(2))
    os.makedirs(ART_OUT + 'LuaRules/Configs', exist_ok=True); num = lambda v: ('%.1f' % v).rstrip('0').rstrip('.').replace('-0', '-0') if abs(v) >= .05 else '0'
    with open(ART_OUT + 'LuaRules/Configs/horse_walk.lua', 'w') as f:
        f.write('-- Made by Tools/art/horse/walk.py: change it there. The walk of Objects3d/Folk/horse.s3o, set out as folk_walk.lua is: cycle is how many elmos it goes in a\n-- whole stride, and each pose has drop, how far the piece body is from standing height, and turns in degrees about x and z.\nreturn {\n\tcycle = %g,\n\tposes = {\n' % GAIT['cycle'])
        for i in range(KEYS): T, drop = pose(i / KEYS); f.write('\t\t{ drop = %.2f, %s },\n' % (drop, ', '.join('%s = { %s }' % (a, ', '.join('%s = %s' % (n, num(v)) for n, (x, v) in T.items() if x == a)) for a in 'xz')))
        f.write('\t},\n}\n')
    if '--film' in sys.argv:
        import sheet; from render import *; import subprocess; os.makedirs('/tmp/horse', exist_ok=True); M = lambda T: {n: turn(*v) for n, v in T.items()}; n = 32
        for i in range(n):
            T, drop = between(i / n); m = M(T); a = draw([sheet.horse(pose=m, drop=drop)], np.pi / 2, .12, 20, 640, 440, 330, 400); b = draw([sheet.horse(pose=m, drop=drop)], .7, .35, 20, 560, 440, 270, 370); o = Image.new('RGB', (1200, 440)); o.paste(a, (0, 0)); o.paste(b, (640, 0)); o.save('/tmp/horse/%03d.png' % i)
