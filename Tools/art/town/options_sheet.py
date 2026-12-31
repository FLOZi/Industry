"""The cottage with its options, to look at: out/cottage_options_sheet.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
from folk_sheet import *
from PIL import ImageDraw, ImageFont
def cottage(x=0., z=0., yaw=0., wood=0, **look):
    seen = {'option_%s_%s' % q for q in dict(dict(door='green', stack='mid', back='plain'), **look).items()}
    T, t, _ = model(find('Objects3d/Building/', 'res_cottage.s3o'), lambda n: int(n[6:]) <= wood if n.startswith('faggot') else not n.startswith('option') or n.rsplit('_', 1)[0] in seen); M = turn('y', yaw); T = T.copy(); T[..., :3] = T[..., :3] @ M.T; T[..., 3:6] = T[..., 3:6] @ M.T; return T, textures(*t), x, z
P = (*ground_plate('res_cottage_plate.png', 8, 6), 0., 0.)
def man(k, i, x, z, yaw=0): return person(k, yaw=yaw, x=x, z=z, **(MEN if k == 'man' else WOMEN)[i])
if __name__ == '__main__':
    o = Image.new('RGB', (2100, 3340), GROUND); d = ImageDraw.Draw(o); F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 22); say = lambda x, y, t: d.text((x, y), t, font=F, fill=(250, 246, 230))
    A = [({}, 'as now'), (dict(porch='leanto', door='red', stack='none'), 'lean-to porch, red door, no middle stack'), (dict(porch='hood', door='blue', gable='coped'), 'stone hood, blue door, raised copings'),
         (dict(door='wood', butt='yes', wood=8), 'bare door, water butt, 8 firewood (full)'), (dict(porch='leanto', gable='coped', bench='yes', butt='yes', stack='none'), 'lean-to, copings, bench, butt'), (dict(porch='hood', door='red', bench='yes', wood=3), 'hood, red door, bench, 3 firewood')]
    for i, (k, t) in enumerate(A): x, y = 700 * (i % 3), 440 * (i // 3); o.paste(draw([P, cottage(**k), man('man', i % 4, 30, 36, 30)], -.38, .42, 6., 700, 440, 345, 300), (x, y)); say(x + 14, y + 10, t)
    o.paste(draw([P, cottage(porch='leanto', door='red', butt='yes', wood=7, gable='coped'), man('woman', 1, 14, 34, 20)], -.45, .3, 15., 1050, 620, 720, 460), (0, 880)); say(14, 890, 'close to')
    o.paste(draw([P, cottage(porch='hood', door='blue', bench='yes', gable='coped', stack='none'), man('man', 0, -8, 32, 20)], .5, .3, 15., 1050, 620, 330, 460), (1050, 880)); say(1064, 890, 'the other side')
    o.paste(draw([P, cottage(gable='coped', stack='none', porch='leanto')], 2.7, .5, 6., 700, 440, 350, 260), (0, 1500)); say(14, 1510, 'back, no middle stack')
    rng = np.random.default_rng(7); pick = lambda a: a[rng.integers(len(a))]; S = []
    for i in range(6): k = dict(door=pick(['green', 'red', 'blue', 'wood']), stack=pick(['mid', 'mid', 'none']), porch=pick(['none', 'none', 'leanto', 'hood']), gable=pick(['plain', 'coped']), back=pick(['plain', 'plain', 'leanto']), **{q: pick(['yes', 'no', 'no']) for q in ('butt', 'bench')}, wood=int(rng.integers(0, 9))); x, z = (i % 3) * 125 - 125, (i // 3) * 95; S += [(P[0], P[1], x, z), cottage(x, z, **k)]
    o.paste(draw(S, -.3, .75, 3.7, 1400, 730, 660, 250), (700, 1500)); say(714, 1510, 'six picked at random')
    L = dict(back='leanto'); o.paste(draw([P, cottage(**L), man('woman', 1, -30, -44, 160)], 2.6, .35, 8.6, 1050, 640, 540, 460), (0, 2230)); say(14, 2240, 'a lean-to along the back')
    o.paste(draw([P, cottage(porch='leanto', gable='coped', stack='none', door='red', **L), man('man', 0, -62, -22, 260)], -1.35, .15, 11.5, 1050, 640, 480, 560), (1050, 2230)); say(1064, 2240, 'the end, with copings and a porch')
    for i in (1, 2, 3):
        T, t, _ = model(find('Objects3d/Building/', 'res_cottage.s3o'), lambda n: n.startswith(('option_back_leanto', 'option_stack_mid')) and int(n[-1]) <= i or n.isdigit() and int(n) <= i)
        o.paste(draw([P, (T, textures(*t), 0., 0.)], 2.6, .6, 6., 700, 470, 350, 290), (700 * (i - 1), 2870)); say(700 * (i - 1) + 14, 2880, 'stage %d' % i)
    o.save(ART_OUT + 'cottage_options_sheet.png')
