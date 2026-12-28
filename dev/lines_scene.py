#!/usr/bin/env python3
"""Turns the story's file with the words of a scene into survival/data/<name>_words.json.

    python3 dev/lines_scene.py <lines.json of the story> <name>

Every line becomes [who, words, small English beneath, how].
"""
import json, sys
from pathlib import Path

story = json.loads(Path(sys.argv[1]).read_text("utf-8"))
talks = {name: [[l[0], l[2], l[3] if len(l) > 3 else "", l[1]] for l in lines] for name, lines in story["talks"].items()}
# What people in the street say by themselves: under their own name if the story gives one, or under the part of the town.
people = {}
MOOD = {"north": "calm", "town": "uneasy", "near_square": "uneasy", "vera": "calm"}
bubbles = story.get("bubbles", {})
for zone, lines in bubbles.items():
    if zone not in MOOD:
        continue
    speakers = bubbles.get("who", {}).get(zone, [zone] * len(lines))
    for who, line in zip(speakers, lines):
        people.setdefault(who, {}).setdefault(MOOD[zone], []).append(line)
out = {**({"people": people} if people else {}), "talks": talks, **{k: story[k] for k in ("names", "questions", "goals") if k in story}}
to = Path(__file__).resolve().parent.parent / "survival" / "data" / (sys.argv[2] + "_words.json")
to.write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n", "utf-8")
