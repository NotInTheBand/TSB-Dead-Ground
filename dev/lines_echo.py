#!/usr/bin/env python3
"""Turns the story's file with the words of the safehouse into survival/data/echo_words.json.

    python3 dev/lines_echo.py <lines.json of the story>

What a man says in his own language comes with the English he says after it. The meaning of his words is for writers only and
stays out. Calls about where somebody comes from have to be true, so there is one for each side (data/hired_calls.json).
"""
import json, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent / "survival" / "data"
JOIN = {"come_2": "come"}
LEFT_OUT = {"contact"}


def main(source):
    story = json.loads(Path(source).read_text("utf-8"))
    calls = json.loads((HERE / "hired_calls.json").read_text("utf-8"))
    barks = {}
    for man, said in story["barks"].items():
        mine = barks[man] = {}
        for about, line in said.items():
            if about in LEFT_OUT:
                continue
            line = calls["instead"].get(man, {}).get(about, line)
            mine.setdefault(JOIN.get(about, about), []).append(line[:2])
        for side, line in calls["sides"][man].items():
            mine[side] = [line]
    talks = {name: [[who, text, "", how] for who, how, text in lines] for name, lines in story["talks"].items()}
    talks["kostya_at_the_roll"] = [[who, text, "", how] for who, how, text in story["kostya_at_the_roll"]]
    # Two lines that answer each other across the yard belong together.
    yard = story["yard"]
    pairs = [yard[i:i + 2] for i in range(0, len(yard), 2)]
    chatter = [{"when": "eased" if any("Спасибо" in l[1] or "Spasibo" in l[1] or "home" in l[1] for l in p) else "stiff",
                "lines": [[l[0] if [x[0] for x in p].count(l[0]) < 2 else l[0], l[1], l[2]] for l in p]} for p in pairs]
    out = {"names": story["names"], "barks": barks, "talks": talks, "chatter": chatter, "counter": story["counter"],
           "roles": story["roles"], "jobs": {k: v[0] for k, v in story["jobs"].items()}}
    (HERE / "echo_words.json").write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n", "utf-8")


main(sys.argv[1])
