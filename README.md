# TSB - Dead Ground

A cooperative survival scenario for one to four players, for the Steam game Defilade, made with [The Scenario Box](https://github.com/NotInTheBand/The-Scenario-Box). A patrol has to get through a town in which the dead get up again.

**State (December 2026): being built, and there is no download yet.** What can be tried is the Yard, a test bench of our own, without Defilade.

What ran in Defilade itself (0.1.277, December 2026):

- *Cooper Street*: an earlier version was played by a person to its end, on Normal, without a crash. The version of 29 December, with the drawn pictures, was won on Easy by a script in a separate copy of the game, without a crash. Two small mends after it (the closing screen counts the pistol, a name on the small map) haven't run there.
- *The first night* (`first_night`), the first map: an earlier version was played through once by a script in that copy, without a crash.
- A small field with ten infected (*Try yard*), by a script.

**The version here is a little newer than that.** Those two mends and quicker looks for hired men ran only in the Yard and in a made-up stand-in for the game. The large land (*siberia*) and playing together have never been tried in Defilade either.

You lead one person, seen from above. You see only what this person looks at. Everything else stays as you last saw it, in shade, your friends included. Everything useful costs you sight or silence.

## What is here
- `dead_ground/rules/`: what is true in the scenario. Knows no window, no game and no network.
- `dead_ground/data/`: every number, name and scene, as `.json`.
- `dead_ground/screen/`: the card, map, commands and voices.
- `dead_ground/together/`: one to four players. The host runs the rules, the others get only what their own person knows.
- `dead_ground/body_defilade/`, `main.gd`, `mod.json`: Dead Ground as a mod for Defilade, over a battle of The Scenario Box. What of it ran there stands above.
- `dev/pack_mod.py` packs both mods for the `mods` folder.
- `dead_ground_missions/`: its scenarios, a mod of its own because a pack for The Scenario Box holds nothing but data. *Try yard* is the first.
- `dead_ground/body_yard/`: the Yard, a small town of our own in plain Godot, to try the rules without Defilade.
- `docs/`: how these parts talk to each other (`BODY.md`), and the cities, far places, saving and playing together.

## Try the Yard
With Godot 4.7.1: `godot --path .`. F1 shows the keys, F3 the pictures a second. `python3 dev/pack.py` makes the program for Windows in `build/`.

- `python3 dev/two.py` starts two windows side by side, already in one match. On two computers: "Play together" on the first page, by address. Over the internet the host's router has to send the port (UDP) on. Nothing is encrypted.
- `dev/shots.gd` takes pictures of set moments in a made-up world, `dev/play.gd` plays the start with the real rules.
- `dev/eyes.gd` takes pictures of what hired men see for a player, of grabs, tracks and the land behind the walls, and measures the eyes.
- `dev/through.gd` lets a test player go through the whole scene in the real program and takes pictures on the way: `godot --path . --script dev/through.gd -- <folder> seed=1 habit=loud role=medic`.
- `python3 dev/by_hand.py` lets an AI play the Yard with real mouse and keys, by nothing but pictures. Time stands still between two commands.
- `dev/press.gd` tries mouse and keyboard, `dev/time.gd` measures how long the processor needs.

`python3 dev/check.py` runs every test, with Godot 4.7.1 in `GODOT`.

## Work on it
This repository is the source of truth. Branch from `main` and open a pull request. [CLAUDE.md](CLAUDE.md) has the rules, for people as well as for AI assistants.

## Licence
[GPL 3.0 only](LICENSE). This is a fan project and isn't made by Defilade's developer. Not made by us: see [CREDITS.md](CREDITS.md).
