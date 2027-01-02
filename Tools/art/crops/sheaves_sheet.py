"""Stooks and sheaves on the stubble, with folk: out/sheaves_sheet.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('../fields', '../folk', '../artlib')]
from folk_sheet import *
from PIL import ImageDraw, ImageFont
import furrow_sheet as G_
def thing(n, x=0., z=0., yaw=0.): T, t, _ = model(find('Objects3d/Building/', n + '.s3o'), None); M = turn('y', yaw); T = T.copy(); T[..., :3] = T[..., :3] @ M.T; T[..., 3:6] = T[..., 3:6] @ M.T; return (T, textures(*t), x, z)
def floor(w, h, k=10):
    """stubble, as the rows show it"""
    s = ('stubble', (.5, .5, .5), 1.); im = G_.ground(w, h, k, [(*s, 999, *s)] * (h // 16 + 2)); q = np.float32([[(-w / 2, 0, h / 2, 0, 1, 0, 0, 1), (w / 2, 0, h / 2, 0, 1, 0, 1, 1), (w / 2, 0, -h / 2, 0, 1, 0, 1, 0)], [(-w / 2, 0, h / 2, 0, 1, 0, 0, 1), (w / 2, 0, -h / 2, 0, 1, 0, 1, 0), (-w / 2, 0, -h / 2, 0, 1, 0, 0, 0)]])
    return q, im
if __name__ == '__main__':
    o = Image.new('RGB', (1800, 1750), GROUND); d = ImageDraw.Draw(o); F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 24)
    def put(s, yaw, pitch, sc, x, y, w, h, cx, cy, t): o.paste(draw(s, yaw, pitch, sc, w, h, cx, cy), (x, y)); d.text((x + 14, y + 10), t, font=F, fill=(250, 246, 230))
    man = lambda x, z, yaw, i=0: person('man', x=x, z=z, yaw=yaw, **MEN[i])
    put([thing('stook_wheat_10')], -.6, .35, 42, 0, 0, 900, 700, 450, 480, 'Ten sheaves'); put([thing('stook_wheat_10', yaw=90)], -.3, .35, 30, 900, 0, 900, 700, 250, 450, 'its side, and one that lies as it was bound'); o.paste(draw([thing('sheaf_wheat')], -.3, .5, 40, 420, 300, 210, 190), (1370, 360))
    for i, n in enumerate((2, 4, 6, 8)): put([thing('stook_wheat_%d' % n)], -.6, .45, 17, 450 * i, 700, 450, 300, 225, 200, '%d' % n)
    R_ = np.random.default_rng(3); far = [thing('stook_wheat_10', -66 + 44 * i, -52 + 48 * j, R_.normal(0, 6)) for i in range(4) for j in range(2)] + [thing('stook_wheat_6', -22, 44, 4)] + [thing('sheaf_wheat', x, z, R_.normal(0, 25)) for x in (20, 34, 48, 62) for z in (30, 46, 62)] + [man(2, 42, 120), man(-52, 22, 30, 1)]
    put(far, -.35, .62, 9.2, 0, 1000, 1800, 750, 900, 390, 'a harvest field (without its ground)'); o.save(ART_OUT + 'sheaves_sheet.png')
