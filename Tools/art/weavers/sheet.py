"""The weavers' cottages, to look at: out/weavers_sheet.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../town', '../folk', '../artlib')]
from options_sheet import *
PLATE = (*ground_plate('res_weavers_plate.png', 9, 6), 0., 0.) if os.path.exists(find('UnitTextures/', 'res_weavers_plate.png')) else None
def row(x=0., z=0., yaw=0., stage=5):
    T, t, _ = model(find('Objects3d/Building/', 'res_weavers.s3o'), lambda n: not n.isdigit() or int(n) <= stage); M = turn('y', yaw); T = T.copy(); T[..., :3] = T[..., :3] @ M.T; T[..., 3:6] = T[..., 3:6] @ M.T; return T, textures(*t), x, z
if __name__ == '__main__':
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
