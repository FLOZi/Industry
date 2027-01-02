"""The horse, to look at: out/horse_sheet.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
from folk_sheet import *
def horse(x=0., z=0., yaw=0., pose={}, bare=False, traces=True, drop=0.):
    T, t, _ = model(find('Objects3d/Folk/', 'horse.s3o'), lambda p: not (bare and p in ('harness', 'bridle', 'traces')) and (traces or p != 'traces'), pose); M = turn('y', yaw); T = T.copy(); T[..., 1] += drop; T[..., :3] = T[..., :3] @ M.T; T[..., 3:6] = T[..., 3:6] @ M.T; return T, textures(*t), x, z
if __name__ == '__main__':
    o = Image.new('RGB', (1920, 1500), GROUND); P = lambda *a: o.paste(draw(*a[:8]), a[8])
    P([horse(), person('man', x=-4.6, z=7, yaw=-20, **MEN[0])], np.pi / 2, .1, 38, 1100, 800, 590, 730, (0, 0)); P([horse()], .55, .2, 36, 820, 800, 400, 700, (1100, 0))
    P([horse(bare=True)], 2.3, .35, 27, 640, 700, 300, 560, (0, 800)); P([horse()], .35, .1, 72, 640, 700, 180, 1400, (640, 800)); P([horse()], -.8, .7, 27, 640, 700, 320, 470, (1280, 800)); o.save(ART_OUT + 'horse_sheet.png')
