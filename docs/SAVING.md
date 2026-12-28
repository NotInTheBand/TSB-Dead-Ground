# Saving in the middle of a match

`rules/keeping.gd` turns a running match into plain data and back. It knows no window, no file and no other mod: whoever calls it puts the data where it belongs.

```gdscript
var d: Dictionary = keeping.save(w, {"p1": memory.save()})   # numbers, texts, lists, places
var text: String = keeping.to_text(d)                        # 70,000 to 310,000 letters
```

Going on:

1. `keeping.why_not(d, scene)`: "" or the reason why this save can't go on, before anything is built.
2. Set the world up as for a new match, with the same scene, `keeping.seats(d)` as its players, and every guest (`rules/town.gd` and others).
3. `keeping.load_state(w, d)`: "" or the reason. After a refusal throw that world away, because half of it may be filled.
4. `memory.load_state(keeping.shade(d, player))` for each screen: what that player has seen so far.

A match that goes on from a save runs exactly like the one that was never interrupted, tick by tick. `dev/tests/keeping.gd` compares them, also with townspeople and traffic.

## What is in it

The world's state `w.s`, the copy of the last stove, the body's own numbers (places, speeds, ways), every random number's place, the guests, and what each player has seen.

Not in it: the scene, its words, and the names of players. Those are only shown while somebody plays and come from the running match.

## For whoever writes rules

- Keep everything in `w.s`, as plain data. Then there is nothing else to do.
- A guest that remembers something elsewhere has `part() -> String` (its name in the save), `save() -> Dictionary` and `load_state(d) -> String` ("" or why not).
- A new entry in the state may be missing in an older save. It then gets the value that a fresh match has, so choose one with which a match can go on.
- If an old save can't go on with new rules at all, raise `VERSION` in `keeping.gd`. The player hears that the save is too old, and it stays where it is.
- A save can be damaged or come from a stranger. `keeping.gd` compares every entry with a fresh match and refuses other kinds of values, endless numbers and huge ones. A guest looks through its own part the same way. `dev/tests/damaged.gd` spoils saves at random: each has to be refused in words or play on without an error.
- The land and what lies where must be those of the save (`print_of`). The course and the words of a scene may change.
