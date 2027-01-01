# The ground decals of a hole in a clay pit, UnitTextures/clay_hole.png, and in a quarry (at the end). The hole is in the middle, its rim at 1/1.55 of the way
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

# The same for a quarry: UnitTextures/stone_hole.png. Buff sandstone in beds, broken along its joints, with soil round the
# lip and rubble on the bank
from scipy.spatial import cKDTree
rng = np.random.default_rng(1851)
u = r + .04 * noise(24) + .02 * noise(8)
FLOOR, ROCK, SOIL, RUBBLE = (104, 94, 76), (166, 145, 108), (104, 82, 56), (150, 134, 104)
# cut back in straight faces, along the joints: so its ledges have corners, each bed its own
bed, step, tone = np.zeros((N, N)), np.ones((N, N)), np.zeros((N, N)); wob = .018 * noise(16) + .008 * noise(3)
for k, out in enumerate(np.linspace(.20, .90, 7)):
    way = np.sort(rng.uniform(0, 2 * np.pi, 3)) ; way = np.concatenate([way, way + np.pi * rng.uniform(.8, 1.2, 3), np.arange(4) * np.pi / 2 + rng.uniform(0, 1.5)])
    far = np.max([(X * np.cos(w) + Y * np.sin(w)) / rng.uniform(.9, 1.06) for w in way], 0) + wob - out # past this ledge: above it
    above = far > 0; step = np.where(above, far, step); bed += above; tone = np.where(above, rng.uniform(-1, 1), tone)
rgb = np.ones((N, N, 3)) * np.array(ROCK, float) * (1 + .09 * tone + .05 * noise(20, 5))[..., None]
rgb = over(rgb, FLOOR, (1 - smooth(.15, .55, u)) * .75)
lit = smooth(.17, .26, u) * (1 - smooth(.84, .94, u))
rgb *= (1 - .50 * (1 - smooth(0, .035, step)) * lit + .10 * (1 - smooth(.035, .07, step)) * smooth(.03, .04, step) * lit)[..., None] # the face of each ledge, in shadow, and its edge
ang, rad = rng.uniform(-np.pi, np.pi, 170), np.sqrt(rng.uniform(0, 1, 170)) * 1.1
d, _ = cKDTree(np.stack([np.cos(ang) * rad, np.sin(ang) * rad], 1)).query(np.stack([X, Y], -1).reshape(-1, 2) + .01 * noise(4).reshape(-1, 1), k=2)
joint = (d[:, 1] - d[:, 0]).reshape(N, N)
rgb *= (1 - .30 * (1 - smooth(.003, .014, joint)) * np.clip(.3 + .8 * noise(22), 0, 1))[..., None] # a crack here and there
loose = np.clip((noise(3.5) - 1.1) * 1.2, 0, 1) * (1 - smooth(.3, .7, u)); rgb = over(rgb, (178, 160, 124), loose * .7)
rgb = over(rgb, (156, 110, 62), np.clip(noise(18) - .9, 0, 1) * .4) # iron stains
rgb = over(rgb, SOIL, smooth(.84, .96, u) * .9)
rgb = over(rgb, RUBBLE, smooth(.98, 1.12, u) * (.35 + .55 * facing))
chips = np.clip((noise(2.6) - 1.0) * .9, 0, 1) * smooth(.85, 1.0, u); rgb = over(rgb, (190, 174, 138), chips * .8)
rgb *= (1 + .06 * noise(6) + .06 * noise(2) + .06 * noise(.8))[..., None]
edge = 1.04 + .40 * facing + .06 * noise(18) + .05 * noise(6) + .03 * noise(2)
a = (1 - smooth(-.16, .06, r - edge)) * .97
a *= np.clip((WIDER - np.maximum(abs(X), abs(Y))) / .06, 0, 1)
a[0] = a[-1] = 0; a[:, 0] = a[:, -1] = 0
Image.fromarray(np.dstack([rgb.clip(0, 255), a * 255]).round().astype(np.uint8), 'RGBA').save(ART_TEX + 'stone_hole.png')
