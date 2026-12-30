"""Adds smoke1 to smoke4 to res_cottage.s3o: empty pieces at the mouths of its four chimney pots, from left to right, for
Scripts/Cottage.lua. Run it after build.py. (Without the Rhino file it takes the game's own model.) Nothing already in
the file is moved: the new pieces go on the end, and base is told of them. That is checked, and so is where the pots are."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('../windmill', '../folk', '../artlib')]
import struct
import numpy as np
from render import find
from paths import *
from pushers import pieces

POTS = ((-45.2, 48.6, 0.), (0., 48.6, -1.6), (0., 48.6, 1.6), (45.2, 48.6, 0.))

if __name__ == '__main__':
    old = open(find('Objects3d/Building/', 'res_cottage.s3o'), 'rb').read(); was = pieces(old)
    if 'smoke1' in was: sys.exit('it has them already')
    v = np.frombuffer(was['4'][4], '<f4').reshape(-1, 8)[:, :3]; rim = v[v[:, 1] > 48]
    for p in POTS:
        r = rim[np.hypot(rim[:, 0] - p[0], rim[:, 2] - p[2]) < 1.3]; assert len(r) and np.allclose((r.max(0) + r.min(0)) / 2, p, atol=.1), (p, r)
    b = bytearray(old); b.extend(bytes(-len(b) % 4)); at, q, *_ = was['base']; new = []
    for i, p in enumerate(POTS):
        n = len(b); b.extend(b'smoke%d\0' % (i + 1)); b.extend(bytes(-len(b) % 4)); new.append(len(b)); b.extend(struct.pack('<10i3f', n, *[0] * 9, *p))
    kids = len(b); b.extend(struct.pack('<%di' % (q[1] + 4), *was['base'][6], *new)); b[at + 4:at + 12] = struct.pack('<2i', q[1] + 4, kids)
    now = pieces(bytes(b)); assert set(now) == set(was) | {'smoke%d' % i for i in (1, 2, 3, 4)}
    for name in was: assert name == 'base' or now[name] == was[name], name
    assert b[:at + 4] == old[:at + 4] and b[at + 12:len(old)] == old[at + 12:]
    open(ART_OBJ + 'res_cottage.s3o', 'wb').write(b); print('res_cottage.s3o: added smoke1 to smoke4 - the rest is unchanged')
