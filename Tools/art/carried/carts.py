"""The barrow and the hand cart, as beams: for folk to push (build.py) and to stand in the yard (../yard/ymodel.py). In elmos, in the space of whoever
pushes it: they stand at 0, 0, 0 and face z. Each: hands, where theirs are (y, z); axle (y, z) and radius of its wheels; body and wheel, lists of
(from, to, wide, high, what it is made of, and how many degrees it is rolled over, if it is); wheels: how far out. The wheel is about its own middle, and turns on x."""
import numpy as np
def wheel(r, n, spokes, wide, rim, tyre=.1):
    """a rim in n straight pieces, with its iron tyre, and a hub"""
    out = []; at = lambda a, k: (0, np.cos(a) * k, np.sin(a) * k); m = r - tyre - rim / 2
    for i in range(n): a, b = [2 * np.pi * (i + j) / n for j in (-.02, 1.02)]; c = np.cos(np.pi / n); out += [(at(a, m / c), at(b, m / c), wide, rim, 'old'), (at(a, (r - tyre / 2) / c), at(b, (r - tyre / 2) / c), wide + .06, tyre, 'iron')]
    for i in range(spokes): a = 2 * np.pi * (i + .5) / spokes; out.append((at(a, 0), at(a, m), wide * .55, wide * .55, 'old'))
    return out + [((-wide * .95, 0, 0), (wide * .95, 0, 0), .8, .8, 'old')]
def mirrored(l): return [q for p, t, w, h, m, *r in l for q in ((p, t, w, h, m, *r), ((-p[0], *p[1:]), (-t[0], *t[1:]), w, h, m, *(-a for a in r)))]
HANDS = (6.2, 2.0)
def handcart():
    y, z, r = 4.1, 13.2, 4.1; b = mirrored([((3.3, 6.35, 5), (3.3, 6.35, 20), .5, .8, 'old'), ((3.2, 6.4, 6.6), (1.95, 6.2, 1.2), .42, .42, 'ash'), ((3.1, 6.2, 7), (3.1, 1.1, 6.7), .45, .45, 'old'), ((3.2, 4.2, z), (3.2, 6., z), .6, 1.1, 'old'), ((3.55, 7.55, 5), (3.55, 7.55, 20), .18, 1.5, 'old')])
    b += [((-2.6 + 1.3 * i, 6.85, 5.1), (-2.6 + 1.3 * i, 6.85, 19.9), 1.22, .22, 'plank' if i == 3 else 'old') for i in range(5)] + [((-4.5, y, z), (4.5, y, z), .45, .45, 'iron'), ((-3.5, 6.35, 5.2), (3.5, 6.35, 5.2), .45, .7, 'old'), ((-3.5, 7.45, 19.9), (3.5, 7.45, 19.9), .18, 1.3, 'old'), ((-3.1, 2.6, 6.8), (3.1, 2.6, 6.8), .3, .3, 'old')]
    return dict(body=b, wheel=wheel(r, 14, 10, .42, .5), wheels=(-4.5, 4.5), axle=(y, z), radius=r, hands=HANDS, leg=(1.1, 6.7))
def barrow():
    y, z, r = 1.9, 13.4, 1.9; p, q = np.array((1.9, 6.2, 1.2)), np.array((.62, y, z)); at = lambda t: p + (q - p) * t; d = (q - p) * (0, 1, 1); d /= np.linalg.norm(d); u = np.array((0, d[2], -d[1])); b = [(p, q + d * .5, .42, .5, 'ash')]
    lo, hi = at(.34), at(.83); up = lambda k: u * k; b += [(lo * (0, 1, 1) + up(1.45) + (2.3, 0, 0), hi * (0, 1, 1) + up(1.45) + (1.9, 0, 0), .2, 2.7, 'old', -24)]
    b = mirrored(b + [(at(.33), (2.05, 1.15, 4.7), .4, .4, 'old')]); c = lambda s, k: s * (0, 1, 1) + up(.35 + k)
    b += [(c(lo, 0) + (x, 0, 0), c(hi, 0) + (x * .8, 0, 0), .95, .2, 'old') for x in (-1.2, -.4, .4, 1.2)] + [(c(s, 1.1) - (w, 0, 0), c(s, 1.1) + (w, 0, 0), .2, 2.6, 'old', float(np.degrees(np.arctan2(-d[1], d[2]))) + f) for s, w, f in ((lo - d * .2, 2.5, -14), (hi + d * .2, 2.1, 20))] + [((-.75, y, z), (.75, y, z), .25, .25, 'iron')]
    return dict(body=b, wheel=wheel(r, 10, 4, .5, .45), wheels=(0.,), axle=(y, z), radius=r, hands=HANDS, leg=(1.15, 4.7), tray=(c(lo, 0), c(hi, 0), d, u))
def rest(c):
    """degrees it is let down, about its axle, for its legs to be on the ground"""
    (y, z), (ly, lz) = c['axle'], c['leg']; r = np.hypot(ly - y, lz - z); return float(np.degrees(np.arcsin(y / r) - np.arcsin((y - ly) / r)))
CARTS = dict(handcart=handcart(), barrow=barrow())
