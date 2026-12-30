"""The woodman's shelter with firewood in store, to look at: out/firewood_sheet.png"""
from stores import *
if __name__ == '__main__':
    def shelter(logs, wood):
        T, t, _ = model(find('Objects3d/Building/', 'woodmans_shelter.s3o'), lambda n: int(n[3:]) <= logs if n.startswith('log') else int(n[6:]) <= wood if n.startswith('faggot') else True); return T, textures(*t), 0., 0.
    P = plate_('woodmans_shelter', 9, 5); o = Image.new('RGB', (2000, 1960), GROUND); d = ImageDraw.Draw(o); F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 24); say = lambda x, y, t: d.text((x, y), t, font=F, fill=(250, 246, 230))
    o.paste(draw([P, shelter(5, 30), man('man', 1, -26, 24, 20), man('woman', 2, 60, 38, -50)], -.38, .4, 13., 2000, 900, 960, 590), (0, 0)); say(20, 16, '30 logs, 30 bundles of firewood: full')
    for i, (l, n, t) in enumerate(((5, 0, 'none'), (5, 11, '11 bundles'), (3, 22, '22 bundles'))): o.paste(draw([P, shelter(l, n), man('man', i, 66, 26, -60)], -.2, .45, 13., 666, 480, -370, 330), (666 * i, 900)); say(666 * i + 16, 912, t)
    o.paste(draw([P, shelter(5, 30), man('woman', 2, 60, 38, -50)], .55, .3, 26., 1000, 580, -380, 60), (0, 1380)); say(20, 1392, 'close to')
    o.paste(draw([P, shelter(5, 30)], -.3, .95, 7.6, 1000, 580, 500, 330), (1000, 1380)); say(1020, 1392, 'from above'); o.save(ART_OUT + 'firewood_sheet.png')
