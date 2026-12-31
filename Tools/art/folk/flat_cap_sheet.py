"""The flat caps, close to, on several men, and in a crowd picked by the game's own odds: out/flat_cap_sheet.png"""
import subprocess, tempfile
from folk_sheet import *
HEAD = ('head_man', 'sides_', 'beard_', 'hat_')
def head(yaw, pitch, scale, w, h, **look):                       # only from the neck up, about the middle of the head
    seen = {p for p in looks.man(**look) if p.startswith(HEAD)}; t, _, _ = model(FOLK + 'folk_man.s3o', lambda p: p in seen); t = t.copy(); t[..., 1] -= 12.8; return draw([(t, TEX, 0, 0)], yaw, pitch, scale, w, h, w // 2, h // 2)
def crowd(n, seed):
    """n men, as LuaRules/Configs/folk_looks.lua picks them: the pieces each shows"""
    lua = 'math.randomseed(%d) local L = dofile("LuaRules/Configs/folk_looks.lua") for i = 1, %d do local s = {} for p in pairs(L.Worn("folk_male", L.Random("folk_male"))) do s[#s + 1] = p end print(table.concat(s, " ")) end' % (seed, n)
    with tempfile.NamedTemporaryFile('w', suffix='.lua') as f:    # (texlua reads only files)
        f.write(lua); f.flush(); return [set(l.split()) for l in subprocess.check_output(['texlua', f.name], text=True, cwd=GAME_DIR).splitlines()]
if __name__ == '__main__':
    W = 2000; o = Image.new('RGB', (W, 2330), GROUND); D = np.radians
    for i, (yaw, pitch) in enumerate(((0, .12), (-90, .05), (-145, .3), (-35, .75))): o.paste(head(D(yaw), pitch, 125, 500, 500, hair=2, hat='flat1'), (500 * i, 0))
    for i, k in enumerate((dict(hair=1, hat='flat2'), dict(hair=3, hat='flat2', beard=True), dict(hair=4, hat='flat3', beard=True), dict(hair=2, hat='flat3', beard=True), dict(hair=4, hat='flat1', beard=True))): o.paste(head(D((-35, -90, -40, 150, 30)[i]), .2, 90, 400, 360, **k), (400 * i, 500))
    men = [dict(hair=1, hat='flat1', top='waistcoat1', legs='trousers1'), dict(hair=2, beard=True, hat='flat2', top='jacket', legs='trousers2'), dict(hair=3, hat='flat3', top='waistcoat2', legs='trousers2'), dict(hair=4, beard=True, hat='flat1', top='jacket', legs='trousers1'), dict(hair=2, hat='flat2', top='waistcoat2', legs='trousers1'), dict(hair=1, beard=True, hat='flat3', top='waistcoat1', legs='trousers2'), dict(hair=1, hat='cap', top='jacket', legs='trousers2'), dict(hair=3, hat='felt', top='waistcoat1', legs='trousers1')]   # the last two for comparison
    for i, k in enumerate(men): o.paste(draw([person('man', yaw=(-30, 25, -80, -25, -150, 30, -30, 25)[i], **k)], 0, .25, 38, 250, 620, 125, 580), (250 * i, 870))
    sc = []; r = np.random.default_rng(3)
    for i, seen in enumerate(crowd(20, 1851)):
        t, _, _ = model(FOLK + 'folk_man.s3o', lambda p: p in seen); M = turn('y', r.uniform(0, 360)); t = t.copy(); t[..., :3] = t[..., :3] @ M.T; t[..., 3:6] = t[..., 3:6] @ M.T; sc.append((t, TEX, (i % 5 - 2) * 13 + r.uniform(-3, 3), (i // 5 - 1.5) * 13 + r.uniform(-3, 3)))
    o.paste(draw(sc, -.4, .85, 14, 1240, 820, 620, 470), (0, 1500)); o.paste(draw(sc, -.4, .85, 5.5, 740, 820, 370, 440), (1250, 1500))   # near, and as far off as the game usually is
    o.save(ART_OUT + 'flat_cap_sheet.png')
