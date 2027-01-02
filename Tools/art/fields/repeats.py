"""scrub.png has its 64 elmos (256 pixels) of pattern six times over, and 4 elmos more of it at each end that are never drawn, so that no decal goes over the
end of its picture (LuaRules/Gadgets/gfx_fields.lua says why). long() makes that of one length of it, which can be wider than it is here, as long as it repeats.
furrows.py does the same for the rows."""
import numpy as np
TIMES, SPARE = 6, 16
def long(a): return np.concatenate([a[:, -SPARE:]] + [a] * TIMES + [a[:, :SPARE]], 1)
