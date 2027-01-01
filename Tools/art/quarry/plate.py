"""Ground plates for the quarry and its crane: trodden earth with stone dust and chippings on it."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('../timber', '../artlib')]
from plate import plate
D = dict(tint=(150, 136, 108), chips=((158, 142, 112), (134, 120, 94), (112, 102, 82)), twigs=900)
plate('quarry', 7, 5, 1871, [(-48, -30, 48, 30)], [(-46, -29, -8, -4), (26, -30, 48, -8), (4, 17, 45, 25), (-22, 14, -2, 26), (6, -15, 18, -7)], [(12, -4, 12), (26, -2, 11), (-18, 2, 9), (24, 27, 10)], [(12, -8, 15), (30, 2, 14), (-20, 10, 12), (-30, 10, 9), (24, 27, 12)], [], **D)
plate('quarry_crane', 6, 6, 1872, [(-36, -36, 36, -10), (-22, -14, 24, 38)], [(-42, -40, -24, -22), (24, -40, 42, -22), (-6, -4, 8, 10)], [(0, 22, 11), (-10, 0, 9), (14, 4, 8)], [(0, 24, 15), (0, 2, 14), (-20, -18, 11), (20, -18, 11)], [], **D)
