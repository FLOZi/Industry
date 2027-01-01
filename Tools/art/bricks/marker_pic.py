"""The clay pit marker's build menu picture, out/UnitPics/clay_marker.png: its peg, drawn larger than it is, before a heap of dug clay."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('../timber', '../artlib')]
from marker_pic import *
clay = list(thing('Building/brick_press', 0, 0, 1.25, 0, lambda p: p.startswith('clay'))); P = clay[0][..., :3].reshape(-1, 3); clay[0][..., 0] -= (P[:, 0].min() + P[:, 0].max()) / 2; clay[0][..., 2] -= (P[:, 2].min() + P[:, 2].max()) / 2; c, s = np.cos(YAW), np.sin(YAW); clay[2:] = [9 * c - 12 * s, -12 * c - 9 * s]
items = [(*ground_plate('clay_hole.png', 5.6, 5.6, GREEN), 0., 0.), tuple(clay), thing('Building/field_post', -12, 9, 4.2, 40, lambda p: p == 'peg')]
p = ART_OUT + 'UnitPics/clay_marker.png'; draw(items, YAW, PITCH, 8.6, 512, 512, 236, 372, ground=GREEN).resize((128, 128), Image.LANCZOS).save(p); print(p)
