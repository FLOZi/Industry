"""Adds the two places at the end of the tailpole, where whoever pushes the mill round stands, to post_mill.s3o:
push_west, for a push towards -x, and push_east. They are empty pieces under buck, so they go round with the tail.
Scripts/Post_Mill.lua turns them the way they face. Where they are is POLE in ../folk/walk.py, with the pose.

Run it after build.py. (Without the Rhino file it takes the game's own model.) Nothing already in the file is
moved: the new pieces go on the end, and buck is told of them. That is checked, and so is where the pole is."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
import struct
import numpy as np
from render import find
from paths import *
from walk import POLE

PLACES = (('push_west', POLE['ahead']), ('push_east', -POLE['ahead'])) # (x, from the pole)

def pieces(d):
    """name: (where its record is, the record, its parent, its place, vertices, triangles, children) of an .s3o"""
    text = lambda o: d[o:d.index(b'\0', o)].decode(); out = {}
    def go(o, parent):
        q = struct.unpack('<10i3f', d[o:o + 52]); kids = struct.unpack('<%di' % q[1], d[q[2]:q[2] + 4 * q[1]]); name = text(q[0])
        out[name] = (o, q, parent, q[10:], d[q[4]:q[4] + 32 * q[3]], d[q[8]:q[8] + 4 * q[7]], kids)
        for k in kids: go(k, name)
    go(struct.unpack('<i', d[36:40])[0], None); return out

def check_pole(v):
    """the end of the pole is where the pose has it, to a tenth of an elmo"""
    v = np.frombuffer(v, '<f4').reshape(-1, 8)[:, :3]; end, far = v[v[:, 2] < -107], v[(v[:, 2] < -88) & (v[:, 2] > -90)]
    a, b = end.mean(0), far.mean(0); slope = (b[1] - a[1]) / (b[2] - a[2]); high = a[1] + slope * (-POLE['out'] - a[2])
    assert abs(high - POLE['high']) < .1 and abs(slope - POLE['slope']) < .01 and abs(end[:, 0].max() - POLE['half']) < .1, (high, slope, end[:, 0].max())
    assert -end[:, 2].max() > POLE['out'] + 2.1, 'the outer hand is past the end'

if __name__ == '__main__':
    old = open(find('Objects3d/Building/', 'post_mill.s3o'), 'rb').read(); was = pieces(old); check_pole(was['4'][4])
    if 'push_west' in was: sys.exit('it has them already')
    b = bytearray(old); b.extend(bytes(-len(b) % 4)); at, q, *_ = was['buck']; new = []
    for name, x in PLACES:
        n = len(b); b.extend(name.encode() + b'\0'); b.extend(bytes(-len(b) % 4)); new.append(len(b)); b.extend(struct.pack('<10i3f', n, *[0] * 9, x, 0, -POLE['out']))
    kids = len(b); b.extend(struct.pack('<%di' % (q[1] + 2), *was['buck'][6], *new)); b[at + 4:at + 12] = struct.pack('<2i', q[1] + 2, kids)
    now = pieces(bytes(b)) # the rest is as it was, and every byte of it but buck's list of children
    assert set(now) == set(was) | {p[0] for p in PLACES}
    for name in was: assert name == 'buck' or now[name] == was[name], name
    assert b[:at + 4] == old[:at + 4] and b[at + 12:len(old)] == old[at + 12:] and now['buck'][2:6] == was['buck'][2:6]
    for name, x in PLACES: assert now[name][2] == 'buck' and np.allclose(now[name][3], (x, 0, -POLE['out']))
    open(ART_OBJ + 'post_mill.s3o', 'wb').write(b); print('post_mill.s3o: added', *[p[0] for p in PLACES], '- the rest is unchanged')
