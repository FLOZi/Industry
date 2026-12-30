"""Pictures of the trees, to look at: out/trees_growing.png, and trees_coppiced.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
from render import *
from species import *
from multiprocessing import Pool
from PIL import ImageDraw, ImageFont
FONT = lambda s: ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', s)
TEX = None
def item(name, x=0., z=0., yaw=0.):
    T, t, _ = model(ART_OUT + 'Objects3d/trees/' + name + '.s3o'); M = turn('y', yaw); T = T.copy(); T[..., :3] = T[..., :3] @ M.T; T[..., 3:6] = T[..., 3:6] @ M.T; return T, TEX, x, z
def row(args):
    name, stages, xs, w, h, scale = args; global TEX; TEX = textures('trees.png', 'trees2.png'); its = [item('%s_%s' % (name, s), x, 0, 25) for s, x in zip(stages, xs)]; its.append(folk(xs[0] - 17, 4)); im = draw(its, -.25, .42, scale, w, h, 62, h - 42); d = ImageDraw.Draw(im); d.text((14, 10), name if name != 'pine' else 'Scots pine', font=FONT(24), fill=(250, 246, 230)); return im
def sheet(rows, file, cols=1):
    with Pool() as p: ims = p.map(row, rows, 1)
    w, h = ims[0].size; n = -(-len(ims) // cols); o = Image.new('RGB', (w * cols, h * n), GROUND); [o.paste(i, (k % cols * w, k // cols * h)) for k, i in enumerate(ims)]; o.save(ART_OUT + file)
def scene(file):
    """a wood beside a cottage, about as the game's camera has it: tall trees, a cut coppice coming up, and one part just felled"""
    global TEX; TEX = textures('trees.png', 'trees2.png'); g = np.random.default_rng(12); its = [(*ground_plate('res_cottage_plate.png', 8, 6), 0., 0.)]; t, tex, _ = model(find('Objects3d/Building/', 'res_cottage.s3o')); its.append((t, textures(*tex), 0., 0.)); its += [folk(30, 62), folk(180, 40)]
    def put(kinds, x0, x1, z0, z1, step, stage):
        for i, z in enumerate(np.arange(z0, z1, step)):
            for x in np.arange(x0 + (i % 2) * step / 2, x1, step): n = kinds[g.integers(len(kinds))]; v = g.integers(1, 3); its.append(item((n + '_' + stage[g.integers(len(stage))]).replace('#', str(v)), x + g.uniform(-9, 9), z + g.uniform(-9, 9), g.uniform(0, 360)))
    put(['oak', 'oak', 'birch', 'ash', 'rowan'], -190, 420, -260, -90, 58, ['mature_#', 'mature_#', 'pole_#']); put(['oak', 'birch', 'ash', 'hazel', 'hazel', 'alder'], 215, 430, -70, 70, 46, ['coppice_3_#', 'coppice_2_#']); put(['oak', 'birch', 'hazel', 'ash'], 110, 215, -60, 90, 44, ['stool_#', 'coppice_1_#', 'coppice_1_#'])
    put(['pine'], -340, -200, -200, 0, 54, ['mature_#', 'pole_#']); put(['oak', 'ash', 'birch'], -250, -90, 30, 130, 46, ['sapling_#', 'young_#', 'young_#', 'regrowth_#', 'felled'])
    draw(its, -.15, .72, 2.35, 1900, 1050, 860, 700).save(ART_OUT + file)
if __name__ == '__main__':
    sheet([(n, ('sapling_1', 'young_1', 'pole_1', 'mature_1', 'mature_2'), (0, 40, 100, 180, 268), 980, 370, 2.4) for n in NAMES], 'trees_growing.png', 2)
    sheet([(n, ('regrowth_1', 'felled', 'stool_1', 'coppice_1_1', 'coppice_2_1', 'coppice_3_1'), (0, 18, 122, 160, 212, 278), 980, 260, 2.4) for n in NAMES if SPECIES[n]['stems']], 'trees_coppiced.png', 2); scene('trees_wood.png')
