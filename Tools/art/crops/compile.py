"""Compiles LuaRules/Shaders/crops.* as the game does (desktop GLSL, with the engine's own definitions from modules/graphics/LuaShader.lua), with Mesa's
software OpenGL by way of EGL. Nothing is drawn."""
import ctypes as C, os, subprocess, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), '../artlib')]
from paths import GAME_DIR
os.environ.update(EGL_PLATFORM='surfaceless', LIBGL_ALWAYS_SOFTWARE='1')
E = C.CDLL('libEGL.so.1'); E.eglGetDisplay.restype = E.eglCreateContext.restype = E.eglGetProcAddress.restype = C.c_void_p; E.eglGetPlatformDisplay.restype = C.c_void_p
d = C.c_void_p(E.eglGetPlatformDisplay(0x31DD, None, None)); assert E.eglInitialize(d, None, None), 'no display'; E.eglBindAPI(0x30A2); cfg, n = C.c_void_p(), C.c_int(); E.eglChooseConfig(d, (C.c_int * 5)(0x3040, 8, 0x3033, 0, 0x3038), C.byref(cfg), 1, C.byref(n))
ctx = C.c_void_p(E.eglCreateContext(d, cfg, None, (C.c_int * 7)(0x3098, 4, 0x30FB, 5, 0x30FD, 2, 0x3038))); assert ctx.value, 'no context: %x' % E.eglGetError(); assert E.eglMakeCurrent(d, None, None, ctx)
def gl(name, res, *args): return C.CFUNCTYPE(res, *args)(E.eglGetProcAddress(name.encode()))
U, I, P = C.c_uint, C.c_int, C.c_void_p
lua = '''Spring = setmetatable({ GetConfigInt = function() return 0 end, HaveAdvShading = function() return true, true end }, { __index = function() return function() return 0 end end }); gl = setmetatable({ GetWaterRendering = function() return 0.1, 0.1, 0.1 end }, { __index = function() return function() return 0 end end }); GL = {}; VFS = { Include = function() return {} end }
local L = dofile("modules/graphics/LuaShader.lua"); io.write(L.GetEngineUniformBufferDefs())'''
open('/tmp/defs.lua', 'w').write(lua); r = subprocess.run(['texlua', '/tmp/defs.lua'], cwd=GAME_DIR, capture_output=True, text=True); assert 'timeInfo' in r.stdout, r.stderr
p = gl('glCreateProgram', U)()
for kind, name in ((0x8B31, 'crops.vert.glsl'), (0x8B30, 'crops.frag.glsl')):
    s = open(GAME_DIR + 'LuaRules/Shaders/' + name).read().replace('//__ENGINEUNIFORMBUFFERDEFS__', r.stdout).encode(); o = gl('glCreateShader', U, U)(kind); gl('glShaderSource', None, U, I, P, P)(o, 1, C.byref(C.c_char_p(s)), None); gl('glCompileShader', None, U)(o); ok = I(); gl('glGetShaderiv', None, U, U, P)(o, 0x8B81, C.byref(ok)); b = C.create_string_buffer(8000); gl('glGetShaderInfoLog', None, U, I, P, P)(o, 8000, None, b); print(name, 'compiles' if ok.value else 'FAILS', b.value.decode()); gl('glAttachShader', None, U, U)(p, o)
gl('glLinkProgram', None, U)(p); ok = I(); gl('glGetProgramiv', None, U, U, P)(p, 0x8B82, C.byref(ok)); b = C.create_string_buffer(8000); gl('glGetProgramInfoLog', None, U, I, P, P)(p, 8000, None, b); print('links' if ok.value else 'DOES NOT LINK', b.value.decode())
for n in ('crop', 'looks', 'folk', 'shadows', 'picture', 'heightTex', 'shadowTex'): print(n, gl('glGetUniformLocation', I, U, C.c_char_p)(p, n.encode()), end='  ')
print()
