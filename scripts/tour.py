#!/usr/bin/env python3
"""60 fps in the real window: opens it for about 45 seconds, plays the hard scenes, and measures when each picture reached the display.
usage: tour.py model.glb [app]     It is seen on the screen: ask first."""
import os, subprocess, sys, tempfile, time
model = os.path.abspath(sys.argv[1]); app = sys.argv[2] if len(sys.argv) > 2 else "/Applications/Maquette.app"
with tempfile.TemporaryDirectory() as d:
    t, l = d + "/tour.txt", d + "/shown.txt"
    subprocess.run(["open", "-n", "-W", "-a", app, "--env", f"VIEWER_SUPPORT_DIR={d}/support", "--env", f"VIEWER_TOUR={t}", "--env", f"VIEWER_SHOWN_LOG={l}", model], timeout=150)
    tour = open(t).read().split("\n"); shown = [tuple(map(float, x.split())) for x in open(l) if len(x.split()) == 3]
shown = sorted(x for x in shown if x[0] > 0); bad = 0
print(tour[0]); print(f"{'scene':16}{'fps':>7}{'median':>8}{'99th':>7}{'worst':>7}  over 17.5 ms  size")
for x in tour[1:]:
    if x.count("|") != 3: print("  " + x) if x and x != "end" else None; continue
    n, a, b, seen = x.split("|"); q = [y for y in shown if float(a) <= y[0] <= float(b)]; g = sorted((k[0] - j[0]) * 1000 for j, k in zip(q, q[1:]))
    if len(g) < 10: print(f"{n:16} only {len(q)} pictures shown, window visible: {seen}"); bad += 1; continue
    late = sum(y > 17.5 for y in g); ok = late <= len(g) // 100; bad += not ok
    when = " ".join(f"{j[0] - float(a):.1f}s:{(k[0] - j[0]) * 1000:.0f}" for j, k in zip(q, q[1:]) if (k[0] - j[0]) * 1000 > 17.5)
    print(f"{n:16}{1000 * len(g) / sum(g):7.1f}{g[len(g) // 2]:8.1f}{g[len(g) * 99 // 100]:7.1f}{g[-1]:7.1f}  {late:4} of {len(g):4}  {min(y[2] for y in q) * 100:.0f}%{'' if ok else '   <- MISSES'}  {when}")
sys.exit(bad > 0)
