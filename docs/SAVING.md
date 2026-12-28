# Saving in the middle of a match

`rules/keeping.gd` turns a running match into plain data and back. It knows no window, no file and no other mod: whoever calls it puts the data where it belongs.

```gdscript
var d: Dictionary = keeping.save(w, {"p1": memory.save()})   # numbers, texts, lists, places
var text: String = keeping.to_text(d)                        # one line, 8,000 to 90,000 letters (rules/keep.gd)
```

Going on:

1. `keeping.why_not(d, scene)`: "" or the reason why this save can't go on, before anything is built.
2. Set the world up as for a new match, with the same scene, `keeping.seats(d)` as its players, and every guest (`rules/town.gd` and others). Who plays now, and who is missing or new, comes after 3: [TOGETHER.md](TOGETHER.md).
3. `keeping.load_state(w, d)`: "" or the reason. Everybody looks through their own part first, so a refused save changes nothing.
4. `memory.load_state(keeping.shade(d, player))` for each screen: what that player has seen so far.

A match that goes on from a save runs exactly like the one that was never interrupted, tick by tick. `dev/tests/whole.gd` compares them in five scenes, `dev/tests/keeping.gd` in a small street and town.

## What is in it

The world's state `w.s`, the copy of the last stove, the body's own numbers (places, speeds, ways), every random number's place, the guests, and what each player has seen.

Not in it: the scene, its words, and the names of players. Those are only shown while somebody plays and come from the running match.

## For whoever writes rules

- **A rule** keeps what is true in `w.s`, as plain data without objects. Then there is nothing else to do.
- **A guest that keeps something beside it** has a `const KIND := "name"`, `save() -> Dictionary`, `unfit(data, s) -> String` (what is wrong, changes nothing) and `load(data, whole)`. `whole` false: the body forgets, so the guest puts its people there again. `rules/shape.gd` compares shapes.
- **A guest that begins its own part in `w.s`** also puts it into `w.saved`, because the world makes its first copy before the guest is there. Its name goes into the list in `_whole` in `keeping.gd`, so that the guest is the one who looks through it.
- **A body** may have `save()`, `unfit(data)` and `load(data)`, too. Without them everybody is put where they were and sets off anew.
- One dictionary may lie in one place only. If a body or a second rule holds on to the same one, a change is lost after loading.
- A new entry in `w.s` may be missing in an older save. It then gets the value that a fresh match has, so choose one with which a match can go on. What a guest or a body keeps for itself has to be complete.
- If an old save can't go on with new rules at all, raise `VERSION` in `keeping.gd`. The player hears that the save is too old, and it stays where it is.
- A save can be damaged or come from a stranger. `keeping.gd` compares every entry with a fresh match and refuses other kinds of values and huge numbers. A guest looks through its own part the same way. `dev/tests/damaged.gd` and `whole.gd` spoil saves at random: each has to be refused in words or play on without an error.
- The land and what lies where must be those of the save (`print_of`). The course and the words of a scene may change.
