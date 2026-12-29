"""How open to the sky each point of a surface is, for the shade that is painted into the textures and ground plates.
The work is in rays.c, which is compiled when it is first needed (it wants gcc)."""
import ctypes, os, subprocess, sys, tempfile
import numpy as np
_here = os.path.dirname(os.path.abspath(__file__))
_so = os.path.join(tempfile.gettempdir(), 'industry_rays_%d.so' % os.getuid())
if not os.path.exists(_so) or os.path.getmtime(_so) < os.path.getmtime(_here + '/rays.c'):
    subprocess.run(['gcc', '-O3', '-march=native', '-ffast-math', '-shared', '-fPIC', _here + '/rays.c', '-o', _so, '-lm'], check=True)
_lib = ctypes.CDLL(_so)

def occl(T, P, N, rays=128, ground=0):
    """T: triangles (n,3,3); P, N: points and normals (m,3). In metres with z up. 1 is open, 0 is shut in.
    ground=1: a ray that goes down counts for a little, as if there was ground all round"""
    f = lambda a: np.ascontiguousarray(a, np.float32); T, P, N = f(T), f(P), f(N); out = np.zeros(len(P), np.float32)
    p = lambda a: a.ctypes.data_as(ctypes.POINTER(ctypes.c_float))
    _lib.occl(p(T), len(T), p(P), p(N), len(P), rays, ground, p(out)); return out
