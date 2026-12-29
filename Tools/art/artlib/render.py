"""Draws models much as the game does (textures, normal maps, roughness, holes), to look at before they go in the game.
It is not the engine: no shadows, no fog, and the light is a guess."""
import struct
import cv2, numpy as np
from PIL import Image
from paths import *

GROUND = (120, 130, 106)

def find(folder, name):
    """a file from out/ if it is there, else the game's own"""
    p = ART_OUT + folder + name
    return p if os.path.exists(p) else GAME_DIR + folder + name

def turn(axis, degrees):
    c, s = np.cos(np.radians(degrees)), np.sin(np.radians(degrees))
    return np.array({'x': [[1, 0, 0], [0, c, -s], [0, s, c]], 'y': [[c, 0, s], [0, 1, 0], [-s, 0, c]], 'z': [[c, -s, 0], [s, c, 0], [0, 0, 1]]}[axis])

def model(path, shown=None, turned={}):
    """An .s3o: its triangles (n, 3, 8: place, normal, texture), names of its two textures, and of its pieces.
    shown(name) says if a piece is seen; turned = {name: matrix}, as a script would turn it"""
    d = open(path, 'rb').read(); text = lambda o: d[o:d.index(b'\0', o)].decode(); head = struct.unpack('<i5f4i', d[12:52]); out = []; names = []
    def piece(o, M, at):
        q = struct.unpack('<10i3f', d[o:o + 52]); name = text(q[0]); names.append(name); at = at + M @ np.array(q[10:]); M = M @ turned.get(name, np.eye(3))
        if q[3] and q[7] and (shown is None or shown(name)):
            v = np.frombuffer(d, '<f4', q[3] * 8, q[4]).reshape(-1, 8).astype(float); v[:, :3] = v[:, :3] @ M.T + at; v[:, 3:6] = v[:, 3:6] @ M.T
            out.append(v[np.frombuffer(d, '<i4', q[7], q[8])].reshape(-1, 3, 8))
        for k in range(q[1]): piece(struct.unpack('<i', d[q[2] + 4 * k:q[2] + 4 * k + 4])[0], M, at)
    piece(head[6], np.eye(3), np.zeros(3))
    return np.concatenate(out) if out else np.zeros((0, 3, 8)), (text(head[8]), text(head[9])), names

def textures(name1, name2=None):
    """colour (with the holes as its alpha), normals and roughness"""
    a = np.asarray(Image.open(find('UnitTextures/', name1)).convert('RGBA')).astype(np.float32); h, w = a.shape[:2]; full = lambda *c: np.tile(np.float32(c), (h, w, 1))
    p = name2 and find('UnitTextures/', name2); b = np.asarray(Image.open(p).convert('RGBA')).astype(np.float32) if p and os.path.exists(p) else full(0, 0, 230, 255)
    p = find('UnitTextures/', name1.rsplit('.', 1)[0] + '_normal.png'); n = np.asarray(Image.open(p).convert('RGBA')).astype(np.float32) if os.path.exists(p) else full(127.5, 127.5, 255, 255)
    b, n = [t if t.shape == a.shape else cv2.resize(t, (w, h)) for t in (b, n)]
    return np.dstack([a[..., :3], b[..., 3]]), n, b

def ground_plate(name, squares_x, squares_z, ground=GROUND):
    """a building's ground decal, as a flat thing to draw"""
    a = np.asarray(Image.open(find('UnitTextures/', name)).convert('RGBA')).astype(np.float32); k = a[..., 3:] / 255; c = a.copy(); c[..., :3] = a[..., :3] * k + np.array(ground) * (1 - k) / 1.02; c[..., 3] = 255
    x, z = squares_x * 8., squares_z * 8.; g = np.zeros((4, 8)); g[:, :3] = [(-x, .02, z), (x, .02, z), (x, .02, -z), (-x, .02, -z)]; g[:, 4] = 1; g[:, 6:] = [(.001, .999), (.999, .999), (.999, .001), (.001, .001)]
    flat = lambda *v: np.tile(np.float32(v), (*a.shape[:2], 1)); return g[[[0, 1, 2], [0, 2, 3]]], (c, flat(127.5, 127.5, 255, 255), flat(0, 0, 255, 255)) # (no shine, so that its edge does not show)

def folk(x, z):
    """a man, 13.6 elmos tall, for scale"""
    worn = ('head_man', 'hair_1', 'hat_cap', '_waistcoat1', '_trousers1', 'foot_boot')
    t, _, _ = model(find('Objects3d/Folk/', 'folk_man.s3o'), lambda p: p.endswith(worn)); return t, textures('folk.png', 'folk2.png'), x, z

def _sample(t, uv):
    h, w = t.shape[:2]; f = np.floor(uv); r = uv - f; x, y = f.astype(int).T; a, b = r[:, :1], r[:, 1:]; g = lambda i, j: t[(y + j) % h, (x + i) % w]
    return (g(0, 0) * (1 - a) + g(1, 0) * a) * (1 - b) + (g(0, 1) * (1 - a) + g(1, 1) * a) * b

def draw(items, yaw, pitch, scale, w, h, cx, cy, light=(.45, .75, .6), ground=GROUND, SS=2):
    """items: (triangles, textures, x, z) each. yaw 0 looks at the front (+z), pi/2 at the +x side; pitch 0 is level.
    scale: pixels an elmo. cx, cy: where on the picture the origin is"""
    W, H = w * SS, h * SS; scale, cx, cy = scale * SS, cx * SS, cy * SS; L = np.array(light, float); L /= np.linalg.norm(L)
    cw, sw, cp, sp = np.cos(yaw), np.sin(yaw), np.cos(pitch), np.sin(pitch); M = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]]) @ np.array([[cw, 0, -sw], [0, 1, 0], [sw, 0, cw]]); half = L + M[2]; half /= np.linalg.norm(half)
    img = np.tile(np.float32(ground), (H, W, 1)); depth = np.full((H, W), -1e9)
    for T, (colour, normal, rough), ox, oz in items:
        T = T.copy(); T[..., 0] += ox; T[..., 2] += oz; P = T[..., :3] @ M.T; S = np.stack([cx + P[..., 0] * scale, cy - P[..., 1] * scale], -1); th, tw = colour.shape[:2]
        for t, (a, b, c) in zip(range(len(T)), S):
            area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
            if area >= 0: continue # its back
            x0, y0 = np.maximum(np.floor(S[t].min(0)), 0).astype(int); x1, y1 = np.minimum(np.ceil(S[t].max(0)), [W - 1, H - 1]).astype(int)
            if x1 < x0 or y1 < y0: continue
            Y, X = np.mgrid[y0:y1 + 1, x0:x1 + 1]; l1 = ((X - a[0]) * (c[1] - a[1]) - (Y - a[1]) * (c[0] - a[0])) / area; l2 = ((b[0] - a[0]) * (Y - a[1]) - (b[1] - a[1]) * (X - a[0])) / area; l0 = 1 - l1 - l2
            z = l0 * P[t, 0, 2] + l1 * P[t, 1, 2] + l2 * P[t, 2, 2]; window = np.s_[y0:y1 + 1, x0:x1 + 1]; m = (l0 >= -1e-4) & (l1 >= -1e-4) & (l2 >= -1e-4) & (z > depth[window])
            if not m.any(): continue
            at = lambda k: (l0 * T[t, 0, k] + l1 * T[t, 1, k] + l2 * T[t, 2, k])[m]; uv = np.stack([at(6) % 1 * tw, at(7) % 1 * th], -1).astype(np.float32) - .5
            co = _sample(colour, uv); ok = co[:, 3] >= 127.5; N = np.stack([at(3), at(4), at(5)], -1); N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
            # the normal map, as the engine and its shader do it
            p1, p2 = T[t, 1, :3] - T[t, 0, :3], T[t, 2, :3] - T[t, 0, :3]; u1, u2 = T[t, 1, 6:] - T[t, 0, 6:], T[t, 2, 6:] - T[t, 0, 6:]; det = u1[0] * u2[1] - u2[0] * u1[1]
            Tn = (p1 * u2[1] - p2 * u1[1]) / det if abs(det) > 1e-12 else np.array([1., 0, 0]); Tn = Tn - N * (N @ Tn)[:, None]; Tn /= np.linalg.norm(Tn, axis=1, keepdims=True) + 1e-9
            q = _sample(normal, uv)[:, :3] / 127.5 - 1; N = Tn * q[:, :1] + np.cross(N, Tn) * q[:, 1:2] + N * q[:, 2:3]; N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
            r = _sample(rough, uv)[:, 2] / 255; shine = np.clip(N @ half, 0, 1) ** (2 / np.maximum(r, .1) ** 4) * (1 - r) * 160
            seen = np.zeros_like(m); seen[m] = ok; depth[window][seen] = z[seen]; img[window][seen] = (co[:, :3] * (.42 + .85 * np.clip(N @ L, 0, 1))[:, None] + shine[:, None])[ok]
    return Image.fromarray(cv2.resize(img.clip(0, 255).astype(np.uint8), (w, h), interpolation=cv2.INTER_AREA))
