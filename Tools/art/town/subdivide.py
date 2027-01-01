"""Puts points along the long edges of the cottage and the bakehouse, so that the shader can bend them (VaryShape in cus_gl4.vert.glsl).
Run it last, after atlas.py. It takes the models in out/, or else the game's. One that has been done already is not changed."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../windmill', '../folk', '../artlib')]
import struct
import numpy as np
from paths import *
from pushers import pieces
from render import find

LONGEST = 15.                                                                # elmos
def divide(v, f):
    """(vertices, triangles) with every edge longer than that cut in half, until there are none. Whether one is cut depends on its two
    ends alone, so that triangles that share an edge still do"""
    v = [tuple(q) for q in v.tolist()]; new = {}; todo = [tuple(t) for t in f.reshape(-1, 3).tolist()]; done = []
    d2 = lambda a, b: sum((v[a][k] - v[b][k]) ** 2 for k in range(3))
    def mid(a, b):
        k = (min(a, b), max(a, b))
        if k not in new:
            m = [(p + q) / 2 for p, q in zip(v[a], v[b])]; l = sum(x * x for x in m[3:6]) ** .5 or 1.; m[3:6] = [x / l for x in m[3:6]]; new[k] = len(v); v.append(tuple(m))
        return new[k]
    while todo:
        a, b, c = todo.pop(); L = [d2(a, b), d2(b, c), d2(c, a)]
        if max(L) <= LONGEST ** 2 + 1e-3: done.append((a, b, c)); continue
        k = L.index(max(L)); a, b, c = ((a, b, c), (b, c, a), (c, a, b))[k]; m = mid(a, b); todo += [(a, m, c), (m, b, c)]      # always the longest first
    return np.array(v, '<f4').reshape(-1, 8), np.array(done, '<i4').reshape(-1)

def write(path, names, base, kids, head):
    """an .s3o: base, and its children (name, (vertices, triangles), place, and its own children if it has any)"""
    b = bytearray(52); put = lambda x: (len(b), b.extend(x))[0]
    def node(name, g, kids, at=(0., 0., 0.)):
        v, i = g; o = put(bytes(52)); n = put(name.encode() + b'\0'); b.extend(bytes(-len(b) % 4)); pv = put(v.tobytes()) if len(v) else 0; pi = put(i.tobytes()) if len(i) else 0; ks = [node(k, g_, more[0] if more else [], p) for k, g_, p, *more in kids]; c = put(struct.pack('<%di' % len(ks), *ks)) if ks else 0
        b[o:o + 52] = struct.pack('<10i3f', n, len(ks), c, len(v), pv, 0, 0, len(i), pi, 0, *at); return o
    r = node('base', base, kids); t = [put(x.encode() + b'\0') for x in names]; b.extend(bytes(-len(b) % 4)); b[:52] = struct.pack('<12si5f4i', b'Spring unit\0', 0, *head, r, 0, *t); open(path, 'wb').write(b)

if __name__ == '__main__':
    for name in ('res_cottage', 'communal_bakehouse', 'res_weavers'):
        if not os.path.exists(find('Objects3d/Building/', name + '.s3o')): continue
        d = open(find('Objects3d/Building/', name + '.s3o'), 'rb').read(); was = pieces(d); kids = []; n = [0, 0]
        for k, (_, q, parent, at, v, i, _) in was.items():
            v, f = np.frombuffer(v, '<f4').reshape(-1, 8), np.frombuffer(i, '<i4'); g = divide(v, f) if len(f) else (v, f); n[0] += len(f) // 3; n[1] += len(g[1]) // 3
            assert parent == 'base' or k == 'base'; assert k == 'base' or not len(f) or at == (0., 0., 0.), k
            if k == 'base': base = g
            else: kids.append((k, g, at))
        write(ART_OBJ + name + '.s3o', ('town_stone.png', 'town_stone2.png'), base, kids, struct.unpack('<5f', d[16:36])); print(name, '%d triangles, now %d' % tuple(n))
