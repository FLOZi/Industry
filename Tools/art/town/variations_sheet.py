"""The cottage's whole variations beside the first one, to look at: out/cottage_variations_sheet.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
from options_sheet import *
def house(name, x=0., z=0., yaw=0., wood=0, stage=4, **look):
    seen = {'option_%s_%s' % q for q in dict(dict(door='green', stack='mid', porch='none', gable='plain'), **look).items()}
    def on(n): return stage == 4 and int(n[6:]) <= wood if n.startswith('faggot') else n.rsplit('_', 1)[0] in seen and int(n[-1]) <= stage if n.startswith('option') else not n.isdigit() or int(n) <= stage
    T, t, _ = model(find('Objects3d/Building/', name + '.s3o'), on); M = turn('y', yaw); T = T.copy(); T[..., :3] = T[..., :3] @ M.T; T[..., 3:6] = T[..., 3:6] @ M.T; return T, textures(*t), x, z
if __name__ == '__main__':
    N = 'res_cottage_leanto'; o = Image.new('RGB', (2100, 2560), GROUND); d = ImageDraw.Draw(o); F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 22); say = lambda x, y, t: d.text((x, y), t, font=F, fill=(250, 246, 230))
    def show(S, yaw, pitch, k, w, h, cx, cy, x, y, t): o.paste(draw(S, yaw, pitch, k, w, h, cx, cy), (x, y)); say(x + 14, y + 10, t)
    show([P, house(N, wood=5), man('man', 1, 30, 36, 30)], -.45, .35, 8.6, 1050, 640, 500, 480, 0, 0, 'the front: the first cottage\'s, under a lower ridge')
    show([P, house(N), man('woman', 1, -30, -38, 160)], 2.6, .35, 8.6, 1050, 640, 540, 480, 1050, 0, 'the back')
    show([P, house(N, stack='none', gable='coped', porch='leanto', door='red'), man('man', 0, -62, -14, 260)], -1.35, .12, 11.5, 1050, 640, 480, 560, 0, 640, 'the end, with copings, a porch and no middle stack')
    show([P, house(N, stack='none', gable='coped', butt='yes')], 2.75, .75, 8.2, 1050, 640, 540, 400, 1050, 640, 'from above')
    for i in (1, 2, 3): show([P, house(N, stage=i)], 2.6 if i == 1 else -.5 if i == 2 else 2.6, .6, 6., 700, 460, 350, 290, 700 * (i - 1), 1280, 'stage %d' % i)
    show([(P[0], P[1], -62, 0), house('res_cottage', -62), (P[0], P[1], 62, 0), house(N, 62), man('man', 2, 0, 40)], -.1, .25, 4.6, 1050, 460, 520, 340, 0, 1740, 'beside the first')
    rng = np.random.default_rng(3); pick = lambda a: a[rng.integers(len(a))]; S = []
    for i in range(8):
        k = dict(door=pick(['green', 'red', 'blue', 'wood']), stack=pick(['mid', 'mid', 'none']), porch=pick(['none', 'none', 'leanto', 'hood']), gable=pick(['plain', 'coped']), **{q: pick(['yes', 'no', 'no']) for q in ('butt', 'bench')}, wood=int(rng.integers(0, 9))); x, z, w = (i % 4) * 125 - 187, (i // 4) * 105, pick([0., 0., np.pi]) if i // 4 == 0 else 0.
        M = turn('y', w); g = P[0].copy(); S += [(g, P[1], x, z), house(['res_cottage', N][(i + i // 4) % 2], x, z, w, **k)]
    show(S, -.3, .75, 2.3, 1050, 460, 520, 200, 1050, 1740, 'the two mixed, with options picked at random')
    o.crop((0, 0, 2100, 2200)).save(ART_OUT + 'cottage_variations_sheet.png')
