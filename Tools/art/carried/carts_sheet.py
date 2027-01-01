"""Folk with the spade, the barrow and the hand cart: out/carts_sheet.png, and with --film out/carts.mp4"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
import sheet; from sheet import *; from carts import CARTS, rest
TOOLS['digging'] = THINGS_['digging'] = ('dig', 'carry', ['spade'])
def stuff(names, M, at, x, z, yaw):
    Y = turn('y', yaw); T = np.concatenate([SHAPES[n] for n in names]).reshape(-1, 3, 8).copy(); T[..., :3] = (T[..., :3] @ M.T + at) @ Y.T; T[..., 3:6] = T[..., 3:6] @ M.T @ Y.T; return T, CT, x, z
def cart(name, load=(), x=0., z=0., yaw=0., rolled=0., down=False):
    """rolled: elmos it has been pushed; down: on its legs"""
    c = CARTS[name]; y_, z_ = c['axle']; M = turn('x', rest(c)) if down else np.eye(3); a = np.array([0, y_, z_]); return [stuff([name, *load], M, a - M @ a, x, z, yaw), stuff([name + 'wheel'], turn('x', np.degrees(rolled / c['radius'])), a, x, z, yaw)]
def pushing(kind, look, name, load=(), x=0., z=0., yaw=0., t=0.):
    """t: elmos walked"""
    F = FIG[kind]; tu, drop = walk.between(KEYS[kind], t / walk.GAIT[kind]['cycle']); tu = {(n, a): v for n, (a, v) in tu.items()}; tu.update({(n, 'x'): a for n, a in walk.hold(F, {'handcart': 'cart'}.get(name, name)).items()}); M = {}
    for (n, a), v in sorted(tu.items(), key=lambda q: q[0][1] == 'x'): M[n] = M.get(n, np.eye(3)) @ turn(a, v)
    b = person(kind, M, x, z, yaw, **look); b[0][..., 1] += drop; return [b] + cart(name, load, x, z, yaw, t)
def digger(kind, look, f, x=0., z=0., yaw=0.):
    Y = turn('y', yaw); p = Y @ (6.5, 0, -7.); return laden(kind, look, 'digging', None, x, z, yaw, f) + cart('barrow', (), x + p[0], z + p[2], yaw, 0, True)
BR = ['cart_bricks_%d' % i for i in range(1, 13)]
if __name__ == '__main__':
    if '--film' in sys.argv:
        import subprocess; from multiprocessing import Pool; N = 150
        def frame(k):
            s = digger('man', MEN[1], k, -4, 6, 25) + pushing('man', MEN[0], 'handcart', BR, -58 + .6 * k, 26, 90, k * .6) + pushing('woman', WOMEN[1], 'barrow', ['clayheap'], 50 - .6 * k, -16, -90, k * .6); draw(s, 0, .5, 10.5, 1200, 560, 600, 250).save('/tmp/carts/%03d.png' % k)
        os.makedirs('/tmp/carts', exist_ok=True)
        with Pool() as p: p.map(frame, range(N))
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', '30', '-i', '/tmp/carts/%03d.png', '-c:v', 'libx264', '-crf', '19', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', ART_OUT + 'carts.mp4'], check=True); sys.exit()
    o = Image.new('RGB', (2100, 1800), GROUND); W, H = 700, 450
    def put(i, s, yaw=-.9, pitch=.32, sc=21, cx=250, cy=350): o.paste(draw(s, yaw, pitch, sc, W, H, cx, cy), (W * (i % 3), H * (i // 3)))
    put(0, pushing('man', MEN[0], 'handcart', BR, t=3.)); put(1, pushing('woman', WOMEN[0], 'handcart', ['cart_stone_1', 'cart_stone_2', 'cart_stone_3'], t=1.5)); put(2, pushing('man', MEN[3], 'handcart', ['cart_timber_1', 'cart_timber_2', 'cart_timber_3'], t=6.))
    put(3, pushing('man', MEN[1], 'barrow', ['clayheap'], t=3.), sc=25); put(4, pushing('woman', WOMEN[3], 'barrow', ['barrowspade'], t=5.), sc=25); put(5, cart('handcart', down=True), yaw=2.4, cx=420, cy=300)
    for i, f in enumerate((18, 34, 56, 66, 50, 0)): put(6 + i, digger('woman' if i == 2 else 'man', (WOMEN if i == 2 else MEN)[1], f), yaw=-.9 if i < 5 else 2.2, sc=24, cx=300, cy=330)
    o.save(ART_OUT + 'carts_sheet.png')
