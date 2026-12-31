"""The weavers' cottages, to look at: out/weavers_sheet.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../town', '../folk', '../artlib')]
from options_sheet import *
PLATE = (*ground_plate('res_weavers_plate.png', 9, 6), 0., 0.) if os.path.exists(find('UnitTextures/', 'res_weavers_plate.png')) else None
PLAINEST = dict(doorl='red', doorm='green', doorr='wood', porch='leanto', endstack='yes')
def row(x=0., z=0., yaw=0., stage=5, wood=0, **look):
    seen = {'option_%s_%s' % q for q in dict(PLAINEST, **look).items()}
    def on(n): return stage == 5 and int(n[6:]) <= wood if n.startswith('faggot') else n.rsplit('_', 1)[0] in seen and int(n[-1]) <= stage if n.startswith('option') else not n.isdigit() or int(n) <= stage
    T, t, _ = model(find('Objects3d/Building/', 'res_weavers.s3o'), on); M = turn('y', yaw); T = T.copy(); T[..., :3] = T[..., :3] @ M.T; T[..., 3:6] = T[..., 3:6] @ M.T; return T, textures(*t), x, z
def options():
    """the options: out/weavers_options_sheet.png"""
    o = Image.new('RGB', (2100, 2700), GROUND); d = ImageDraw.Draw(o); F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 22)
    def show(S, yaw, pitch, k, w, h, cx, cy, x, y, t): o.paste(draw(S, yaw, pitch, k, w, h, cx, cy), (x, y)); d.text((x + 14, y + 10), t, font=F, fill=(250, 246, 230))
    A = [({}, 'as now'), (dict(porch='none', doorl='blue', hoods='yes', doorr='red'), 'no porch, hoods, blue and red doors'), (dict(gable='coped', endstack='no', doorm='wood', bench='yes'), 'copings, no right-hand stack, bench'), (dict(porch='none', endstack='no', gable='coped', butt='yes', bench='yes', doorl='green', doorm='blue', doorr='green'), 'no porch or right stack; copings, butt, bench')]
    for i, (k, t) in enumerate(A): show([PLATE, row(**k), man('man', i, 14, 40, 20)], .38, .3, 7.3, 1050, 640, 510, 520, 1050 * (i % 2), 640 * (i // 2), t)
    show([PLATE, row(porch='none', hoods='yes', butt='yes', bench='yes', gable='coped', doorr='blue', endstack='no')], .62, .3, 9.5, 1050, 620, 330, 540, 0, 1280, 'close to, with no right-hand stack')
    show([PLATE, row(wood=11, gable='coped'), man('woman', 0, -34, -40, 160)], 2.75, .3, 7.4, 1050, 620, 540, 500, 1050, 1280, 'the back: its firewood, a faggot for each bundle (11 of 16)')
    rng = np.random.default_rng(5); pick = lambda a: a[rng.integers(len(a))]; S = []; c = ['green', 'red', 'wood', 'blue']
    for i in range(6): k = dict(doorl=pick(c), doorm=pick(c), doorr=pick(c), porch=pick(['leanto', 'none']), endstack=pick(['yes', 'yes', 'no']), gable=pick(['plain', 'coped']), **{q: pick(['yes', 'no', 'no']) for q in ('hoods', 'butt', 'bench')}); x, z = (i % 3) * 145 - 145, (i // 3) * 115; S += [(PLATE[0], PLATE[1], x, z), row(x, z, **k)]
    show(S, .3, .6, 3.9, 2100, 800, 1000, 380, 0, 1900, 'six picked at random'); o.save(ART_OUT + 'weavers_options_sheet.png')
if __name__ == '__main__':
    options()
    o = Image.new('RGB', (2100, 3460), GROUND); d = ImageDraw.Draw(o); F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 22); G = [PLATE] if PLATE else []
    def show(S, yaw, pitch, k, w, h, cx, cy, x, y, t): o.paste(draw(S, yaw, pitch, k, w, h, cx, cy), (x, y)); d.text((x + 14, y + 10), t, font=F, fill=(250, 246, 230))
    show([*G, row(), man('man', 0, 14, 38, 20), man('woman', 1, -20, 40, -30)], .42, .2, 12., 2100, 1080, 1010, 870, 0, 0, "weavers' cottages, from the front")
    show([*G, row(), man('woman', 0, -20, -34, 160)], 2.65, .3, 7.2, 1050, 680, 540, 540, 0, 1080, 'the back')
    show([*G, row(), man('man', 1, -30, 40, 0)], -.6, .3, 7.2, 1050, 680, 500, 540, 1050, 1080, 'from the other side')
    show([*G, row(), man('man', 2, 66, 4, 80)], 1.35, .1, 7.8, 700, 640, 370, 570, 0, 1760, 'the end: a door for wool and cloth')
    show([*G, row()], -1.35, .1, 7.8, 700, 640, 330, 570, 700, 1760, 'the other end')
    show([*G, row()], .35, .85, 5.4, 700, 640, 350, 370, 1400, 1760, 'from above')
    for i in (1, 2, 3, 4): show([*G, row(stage=i)], .45, .55, 4., 525, 420, 262, 310, 525 * (i - 1), 2400, 'stage %d' % i)
    S = [(P[0], P[1], -76, 0), cottage(-76, 0, door='red', porch='leanto', back='leanto', wood=5), row(64, 0), man('man', 3, -8, 40)] + ([(PLATE[0], PLATE[1], 64, 0)] if PLATE else []); show(S, .12, .22, 7.2, 2100, 640, 1050, 530, 0, 2820, 'beside a cottage')
    o.crop((0, 0, 2100, 3460)).save(ART_OUT + 'weavers_sheet.png')
