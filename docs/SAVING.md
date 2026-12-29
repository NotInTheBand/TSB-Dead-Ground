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

## The map

Each player's window keeps the map as that player has seen it, and their marks on the large one. `screen.kept()` packs it, `screen.take_kept(part)` puts it back after `set_scene`. In the save it lies in that player's shade, under `window`: `{"p1": {..., "window": {"scene", "map", "sheet", "pins"}}}`. It takes about 100 bytes for a street and 5 to 10 KB for the large land, packed in about 2 ms.

- A window on another computer hands its part in every 20 seconds, if it has changed, and when that player leaves (`window` in `together/guest.gd`). The host only keeps it (`windows` in `host.gd`) and gives it back to whoever returns, in the same match or from a save. So after a broken line up to 20 seconds of map are missing.
- The rules never look into it. `together/window_part.gd` checks its shape and size, because it may come from anybody.
- An older save has no `window`. Then the map begins dark and everything else goes on.
- A part names its scene, and another scene's isn't taken.

`dev/tests/window_part.gd` tries all of it with real packets, `dev/tests/large_map.gd` on the large land.

## In The Scenario Box

`together/box_link.gd` joins us to a scenario of the Box and hands over our part of its saves, so "Continue" on the scenario's page and "Your saves" work for Dead Ground too. The scenario says:

```json
"with_mods": { "dead_ground": { "scene": "cooper_street", "role": "medic", "level": "normal" } },
"saved_as": "notes"
```

`"notes"` means that the game itself saves nothing: the Box keeps its story, and we keep everything of ours. Whoever builds the match gives `setup` a function that makes the world with its body and all guests, and one that gives what each player has seen. A further one, `land`, may add what stands on the map to the scene; saves are compared with that. Both may refuse in a sentence. It hears `began(world, shades)`, `went_on()` after each step, `ended(message)` and `over(world)`. For the body in Defilade that is `body_defilade/match.gd`, joined in `main.gd`. In the save lie the match's number, `seats.save()` and `keeping.to_text(...)`. It needs a Box with `docs/companions.md`.

A script that has functions without an object and needs another script has `static var library`. `lib.gd` puts itself there. Never use a path with `res://` in the rules: in the game there is none.

A match with friends is saved the same way, by the host alone, and a lobby goes on from it (the Box's `docs/together.md`): with the same people, fewer, more or others. How that goes with us is in [TOGETHER.md](TOGETHER.md), "Inside of Defilade".

## What is in it

The world's state `w.s`, the copy of the last stove, the body's own numbers (places, speeds, ways), every random number's place, the guests, and what each player has seen.

Not in it: the scene, its words, and the names of players. Those are only shown while somebody plays and come from the running match.

## For whoever writes rules

- **A rule** keeps what is true in `w.s`, as plain data without objects. Then there is nothing else to do.
- **Residents of a large land** (`dwellers` in the town's part, `rules/dwellers.gd`): homes of the blocks that are awake, houses still to fill, and who isn't there any more. A save from before has none, and then everybody begins at home.
- **A guest that keeps something beside it** has a `const KIND := "name"`, `save() -> Dictionary`, `unfit(data, s) -> String` (what is wrong, changes nothing) and `load(data, whole)`. `whole` false: the body forgets, so the guest puts its people there again. `rules/shape.gd` compares shapes.
- **A guest that begins its own part in `w.s`** also puts it into `w.saved`, because the world makes its first copy before the guest is there. Its name goes into the list in `_whole` in `keeping.gd`, so that the guest is the one who looks through it.
- **A body** may have `save()`, `unfit(data)` and `load(data)`, too. Without them everybody is put where they were and sets off anew.
- One dictionary may lie in one place only. If a body or a second rule holds on to the same one, a change is lost after loading.
- A new entry in `w.s` may be missing in an older save. It then gets the value that a fresh match has, so choose one with which a match can go on. What a guest or a body keeps for itself has to be complete.
- If an old save can't go on with new rules at all, raise `VERSION` in `keeping.gd`. The player hears that the save is too old, and it stays where it is.
- Backpacks were added that way: a person's `pack` is empty when an older save goes on, and what lies on the ground without `holds` is no worn one.
- A save can be damaged or come from a stranger. `keeping.gd` compares every entry with a fresh match and refuses other kinds of values and huge numbers. A guest looks through its own part the same way. `dev/tests/damaged.gd` and `whole.gd` spoil saves at random: each has to be refused in words or play on without an error.
- The land and what lies where must be those of the save (`print_of`). The course and the words of a scene may change.
