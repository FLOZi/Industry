"""The walk, worked out from the ground up: a foot that is down moves back exactly as fast as the walker goes
forward, so it does not slide, and the hips and knees are turned to suit (KEYS poses to a cycle, and straight
turns between them, as a script does it). Makes out/LuaRules/Configs/folk_walk.lua, which
Scripts/Folk.lua plays, and with --film also out/folk_walk.mp4, at several speeds side by side."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
import numpy as np, shape
KEYS = 6
# cycle: elmos covered in two steps; down: the part of the cycle a foot is on the ground; lift: how high it is carried
GAIT = dict(man=dict(cycle=11.6, down=.53, lift=1.0, arm=24, elbow=22, sway=4), woman=dict(cycle=8.8, down=.55, lift=.7, arm=15, elbow=14, sway=5))
def leg(F, side, y, z):
    """hip and knee turns (degrees about x; minus is forward) to put the ankle at y, z from the hip"""
    H, K, A = (np.array(F.joints[side + n][1], float)[1:] for n in ('thigh', 'leg', 'foot')); a, b = K - H, A - K; la, lb = np.hypot(*a), np.hypot(*b); d = min(np.hypot(y, z), (la + lb) * .998)
    ang = lambda v: np.arctan2(-v[1], -v[0])                       # 0 is straight down, plus is behind
    hip = np.arctan2(-z, -y) - np.arccos(np.clip((la * la + d * d - lb * lb) / (2 * la * d), -1, 1)); bend = np.pi - np.arccos(np.clip((la * la + lb * lb - d * d) / (2 * la * lb), -1, 1))
    t = hip - ang(a); return np.degrees(t), np.degrees(hip + bend - ang(b) - t)
def pose(kind, F, t, gait=None):
    """(turns, how far the hips drop) at t, 0 to 1, of the cycle"""
    g = gait or GAIT[kind]; J = F.joints; turns = {}; drop = -.42 - .16 * np.cos(4 * np.pi * (t - .02)) if kind == 'man' else -.3 - .12 * np.cos(4 * np.pi * (t - .02)); half = g['cycle'] * g['down'] / 2; drop -= g.get('low', 0); back = g.get('back', 0)
    for side, off in (('l', 0.), ('r', .5)):
        p = (t + off) % 1; hy, hz = J[side + 'thigh'][1][1:]; ay, az = J[side + 'foot'][1][1:]; L = sum(np.linalg.norm(np.subtract(J[side + a][1], J[side + b][1])[1:]) for a, b in (('thigh', 'leg'), ('leg', 'foot')))
        if p < g['down']: z = half * (1 - 2 * p / g['down']); y = 0.
        else: q = (p - g['down']) / (1 - g['down']); z = half * -np.cos(np.pi * q) - .5 * np.sin(2 * np.pi * q) * (half * .28); y = g['lift'] * np.sin(np.pi * q) ** .8 * (1.15 - .5 * q)
        z -= back; up = hy + drop - ay; reach = np.sqrt(max((L * .995) ** 2 - z * z, .1)); y = max(y, up - reach)        # on its toes, or its heel, if it can't reach
        hip, knee = leg(F, side, -(up - y), z + (az - hz) * .0); pitch = (28 * np.clip((p - .36) / (g['down'] - .36), 0, 1) if p < g['down'] else 28 * np.clip(1 - (p - g['down']) / .16, 0, 1) - 16 * np.clip((p - .84) / .16, 0, 1)) - (16 * np.clip(1 - p / .07, 0, 1) if p < .07 else 0)
        turns[side + 'thigh'] = ('x', hip); turns[side + 'leg'] = ('x', knee); turns[side + 'foot'] = ('x', pitch - hip - knee)
        s = np.cos(2 * np.pi * p); turns[side + 'uparm'] = ('x', g['arm'] * s + 2); turns[side + 'loarm'] = ('x', -g['elbow'] * (1 - .75 * s))        # an arm goes with the other leg
    c = np.cos(2 * np.pi * t); turns['pelvis'] = ('y', -g['sway'] * c); turns['torso'] = ('y', 1.9 * g['sway'] * c); turns['head'] = ('y', -.9 * g['sway'] * c)
    if kind == 'woman': turns['skirt'] = ('y', -1.2 * g['sway'] * np.cos(2 * np.pi * (t - .08)))
    return turns, drop
# where the hands are when something is carried: from the piece it is on, up and forward. One hand (r) or both
HOLD = dict(hod=('rshoulder', 'r', -2.7, 1.2), shoulder=('rshoulder', 'r', -.05, 2.3), sack=('rshoulder', 'r', .1, 1.9), arms=('carry', 'lr', -.85, .15))
PUSHED = dict(barrow=9., cart=13.)                                           # how far they lean to one of these. Their hands are where carts.py has them: 6.2 up, 2 in front
def hold(F, name):
    """turns of the arms (degrees about x) that put the hand, or both, there: tried one by one"""
    if name in PUSHED: q = np.radians(PUSHED[name]); T, c = (np.array(F.joints[k][1], float) for k in ('torso', 'carry')); y, z = 6.2 - T[1], 2. - T[2]; return dict(**reach(F, 'carry', 'lr', np.cos(q) * y + np.sin(q) * z + T[1] - c[1], np.cos(q) * z - np.sin(q) * y + T[2] - c[2]), torso=PUSHED[name], head=-.6 * PUSHED[name])
    return reach(F, *HOLD[name])
def reach(F, at, sides, up, fwd):
    J = {k: np.array(v[1], float)[1:] for k, v in F.joints.items()}; goal = J[at] + [up, fwd]; out = {}
    for d in sides:
        S, E, W = J[d + 'uparm'], J[d + 'loarm'], J[d + 'hand']; a, b = np.meshgrid(np.radians(np.arange(-120, 61.)), np.radians(np.arange(-150, 1.)), indexing='ij')
        t = lambda v, k: (np.cos(k) * v[0] - np.sin(k) * v[1], np.sin(k) * v[0] + np.cos(k) * v[1]); e, w = t(E - S, a), t(W - E, a + b); miss = np.hypot(S[0] + e[0] + w[0] - goal[0], S[1] + e[1] + w[1] - goal[1]) + .002 * np.abs(np.degrees(a)); i = np.unravel_index(miss.argmin(), miss.shape)
        out[d + 'uparm'], out[d + 'loarm'] = np.degrees(a[i]), np.degrees(b[i])
    return out
# Work: poses in turn, for ever, as (frames to get there, turns about x, turns about y). The first has all that ever
# moves, and is how the tool is held when it is not in use. Arms on a tool that hangs from the chest stay on it,
# and it is swung by turning the body (minus is to their right)
SAW = dict(cycle=48, steps=8, stroke=2.3)                              # as in Scripts/Saw_Pit.lua
def saw(F, below):
    """one stroke of the pit saw, up and down, for the one on top of the baulk or the one under it: hands on the handle all the way"""
    T, c, ps = np.array(F.joints['torso'][1], float), np.array(F.joints['carry'][1], float), []
    for i in range(1, SAW['steps'] + 1):
        lift = SAW['stroke'] * np.sin(2 * np.pi * i / SAW['steps']); lean = 0. if below else 4 - 4 * lift; q = np.radians(lean); y, z = (10.9 if below else 9.6) + lift - T[1], (3.4 if below else 3.2) - T[2]        # the handle, above their feet and in front of them
        a = reach(F, 'carry', 'lr', np.cos(q) * y + np.sin(q) * z + T[1] - c[1], np.cos(q) * z - np.sin(q) * y + T[2] - c[2]); ps.append((SAW['cycle'] // SAW['steps'], dict(**a, torso=lean, head=-22 if below else -.4 * lean), {}))
    return ps
# The brick press's lever: how high its pin is, how long it is, how far beyond its end they stand, and for each step of one pull,
# how far it is down (degrees). Scripts/Brick_Press.lua and ../bricks/build.py go by the same numbers
LEVER = dict(y=12.4, long=14.4, stand=3.3, frames=8, steps=(-5, 0, 10, 19, 19, 11, 2, -5, -5, -5))
def lever(F):
    ps, c, T = [], np.array(F.joints['carry'][1], float), np.array(F.joints['torso'][1], float)
    for a in LEVER['steps']:
        down = (a + 5) / 24; lean = 2 + 20 * down; q = np.radians(lean); L = LEVER['long'] - .5; y = LEVER['y'] - L * np.sin(np.radians(a)) - T[1]; z = LEVER['stand'] + L * (1 - np.cos(np.radians(a))) - T[2]
        ps.append((LEVER['frames'], dict(**reach(F, 'carry', 'lr', np.cos(q) * y + np.sin(q) * z + T[1] - c[1], np.cos(q) * z - np.sin(q) * y + T[2] - c[2]), torso=lean, head=-.5 * lean + 6), {}))
    return ps
def mould(F):
    """at the bench (its top is 7 up): a lump of clay from the heap on their right, thrown down in the mould, pressed in and struck off, and the brick set down on their left"""
    c, T = np.array(F.joints['carry'][1], float), np.array(F.joints['torso'][1], float)
    def to(frames, y, z, lean, turned, head=0):
        q = np.radians(lean); y, z = y - T[1], z - T[2]; return frames, dict(**reach(F, 'carry', 'lr', np.cos(q) * y + np.sin(q) * z + T[1] - c[1], np.cos(q) * z - np.sin(q) * y + T[2] - c[2]), torso=lean), dict(torso=turned, head=-.3 * turned)
    return [to(16, 8.6, 4.6, 14, -42), to(8, 8.2, 4.8, 18, -42), to(14, 12.2, 3.4, 0, 0), to(4, 8., 4.4, 18, 0), to(8, 8., 5., 20, 0), to(8, 8., 3.8, 14, 0), to(8, 8., 5., 20, 0), to(10, 8.2, 3.8, 14, 0), to(16, 8.6, 4.4, 10, 38), to(6, 7.8, 4.8, 16, 38), to(10, 8.8, 4., 8, 30)]
# A spade: its two ends, up and forward from the chest. It is driven in by bending at the hips, and thrown to their left, where the barrow is
SPADE = dict(grip=(1.3, 1.69), tip=(-2.15, 9.05), lean=44)
# A pick, for stone: swung by the whole body, from above the head to as low as they can bend
PICK = dict(grip=(.25, .5), tip=(3.1, 7.3))
def both(F, tool, right, left):
    """both hands on the shaft of a tool, so far along it: the arms (about x), and turned in to the middle (about y)"""
    g, t = np.array(tool['grip']), np.array(tool['tip']); d = (t - g) / np.linalg.norm(t - g); arms, turned = {}, {}; c = np.array(F.joints['carry'][1], float)
    for side, far, sg in (('r', right, 1), ('l', left, -1)):                       # both hands on the shaft: the arms turned in to the middle, and so longer
        S = np.array(F.joints[side + 'uparm'][1], float); y, z = g + d * far; x = F.joints[side + 'hand'][1][0]; f = z + c[2] - S[2]; arms.update(reach(F, 'carry', side, y, np.hypot(f, x) + S[2] - c[2])); turned[side + 'uparm'] = sg * np.degrees(np.arctan2(abs(x), f))
    return arms, turned
def picking(F):
    arms, turned = both(F, PICK, .2, 2.1); go = lambda frames, lean, head, y=0.: (frames, dict(**arms, torso=lean, head=head), dict(**turned, torso=y))
    return [go(16, -12., 2., 10.), go(6, -19., 6., 12.), go(5, 57., -28.), go(3, 61., -30.), go(9, 46., -22., -5.), go(9, 20., -8., 2.)]
def dig(F):
    arms, turned = both(F, SPADE, .1, 1.3); go = lambda frames, lean, y=0.: (frames, dict(**arms, torso=lean, head=-.45 * lean), dict(**turned, torso=y, head=-.3 * y))
    return [go(14, SPADE['lean'] - 9), go(6, SPADE['lean'] + 2), go(8, SPADE['lean'] + 4), go(12, 24.), go(10, 17., 52.), go(6, 27., 62.), go(14, 20., 10.)]
def work(F):
    on = lambda side, up, fwd: reach(F, 'carry', side, up, fwd)
    return dict(
        hammer=[(12, dict(ruparm=-58, rloarm=-112, luparm=-28, lloarm=-62), dict(torso=-8, head=4)), (4, dict(ruparm=-44, rloarm=-46), dict(torso=5)), (3, {}, {}), (5, dict(ruparm=-48, rloarm=-66), {}), ],
        scythe=[(20, {**on('l', -.85, .5), **on('r', -2.5, 1.5)}, dict(torso=-34, head=20)), (13, {}, dict(torso=36, head=-14)), (3, {}, {})],
        sow=[(13, {**on('l', -1.2, .2), **on('r', -.7, .3)}, dict(torso=6, head=0)), (3, {}, {}), (8, dict(ruparm=-58, rloarm=-22), dict(torso=-20, head=10)), (3, {}, {})],
        axe=[(18, {**on('l', -.8, .5), **on('r', -2.2, 1.1)}, dict(torso=-22, head=24)), (4, {}, {}), (6, {}, dict(torso=62, head=-34)), (7, {}, {})],
        saw=saw(F, False), pit=saw(F, True), lever=lever(F), mould=mould(F), dig=dig(F), pick=picking(F),
        plant=[(16, dict(torso=34, head=-6, luparm=-46, lloarm=-30, ruparm=-40, rloarm=-42), {}), (8, dict(ruparm=-62, rloarm=-14, torso=40), {}), (8, dict(ruparm=-40, rloarm=-42), {}), (8, dict(luparm=-60, lloarm=-14), {})])
# Pushing: a walk bent to something heavy, both hands on it all the while. The only one is the windmill's tailpole, on
# the ground behind it: how far from the post they walk, how high the middle of the pole is there, how much
# higher an elmo nearer the post, how far in front of their feet it is, and half its width.
# ../windmill/pushers.py puts the pieces they stand at in the model by these numbers, and checks them against it
POLE = dict(out=103., high=9.28, slope=.26, ahead=6.4, half=.88)
# low: how far the hips are let down; back: how far behind them the feet are; lean: of the body, and tilt: of the skirt, in degrees
PUSH = dict(man=dict(cycle=8.6, down=.6, lift=.7, arm=0, elbow=0, sway=0, low=.55, back=1.5, lean=33), woman=dict(cycle=7.6, down=.6, lift=.6, arm=0, elbow=0, sway=0, low=.5, back=1.3, lean=30, tilt=9))
def push(kind, F, left):
    """the poses of one cycle, as (turns about x, how far the hips drop). left: 1 with the post on their left, -1 on their right"""
    g = PUSH[kind]; J = {k: np.array(v[1], float) for k, v in F.joints.items()}; q = np.radians(g['lean']); ps = []
    for i in range(KEYS):
        turns, drop = pose(kind, F, i / KEYS, g); x = {n: v for n, (_, v) in turns.items() if n[1:] in ('thigh', 'leg', 'foot')}
        for d, s in (('l', 1), ('r', -1)):
            y, z = POLE['high'] + POLE['slope'] * s * left * J[d + 'hand'][0] * s - drop - J['torso'][1], POLE['ahead'] - POLE['half'] - J['torso'][2]
            x.update(reach(F, 'torso', d, np.cos(q) * y + np.sin(q) * z, np.cos(q) * z - np.sin(q) * y))
        x.update(torso=g['lean'], head=-.6 * g['lean'], **({'skirt': g['tilt']} if 'tilt' in g else {})); ps.append((x, drop))
    return ps
def keys(kind, F): return [pose(kind, F, i / KEYS) for i in range(KEYS)]
def between(ks, t):
    i = int(t % 1 * KEYS); f = t % 1 * KEYS - i; (a, da), (b, db) = ks[i], ks[(i + 1) % KEYS]; return {n: (a[n][0], a[n][1] * (1 - f) + b[n][1] * f) for n in a}, da * (1 - f) + db * f
if __name__ == '__main__':
    import subprocess, cv2
    from multiprocessing import Pool
    from PIL import ImageDraw, ImageFont
    from folk_sheet import *
    figs = {'man': shape.man(), 'woman': shape.woman()}; ks = {k: keys(k, F) for k, F in figs.items()}; SPEEDS = (.6, .8, 1.); FRAMES = 150
    # how far a foot that is flat on the ground slides, with the straight turns between the keys
    for kind, F in figs.items():
        path = []
        for i in range(161):
            t = i / 160; tu, dr = between(ks[kind], t); g = GAIT[kind]; M = lambda a: turn('x', a); h, k, a = (np.array(F.joints['l' + n][1], float) for n in ('thigh', 'leg', 'foot')); w = M(tu['lthigh'][1]); q = h + w @ (k - h) + w @ M(tu['lleg'][1]) @ (a - k); path.append((t, q[1] + dr - a[1], q[2] + g['cycle'] * t))
        planted = np.array([p for p in path if .08 < p[0] < .4]); print(kind, 'planted foot: drifts %.2f elmos, rises %.2f' % (np.ptp(planted[:, 2]), np.ptp(planted[:, 1])))
    with open(ART_OUT + 'LuaRules/Configs/folk_walk.lua', 'w') as f:
        f.write('-- Made by Tools/art/folk/walk.py: change it there. How folk walk: the poses of one cycle (two steps).\n-- cycle: elmos covered in it. Each pose: drop, how far the hips are from standing height, and turns in degrees.\nreturn {\n')
        for kind, name in (('man', 'folk_male'), ('woman', 'folk_female')):
            f.write('\t%s = {\n\t\tcycle = %.4g,\n\t\tposes = {\n' % (name, GAIT[kind]['cycle']))
            for tu, d in ks[kind]: f.write('\t\t\t{ drop = %.2f, x = { %s }, y = { %s } },\n' % (d, ', '.join('%s = %.1f' % (n, v) for n, (a, v) in tu.items() if a == 'x'), ', '.join('%s = %.1f' % (n, v) for n, (a, v) in tu.items() if a == 'y')))
            f.write('\t\t},\n\t\thold = { -- how the arms are when carrying: these stay as they are\n')
            for h in (*HOLD, *PUSHED): f.write('\t\t\t%s = { %s },\n' % (h, ', '.join('%s = %.0f' % i for i in hold(figs[kind], h).items())))
            f.write('\t\t},\n\t\twork = { -- poses one after another, each taking so many frames; what is not named stays put\n')
            for w, ps in work(figs[kind]).items(): f.write('\t\t\t%s = {\n' % w + ('\t\t\t\tcycle = %d, -- all in step\n' % sum(p[0] for p in ps) if w in ('saw', 'pit', 'lever') else '') + ''.join('\t\t\t\t{ frames = %d, x = { %s }, y = { %s } },\n' % (n, *(', '.join('%s = %.0f' % i for i in d.items()) for d in (x, y))) for n, x, y in ps) + '\t\t\t},\n')
            f.write('\t\t},\n\t\tpush = { -- walking bent to a load: as the walk itself, with the hands on it\n')
            for name, left in (('push_west', 1), ('push_east', -1)): f.write('\t\t\t%s = {\n\t\t\t\tcycle = %.4g,\n' % (name, PUSH[kind]['cycle']) + ''.join('\t\t\t\t{ drop = %.2f, x = { %s }, y = {} },\n' % (d, ', '.join('%s = %.1f' % i for i in x.items())) for x, d in push(kind, figs[kind], left)) + '\t\t\t},\n')
            f.write('\t\t},\n\t},\n')
        f.write('}\n')
    if '--film' not in sys.argv: sys.exit()
    rng = np.random.default_rng(4); n = 512; g = np.ones((n, n, 3), np.float32) * (118, 112, 98)
    for r in range(8):
        for c in range(5): x = (c * 102 + r % 2 * 51) % n; cv2.rectangle(g, (x, r * 64), (x + 101, r * 64 + 63), tuple(float(v) for v in np.array((122, 116, 103)) * rng.uniform(.82, 1.12)), -1); cv2.rectangle(g, (x, r * 64), (x + 101, r * 64 + 63), (74, 72, 62), 3)
    g *= 1 + .05 * cv2.GaussianBlur(rng.normal(size=(n, n)).astype(np.float32), (0, 0), 1.2)[..., None] * 3; flat = lambda *v: np.tile(np.float32(v), (n, n, 1)); PAVE = (np.dstack([g, np.full((n, n), 255.)]).astype(np.float32), flat(127.5, 127.5, 255, 255), flat(0, 0, 255, 255))
    def ground(d): q = np.zeros((4, 8)); q[:, :3] = [(-13, 0, 15), (13, 0, 15), (13, 0, -15), (-13, 0, -15)]; q[:, 4] = 1; q[:, 6] = q[:, 0] / 22; q[:, 7] = -(q[:, 2] + d) / 22; return q[[[0, 1, 2], [0, 2, 3]]], PAVE, 0., 0.
    LOOK = {.6: (MEN[0], WOMEN[0]), .8: (MEN[1], WOMEN[1]), 1.: (MEN[2], WOMEN[2])}
    def frame(i):
        o = Image.new('RGB', (1380, 560), GROUND); dr = ImageDraw.Draw(o); font = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 20)
        for c, sp in enumerate(SPEEDS):
            items = [ground(sp * i)]
            for kind, look, x, z in (('man', LOOK[sp][0], -4, -3.5), ('woman', LOOK[sp][1], 4, 3)):
                tu, d = between(ks[kind], sp * i / GAIT[kind]['cycle'] + .3 * (kind == 'woman')); it = person(kind, {n: turn(a, v) for n, (a, v) in tu.items()}, x, z, **look); it[0][..., 1] += d; items.append(it)
            o.paste(draw(items, -.95, .33, 21, 460, 560, 230, 400, light=(-.2, .8, .7)), (460 * c, 0)); dr.text((460 * c + 14, 10), '%.1f elmos a frame%s' % (sp, ''), font=font, fill=(250, 246, 230)); dr.text((460 * c + 14, 36), '%.1f m/s' % (sp * 30 / 8), font=font, fill=(225, 220, 200))
        o.save('/tmp/walk/%04d.png' % i)
    os.makedirs('/tmp/walk', exist_ok=True)
    with Pool() as p: p.map(frame, range(FRAMES))
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', '30', '-i', '/tmp/walk/%04d.png', '-c:v', 'libx264', '-crf', '18', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', ART_OUT + 'folk_walk.mp4'], check=True)
