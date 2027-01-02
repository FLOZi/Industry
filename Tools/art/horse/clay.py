"""The shape alone, in plain clay, to judge it by: out/horse_clay.png"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../artlib')]
import shape; from render import *
def tris(H, skip=()):
    o = []
    for piece, j, c, P, N, two in H.patches:
        if c in skip: continue
        h, w = P.shape[:2]
        for i in range(h - 1):
            for k in range(w - 1):
                for q in (((i, k), (i, k + 1), (i + 1, k + 1)), ((i, k), (i + 1, k + 1), (i + 1, k))):
                    t = np.zeros((3, 8)); t[:, :3] = [P[a] for a in q]; t[:, 3:6] = [N[a] for a in q]; t[:, 6:] = .5 
                    if np.linalg.norm(np.cross(t[1, :3] - t[0, :3], t[2, :3] - t[0, :3])) > 1e-5:
                        o.append(t)
                        if two: u = t[::-1].copy(); u[:, 3:6] *= -1; o.append(u)
    return np.array(o)
if __name__ == '__main__':
    H = shape.horse(); T = tris(H); f = lambda *c: np.tile(np.float32(c), (4, 4, 1)); tex = (f(176, 160, 140, 255), f(127.5, 127.5, 255, 255), f(0, 0, 220, 255)); o = Image.new('RGB', (1800, 1260), GROUND)
    for i, (yaw, pitch) in enumerate(((np.pi / 2, .05), (.0, .08), (.75, .3), (np.pi, .1), (2.4, .35), (-.9, .6))): o.paste(draw([(T, tex, 0, 0)], yaw, pitch, 27, 600, 630, 300 + (40 if i == 0 else 0), 560), (600 * (i % 3), 630 * (i // 3)))
    o.save(ART_OUT + 'horse_clay.png')
