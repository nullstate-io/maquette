#!/usr/bin/env python3
"""60 fps audit, without a window: runs the app's own pacing test over a list of scenes and names whatever else used the GPU meanwhile.
usage: audit.py model.glb [app binary] [WxH] [frames] [rate] [only these scenes, comma separated]"""
import os, re, subprocess, sys, time
SCENES = {"turning": "", "punch": "clip=punch_1", "get up": "clip=getup_back", "sledge, wrecked": "state=3 clip=sledge_1", "rifle fire": "clip=fire_auto fire=1",
          "helmet off": "helmet=1 clip=idle_1", "exploded": "explode=1", "suit-up": "suit=20", "battle, injured": "battle=3 injured=1 clip=injured_idle_1", "skeleton": "skeleton=1 clip=sentry"}
model = sys.argv[1]; app = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "../build/Maquette.app/Contents/MacOS/Maquette")
size = sys.argv[3] if len(sys.argv) > 3 else "3840x2160"; frames = sys.argv[4] if len(sys.argv) > 4 else "300"; rate = sys.argv[5] if len(sys.argv) > 5 else "60"
only = sys.argv[6].split(",") if len(sys.argv) > 6 else list(SCENES)

def others():
    o = subprocess.run(["ioreg", "-r", "-c", "AGXDeviceUserClient", "-l", "-w0"], capture_output=True, text=True).stdout; d = {}
    for b in o.split("+-o ")[1:]:
        w = re.search(r'"IOUserClientCreator" = "pid (\d+), (.*?)"', b)
        if w: d[w.groups()] = d.get(w.groups(), 0) + sum(map(int, re.findall(r'"accumulatedGPUTime"=(\d+)', b)))
    return d

limit = 1000 / float(rate); bad = 0
print(f"{size} at {rate} Hz, {frames} frames each, limit {limit:.1f} ms\n{'scene':18}{'gpu med':>9}{'gpu 99th':>9}{'main 99th':>10}{'done 99th':>10}{'beat 99th':>10}{'skipped':>8}{'size':>6}  other GPU users")
for n in only:
    a, t = others(), time.time()
    r = subprocess.run([app], capture_output=True, text=True, timeout=120, env={**os.environ, "CAPTURE_OFFSCREEN": "1", "VIEWER_SHOW": "pace", "VIEWER_FILE": model, "VIEWER_DO": SCENES[n], "VIEWER_SIZE": size, "VIEWER_FRAMES": frames, "VIEWER_RATE": rate, "VIEWER_SUPPORT_DIR": os.path.expanduser("~/work/scratch/maquette/support")})
    b, dt = others(), time.time() - t; v = {m[0].strip(): (float(m[1]), float(m[2])) for m in re.findall(r"BENCH (.{10}) median ([\d.]+)  95th [\d.]+  99th ([\d.]+)", r.stdout)}
    s = re.search(r"(\d+) beats skipped, moving pictures at (\d+)%", r.stdout)
    if not s: print(f"{n:18}failed: {(r.stdout + r.stderr)[-200:]}"); bad += 1; continue
    use = sorted(((k[1], (x - a[k]) / 1e7 / dt) for k, x in b.items() if k in a), key=lambda q: -q[1]); use = ", ".join(f"{k} {p:.0f}%" for k, p in use if p >= 2) or "none"
    ok = v["gpu"][1] < limit and int(s[2]) == 100 and int(s[1]) <= int(frames) // 100; bad += not ok
    print(f"{n:18}{v['gpu'][0]:9.1f}{v['gpu'][1]:9.1f}{v['main'][1]:10.1f}{v['to done'][1]:10.1f}{v['rhythm'][1]:10.1f}{s[1]:>8}{s[2]:>5}%  {use}{'' if ok else '   <- MISSES'}", flush=True)
sys.exit(bad > 0)
