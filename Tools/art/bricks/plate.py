"""Ground plates for the brickworks: clay trodden into the earth at the press and the drying yard, ash and red brick dust at the clamp and the kiln."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('../timber', '../artlib')]
from plate import plate
import numpy as np
WET = dict(tint=(134, 112, 88), chips=((150, 126, 100), (128, 106, 84), (112, 92, 72)), twigs=1200); RED = dict(tint=(142, 84, 64), chips=((172, 92, 66), (150, 78, 58), (120, 66, 54)), twigs=2200)
RING = [(36 + 18 * np.cos(a), -13 + 18 * np.sin(a)) for a in np.linspace(0, 2 * np.pi, 20, False)]                                          # trodden round the pug mill
plate('brick_press', 9, 6, 1862, [(-65, -31, 4, 27), (26, -23, 46, -3), (4, 14, 62, 33), (-10, 0, 14, 30)] + [(x - 4, z - 4, x + 4, z + 4) for x, z in RING], [(-61, -30, -2, 2), (-59, 5, -41, 13), (-29, 4, -21, 14), (30, -19, 42, -7), (6, 18, 26, 30), (31, 20, 61, 32)], [(-30, 18, 9), (-4, 20, 8), (46, 16, 8), (-50, 12, 7)], [(16, 24, 15), (36, -13, 11), (-36, 15, 15), (30, 16, 10)] + [(x, z, 5.5) for x, z in RING], [], **WET)
plate('drying_yard', 7, 5, 1863, [(-46, -23, 46, 25)], [(-45, -22, 45, 22)], [(0, 25, 9), (-40, 0, 6), (40, 0, 6)], [(-46, 0, 10), (46, 0, 10), (0, 0, 16), (24, 0, 12), (-24, 0, 12)], [], **WET)
plate('brick_clamp', 5, 5, 1864, [(-30, -28, 30, 31)], [(-26, -24, 26, 14), (-20, 20, 2, 30), (-30, -28, 30, -25)], [(0, 17, 8), (22, 20, 6), (-9, 25, 6)], [(14, 18, 10), (-20, 16, 9), (27, -5, 8)], [], **RED)
plate('brick_kiln', 7, 5, 1865, [(-48, -29, 46, 31)], [(-46, -23, 28, 23), (33, -26, 42, -5)], [(-9, 28, 10), (36, 8, 7), (38, -15, 6)], [(-9, 27, 14), (-34, 27, 10), (18, 27, 10), (36, 2, 9), (-49, 0, 8)], [], **RED)
