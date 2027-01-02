"""The builder's yard, full, empty, as it goes up, and from close to: out/yard_sheet.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from render import *; from PIL import ImageDraw, ImageFont
FONT = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 26)
def yard(full=5, stage=3, cart=True, path=None, tex=None, ground='yard_ground.png'):
    def on(p): k = p.rstrip('0123456789'); return cart if p == 'cart' else int(p[len(k):]) <= full if k in ('stone', 'brick', 'timber') else not p.isdigit() or int(p) <= stage
    T, t, _ = model(path or find('Objects3d/Building/', 'log_buildersyard.s3o'), on); return [(*ground_plate(ground, 9, 9), 0, 0), (T, tex or textures(*t), 0, 0), folk(8, 22)]
def at(s, yaw, pitch, scale, look, w, h):
    """with the point `look` in the middle"""
    cw, sw, cp, sp = np.cos(yaw), np.sin(yaw), np.cos(pitch), np.sin(pitch); q = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]]) @ np.array([[cw, 0, -sw], [0, 1, 0], [sw, 0, cw]]) @ np.array(look, float); return draw(s, yaw, pitch, scale, w, h, int(w / 2 - q[0] * scale), int(h / 2 + q[1] * scale))
def sheet(rows, width):
    """rows of (height, [(scene, yaw, pitch, scale, look, what it is)])"""
    o = Image.new('RGB', (width, sum(h for h, _ in rows)), GROUND); d = ImageDraw.Draw(o); y = 0
    for h, shots in rows:
        w = width // len(shots)
        for i, (*v, t) in enumerate(shots): o.paste(at(*v, w, h), (i * w, y)); d.text((i * w + 14, y + 10), t, font=FONT, fill=(250, 246, 230))
        y += h
    return o
if __name__ == '__main__':
    F, E = yard(), yard(0); M = (0, 6, 2)
    sheet([(1000, [(F, -.45, .6, 10.5, M, 'Full'), (E, .5, .6, 10.5, M, 'Empty')]), (900, [(F, 2.6, .6, 9, M, 'From behind'), (F, 4.2, .6, 9, M, 'From the left')]), (620, [(yard(0, i, False), -.45, .6, 5.8, M, 'Stage %d' % i) for i in (1, 2, 3)]),
           (900, [(F, .12, .3, 22, (-24, 12, 36), 'The doors'), (F, -.6, .45, 20, (38, 6, 20), 'The stone')]), (900, [(F, .8, .42, 19, (-4, 7, 10), 'Under the lean-to'), (F, .4, .5, 19, (20, 4, -32), 'Timber and brick')])], 2400).save(ART_OUT + 'yard_sheet.png')
