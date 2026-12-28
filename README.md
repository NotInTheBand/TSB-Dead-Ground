# TSB - Dead Ground

A cooperative survival scenario for one to four players, for the Steam game Defilade and its mod The Scenario Box. A patrol has to get through a town in which the dead get up again.

**State: being built. Nothing of it has been tried in the real game, and there is no download yet.**

You lead one person, seen from above. You see only what this person looks at. Everything else stays as you last saw it, in shade, your friends included. Everything useful costs you sight or silence.

## What is here
- `dead_ground/rules/`: what is true in the scenario. Knows no window, no game and no network.
- `dead_ground/data/`: every number, name and scene, as `.json`.
- `dead_ground/screen/`: the card, map, commands and voices.
- `dead_ground/body_defilade/`, `main.gd`, `mod.json`: Dead Ground as a mod for Defilade, over a battle of The Scenario Box. Tried only outside the game (28 December 2026).
- `dev/pack_mod.py` packs both mods for the `mods` folder.
- `dead_ground_missions/`: its scenarios, a mod of its own because a pack for The Scenario Box holds nothing but data. *Try yard* is the first.
- `dead_ground/body_yard/`: the Yard, a small town of our own in plain Godot, to try the rules without Defilade.
- `docs/BODY.md`: how these parts talk to each other.

## Try the Yard
With Godot 4.7.1: `godot --path .`. F3 shows the pictures a second. `python3 dev/pack.py` makes the program for Windows in `build/`.

- `dev/shots.gd` takes pictures of set moments in a made-up world, `dev/play.gd` plays the start with the real rules.
- `dev/press.gd` tries mouse and keyboard, `dev/time.gd` measures how long the processor needs.

## Licence
GPL 3.0 only, see `LICENSE`. Not made by us: see `CREDITS.md`.
