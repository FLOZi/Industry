# The ground decal of a hole in a clay pit: UnitTextures/clay_hole.png. The hole is in the middle, its rim at 1/1.55 of the way
# out, and the bank of spoil to the right (LuaRules/Includes/claypit.lua has their shapes)
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from paths import *
import numpy as np
from PIL import Image
rng = np.random.default_rng(1850); N = 512; WIDER = 1.55
def noise(s, sv=None):
    sv = sv or s
    f = np.fft.rfft2(rng.normal(size=(N, N))); fy = np.fft.fftfreq(N)[:, None]; fx = np.fft.rfftfreq(N)[None]
    n = np.fft.irfft2(f * np.exp(-2 * np.pi**2 * ((fx * s)**2 + (fy * sv)**2)), s=(N, N)); return (n - n.mean()) / n.std()
def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def over(rgb, colour, a): return rgb * (1 - a[..., None]) + np.array(colour, float) * a[..., None]

y, x = np.mgrid[0:N, 0:N]; X, Y = ((x + .5) / N * 2 - 1) * WIDER, ((y + .5) / N * 2 - 1) * WIDER
r = np.hypot(X, Y); facing = (1 + X / np.maximum(r, 1e-6)) / 2; angle = np.arctan2(Y, X)
u = r + .05 * noise(24) + .025 * noise(8) # ragged

DAMP, CLAY, WORN, SPOIL = (66, 50, 39), (118, 84, 58), (146, 118, 84), (132, 101, 71)
rgb = np.ones((N, N, 3)) * np.array(CLAY, float)
rgb = over(rgb, WORN, smooth(.62, .98, u) * .85)
rgb = over(rgb, SPOIL, smooth(.95, 1.08, u) * .9)
rgb = over(rgb, DAMP, (1 - smooth(.12, .62, u + .06 * noise(14))) * .92)
rgb = over(rgb, (112, 112, 104), np.clip(noise(16, 9) - 1.0, 0, 1) * .16 * (1 - smooth(.5, .8, u))) # streaks of blue-grey clay, as there are in the Coal Measures
# spade cuts: short steps that run round the sides
cuts = np.sin(r * 40 + 3.5 * noise(26) + 1.6 * noise(9)); side = smooth(.25, .4, u) * (1 - smooth(.8, .95, u))
rgb *= (1 + .09 * np.clip(cuts, -1, .6) * side * np.clip(.35 + .7 * noise(17), 0, 1))[..., None] # here and there
rgb *= (1 + .07 * noise(6) + .07 * noise(2) + .06 * noise(.8))[..., None]
clods = np.clip((noise(2.2) - 1.3) * .9, 0, 1) * smooth(.9, 1.05, u)
rgb = over(rgb, (160, 130, 96), clods * .6)

# to where it reaches: as far as the bank does, and a little trodden ground everywhere else
edge = 1.06 + .40 * facing + .06 * noise(18) + .05 * noise(6) + .03 * noise(2)
a = (1 - smooth(-.16, .06, r - edge)) * .97
a *= np.clip((WIDER - np.maximum(abs(X), abs(Y))) / .06, 0, 1)
a[0] = a[-1] = 0; a[:, 0] = a[:, -1] = 0
Image.fromarray(np.dstack([rgb.clip(0, 255), a * 255]).round().astype(np.uint8), 'RGBA').save(ART_TEX + 'clay_hole.png')
