"""Pictures of a model, to show before it goes in the game: front, back, from above, and each stage of building.

  python3 Tools/art/preview.py communal_bakehouse --plate communal_bakehouse_plate.png 7 6 --show 1837
  python3 Tools/art/preview.py post_mill --plate post_mill_plate.png 9 14 --turn shaft x -14.56 --turn buck y 35
  python3 Tools/art/preview.py communal_bakehouse --plate communal_bakehouse_plate.png 7 6 --pic bakehouse

It takes files from out/ if they are there, and the game's own if not, and writes out/<model>_preview.png.
  --plate PICTURE X Z     its ground decal, and the decal's size in footprint squares
  --beside MODEL          another building next to it, to compare
  --turn PIECE AXIS DEG   as its script would
  --show YEAR             the date on a date stone
  --pic NAME              make its build menu picture instead: out/UnitPics/NAME.png
  --fill PART             how much of that picture the model fills (0.86)

unitpics.sh has the command for each of the build menu pictures."""
import argparse, os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'artlib'))
from render import *

ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument('model'); ap.add_argument('--plate', nargs=3); ap.add_argument('--beside'); ap.add_argument('--turn', nargs=3, action='append', default=[]); ap.add_argument('--show', default='1837'); ap.add_argument('--pic'); ap.add_argument('--fill', type=float, default=.86)
a = ap.parse_args()
turned = {p: turn(axis, float(deg)) for p, axis, deg in a.turn}
def load(name, stages=99, x=0.):
    path = find('Objects3d/Building/', name + '.s3o')
    def shown(piece):
        if piece == 'peg': return False
        kind = piece.rstrip('0123456789'); n = int('0' + piece[len(kind):]) # (the brickworks: some of what is in store, and the fires lit)
        if name in ('brick_clamp', 'brick_kiln') and kind in ('dried', 'red'): return False
        if name == 'drying_yard' and kind in ('formed', 'dried'): return stages > 9 and (kind == 'dried') == (n % 20 in range(1, 15))
        if piece.startswith('option_'): return piece.rsplit('_', 1)[0] in ('option_door_green', 'option_stack_mid', 'option_back_plain', 'option_doorl_red', 'option_doorm_green', 'option_doorr_wood', 'option_porch_leanto' if name == 'res_weavers' else '', 'option_endstack_yes') # (the cottage's plainest)
        if piece.startswith('year'): return stages > 9 and piece in ['year%d_%s' % (i + 1, c) for i, c in enumerate(a.show)]
        return not piece.isdigit() or int(piece) <= stages
    t, tex, pieces = model(path, shown, turned if name == a.model else {}); return (t, textures(*tex), x, 0.), pieces
it, pieces = load(a.model); T = it[0]; lo, hi = T[..., :3].reshape(-1, 3).min(0), T[..., :3].reshape(-1, 3).max(0); lo[1] = max(lo[1], 0)
plate = [(*ground_plate(a.plate[0], float(a.plate[1]), float(a.plate[2])), 0., 0.)] if a.plate else []
def fit(items, yaw, pitch, w, h, margin=.05, **k):   # as large as fits
    P = np.concatenate([(i[0][..., :3] + [i[2], 0, i[3]]).reshape(-1, 3) for i in items]); P = P[P[:, 1] > -.5]; c, s, cp, sp = np.cos(yaw), np.sin(yaw), np.cos(pitch), np.sin(pitch)
    x = P[:, 0] * c - P[:, 2] * s; y = P[:, 1] * cp - (P[:, 0] * s + P[:, 2] * c) * sp; sc = min(w * (1 - 2 * margin) / np.ptp(x), h * (1 - 2 * margin) / np.ptp(y)); return draw(items, yaw, pitch, sc, w, h, w / 2 - (x.min() + x.max()) / 2 * sc, h / 2 + (y.min() + y.max()) / 2 * sc, **k)
if a.pic:
    ground = (98, 112, 84); plate = [(*ground_plate(a.plate[0], float(a.plate[1]), float(a.plate[2]), ground), 0., 0.)] if a.plate else []
    # what is above the ground fills it; its ground may run off the edge
    P = T[..., :3].reshape(-1, 3) * 1.; P[:, 1] = P[:, 1].clip(0); c, s, cp, sp = np.cos(.62), np.sin(.62), np.cos(.5), np.sin(.5); x = P[:, 0] * c - P[:, 2] * s; y = P[:, 1] * cp - (P[:, 0] * s + P[:, 2] * c) * sp; sc = a.fill * 512 / max(np.ptp(x), np.ptp(y))
    p = ART_OUT + 'UnitPics/%s.png' % a.pic; draw(plate + [it], .62, .5, sc, 512, 512, 256 - (x.min() + x.max()) / 2 * sc, 256 + (y.min() + y.max()) / 2 * sc, ground=ground).resize((128, 128), Image.LANCZOS).save(p); print(p); sys.exit()
o = Image.new('RGB', (2000, 1650), GROUND); m = 9.
o.paste(fit(plate + [it, folk(lo[0] * .4, hi[2] + m)], -.5, .45, 1000, 950), (0, 0)); o.paste(fit(plate + [it, folk(hi[0] * .4, lo[2] - m)], 2.64, .45, 1000, 950), (1000, 0))
n = max([int(p) for p in pieces if p.isdigit()] or [0]); w = 2000 // (n + 1)
for k in range(1, n + 1): o.paste(fit([load(a.model, k)[0], (it[0] * 0, it[1], 0, 0)] if k > n else [load(a.model, k)[0]], -.5, .6, w, 700, .08), (w * (k - 1), 950))
if a.beside:
    other, _ = load(a.beside); x0 = other[0][..., 0].max(); last = [it, (other[0], other[1], lo[0] - x0 - 10, 0.)]; o.paste(fit(last, .35, .42, w, 700), (w * n, 950))
else: o.paste(fit(plate + [it], 0, 1.5, w, 700), (w * n, 950))
p = ART_OUT + a.model + '_preview.png'; o.save(p); print(p, len(T), 'triangles; from', lo.round(1), 'to', hi.round(1))
