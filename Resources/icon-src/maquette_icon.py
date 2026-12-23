"""The app icon's object: a sculptor's jointed study on a turntable. Metres, Z up, front -Y.
Needs Setpiece (github.com/nullstate-io/setpiece); run from its folder: .venv/bin/python <this file> out.glb [voxel size]"""
import os, sys
sys.path.insert(0, os.getcwd())
from setpiece import sculpt as S

cut = .0022                                                       # seams between the turned pieces
# head: an egg, with the sculptor's two guide lines
head = S.ellipsoid((.039, .046, .053), (0, -.003, .232)).union(S.ellipsoid((.028, .034, .034), (0, -.011, .204)), k=.022)
band = S.SDF(lambda p: abs(p[:, 2] - .228) - .0021)                # eye line
mid = S.SDF(lambda p: abs(p[:, 0]) - .0021)                        # middle line
front = S.SDF(lambda p: p[:, 1] + .004)
lines = band.union(mid).intersect(front)
core = head.offset(-.0026)
skull = head.cut(lines, k=.0012)
neck = S.sphere(.0215, (0, 0, .170)).union(S.capsule((0, 0, .150), (0, -.002, .190), .0145), k=.004)
# chest: broad at the shoulders, narrow at the waist
chest = S.ellipsoid((.066, .043, .040), (0, 0, .126)).union(S.ellipsoid((.045, .036, .042), (0, 0, .096)), k=.030)
chest = chest.cut(S.sphere(.0245, (0, 0, .170)), k=.002).cut(S.plane((0, 0, 1), .066), k=.004)
chest = chest.cut(S.sphere(.0275, (.076, 0, .133)).mirror_x(), k=.003)
ball = S.sphere(.0245, (.076, 0, .133)).mirror_x()
arm = S.capsule((.090, 0, .118), (.101, 0, .080), .0200, .0170)
arm = arm.cut(S.sphere(.0270, (.076, 0, .133)), k=.002).cut(S.plane((0, 0, 1), .076), k=.003).mirror_x()
waist = S.sphere(.027, (0, 0, .062)).union(S.capsule((0, 0, .030), (0, 0, .062), .0125), k=.003)
top = S.lathe([(0, .0215), (.088, .0215), (.088, .033), (0, .033)], r=.0035)
ring = S.lathe([(0, .0130), (.0868, .0130), (.0868, .0225), (0, .0225)], r=.0005)
foot = S.lathe([(0, 0), (.090, 0), (.090, .0140), (0, .0140)], r=.0035)
B = lambda x, y, a, b: ((-x, -y, a), (x, y, b))
parts = [('head_shell', skull, 'cream', B(.05, .06, .16, .295)), ('head_core', core, 'charcoal', B(.05, .06, .16, .295)),
         ('neck_ball', neck, 'orange', B(.03, .03, .13, .20)), ('chest', chest, 'cream', B(.085, .06, .05, .18)),
         ('shoulder_balls', ball, 'charcoal', B(.11, .04, .10, .165)), ('arm_stubs', arm, 'cream', B(.13, .04, .06, .15)),
         ('waist_ball', waist, 'charcoal', B(.035, .035, .01, .095)), ('table_top', top, 'cream', B(.095, .095, .012, .04)),
         ('table_ring', ring, 'orange', B(.095, .095, .008, .03)), ('table_foot', foot, 'charcoal', B(.095, .095, -.006, .02))]
out, h = [], float(sys.argv[2]) if len(sys.argv) > 2 else .0008
for name, s, mat, b in parts:
    V, F = S.weld(*S.mesh(s, bounds=b, h=h, workers=8, verbose=False)); out.append(dict(name=name, verts=V, faces=F, material=mat))
S.export_glb(sys.argv[1], out)
