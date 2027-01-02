"""Draws fields of corn with the game's own shaders and mesh (LuaRules/Shaders/crops.*, LuaRules/Includes/cropmesh.lua) in Chrome's WebGL: out/crops_sheet.png.
The versions of GLSL differ a little, so it is no proof that the engine will compile them, but typing errors are found, and it is how it should look, without
shadows. Wants playwright and texlua."""
import os, sys, json, base64, io, subprocess, re; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), p) for p in ('.', '../folk', '../artlib')]
from folk_sheet import *
from paths import *
from PIL import ImageDraw, ImageFont
def mesh():
    f = '/tmp/cropmesh_dump.lua'; open(f, 'w').write("local M=dofile('LuaRules/Includes/cropmesh.lua') local v,i,s=M.Make() print('['..table.concat(v,',')..']') print('['..table.concat(i,',')..']') print(s)"); o = subprocess.run(['texlua', f], cwd=GAME_DIR, capture_output=True, text=True); assert o.stdout, o.stderr
    a, b, c = o.stdout.strip().split('\n'); return json.loads(a), json.loads(b), int(c)
BLOCK = '''uniform mat4 cameraViewProj; uniform mat4 shadowView; uniform vec4 timeInfo; uniform vec4 windInfo; uniform vec4 mapSize; uniform vec4 sunDir; uniform vec4 sunAmbientModel; uniform vec4 sunDiffuseModel; uniform vec4 shadowDensity; uniform vec4 fogParams; uniform vec4 fogColor;'''
def glsl(n): s = open(GAME_DIR + 'LuaRules/Shaders/' + n).read(); s = re.sub(r'#(version|extension).*', '', s); return '#version 300 es\nprecision highp float; precision highp int; precision highp sampler2D; precision highp sampler2DShadow;\n' + s.replace('//__ENGINEUNIFORMBUFFERDEFS__', BLOCK)
JS = r'''async (a) => {
 const cv = document.createElement('canvas'); cv.width = a.w; cv.height = a.h; const gl = cv.getContext('webgl2', {antialias: true, preserveDrawingBuffer: true}); gl.getExtension('OES_texture_float_linear');
 const sh = (t, s) => { const o = gl.createShader(t); gl.shaderSource(o, s); gl.compileShader(o); if (!gl.getShaderParameter(o, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(o)); return o };
 const prog = (v, f) => { const p = gl.createProgram(); gl.attachShader(p, sh(gl.VERTEX_SHADER, v)); gl.attachShader(p, sh(gl.FRAGMENT_SHADER, f)); gl.linkProgram(p); if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p)); return p };
 const tex = async (url, mip) => { const i = new Image(); i.src = url; await i.decode(); const t = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, t); gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, i); gl.generateMipmap(gl.TEXTURE_2D); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); return t };
 const buf = (d, k) => { const b = gl.createBuffer(); gl.bindBuffer(k, b); gl.bufferData(k, d, gl.STATIC_DRAW); return b };
 const un = (p, o) => { for (const k in o) { const l = gl.getUniformLocation(p, k); if (!l) continue; const v = o[k]; if (k == 'folk') gl.uniform1fv(l, v); else if (v.length == 16) gl.uniformMatrix4fv(l, false, v); else if (v.length == 4) gl.uniform4fv(l, v); else if (v.length == 2) gl.uniform2fv(l, v); else gl.uniform1f(l, v) } };
 gl.viewport(0, 0, a.w, a.h); gl.clearColor(...a.sky, 1); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT); gl.enable(gl.DEPTH_TEST);
 const P = prog(`#version 300 es
 in vec3 p; in vec3 n; in vec2 t; uniform mat4 m; out vec2 u; out float l; uniform vec3 sun; void main() { u = t; l = max(dot(normalize(n), sun), 0.); gl_Position = m * vec4(p, 1.); }`, `#version 300 es
 precision highp float; in vec2 u; in float l; uniform sampler2D s; uniform vec3 am; uniform vec3 di; out vec4 c; void main() { c = texture(s, u); if (c.a < .5) discard; c = vec4(c.rgb * min(am + di * l, vec3(1.35)), 1.); }`);
 const e = a.engine; for (const o of a.things) { gl.useProgram(P); gl.bindVertexArray(gl.createVertexArray()); buf(new Float32Array(o.v), gl.ARRAY_BUFFER); for (const [k, n, f] of [['p', 3, 0], ['n', 3, 12], ['t', 2, 24]]) { const l = gl.getAttribLocation(P, k); gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, n, gl.FLOAT, false, 32, f) } gl.activeTexture(gl.TEXTURE0); await tex(o.t); gl.uniformMatrix4fv(gl.getUniformLocation(P, 'm'), false, e.cameraViewProj); gl.uniform3fv(gl.getUniformLocation(P, 'sun'), e.sunDir.slice(0, 3)); gl.uniform3fv(gl.getUniformLocation(P, 'am'), e.sunAmbientModel.slice(0, 3)); gl.uniform3fv(gl.getUniformLocation(P, 'di'), e.sunDiffuseModel.slice(0, 3)); gl.drawArrays(gl.TRIANGLES, 0, o.v.length / 8) }
 const C = prog(a.vert, a.frag); gl.useProgram(C); gl.activeTexture(gl.TEXTURE0); await tex(a.picture); gl.activeTexture(gl.TEXTURE1); const h = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, h); gl.texImage2D(gl.TEXTURE_2D, 0, gl.R32F, 2, 2, 0, gl.RED, gl.FLOAT, new Float32Array(4)); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
 gl.activeTexture(gl.TEXTURE2); const d = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, d); gl.texImage2D(gl.TEXTURE_2D, 0, gl.DEPTH_COMPONENT24, 2, 2, 0, gl.DEPTH_COMPONENT, gl.UNSIGNED_INT, null); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
 for (const [k, n] of [['picture', 0], ['heightTex', 1], ['shadowTex', 2]]) gl.uniform1i(gl.getUniformLocation(C, k), n); un(C, e); const V = buf(new Float32Array(a.mesh), gl.ARRAY_BUFFER), I = new Uint16Array(a.index);
 for (const f of a.fields) { gl.bindVertexArray(gl.createVertexArray()); gl.bindBuffer(gl.ARRAY_BUFFER, V); for (const [l, n, o] of [[0, 4, 0], [1, 3, 16], [2, 2, 28]]) { gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, n, gl.FLOAT, false, 36, o) } buf(new Float32Array(f.patches), gl.ARRAY_BUFFER); for (const [l, o] of [[3, 0], [4, 16]]) { gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, 4, gl.FLOAT, false, 32, o); gl.vertexAttribDivisor(l, 1) } buf(I, gl.ELEMENT_ARRAY_BUFFER); un(C, f.u); gl.drawElementsInstanced(gl.TRIANGLES, I.length, gl.UNSIGNED_SHORT, 0, f.patches.length / 8) }
 if (gl.getError()) throw new Error('gl error'); return cv.toDataURL('image/png') }'''
def url(im): b = io.BytesIO(); im.save(b, 'PNG'); return 'data:image/png;base64,' + base64.b64encode(b.getvalue()).decode()
def camera(eye, at, fov, aspect):
    f = np.array(at, float) - eye; f /= np.linalg.norm(f); r = np.cross(f, [0, 1, 0]); r /= np.linalg.norm(r); u = np.cross(r, f); V = np.eye(4); V[:3, :3] = [r, u, -f]; V[:3, 3] = -V[:3, :3] @ np.array(eye, float); t = 1 / np.tan(np.radians(fov) / 2); n, F = 4., 8000.; P = np.array([[t / aspect, 0, 0, 0], [0, t, 0, 0], [0, 0, (F + n) / (n - F), 2 * F * n / (n - F)], [0, 0, -1, 0]]); return (P @ V).T.ravel().tolist()
HIGH = dict(wheat=11., barley=9.)
def field(kind, x, z, rows, long, growth, worked=(0., 0.), looks=(1, 2), folk=()):
    """rows across x, running along z. worked: how far along each row, one after another"""
    p = []
    for i in range(rows):
        n = round(long / 16); w = worked[i] if i < len(worked) else worked[-1]
        for k in range(n): L = long / n; a = z - long / 2 + k * L; t = (z - long / 2 + w * long - a) / L - .5; p += [x + (i - rows / 2 + .5) * 16, a + L / 2, 0, 1, 16, L, -.5, float(np.clip(t, -.5, .5)) if w > 0 else -.5]
    f = np.zeros(48); f[:3 * len(folk)] = np.ravel([(a, b, 6.5) for a, b in folk]) if folk else []; return dict(patches=p, u=dict(crop=[('wheat', 'barley').index(kind), HIGH[kind], growth, 1], looks=list(looks), folk=f.tolist()))
def soil(w, h, cols, seed=3):
    """the ground under it, as gfx_fields.lua draws it: grass, and furrows in the colours they have then. cols: (x0, x1, z0, z1, tint)"""
    import importlib.util as iu; sp = iu.spec_from_file_location('roads', os.path.join(os.path.dirname(os.path.abspath(__file__)), '../roads/sheet.py')); m = iu.module_from_spec(sp); sp.loader.exec_module(m); K = 10; g = m.flat(w, h, [], K, seed).astype(np.float32)
    def fu(n): f = find('UnitTextures/', n + '.png'); n_ = np.asarray(Image.open(f.replace('.png', '_normal.png')).convert('RGB')).astype(np.float32)[10:170, 40:680] / 127.5 - 1; c = np.asarray(Image.open(f).convert('RGB')).astype(np.float32)[10:170, 40:680]; return (c * np.clip(.45 + .55 * (n_ @ np.array([.55, -.42, .72])) / .72, 0, 2)[..., None]).transpose(1, 0, 2)   # a row is 16 elmos across, and repeats every 64: see fields/furrows.py
    for x0, x1, z0, z1, (*t, n) in cols: a, b, c, d = (int((x0 + w / 2) * K), int((x1 + w / 2) * K), int((z0 + h / 2) * K), int((z1 + h / 2) * K)); g[c:d, a:b] = np.tile(fu(n), ((d - c) // (64 * K) + 1, (b - a) // (16 * K) + 1, 1))[:d - c, :b - a] * np.array(t) * 2
    return Image.fromarray(g.clip(0, 255).astype(np.uint8))
def thing(item): T, t, x, z = item; T = T.copy(); T[..., 0] += x; T[..., 2] += z; return dict(v=T.reshape(-1, 8).ravel().tolist(), t=url(Image.fromarray(t[0].clip(0, 255).astype(np.uint8), 'RGBA')))
def plane(im, w, h): q = [(-w / 2, 0, h / 2, 0, 1), (w / 2, 0, h / 2, 1, 1), (w / 2, 0, -h / 2, 1, 0), (-w / 2, 0, -h / 2, 0, 0)]; return dict(v=[n for i in (0, 1, 2, 0, 2, 3) for n in (*q[i][:3], 0, 1, 0, *q[i][3:])], t=url(im))
STUBBLE, SOIL, SHOOTS, RIPE = (.5, .5, .5, 'stubble'), (.5, .5, .5, 'furrow'), (.48, .72, .36, 'furrow'), (.95, .95, .6, 'furrow')
class Chrome:
    def __enter__(self):
        from playwright.sync_api import sync_playwright
        self.p = sync_playwright().start(); self.b = self.p.chromium.launch(args=['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist']); self.g = self.b.new_page(); self.m = mesh(); self.pic = url(Image.open(find('UnitTextures/', 'crops.png'))); return self
    def __exit__(self, *_): self.b.close(); self.p.stop()
    def draw(self, w, h, eye, at, fields, things, fov=45, t=3., SS=2):
        e = dict(cameraViewProj=camera(eye, at, fov, w / h), shadowView=np.eye(4).ravel().tolist(), timeInfo=[0, 0, t, 0], windInfo=[6, 0, 3, 7], mapSize=[8192, 8192, 8192, 8192], sunDir=[.42, .72, .55, 1], sunAmbientModel=[.55, .56, .6, 1], sunDiffuseModel=[.78, .74, .66, 1], shadowDensity=[0, 0, 0, 0], fogParams=[1, 1e9, 0, 1], fogColor=[1, 1, 1, 1], shadows=[0])
        for f in fields: f['u']['patchOff'] = [0, 0]
        r = self.g.evaluate(JS, dict(w=w * SS, h=h * SS, sky=[.66, .72, .78], engine=e, things=things, vert=glsl('crops.vert.glsl'), frag=glsl('crops.frag.glsl'), picture=self.pic, mesh=self.m[0], index=self.m[1], fields=fields)); return Image.open(io.BytesIO(base64.b64decode(r.split(',')[1]))).convert('RGB').resize((w, h), Image.LANCZOS)
# (the map begins at 0, 0, and the heights are all 0 there: so everything is moved to the middle of one in the shader's eyes by not caring)
if __name__ == '__main__':
    F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 22); W, H = 960, 560; o = Image.new('RGB', (1920, 2240)); d = ImageDraw.Draw(o)
    man = lambda x, z, yaw, i=0: thing(person('man', x=x, z=z, yaw=yaw, **MEN[i])); wife = lambda x, z, yaw, i=0: thing(person('woman', x=x, z=z, yaw=yaw, **WOMEN[i]))
    with Chrome() as c:
        def put(i, t, im): o.paste(im, (960 * (i % 2), 560 * (i // 2))); d.text((960 * (i % 2) + 14, 560 * (i // 2) + 10), t, font=F, fill=(255, 250, 235), stroke_width=2, stroke_fill=(40, 34, 28))
        eye, at = (-150, 120, 190), (0, 0, 5); mix = lambda a, b, t: tuple(x + (y - x) * t for x, y in zip(a, b))
        for i, (k, g, t, s) in enumerate((('wheat', .1, 'Wheat, just up', SOIL), ('wheat', .4, 'in leaf', SOIL), ('wheat', .68, 'in green ear', SOIL))): put(i, t, c.draw(W, H, eye, at, [field(k, 0, 0, 12, 160, g, folk=[(40, 40)])], [plane(soil(400, 360, [(-96, 96, -80, 80, s)]), 400, 360), man(40, 40, 200)]))
        reap = [.9, .9, .85, .6, .2]; w = [1, 1, 1, 1, .8, .55, .4, 0]
        CUT = [(-96 + 16 * i, -80 + 16 * i, a, b, t) for i in range(12) for q in [int(-80 + 160 * (w[i] if i < 8 else 0))] for a, b, t in ((-80, q, STUBBLE), (q, 80, SOIL)) if b > a]
        put(3, 'ripe, and being reaped', c.draw(W, H, eye, at, [field('wheat', 0, 0, 12, 160, 1., w, folk=[(-24, 48), (-8, 8), (8, -16)])], [plane(soil(400, 360, CUT), 400, 360), man(-24, 50, 180), man(-8, 9, 180, 1), wife(8, -14, 180)]))
        put(4, 'Barley, in green ear', c.draw(W, H, eye, at, [field('barley', 0, 0, 12, 160, .7, folk=[(40, 40)])], [plane(soil(400, 360, [(-96, 96, -80, 80, SOIL)]), 400, 360), man(40, 40, 200)])); put(5, 'ripe', c.draw(W, H, eye, at, [field('barley', 0, 0, 12, 160, 1., w, folk=[(40, 40)])], [plane(soil(400, 360, CUT), 400, 360), man(40, 40, 200)]))
        put(6, 'close to', c.draw(W, H, (-62, 24, 84), (-8, 6, 10), [field('wheat', 0, 0, 12, 160, 1., w, folk=[(-24, 48), (-8, 8), (8, -16)])], [plane(soil(400, 360, CUT), 400, 360), man(-24, 50, 180), man(-8, 9, 180, 1), wife(8, -14, 180)]))
        put(7, 'from above: wheat, and barley', c.draw(W, H, (0, 420, 190), (0, 0, 10), [field('wheat', -110, 0, 12, 160, 1., w), field('barley', 110, 0, 12, 160, .7)], [plane(soil(900, 600, [(a - 110, b - 110, c, d, t) for a, b, c, d, t in CUT] + [(14, 206, -80, 80, SOIL)]), 900, 600)]))
    o.save(ART_OUT + 'crops_sheet.png')
