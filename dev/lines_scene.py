#!/usr/bin/env python3
"""Turns the story's file with the words of a scene into survival/data/<name>_words.json.

    python3 dev/lines_scene.py <lines.json of the story> <name>

Every line becomes [who, words, small English beneath, how].
"""
import json, sys
from pathlib import Path

story = json.loads(Path(sys.argv[1]).read_text("utf-8"))
talks = {name: [[l[0], l[2], l[3] if len(l) > 3 else "", l[1]] for l in lines] for name, lines in story["talks"].items()}
out = {"talks": talks, **{k: story[k] for k in ("names", "questions", "goals") if k in story}}
to = Path(__file__).resolve().parent.parent / "survival" / "data" / (sys.argv[2] + "_words.json")
to.write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n", "utf-8")
