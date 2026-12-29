"""Compares what is in out/ with the game's own files, to see what a change to a script has changed.
python3 Tools/art/check.py [part of a name]"""
import os, struct, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'artlib'))
from paths import *
import numpy as np
from PIL import Image

def image(a, b):
    a, b = [np.asarray(Image.open(p).convert('RGBA')).astype(int) for p in (a, b)]
    if a.shape != b.shape: return 'size %dx%d, was %dx%d' % (*a.shape[1::-1], *b.shape[1::-1])
    d = abs(a - b).max(2)
    if not d.any(): return 'the same'
    return '%.1f%% of pixels differ, by %.1f on average and %d at most' % (100 * (d > 0).mean(), d[d > 0].mean(), d.max())

def triangles(path):
    d = open(path, 'rb').read(); n = 0; todo = [struct.unpack('<i', d[36:40])[0]]
    while todo:
        q = struct.unpack('<10i', d[todo.pop():][:40]); n += q[7] // 3; todo += struct.unpack('<%di' % q[1], d[q[2]:q[2] + 4 * q[1]])
    return n

for folder, _, names in sorted(os.walk(ART_OUT)):
    for name in sorted(names):
        new = os.path.join(folder, name); path = os.path.relpath(new, ART_OUT); old = GAME_DIR + path
        if sys.argv[1:] and sys.argv[1] not in path: continue
        if not os.path.exists(old): result = 'new'
        elif open(new, 'rb').read() == open(old, 'rb').read(): result = 'the same'
        elif name.endswith('.png'): result = image(new, old)
        elif name.endswith('.s3o'): result = '%d triangles, was %d' % (triangles(new), triangles(old))
        else: result = 'differs'
        print('%-52s %s' % (path, result))
