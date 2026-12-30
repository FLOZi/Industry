"""The log stack and the drying shed, to look at: out/stores_sheet.png. Empty, part full and full, from both sides, and in the yard"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
from folk_sheet import *
from PIL import ImageDraw, ImageFont
def it(name, count, x=0., z=0., stages=9):
    goods = 'timber' if name == 'drying_shed' else 'log'; T, t, _ = model(find('Objects3d/Building/', name + '.s3o'), lambda n: int(n[len(goods):]) <= count if n.startswith(goods) else not n.isdigit() or int(n) <= stages); return T, textures(*t), x, z
def plate_(name, a, b, x=0., z=0.): return (*ground_plate(name + '_plate.png', a, b), x, z)
def man(k, i, x, z, yaw=0): return person(k, yaw=yaw, x=x, z=z, **(MEN if k == 'man' else WOMEN)[i])
if __name__ == '__main__':
    o = Image.new('RGB', (2000, 2130), GROUND); d = ImageDraw.Draw(o); F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 22); say = lambda x, y, t: d.text((x, y), t, font=F, fill=(250, 246, 230)); L = plate_('log_stack', 5, 3); D = plate_('drying_shed', 7, 5)
    for i, (n, t) in enumerate(((0, 'empty'), (22, '22 logs'), (60, '60 logs'))): o.paste(draw([L, it('log_stack', n), man('man', i, 36, 10, -30)], -.4, .45, 5.9, 666, 420, 320, 260), (666 * i, 0)); say(666 * i + 16, 12, t)
    for i, (n, t) in enumerate(((0, 'empty'), (5, '25 timber'), (12, '60 timber'))): o.paste(draw([D, it('drying_shed', n), man('woman', i, 53, 22, -40)], -.4, .34, 5.3, 666, 480, 325, 330), (666 * i, 420)); say(666 * i + 16, 432, t)
    for i, s in enumerate((1, 2, 3)): o.paste(draw([D, it('drying_shed', 0, stages=s)], -.4, .4, 3.4, 400, 330, 200, 215), (400 * i, 900)); say(400 * i + 16, 910, 'stage %d' % s)
    o.paste(draw([D, it('drying_shed', 12)], 2.6, .3, 4.1, 400, 330, 200, 215), (1200, 900)); say(1216, 910, 'back'); o.paste(draw([L, it('log_stack', 60)], 2.5, .4, 4., 400, 330, 200, 200), (1600, 900)); say(1616, 910, 'back')
    yard = [plate_('woodmans_shelter', 9, 5), it('woodmans_shelter', 5), plate_('saw_pit', 7, 5, 140, 10), it('saw_pit', 3, 140, 10), plate_('log_stack', 5, 3, -8, 74), it('log_stack', 47, -8, 74), plate_('drying_shed', 7, 5, 106, 96), it('drying_shed', 9, 106, 96), man('man', 0, 46, 60, 30), man('woman', 1, 44, 100, 80), man('man', 2, -62, 70, 100)]
    o.paste(draw(yard, -.3, .75, 5.9, 2000, 900, 640, 330), (0, 1230)); o.save(ART_OUT + 'stores_sheet.png')
