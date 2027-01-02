"""The horse at the pug mill, to see that there is room: out/horse_mill.png. R: how far out it walks; AHEAD: how far ahead of the beam (degrees)"""
import os, sys; HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [os.path.join(HERE, p) for p in ('.', '../bricks', '../folk', '../artlib')]
import importlib.util as iu
def load(n, p): s = iu.spec_from_file_location(n, os.path.join(HERE, p)); m = iu.module_from_spec(s); s.loader.exec_module(m); return m
B = load('works_sheet', '../bricks/sheet.py'); HS = load('horse_sheet', 'sheet.py'); import walk
from folk_sheet import *
R, AHEAD, MILL = 16.5, 36., (36., -13.)
def scene(a, t=0.):
    """a: where the beam is (degrees). It goes the way that they push it"""
    T, tex, _ = model(find('Objects3d/Building/', 'brick_press.s3o'), lambda p: p != '9' , {'sweep': turn('y', a)}); g = ground_plate('brick_press_plate.png', 9, 6); d = (turn('y', a - AHEAD) @ np.array([R, 0, 0])); P, drop = walk.between(t)
    return [(*g, 0, 0), (T, textures(*tex), 0, 0), HS.horse(MILL[0] + d[0], MILL[1] + d[2], a - AHEAD, {n: turn(*v) for n, v in P.items()}, drop=drop)] + [B.man(1, MILL[0] + (turn('y', a - AHEAD - 52) @ np.array([22., 0, 0]))[0], MILL[1] + (turn('y', a - AHEAD - 52) @ np.array([22., 0, 0]))[2], a - AHEAD - 52)]
if __name__ == '__main__':
    o = Image.new('RGB', (1900, 1500), GROUND); o.paste(draw(scene(200, .1), -.3, .6, 12, 1900, 1000, 800, 560), (0, 0)); o.paste(draw(scene(60, .3), -.3, .6, 10, 950, 500, 200, 330), (0, 1000)); o.paste(draw(scene(200, .1), 0, 1.5, 7, 950, 500, 400, 260), (950, 1000)); o.save(ART_OUT + 'horse_mill.png')
