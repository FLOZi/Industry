"""The brickworks with its folk, to look at before it goes in the game: out/bricks_sheet.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
from folk_sheet import *
from PIL import ImageDraw, ImageFont
SIZE = dict(brick_press=(7, 5), drying_yard=(7, 5), brick_clamp=(5, 5), brick_kiln=(7, 5))
def works(name, x=0., z=0., stage=9, yaw=0., **n):
    """n: how many of each are there, as formed=8 or a pair (from, to); fire=1 and burning=1 to have it lit"""
    def on(p):
        k = p.rstrip('0123456789'); i = int('0' + p[len(k):])
        if not k: return i <= stage
        if k in ('lever', 'sweep'): return stage > 4
        a, b = n[k] if isinstance(n.get(k), tuple) else (1, n.get(k, 0)); return a <= i <= b if i else bool(b)
    T, t, _ = model(find('Objects3d/Building/', name + '.s3o'), on); M = turn('y', yaw); T = T.copy(); T[..., :3] = T[..., :3] @ M.T; T[..., 3:6] = T[..., 3:6] @ M.T; G, tex = ground_plate(name + '_plate.png', *SIZE[name]); G = G.copy(); G[..., :3] = G[..., :3] @ M.T
    return [(G, tex, x, z), (T, textures(*t), x, z)]
SIZE.update(quarry=(7, 5), quarry_crane=(6, 6))
def man(i, x, z, yaw=0., k='man', pose={}): return person(k, pose, x=x, z=z, yaw=yaw, **(MEN if k == 'man' else WOMEN)[i])
def inside(): T, t, _ = model(find('Objects3d/Building/', 'brick_press.s3o'), lambda p: p in ('4', '5', 'lever', 'sweep')); return [(T, textures(*t), 0, 0)]
if __name__ == '__main__':
    W = 2100; o = Image.new('RGB', (W, 4400), GROUND); d = ImageDraw.Draw(o); F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 24)
    def put(s, yaw, pitch, sc, x, y, w, h, cx, cy, t): o.paste(draw(s, yaw, pitch, sc, w, h, cx, cy), (x, y)); d.text((x + 14, y + 10), t, font=F, fill=(250, 246, 230))
    press = works('brick_press', clay=10, formed=20) + [man(3, -30, 9.5, 180), man(0, -1, 13., 180)]
    put(press, -.38, .40, 11., 0, 0, 1250, 700, 640, 440, 'Brick press: moulding bench, lever press, pug mill, clay, formed bricks'); put(works('brick_press', clay=4, formed=9), .55, .34, 7.6, 1250, 0, 850, 700, 440, 420, 'part full')
    put(works('brick_press', stage=1, clay=10, formed=20) + inside() + [man(3, -30, 9.5, 180), man(0, 1.5, 14., 200)], .35, .5, 11.5, 0, 3760, 1250, 640, 690, 370, 'Brick press with the roof off'); put(works('brick_kiln', dried=40, fire=1), -1.2, .3, 7.6, 1250, 3760, 850, 640, 440, 420, 'the end of the kiln')
    dry = works('drying_yard', formed=(31, 40), dried=30) + [man(1, -48, 0, 90)]
    put(dry, -.42, .36, 11., 0, 700, 1250, 640, 630, 390, 'Drying yard: 30 dry, 10 still wet'); put(works('drying_yard', formed=(1, 14)), 1.0, .30, 9., 1250, 700, 850, 640, 400, 400, 'from the end, 14 wet')
    for i, (k, t) in enumerate([(dict(dried=8, faggot=5), 'Clamp: 8 dried, 5 firewood'), (dict(dried=20, faggot=12), 'full, ready to light'), (dict(burning=1, fire=1, faggot=6), 'burning (smoke from the top)'), (dict(red=18), 'opened: red bricks')]): put(works('brick_clamp', **k) + ([man(2, 24, 22, 20)] if i in (1, 2) else []), -.42, .42, 7.2, 525 * i, 1340, 525, 480, 262, 300, t)
    put(works('brick_kiln', dried=40, faggot=16, fire=1) + [man(0, -9, 32, 170), man(2, 44, 24, 200)], -.42, .42, 11., 0, 1820, 1250, 800, 640, 530, 'Scotch kiln, lit'); put(works('brick_kiln', dried=26, faggot=9), .5, .85, 7.6, 1250, 1820, 850, 800, 420, 430, 'being filled: 26 dried')
    put(works('brick_kiln', red=39), 2.7, .45, 5.6, 0, 2620, 640, 440, 320, 280, 'from behind, red bricks')
    for i in range(3): put(works('brick_kiln', stage=i + 1), -.42, .42, 3.1, 640 + 280 * i, 2620, 280, 440, 140, 270, 'stage %d' % (i + 1))
    put(works('brick_press', stage=2), -.42, .42, 3.2, 1480, 2620, 310, 440, 160, 270, 'press'); put(works('drying_yard', stage=2), -.42, .42, 3.2, 1790, 2620, 310, 440, 155, 270, 'yard')
    far = works('brick_press', -72, 38, clay=8, formed=12) + works('drying_yard', 64, 40, formed=12, dried=(13, 34)) + works('brick_clamp', -78, -45, burning=1, fire=1, faggot=8) + works('brick_kiln', 50, -42, dried=40, fire=1, faggot=12) + [man(i % 4, x, z, 50 * i, 'woman' if i == 2 else 'man') for i, (x, z) in enumerate([(-92, 54), (-63, 58), (-5, 45), (0, -10), (75, -14), (-40, -20)])]
    put(far, -.3, .8, 4.9, 0, 3060, 2100, 700, 1030, 375, 'together'); o.save(ART_OUT + 'bricks_sheet.png')
