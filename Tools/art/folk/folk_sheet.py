"""Pictures of the folk, to look at before they go in the game: out/folk_sheet.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from render import *
import looks
TEX = textures('folk.png', 'folk2.png'); FOLK = ART_OUT + 'Objects3d/Folk/'
def person(kind, pose={}, x=0., z=0., yaw=0., move={}, **look):
    seen = set(getattr(looks, kind)(**look)); t, _, _ = model(FOLK + ('folk_man' if kind == 'man' else 'folk_woman') + '.s3o', lambda p: p in seen, pose); M = turn('y', yaw); t = t.copy(); t[..., :3] = t[..., :3] @ M.T; t[..., 3:6] = t[..., 3:6] @ M.T; return t, TEX, x, z
MEN = [dict(hair=1, hat='cap', top='waistcoat1', legs='trousers1'), dict(hair=2, beard=True, hat='felt', top='jacket', legs='trousers2'), dict(hair=3, top='waistcoat2', legs='trousers2', beard=True), dict(hair=4, beard=True, hat='cap', top='jacket', legs='trousers1')]
WOMEN = [dict(hair=1, hat='bonnet', top='bodice1', skirt=1, apron=1), dict(hair=3, top='bodice2', skirt=3, shawl=1), dict(hair=2, hat='cap', top='bodice2', skirt=2, apron=2), dict(hair=4, hat='bonnet', top='bodice1', skirt=2, shawl=2, apron=1)]
if __name__ == '__main__':
    W = 2000; o = Image.new('RGB', (W, 1720), GROUND)
    row = [('man', k) for k in MEN] + [('woman', k) for k in WOMEN]
    for y, yaw, pitch, h in ((0, 28, .22, 620), (620, 205, .22, 620)):
        for i, (kind, k) in enumerate(row): o.paste(draw([person(kind, yaw=-yaw, **k)], 0, pitch, 38, 250, h, 125, h - 40), (250 * i, y))
    sc = [person(kind, x=(i - 3.5) * 9, z=(i % 3) * 5, yaw=(i * 77) % 360, **k) for i, (kind, k) in enumerate(row)]
    o.paste(draw(sc, -.4, .75, 11, 1100, 460, 550, 280), (0, 1250)); o.paste(draw(sc, -.4, .75, 4.5, 450, 460, 225, 260), (1120, 1250))
    o.paste(draw([person('man', x=4, **MEN[0]), person('woman', x=-4, **WOMEN[0])], 0, .1, 16, 420, 460, 210, 330), (1570, 1250))
    o.save(ART_OUT + 'folk_sheet.png')
