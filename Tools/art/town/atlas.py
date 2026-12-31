"""One sheet for the stone buildings of the starting town, town_stone.png (and town_stone2, town_stone_normal): 2048 x 2048.
The top left quarter is the cottage's sheet and the top right the bakehouse's, pixel for pixel as their scripts make them. The
bottom left is for options (options.py), with the ends of the weavers' cottages under them; the rest of those is the bottom right
(../weavers/build.py).

Run it after ../cottage/build.py, ../bakehouse/build.py or options.py: it takes the sheets and models they left in out/, puts the sheets
in their quarters, and points the models there. A quarter with nothing new in out/ is taken from the game's own sheet."""
import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '../artlib'))
import struct
import numpy as np
from PIL import Image
from paths import *

SHEET, SIZE, Q = 'town_stone', 2048, 1024
QUARTERS = dict(res_cottage=(0, 0), communal_bakehouse=(1, 0), town_options=(0, 1))    # sheet (and the model that goes with it): which quarter (across, down)
SHORT = dict(town_options=456)                                                # only the top of that quarter is its own
PARTS = dict(town_weavers=(1024, 1024), town_weavers_ends=(0, 1484))          # sheets that may be missing, and go where they are put
EMPTY = {'': (128, 122, 110, 0), '2': (0, 0, 230, 255), '_normal': (128, 128, 255, 255)}      # plain stone, dull, flat

def move(d, name, across, down):
    """the .s3o with its texture coordinates in that quarter, and the names of the shared sheet. None if it has them already"""
    text = lambda o: d[o:d.index(b'\0', o)].decode(); head = struct.unpack('<i5f4i', d[12:52])
    if text(head[8]) == SHEET + '.png': return None
    assert text(head[8]) == name + '.png', text(head[8])
    b = bytearray(d); done = set()
    def piece(o):
        q = struct.unpack('<10i', d[o:o + 40])
        if q[3] and q[4] not in done:
            done.add(q[4]); v = np.frombuffer(d, '<f4', q[3] * 8, q[4]).reshape(-1, 8).copy(); assert v[:, 6:].min() >= 0 and v[:, 6:].max() <= 1, 'it goes off the sheet'
            v[:, 6:] = (v[:, 6:] + (across, down)) * Q / SIZE; b[q[4]:q[4] + 32 * q[3]] = v.tobytes()
        for k in range(q[1]): piece(struct.unpack('<i', d[q[2] + 4 * k:q[2] + 4 * k + 4])[0])
    piece(head[6]); at = []
    for n in (SHEET + '.png', SHEET + '2.png'): at.append(len(b)); b.extend(n.encode() + b'\0')
    b.extend(bytes(-len(b) % 4)); b[44:52] = struct.pack('<2i', *at); return bytes(b)

if __name__ == '__main__':
    for part, colour in EMPTY.items():
        own = GAME_TEX + SHEET + part + '.png'; sheet = Image.open(own).convert('RGBA') if os.path.exists(own) else Image.new('RGBA', (SIZE, SIZE), colour)
        for name, (x, y) in QUARTERS.items():
            new = ART_TEX + name + part + '.png'
            if os.path.exists(new): im = Image.open(new).convert('RGBA'); assert im.size == (Q, Q); im = im.crop((0, 0, Q, SHORT.get(name, Q))); sheet.paste(im, (x * Q, y * Q)); print('from out/:', name + part)
            elif not os.path.exists(own): sys.exit('nothing for ' + name)
        for name, at in PARTS.items():
            if os.path.exists(ART_TEX + name + part + '.png'): sheet.paste(Image.open(ART_TEX + name + part + '.png').convert('RGBA'), at); print('from out/:', name + part)
        sheet.save(ART_TEX + SHEET + part + '.png')
    for name, quarter in QUARTERS.items():
        p = ART_OBJ + name + '.s3o'
        if os.path.exists(p):
            d = move(open(p, 'rb').read(), name, *quarter)
            if d: open(p, 'wb').write(d); print('moved', name)
