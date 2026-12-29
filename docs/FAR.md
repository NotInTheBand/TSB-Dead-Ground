# Near and far: one land with many places

An open world of 3,980 m in which only what is near a player is awake. The proof is the scene `far_try` (made by `dev/make_far_try.py`): OP Echo, Bondarnaya Street 2.5 km of road away, and the street twice more in other corners, turned.

All numbers here are from a computer that others used at the same time, without a graphics card. Take them as rough. Nothing of this was tried in Defilade itself.

## How it works

**The land's file** has a `land`:
```
"size": [-1990, -1990, 1990, 1990],
"land": {"places": [{"id": "echo", "scene": "echo_home", "origin": [200, -640], "turn": 0, "size": [-80, -45, 90, 45], "crew": true},
                    {"id": "west", "scene": "cooper_street", "origin": [-1500, -1500], "turn": 1, "size": [...], "as": "w_"}],
         "water": [[x, z, wide, long], ...]}
```
`origin` is where the place's 0, 0 lies, `turn` counts quarter turns to the right, `size` is that of the place's own file. Its file is an ordinary scene and knows nothing of the land. `as` goes before every name in it, so that a scene can be there twice. What the land's file has itself (roads, cars, `places`, `start`) is always there. `size` stands in both files, so that a place can be measured without reading it.

**Rules** (`rules/places.gd`). A place wakes when a player is 220 m from its edge and falls asleep when all are more than 300 m away. Its file is read and its ground made on another core. What comes on the main thread is spread over ticks, at most five infected in one.
- Awake it is as in a scene of its own. Asleep it is a list of what is different from its file: doors, what lies there, what was taken, boots, the dead, how many live and where they stood. That is also what a save has.
- Asleep nobody moves in it and its time stands still. The dead stay dead, doors stay as they are, what is empty stays empty.
- Its course begins when somebody comes in (`<place>.entered`), not when it wakes. Its `end` sets the flag `<place>.over` and doesn't end the match.
- `w.scene` is the land with everything in the places that are awake, so most rules didn't have to change.

**Ways** (`body_yard/patches.gd`, `far` of `body_yard/ground.gd`). Each place that is awake has a ground as fine as always (0.5 m). Between them there is open land, of which only the water is known, in squares of 16 m. A way goes to a gate at the edge of a place, over open land, and through a gate of the next. Cars drive on the land's own `roads` as before, from one stretch to the next.

**Picture in the Yard** (`body_yard/towns.gd`, with the functions of `town.gd`). Each screen decides by where its player is. Houses are worked out and models read on another core; what is left is one piece after the other, 3 ms in a picture and always at least one piece. A place that is left is taken away in the same manner. What a player has seen is kept for 256 m around them, on a sheet that goes along every 64 m.

**Body for Defilade** (`body_defilade`). `make_ready`, `wake` and `sleep` of `body.gd` are called by the rules. `homes.gd` puts a place's walls into the game's list bit by bit (`work`, 2 ms in a step) and then has the game make its ways anew, in squares of 10 m and only where something stands. The walls stay when the place falls asleep, because the game's list never gets shorter: putting them there again each time would let it grow. The houses one sees come and go as in the Yard. On a friend's computer, where no rules run, the picture says which place is there. A city's blocks go the same way, with the game's ways made much more slowly ([CITIES.md](CITIES.md)). Fences that hide somebody and stop no bullet are on a layer of their own (`SCREENS`), which only looks ask.

## Numbers

**Why one large scene doesn't work.** The ground alone takes 1.2 s and 69 MB for a scene of 480 m, 4.6 s and 321 MB for 1,000 m, 19 s and 1.4 GB for 2,000 m. For 3,980 m that would be about 80 s and 5.6 GB (worked out, not tried). The rules' own tick doesn't grow with the land, only with who is awake.

**With places** (`dev/tests/far.gd`, 78 tries; `dev/far_look.gd`, the drive with a picture, twice there and back):

| | |
|---|---|
| the drive, 2.5 km at up to 15 m/s | 168 s there, 170 s back |
| longest picture of ours on the four ways | 14.5, 8.4, 9.6 and 10.8 ms (before: 280 to 490 ms) |
| 99 of 100 pictures below | 5.3, 1.6, 1.9 and 3.2 ms, 0.4 ms in the middle |
| ticks of the rules | 0.4 ms in the middle, longest 1.5 to 3 ms without a picture, up to 20 ms in the run with one |
| the street stands there whole at | 197 to 218 m |
| nobody new nearer than | 234 m |
| memory | 105 MB with the street, 100 MB with Echo; 418 and 410 MB of models and pictures, which stay |
| a place asleep | 2 KB, no time |
| the street awake | about 0.4 ms in a tick with one player; four places with 114 infected and four players at four ends: 4.1 ms, 99 of 100 below 5.5 |

These are the script's part of a picture. How long a graphics card needs for one wasn't measured.

**Saves.** One place awake: 7 KB, 9 ms to write, 19 ms to read. Four awake: 30 KB, 40 ms to write, 530 ms to read. A match loaded from one goes on tick by tick like the one that was saved, also one from the middle of waking. Ten damaged ones were refused.

**In the made-up game** (`dev/tests/far_homes.gd`): the street stands there with 186 solid things and every wall in its place; ways and sight are as in the street by itself, of 589 pairs all and 577. There and back three times leaves the list as long as after the first time. In two runs with a picture a step took 0.4 to 0.5 ms in the middle and 7 to 10 ms at the longest, and our part of a picture 0.8 ms in the middle and 18 ms at the longest. The whole stage was also played there once, on a land with the street in the middle: it begins beside the street, all parts of the houses stand, gate and houses work, a save goes on where it was, and nothing is left after leaving. Nobody has driven from place to place with the whole stage.

## What stays open

*In Defilade.* Never tried there. To look at first: how long the game needs to make its ways anew for one square and in all, how long a map of 3,980 m takes to load and how much memory it needs, whether plants go away without a halt (`_clear_land` clears a whole place at once), and how the heights of its land fit a place, which lies flat at the height of its origin.

*Halts that are left.* Getting up at the last stove, when everybody fell, puts all of a place back at once: about 80 ms. Loading a save with four places awake: half a second. If the other core isn't done with a place after 20 ticks, the tick waits for it, so that every computer comes to the same result; on a busy one that was seen to take up to 0.7 s.

*In the rules.*
- Only one place can have a crew. `town`, `people` and `tide` of a place's file aren't used yet, nor are posts, ice and decks (`defence`): the land has one of each.
- Four places awake at once cost ten times as much as one. Most of it is sight and hearing, where everybody is asked about everybody. The next thing to do if there are to be larger towns.
- A stove in a place that sleeps can't be come back to: then it goes on from the start of the land.
- Townspeople who walk over land cross a sleeping place as if nothing stood there.
- Walls and things of the land itself, outside of places, don't stop anybody.
- If a place's file changes after a save, everything is put back by name, and what is gone is left out. Places by number (where somebody stood) stay as they were.
- Around cars that stand in the open there is only a simple way.

*On the screen.*
- The small map shows the land in squares of 8 m, which is too coarse to be of use. It needs a window that goes along, like what was seen.
- What was seen farther than 256 m away is forgotten.
- Two houses far from each other can't be seen at once: nothing stands beyond 220 m. From high up that shows.

*With friends.* A friend's view of the land is the host's, also with one in Echo and the other in the street (a made-up line, 20 s, about 9 KB). Two windows of the Yard on one computer played 20 s in Echo together. Four players at four ends were tried in the rules only. No two computers, and no drive of friends with a picture. In the Yard a friend's own ground has a place's walls once the picture shows it; in the body for Defilade the game's own ways come from the picture, too.

## Tries

`far.gd` the rules (`-- drive`, `ends`, `saved`, `friends` ... for a part), `far_homes.gd` the body for Defilade in a made-up game, with `xvfb-run` also what it draws. `dev/far_look.gd -- <folder>` drives in the Yard and says how long pictures took. It draws one now and then on purpose: otherwise work for the graphics card piles up and stops a picture for half a second, which has nothing to do with places. `dev/far_cost.gd` measures the land without places.
