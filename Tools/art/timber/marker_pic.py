"""The coppice marker's build menu picture, out/UnitPics/coppice_marker.png: its peg, before a coppiced tree with its
poles grown and one just cut. The peg is drawn larger than it is beside them: at its true size it would be lost."""
import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '../artlib'))
from render import *

GREEN = (98, 112, 84) # as preview.py has it
YAW, PITCH = .62, .5
def thing(path, right, near, size=1., yaw=0., shown=None):
    """a model, so far to the right in the picture and towards us, in elmos on the ground"""
    T, tex, _ = model(find('Objects3d/', path + '.s3o'), shown); T = T.copy(); M = turn('y', yaw).T
    T[..., :3] = T[..., :3] @ M * size; T[..., 3:6] = T[..., 3:6] @ M; c, s = np.cos(YAW), np.sin(YAW)
    return T, textures(*tex), right * c + near * s, near * c - right * s

if __name__ == '__main__':
    items = [(*ground_plate('scrub_patch.png', 6.8, 6.8, GREEN), 0., 0.), thing('trees/birch_coppice_3_1', 9, -14), thing('trees/hazel_stool_1', 17, 10),
        thing('Building/field_post', -17, 8, 4.6, 40, lambda p: p == 'peg')]
    p = ART_OUT + 'UnitPics/coppice_marker.png'; draw(items, YAW, PITCH, 8.2, 512, 512, 226, 418, ground=GREEN).resize((128, 128), Image.LANCZOS).save(p); print(p)
