"""The wood store, to look at: out/wood_store_sheet.png. Full, part full and empty, as it is built, and in the yard"""
from stores import *
if __name__ == '__main__':
    def ws(n, x=0., z=0., stages=9): T, t, _ = model(find('Objects3d/Building/', 'wood_store.s3o'), lambda p: int(p[6:]) <= n if p.startswith('faggot') else not p.isdigit() or int(p) <= stages); return T, textures(*t), x, z
    P = plate_('wood_store', 5, 3); o = Image.new('RGB', (2000, 2640), GROUND); d = ImageDraw.Draw(o); F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 24); say = lambda x, y, t: d.text((x, y), t, font=F, fill=(250, 246, 230))
    o.paste(draw([P, ws(90), man('man', 1, 12, 13, 60), man('woman', 2, -33, 12, 30)], -.38, .36, 25., 2000, 900, 985, 590), (0, 0)); say(20, 16, '90 bundles: full')
    for i, (n, t) in enumerate(((0, 'empty'), (24, '24 bundles'), (62, '62 bundles'))): o.paste(draw([P, ws(n), man('man', i, 12, 13, 60)], -.38, .42, 8.6, 666, 480, 330, 310), (666 * i, 900)); say(666 * i + 16, 912, t)
    for i, s in enumerate((1, 2, 3)): o.paste(draw([P, ws(0, stages=s)], -.4, .42, 6., 500, 360, 250, 220), (500 * i, 1380)); say(500 * i + 16, 1392, 'stage %d' % s)
    o.paste(draw([P, ws(90)], 2.7, .42, 6., 500, 360, 250, 220), (1500, 1380)); say(1516, 1392, 'back')
    S = model(find('Objects3d/Building/', 'woodmans_shelter.s3o')); yard = [plate_('woodmans_shelter', 9, 5), (S[0], textures(*S[1]), 0., 0.), plate_('log_stack', 5, 3, -60, 74), it('log_stack', 47, -60, 74), plate_('drying_shed', 7, 5, 140, 4), it('drying_shed', 9, 140, 4), plate_('wood_store', 5, 3, 50, 74), ws(77, 50, 74), man('man', 0, 0, 66, 30), man('woman', 1, 44, 98, 80), man('man', 2, 118, 60, 100)]
    o.paste(draw(yard, -.3, .7, 5.9, 2000, 900, 740, 330), (0, 1740)); say(20, 1752, 'with the rest of the yard'); o.save(ART_OUT + 'wood_store_sheet.png')
