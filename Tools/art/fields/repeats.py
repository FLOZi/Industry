"""furrow.png and scrub.png have their 64 elmos (256 pixels) of pattern six times over, and 4 elmos more of it at each end that are never drawn, so that
no decal goes over the end of its picture (LuaRules/Gadgets/gfx_fields.lua says why). long() makes that of one length of it, which can be wider than it is
here, as long as it repeats. Run by itself it does it to the game's furrow.png, which has no script of its own, if that is not done already."""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np
from PIL import Image
TIMES, SPARE = 6, 16
def long(a): return np.concatenate([a[:, -SPARE:]] + [a] * TIMES + [a[:, :SPARE]], 1)
if __name__ == '__main__':
    a = np.asarray(Image.open(GAME_TEX + 'furrow.png').convert('RGBA')); a = a if a.shape[1] == 256 else a[:, SPARE:SPARE + 256]
    Image.fromarray(long(a)).save(ART_TEX + 'furrow.png')
