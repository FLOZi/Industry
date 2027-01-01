"""The quarry marker's build menu picture, out/UnitPics/quarry_marker.png: its peg, drawn larger than it is, before some rough stones."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('../timber', '../artlib')]
from marker_pic import *
def put(pick, x, z, s, t): a = list(thing('Building/quarry', 0, 0, s, t, lambda p: p in pick)); P = a[0][..., :3].reshape(-1, 3); a[0][..., 0] -= (P[:, 0].min() + P[:, 0].max()) / 2; a[0][..., 2] -= (P[:, 2].min() + P[:, 2].max()) / 2; c, s_ = np.cos(YAW), np.sin(YAW); a[2:] = [x * c + z * s_, z * c - x * s_]; return tuple(a)
items = [(*ground_plate('stone_hole.png', 5.6, 5.6, GREEN), 0., 0.), put(['stone%d' % i for i in (1, 2, 3, 11, 12, 13, 21, 22)], 8, -14, 2.7, 25), put(['stone4'], 20, 8, 2., 70), put(['stone5'], 6, 12, 1.7, -20), thing('Building/field_post', -12, 9, 4.2, 40, lambda p: p == 'peg')]
p = ART_OUT + 'UnitPics/quarry_marker.png'; draw(items, YAW, PITCH, 8.6, 512, 512, 236, 372, ground=GREEN).resize((128, 128), Image.LANCZOS).save(p); print(p)
