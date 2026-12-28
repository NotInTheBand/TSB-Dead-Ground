#!/usr/bin/env python3
"""Starts a host and friends side by side on this computer, already in one match.

    python3 dev/two.py [--friends 1..3] [--godot <path>]
    xvfb-run -a -s "-screen 0 1280x720x24" python3 dev/two.py --tries <folder>     # nobody plays: pictures of both at the same moments
"""
import argparse, os, pathlib, random, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent.parent
p = argparse.ArgumentParser()
p.add_argument("--friends", type=int, default=1, choices=[1, 2, 3])
p.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
p.add_argument("--tries", default="")
p.add_argument("--headless", action="store_true", help="without windows, only to see whether it runs")
a = p.parse_args()
if a.tries:
    pathlib.Path(a.tries).mkdir(parents=True, exist_ok=True)

port = random.randint(20000, 40000)
people = [("Hartley", "driver"), ("Lena", "medic"), ("Osei", "scout"), ("Marsh", "signaller")][: a.friends + 1]
running = []
with tempfile.TemporaryDirectory() as tmp:
    for i, (name, role) in enumerate(people):
        # each keeps its settings in a folder of its own, or they would overwrite each other's way back
        own = dict(os.environ, XDG_DATA_HOME=f"{tmp}/{i}", XDG_CONFIG_HOME=f"{tmp}/{i}", APPDATA=f"{tmp}\\{i}" if os.name == "nt" else "")
        size = "1280x720" if a.tries else "940x640"
        run = [a.godot, "--path", str(HERE), "--resolution", size, "--position", f"{20 + 950 * (i % 2)},{40 + 60 * (i // 2)}"]
        if a.headless:
            run.append("--headless")
        run += ["--script", "dev/two.gd", "--", "host" if i == 0 else "join", f"port={port}", f"name={name}", f"role={role}", f"friends={a.friends}"]
        if a.tries:
            run.append(f"tries={os.path.abspath(a.tries)}")
        running.append(subprocess.Popen(run, env=own))
    try:
        codes = [r.wait(240 if a.tries else None) for r in running]
    except (KeyboardInterrupt, subprocess.TimeoutExpired):
        codes = [1]
    finally:
        for r in running:
            if r.poll() is None:
                r.terminate()
sys.exit(max(codes))
