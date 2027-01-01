"""The quarry with its folk, and the crane that could be a part of it: out/quarry_sheet.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('../bricks', '../carried', '../folk', '../artlib')]
import importlib.util as iu
def load(name, path): s = iu.spec_from_file_location(name, os.path.join(os.path.dirname(os.path.abspath(__file__)), path)); m = iu.module_from_spec(s); s.loader.exec_module(m); return m
W_ = load('works_sheet', '../bricks/sheet.py'); from folk_sheet import *; from PIL import ImageDraw, ImageFont
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '../carried')); C = load('carts', '../carried/carts.py'); sys.modules['carts'] = C; SH = load('sheet', '../carried/sheet.py'); SH.TOOLS['picking'] = SH.THINGS_['picking'] = ('pick', 'carry', ['pick'])
CS = load('carts_sheet', '../carried/carts_sheet.py')
def quarry(x=0., z=0., stones=40, stage=9):
    def on(p): return (stage > 3 if p == 'wheel' else int(p) <= stage) if p == 'wheel' or p.isdigit() else int(p[5:]) <= stones
    T, t, _ = model(find('Objects3d/Building/', 'quarry.s3o'), on); return [(*ground_plate('quarry_plate.png', 7, 5), x, z), (T, textures(*t), x, z)]
def crane(x=0., z=0., slew=0., stage=9, load=True, wound=0.):
    T, t, _ = model(find('Objects3d/Building/', 'quarry_crane.s3o'), lambda p: int(p) <= stage if p.isdigit() else stage > 2 and (load or p != 'hoist'), {'slew': turn('y', slew), 'crank': turn('x', wound)}); return [(*ground_plate('quarry_crane_plate.png', 6, 6), x, z), (T, textures(*t), x, z)]
def man(i, x, z, yaw=0., k='man'): return person(k, x=x, z=z, yaw=yaw, **(MEN if k == 'man' else WOMEN)[i])
def picker(i, f, x, z, yaw, k='man'): return SH.laden(k, (MEN if k == 'man' else WOMEN)[i], 'picking', None, x, z, yaw, f)
def barrow(i, load, x, z, yaw, t=0., k='man'): return CS.pushing(k, (MEN if k == 'man' else WOMEN)[i], 'barrow', load, x, z, yaw, t)
def carrier(i, x, z, yaw, k='man'): return SH.laden(k, (MEN if k == 'man' else WOMEN)[i], 'stone', .3, x, z, yaw)
if __name__ == '__main__':
    SH.THINGS_['stone'] = ('arms', 'carry', ['stone']); o = Image.new('RGB', (2100, 3250), GROUND); d = ImageDraw.Draw(o); F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 24)
    def put(s, yaw, pitch, sc, x, y, w, h, cx, cy, t): o.paste(draw(s, yaw, pitch, sc, w, h, cx, cy), (x, y)); d.text((x + 14, y + 10), t, font=F, fill=(250, 246, 230))
    put(quarry() + carrier(0, 2, 27, 60) + [man(2, -23, 9, -90)], -.38, .5, 11.5, 0, 0, 1300, 760, 650, 440, 'Quarry, full: 40 stones'); put(quarry(stones=13), .55, .4, 7.6, 1300, 0, 800, 760, 400, 440, '13 stones, from the other side')
    put(quarry(stones=26), 2.7, .55, 6.6, 0, 760, 760, 540, 380, 290, 'from behind')
    for i in range(3): put(quarry(stones=0, stage=i + 1), -.38, .5, 4.2, 760 + 447 * i, 760, 447, 540, 224, 300, 'stage %d' % (i + 1))
    put(crane(slew=75) + [(lambda p, i, y: man(i, p[0], p[2] + 4., y))(turn('y', 75) @ np.array(q, float), i, y) for q, i, y in (((6.6, 0, -8.), 0, 75), ((-6.6, 0, -1.), 1, 255))], -.25, .38, 10.5, 0, 1300, 1200, 860, 520, 600, 'A hand crane, as a part to add later'); put(crane(slew=-60, wound=90), .6, .8, 8., 1200, 1300, 900, 860, 430, 480, 'its jib swings round')
    for i, f in enumerate((0, 20, 26, 36)): put(picker(i, f, 0, 0, 0, 'woman' if i == 2 else 'man'), -1.1, .25, 24, 525 * i, 2160, 525, 440, 210, 360, 'A pick, in place of the hammer' if i == 0 else '')
    hole = lambda x, z, k: (*ground_plate('stone_hole.png', k, k), x, z)
    far = quarry(-62, 30, 25) + crane(44, -2, -30) + [hole(-52, -52, 6.2), hole(118, 30, 6.)] + picker(1, 24, -58, -52, 60) + picker(0, 5, -44, -46, 250) + picker(3, 30, 116, 30, 200) + carrier(2, -40, -22, 200) + carrier(0, 88, 34, 265, 'woman')
    put(far, -.3, .8, 5., 0, 2600, 2100, 650, 950, 325, 'together, with two holes'); o.save(ART_OUT + 'quarry_sheet.png')
