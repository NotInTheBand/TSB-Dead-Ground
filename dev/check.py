#!/usr/bin/env python3
"""Runs every test, several at a time: python3 dev/check.py [--only rules] [--quick]. Ends with 1 if one fails."""
import argparse, concurrent.futures, os, re, subprocess, sys, time
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
TOOLS = {"small_world", "newcomer_player", "first_hour", "saving", "plays", "bot", "holder", "driver", "kit", "other_body", "try_out", "duels", "line", "group"}   # lie among the tests, but are none
# Long ones, in parts of their own that run side by side.
PARTS = {"map": ["town", "south", "road"], "first_night": ["places", "alone", "four"], "onward": ["quick", "play"], "curious": ["hires", "all"], "waves": ["play", "medic"], "van": ["play", "parts"], "whole": ["cooper_street", "day_before", "echo_home", "echo_eve", "first_night", "the_van", "front", "forgetful"], "together": ["_scenes", "rest"], "city_homes": ["host", "lived"], "damaged": ["_harm_street", "_harm_town"]}
PARTS["whole"] += [n + "_damaged" for n in PARTS["whole"][:7]]
SLOW = {"bots", "newcomer", "together_bots", "programs", "leak", "speed"}

p = argparse.ArgumentParser()
p.add_argument("--only", default="")
p.add_argument("--quick", action="store_true")
p.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
a = p.parse_args()

names = sorted(f.stem for f in (HERE / "dev/tests").glob("*.gd") if f.stem not in TOOLS)
names = [n for n in names if (a.only in n if a.only else not (a.quick and n in SLOW))]
names = [n + part for n in names for part in ([" " + x for x in PARTS[n]] if n in PARTS else [""])]


def run(name):
    began = time.time()
    try:
        got = subprocess.run([a.godot, "--headless", "--path", str(HERE), "--script", f"dev/tests/{name.split()[0]}.gd", "--"] + name.split()[1:],
                             capture_output=True, text=True, timeout=300, errors="replace")
        out, bad = got.stdout + got.stderr, got.returncode != 0
    except subprocess.TimeoutExpired as late:
        out, bad = str(late.stdout or "") + "\nnot done after 5 minutes", True
    # A script that breaks off says nothing in its exit code.
    bad = bad or "SCRIPT ERROR" in out or "Parse Error" in out
    return name, bad, time.time() - began, out


# Opens the project once, so that the tests don't all do that at the same moment.
subprocess.run([a.godot, "--headless", "--path", str(HERE), "--import"], capture_output=True, timeout=300)
failed = []
# What has a limit in milliseconds runs alone at the end, or the others beside it push it over.
alone = [n for n in names if n.split()[0] in {"speed", "people", "pages", "map", "camps", "crew", "crowd", "gear", "large_map", "morale", "parked", "pointer", "screen"}]
with concurrent.futures.ThreadPoolExecutor(max(1, (os.cpu_count() or 2) - 1)) as pool:
    results = list(pool.map(run, [n for n in names if n not in alone])) + [run(n) for n in alone]
for name, bad, seconds, out in results:
    last = [l for l in out.strip().splitlines() if l.strip()][-1:] or [""]
    print(f"{'FAILED' if bad else 'ok':7}{name:12}{seconds:5.0f} s  {'' if bad else last[0][:90]}")
    if bad:
        failed.append(name)
        lines = [l for l in out.splitlines() if re.search(r"wrong|WRONG|FAIL|not ok|NOT|ERROR|Error|no:", l)][:12] or out.splitlines()[-12:]
        print("\n".join("        " + l[:200] for l in lines))
sys.exit(1 if failed else 0)
