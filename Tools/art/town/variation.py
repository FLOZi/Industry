"""Runs the shader's own code for making buildings differ (between the <building variation> lines in ModelMaterials_GL4/templates) in
Chrome's WebGL, by way of playwright. python3 town/variation.py checks it, and draws out/variation_sheet.png.
The versions of GLSL differ a little, so this is not proof that the engine will compile it, but typing errors are found."""
import os, sys, json; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
import re
import numpy as np
from paths import GAME_DIR

T = GAME_DIR + 'ModelMaterials_GL4/templates/'
def settings():
    s = open(GAME_DIR + 'LuaRules/Configs/cus_defs.lua').read(); b = s[s.index('stonebuilding = {'):]; g = lambda k: float(re.search(k + r'\s*=\s*([\d.]+)', b).group(1)); return g('baseVertexDisplacement'), g('colourVariation')
def source():
    v, f = open(T + 'cus_gl4.vert.glsl').read(), open(T + 'cus_gl4.frag.glsl').read(); block = lambda s: s[s.index('// <building variation>'):s.index('// </building variation>')]
    fn = lambda s, head: s[s.index(head):s.index('\n}', s.index(head)) + 2]
    return '\n'.join([fn(v, 'float Perlin3D('), fn(v, 'vec3 hash31('), block(v), block(f)])
JS = '''([src, pts, place, shape, colour]) => {
 const gl = document.createElement('canvas').getContext('webgl2'); const sh = (t, s) => { const o = gl.createShader(t); gl.shaderSource(o, s); gl.compileShader(o); if (!gl.getShaderParameter(o, gl.COMPILE_STATUS)) throw gl.getShaderInfoLog(o); return o };
 const p = gl.createProgram(); gl.attachShader(p, sh(gl.VERTEX_SHADER, '#version 300 es\\nprecision highp float; in vec3 pos; uniform vec2 place; uniform float shape; uniform float colour; out vec3 moved; out vec3 walls; out vec3 roof;\\n' + src + '\\nvoid main() { float s = BuildingSeed(place); moved = VaryShape(pos, s, shape); walls = VaryColour(vec3(1.0), s, colour, 0.0); roof = VaryColour(vec3(1.0), s, colour, 0.9); gl_Position = vec4(0.0); }'));
 gl.attachShader(p, sh(gl.FRAGMENT_SHADER, '#version 300 es\\nprecision highp float; out vec4 c; void main() { c = vec4(1.0); }')); gl.transformFeedbackVaryings(p, ['moved', 'walls', 'roof'], gl.INTERLEAVED_ATTRIBS); gl.linkProgram(p); if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw gl.getProgramInfoLog(p); gl.useProgram(p);
 const b = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, b); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(pts), gl.STATIC_DRAW); const l = gl.getAttribLocation(p, 'pos'); gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, 3, gl.FLOAT, false, 0, 0); gl.bindBuffer(gl.ARRAY_BUFFER, null);
 const n = pts.length / 3, o = gl.createBuffer(); gl.bindBuffer(gl.TRANSFORM_FEEDBACK_BUFFER, o); gl.bufferData(gl.TRANSFORM_FEEDBACK_BUFFER, n * 36, gl.STREAM_READ); gl.bindBufferBase(gl.TRANSFORM_FEEDBACK_BUFFER, 0, o);
 gl.uniform2f(gl.getUniformLocation(p, 'place'), place[0], place[1]); gl.uniform1f(gl.getUniformLocation(p, 'shape'), shape); gl.uniform1f(gl.getUniformLocation(p, 'colour'), colour); gl.enable(gl.RASTERIZER_DISCARD); gl.beginTransformFeedback(gl.POINTS); gl.drawArrays(gl.POINTS, 0, n); gl.endTransformFeedback(); gl.finish();
 const r = new Float32Array(n * 9); gl.getBufferSubData(gl.TRANSFORM_FEEDBACK_BUFFER, 0, r); return Array.from(r) }'''
class Shader:
    def __enter__(self):
        from playwright.sync_api import sync_playwright
        self.p = sync_playwright().start(); self.b = self.p.chromium.launch(args=['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist']); self.g = self.b.new_page(); self.src = source(); return self
    def __exit__(self, *_): self.b.close(); self.p.stop()
    def run(self, points, place, shape, colour):
        """where the points go, and what the colours of walls and roof are multiplied by"""
        r = np.array(self.g.evaluate(JS, [self.src, np.asarray(points, float).ravel().tolist(), list(place), shape, colour])).reshape(-1, 9); return r[:, :3], r[0, 3:6], r[0, 6:]

if __name__ == '__main__':
    from options_sheet import *
    shape, colour = settings(); grid = np.array([(x, y, z) for x in range(-48, 49, 4) for y in range(0, 52, 4) for z in range(-24, 25, 4)], float)
    with Shader() as s:
        most, ground, step, W = [], [], [], []
        for i in range(60):
            at = (1000. + 16 * (i * 37 % 211), 3000. + 16 * (i * 91 % 197)); m, w, r = s.run(grid, at, shape, colour); d = m - grid; most.append(abs(d).max()); ground.append(abs(d[grid[:, 1] == 0]).max()); q = d.reshape(25, 13, 13, 3); step.append(max(abs(np.diff(q, axis=a)).max() for a in (0, 1, 2)) / 4); W.append((*w, *r))
            assert abs(d[grid[:, 1] == 0][:, 1]).max() < 1e-5, 'it leaves the ground'
        again = s.run(grid, (at[0] + .6, at[1] - .6), shape, colour)[0]; assert np.array_equal(again, m), 'a hair to one side is another building'
        W = np.array(W); print('moved: most %.2f elmos, usually %.2f; along the ground %.2f; bent by %.3f an elmo at most' % (max(most), np.median(most), max(ground), max(step))); print('colour: x', W.min(0).round(3), 'to', W.max(0).round(3)); assert max(most) <= shape * 1.01 and W.std(0).min() > .005
        o = Image.new('RGB', (2100, 1980), GROUND); d = ImageDraw.Draw(o); F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 22); say = lambda x, y, t: d.text((x, y), t, font=F, fill=(250, 246, 230))
        def vary(item, at, k=1.):
            T, t, x, z = item; T = T.copy(); m, w, r = s.run(T[..., :3].reshape(-1, 3), at, shape * k, colour * k); T[..., :3] = m.reshape(-1, 3, 3); up = T[..., 4].mean(1) > .45; T_ = []
            for q, c in ((T[~up], w), (T[up], r)): a = t[0].copy(); a[..., :3] = (a[..., :3] * c).clip(0, 255); T_.append((q, (a, *t[1:]), x, z))
            return T_
        plain = lambda x=0., z=0.: cottage(x, z); bake = lambda x=0., z=0.: (lambda M: (M[0], textures(*M[1]), x, z))(model(find('Objects3d/Building/', 'communal_bakehouse.s3o'), lambda n: not n.startswith('year') or n in ('year1_1', 'year2_8', 'year3_3', 'year4_7')))
        o.paste(draw([P, plain()], -.38, .42, 6., 700, 440, 345, 300), (0, 0)); say(14, 10, 'without')
        for i, at in enumerate(((2000, 3104), (2208, 3344), (2512, 3008), (2720, 3200), (3008, 3056))): x, y = 700 * ((i + 1) % 3), 440 * ((i + 1) // 3); o.paste(draw([P, *vary(plain(), at)], -.38, .42, 6., 700, 440, 345, 300), (x, y)); say(x + 14, y + 10, 'in another place')
        for i, (k, t) in enumerate(((0, 'level with the eye: without'), (1, 'as it is'), (3, 'three times as much, to see what it does'))): o.paste(draw([P, *vary(plain(), (2208, 3344), k)], -.12, .12, 6.4, 700, 380, 350, 330), (700 * i, 880)); say(700 * i + 14, 890, t)
        S = []
        for i in range(6): x, z = (i % 3) * 125 - 125, (i // 3) * 95; S += [(P[0], P[1], x, z), *vary(plain(x, z), (2000 + 176 * i, 3104 + 240 * (i % 4)))]
        o.paste(draw(S, -.3, .75, 3.7, 1400, 720, 660, 250), (0, 1260)); say(14, 1270, 'plain cottages, from above'); o.paste(draw(vary(bake(), (2304, 3408)), -.38, .42, 5.4, 700, 720, 350, 560), (1400, 1260)); say(1414, 1270, 'the bakehouse')
        o.save(ART_OUT + 'variation_sheet.png')
