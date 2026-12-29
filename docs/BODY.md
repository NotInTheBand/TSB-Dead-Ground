# How the parts talk to each other

**Rules** decide what is true. A **body** is the place where it happens: the Yard, or a battle in Defilade. The **screen** shows one player's view and sends wishes. All three only meet through what is written here, so each can be tried alone. Whoever needs something new adds it here first.

Places are `Vector2(x, z)` in metres, x to the east, z to the south. Angles are radians, `Vector2.from_angle(a)` is the direction. Ids are Strings. Everything in a view, a wish or an event is plain data that JSON can hold (places as `[x, z]`), because it may travel to another computer.

Scripts have no `class_name` and no `preload`. `lib.gd` hands them out.

## Tests
`godot --headless --path . --script dev/tests/<name>.gd`, each ends with `all N ok`. `ground` the place, `pointer` what the pointer is at and how generous that is, `rules` one try for each rule, `leak` that nobody's view holds what they can't know, `rough` wishes without sense, `speed` how long a tick takes, `whole` that a loaded match goes on exactly like the one that was saved, `duels` a table of what fights cost, `bots` test players who see only a view and go through Bondarnaya Street (`-- players=1 habit=careful seeds=8 tell`). Run `duels` and `bots` after changing a number in `data/`.

`godot --headless --path . --script dev/tests/<name>.gd`, each ends with `all N ok`. `ground` the place, `rules` one try for each rule, `leak` that nobody's view holds what they can't know, `rough` wishes without sense, `speed` how long a tick takes, `whole` that a loaded match goes on exactly like the one that was saved, `duels` a table of what fights cost, `bots` test players who see only a view and go through Bondarnaya Street (`-- players=1 habit=careful seeds=8 tell`). `newcomer` somebody who plays for the first time (`-- level=easy,normal seeds=24 scene=cooper_street from=1 programs=2 day tell`): knows no place, reacts after 1.5 s, forgets F for 3 s, clicks beside one time in three. On Easy 23 of 24 have to get through. Run `duels`, `bots` and `newcomer` after changing a number in `data/`. `watch_infected` counts what looks stupid about the infected, in small places, and with `-- scenes` in whole ones: run it after changing how they walk or search. `curious` follows the signs of the safehouse and does every job (`-- all tell seeds=2`). The newcomer finds no way round long walls and knows nothing about cars, so it says nothing about The van.

## Rules: `rules/world.gd`
```
var w = lib.of("rules/world").new()
w.setup(lib, body, scene: Dictionary, players: Array, seed: int, level := "hard")
      # players: [{"id": "p1", "name": "...", "role": "driver"}]
w.tick(dt)                         # always 0.05 s of time in the scene
w.wish(player, {"do": ...}) -> String      # "" or a sentence why not
w.view(player) -> Dictionary       # only what this player's person may know
w.news(player) -> Array            # what happened since the last call, for this player only
w.over -> Dictionary               # everybody down is NOT over: it goes on from the last stove (news "back"). {} or {"how": "through" | "lost", "count": {...}}
```
Same scene, seed and wishes: same result.

**Levels.** `level` is "easy", "normal" or "hard" and lies in `w.s.level`, so it is saved. The wish `{"do": "level", "to": "easy"}` changes it at once, in the middle of a match, and only the first player may. The view says it as `level`. Whoever gives none to `setup` gets "hard", which is round 1 as it was. All numbers that differ are in `levels` in `data/numbers.json`, with what each means in its `note`. The rules ask `w.lv("grab")` each time and never keep the answer; `together/guest.gd` asks the same function in `rules/hero.gd`. What else differs:
- *Easy and Normal, fights by itself* (`for_itself` in `fight.gd`): strikes at whoever comes within reach, turning to them, also while walking or searching, and shoots at whoever is awake within 9 m. The order to walk goes on meanwhile. A chosen target goes first. Never while creeping. An empty pistol gives way to what the other hand holds.
- *Going down with nobody left on their feet:* after 5 s, on Easy they get up where they lie, with half their health, no wound more, and unseen for 8 s. On Normal everybody comes round at the last named place they came to in peace, with their things (news `back` with `what`: "place", counted in `count.back`). `ups` says how often one gets up on the spot between two stoves.
- *Searches* last at most 1 s and 2 s, and go on where they were broken off. Something heavy makes room for itself in the bag.
- `by_level` in a spot: `{"easy": [{"thing", "count"}], ...}` is found there as well. Rules never read the clock of the computer.

## Body: what the rules ask
```
put(id, kind, at: Vector2, facing: float, look: Dictionary)     # kind: hero | infected | person | car | thing
take(id)
where(id) -> Vector2
facing(id) -> float
go(id, to: Vector2, speed: float)      # finds its way by itself, comes as near as it can. A new call replaces the old one
drive(id, points: Array, speed)        # cars: along these points
stop(id)
is_going(id) -> bool
turn(id, angle: float, per_second: float)     # looks there, also while walking
act(id, movement: String, seconds: float)     # stand walk run creep wander come hurry grab hit blow shoot search kneel down crawl rise fall lie sit
sees(a: Vector2, b: Vector2) -> bool          # nothing in between that hides a standing person
shot(a: Vector2, b: Vector2) -> bool          # nothing in between that stops a round
way(a: Vector2, b: Vector2) -> float          # metres on foot, INF if there is no way
door(id, open: bool)                          # ways, sight and rounds follow
is_inside(at: Vector2) -> String              # id of the building, "" outside
nearest(from, to) -> Vector2                  # the nearest place to `to` that can be reached from `from`, doors as they stand
shove(id, by: Vector2)                        # pushes somebody a little, never into a wall
tick(dt)                                      # called once by whoever drives the rules, before w.tick
```
Townspeople and cars need more words for `act` (talk look carry limp knock cower struggle hurry sit search kneel fall lie), and use further calls if the body has them, see "People and cars".

`body_yard/ground.gd` answers this from the scene's data alone, without a picture, so tests and test players need no window. With `by_turns`, set before `setup` and off so far, the infected and soldiers find long ways from square to square (`body_yard/hops.gd`), and whoever waits for one walks on along the old one: for hundreds of them. `body_defilade/body.gd` has the same switch for its `plan`. The tests `horde` and `watch_infected` take the word `by_turns`.

## A scene: `data/scenes/<id>.json`
```
{ "id", "name", "size": [x0, z0, x1, z1], "light": {"hour": 17.5, "dark": 0.0..1.0},
  "start": [[x, z, facing] ... four],
  "ground": [{"kind": "road|pavement|grass|yard|floor", "rect": [x, z, w, d]}],
  "walls":  [{"from": [x, z], "to": [x, z], "height": 2.6, "kind": "house|yard|fence|inner", "hides": true, "stops": true}],
  "windows": [{"from", "to", "building", "lamp": false, "floor": 0}],         # seen and shot through, not walked through
  "buildings": [{"id", "name", "rect": [x, z, w, d], "enter": true, "height": 6.0, "rooms": [{"id", "rect"}]}],
  "doors":  [{"id", "from", "to", "open": false, "locked": false, "key": "", "bar": false, "kind": "door|gate|wedged"}],
  "props":  [{"id", "kind", "at", "size": [w, d], "height", "turn": 0.0, "blocks": "walk|both|none"}],      # both: also hides
  "spots":  [{"id", "kind": "search|bench|stove|radio|window|read", "at", "label", "seconds": 3, "holds": [{"thing", "count"}], "for_each_two": false}],
  "infected": [{"id", "kind", "at", "facing", "lying": false, "players": 1}],      # "players": 2 = only from two players on
  "people": [], "cars": [],
  "places": {"yard": {"rect" or "at" + "radius"}},
  "tide": {"budget": 0},
  "course": [{"id", "when": {...}, "do": [...]}] }
```
Course, `when` (all of them have to be true, each entry comes once): `start`, `after` (seconds, since `from` another entry), `enters` [who|"any"|"all_up", place], `done` spot id, `has` thing, `talk_over` id, `awake` [place, at_least], `players` at_least, `flag`, `level` [levels], `armed` true or false (whether anybody holds a weapon).
Course, `do`: `{"talk": id}`, `{"goal": id, "text", "at": [x, z], "spot": spot id, "spot_after": flag}` (where it is: `at`, or where the spot is, once the player had it in sight or the flag is set; `"by": [[x, z], ...]` are places on the way there, and the mark stands at the next one until somebody has passed it: 4.5 m on foot and not through a wall, 14 m in a car. Whoever strays back to an earlier one is led on from there), `{"goal_done": id}`, `{"rise": infected id}`, `{"walk_to": [infected ids], "to": [x, z], "heard": metres}` (they go there as if to a noise that nobody else heard, and their feet are heard so far on the way; those who lie, are dead, or are after somebody don't; ids that this many players don't have are left out), `{"walk_to": [ids], "door": door id, "seconds": 8}` (they throw themselves against this shut door for so long, then go back to where they stood; the blows are real noise, and count against the door), `{"noise": [kind, x, z]}`, `{"sound": [kind, x, z], "loud"}` (only people hear it), `{"offer": id, "label", "do": [...]}`, `{"flag": name}`, `{"choice": id, "for": "whoever", "answers": [...]}`, `{"end": "through"}`.
Talks are in `data/scenes/<id>.words.json` as `[who, how, text]`; `{me}`, `{p1}` to `{p4}` are filled in when shown.

`"their_car": id` is the car that belongs to the players from the beginning, with `"their_boot"` in it. `"important": true`: see "What nobody may miss".

### What the pieces of a scene mean exactly
- **Walls already have their gaps.** Where a window or a door is, no wall is written, so nobody has to cut anything out. A window in a gap shuts it for walking only. A window with `"shut": true` (all upstairs ones, and those of houses nobody enters) is only painted on a whole wall. `"lamp": true` has light behind it.
- A prop's `at` is its middle, `size` is along x and z before it is turned, `turn` as in `Vector2.rotated`. `blocks`: `walk`, `both` (hides and stops rounds, too), `none`. Further words for the picture: `state` (whole, damaged, burnt), `light` (gives warm light and lets people see 14 m in that house), `hangs`, `number`.
- `look` of an infected is for the picture: `clothes`, `sheet`, `sits`, `blanket`, `tin`, `name`.
- Spots may have `loud` (metres), `for_each` (one portion for each player), `for_each_two`, `choose: n` (each player picks n of what is there, by `choice`), `more_from` + `more` (further things from so many players on), `after` (only there once this flag is set), `reads` (a key of `looked_at` in the words).
- Doors may have a `label`, and `stays`: a sentence why this one never opens in this scene (the gate behind you). `bar: true`: can be barred from inside the house. A `wedged` one has a chair under its handle, which has to be taken away.
- A place with `steps` makes every step in it at least so loud (broken glass). A place with a `name` is what `view.place` says.
- `tide`: see the top of `rules/tide.gd`. With a budget of 0 nobody comes.
- `course`, besides what stands above: any `do` may have `players` (left out if there are fewer). `talk` may have `at` and `hear` (metres): then only those near hear it, and it waits while nobody does. `noise` may have `loud`. `{"tide": n}` gives the tide more. Answers of a `choice` are `{"text", "do", "if": flag}`, with `seconds` until the last one counts by itself.
- **Lessons** (`body_yard/first_minute.gd`, tried by `dev/tests/lessons.gd`): one line at a time at the top, gone once done, and never shown to whoever has already done it. A scene may have `"lessons": {"waits": [ids], "dressings": {"text", "near": [x, z, metres]}}`: the lines in `waits` come only after the course has asked for them with `{"lesson": id, "at": [x, z]}` (`at` for `alt`: where to look), and `{"lesson_gone": id}` takes one away. With `choose` in `waits` a scene begins with nobody chosen. Lines wait while somebody near speaks, apart from `heal` and `run`. What was asked for and not done comes back once. The player's switch is `lessons` (menu of the Yard, F9 in Defilade).
- Course, further: the condition `{"looks_at": [x, z, degrees]}` is true once somebody faces that place. `{"shows": [spot ids]}` lets whoever stands within 25 m know those spots without having seen them. `counts` of a mission takes `"goal <id>"` or `"course <id>"` (has this entry happened).
- A spot of the kind `tin` is something to shoot at: a right click on it fires, nine of ten rounds hit, and the first hit sets the flag `tin_shot`. Its `portions` is 0 once it has fallen.

- **Goals that change:** `{"goal_says": id, "text", "at"}` tells the same goal anew, `{"goal_gone": id}` takes it out of the list. In the view a goal with places on the way has `on`: how many metres it still is from the mark to the end. A click on the mark, or on its sign at the edge, leads all the way.
- **Offers:** `{"offer": flag, "label", "near": [x, z, metres], "do": [...]}`. Without `near` it is there everywhere.
- **Spots** may have `verb` (the word on the button in place of "Search") and `sign` (see `me.signs`). A scene may have `yaw`, the camera's first direction.
- `gives` with `"lacking": true` goes only to those who have none yet. A `talk` with `"all": true` is heard by everybody, wherever they are.

**Three moments** of Bondarnaya Street turn one round, on every level, all of them entries of its course: a door bangs and a group comes out of the lane between No. 4 and No. 6 (`alley`), somebody rises behind whoever searches the truck (`truck_rises`), and the chemist throws himself against his own door (`chemist_door`). Each is heard first, as marks and as a line, and leaves time to go another way. More players, more of them. `dev/tests/moments.gd` tries them with one and four and a save in the middle, `dev/moments.gd` takes pictures.

`dev/make_street.py` writes `cooper_street.json`: change the street there.

### Further of the Yard's ground, for the picture and the tests
```
look_around(at, facing, wide, far, rays = 360) -> {"angles": PackedFloat32Array, "distances": PackedFloat32Array}
      # what can be seen from there, evenly from left to right; the cone is cut from it. About 0.35 ms. wide = TAU: all around
acting(id) -> String          # the movement somebody does now
clear(a, b) -> bool           # nothing in the way of walking straight there
is_open(door) -> bool
bodies: id -> {id, kind, look, at, facing, act, going}
```

### Further parts
Other rules (people, traffic) join through `w.guests.append(part)`. All are optional: `tick(w, dt)` each tick; `ids() -> Array` who can be seen, and `shown(w, id) -> Dictionary` their entry in `seen`; `prey(w) -> [{"id", "at"}]` whom the infected may go for, and `caught(w, id, by)`; `hear(w, what, at, loud, by)` every noise; `eyes(player) -> Array` further eyes for a player, see "Eyes". A part with very many says who is near instead of `ids`: `near(at, far) -> [{"id", "at"}]`, always in the same order, and may have `wake(id)`, which gives one of them a body before somebody attacks it. `w.near_infected(at, far)` and `w.near_prey(at, far)` find whoever is near without asking everybody; both give some a little farther away, too. They make noises with `w.noise.make(w, what, at, loud, by)` and new infected with `w.infected.add(w, {...})`. They keep nothing in `w.s` that isn't plain data, and what is there comes back when a stretch begins again.

### Soldiers who live by themselves: `rules/soldiers.gd`
Scene part `soldiers`: {"posts": [{"id", "side": "west|east", "at", "radius"}], "men": [{"id", "side", "at", "facing", "task": "defend"}]}. Numbers are in `data/soldiers.json`, all guesses. Whoever has no task goes after an infected that he saw or was told of. Before too many he runs to the nearest post of his side, all the way. Whoever defends stays. The rules only say where to and when to hold fire; a body with `fights(id)` and `lead(id, what, at, radius)` has him aim and shoot by himself (in Defilade the game's own AI does), otherwise the rules shoot.
The course says {"against": ["<id>", ...]} when a camp turns hostile: words and a raised weapon belong before it, and never name a player's own recruit. In Defilade nobody changes sides alive. Each is exchanged for one of the group that the scenario names as `"soldiers": {"against": "<group of the other side>"}`, in the same place, while no player sees him, or after 4 s all the same. With too few of them nobody turns. They still shoot at the infected, by our simple rules. Tried in our made-up copy of the game only. In a body without `fights` they do nothing to the players yet. That group must not count for whether the scenario is won or lost.

Before that, `soldiers.raise(ids, at)`: they stop, their weapons go up at this place, and nobody fires. Call it again as whoever is meant moves, and `lower(ids)` when they have left. An infected within `points_past` metres comes first, then the warning goes on. A body with soldiers of its own has `point_gun(id, at)` for it, `Vector2.INF` lets go; the others get the movement `aim`. Words and the time to leave belong to whoever calls this.

### A crowd: `rules/crowd.gd`
Scene part `crowd`: [{"id": "lenin_street", "along": [[x, z], ...], "wide": 6, "count": 40, "lost": 0.5}]. So many infected walk up and down that street, within `wide` metres, without a body and without looking for a way: 3,000 of them take under 1 ms a step (cloud computer, our own test). `along` has to be free of houses and cars over its whole width. Whoever is within 30 m of a player, 16 m of anybody else they go after, hears a noise or is attacked becomes one of `w.s.infected`, with the same name, clothes, wounds and place. Left alone, farther than 48 m and out of sight, it goes back. Players see them like any other infected; `state` is `stand`.
`lost` says how long ago the place fell, 0 to 1, and with it who they are (`ages` in `data/crowd.json`). The oldest go in herds: one wakes, all wake.

**Those who roam** (`rules/roam.gd`, scene part `roam`, with `crowd` and `roads`): groups on their way along the roads from one crossing to the next, as part of the crowd, so they become the same people when somebody is near and go on afterwards. `{"groups": [{"id", "count": [8, 14], "lost": 0.9, "in": [x, z, x, z]}], "supply": 120, "keep_from": [[x, z, metres], ...]}`: `in` is the part of the land a group stays in, corner to corner, `keep_from` where none goes, `supply` how many more may ever come once a group is gone.
- A loud noise (45 m and more) calls the nearest group from up to five times as far, to somewhere near it. One group at a time, then none for 90 seconds.
- Where a street has been emptied, some of a group that arrives there stay, up to half of what the street had, never with a player within 220 m.
- A group of six and more is heard from 110 m. All numbers are guesses, in `data/crowd.json` under `roam`.
- `dev/make_map_2.py` writes the groups of the large land (`ROAMS` in `dev/make_crowd.py`): fewer in the north, more and older ones to the south. Tried in our own tests only.

## Wishes
| `do` | with | |
| --- | --- | --- |
| `go` | `at`, `run` | |
| `look` | `at` | where the pointer is, sent at most 10 times a second |
| `look` | `at`, `keep` | keeps looking there, also while walking, until the next order. `at` null ends it |
| `heal` | | the smallest thing that helps, from the pockets or the backpack |
| `fire`, `hold_fire` | | may shoot by themselves, or not |
| `boot` | `n`, `into`; or `how`: all, shut | the open boot, box or store. Its places count from 40 on (rules/boots.gd) |
| `vest` | `n`, `into`; or `how`: fit, drop | the plate carrier. Its pouches count from 30 on (rules/vest.gd) |
| `attack` | `target` or `at` | walks into reach first |
| `hold` | | drops everything |
| `stance` | `to`: walk, creep | |
| `use` | `target` (spot, door, thing on the ground), `how` (a verb from `at_hand`) | walks there first |
| `pocket` | `n` 0 to 5, `target` or `at` if it needs one | |
| `drop` | `n` | also a place of the backpack |
| `pack` | `n`, `into` if it matters | that thing from a pocket into the backpack or back. Places count on after the pockets: 6 is the first one in the backpack. `into`: this very place, the two swap |
| `pack` | `how`: drop | the whole backpack goes on the ground |
| `swap` | | the other weapon |
| `level` | `to`: easy, normal, hard | only the first player |
| `help` | `target` | get a friend up |
| `ability` | `at` or `target` | what only this role can do |
| `call` | | shout |
| `say` | `text` | typed words |
| `choose` | `id`, `n` | an answer, or the way of a weapon |

What the screen sends in some cases: `look` with `keep: true` after the order Look (eyes stay there until the next order, whatever the pointer does). `use` with an empty `how` when the player clicked the target instead of choosing a verb: the first one that can be done is meant. In a car `use` with the car as target and `how` = `drive`, `leave` or `lights`. A weapon's way is a verb of the workbench: `how` is its id (`pistol_quiet`). `choose` for an offer: `n` is 0. `ability` comes with a `target` from the medic and the driver, and without anything from the signaller and the scout. `pocket` with a friend's id as `target`: a thing dragged onto them.

## A view
```
{ "time", "scene", "place": "Bondarnaya Street", "over": {},
  "me": { "id", "name", "role", "at", "facing", "act", "state": "up|grabbed|down|dead", "left": seconds,
          "health", "most", "wounds", "breath": 0..1, "stance",
          "traits": {"eyes", "hands", "legs", "nerve"}, "conditions": ["wounded", "bandaged", "tired"],
          "weapon": {"id", "rounds", "spare", "ways": [ids], "missing": "parts"}, "other": {"id"},
          "bag": [null | {"thing", "count"}, x 6], "tag": true,
          "pack": null | {"thing", "holds": [null | {"thing", "count"}, x 3, 6 or 9]},
          "doing": null | {"what", "label", "share": 0..1, "target"},
          "sight": {"wide": radians, "far", "near"} },
  "friends": [{"id", "name", "role", "health", "state", "left", "seen": bool, "heard": null | {"at", "off": metres, "age"}}],
  "seen": { id: {"kind", "look", "at", "facing", "act", "since", "state"} },       # in sight now, friends too
  "spots": { id: {"kind", "at", "label", "searched"} },                             # seen at least once
  "things": { id: {"thing", "count", "at", "mine"?, "full"?} },                                      # lying about, in sight or remembered
  "doors": { id: {"open", "locked", "broken"} },                                   # as last seen
  "at_hand": null | {"target", "label", "verbs": [{"how", "label", "seconds", "loud": metres, "can", "why"}]},
  "orders": [12 x {"id", "state": "can|on|now|off", "why"}],
          # move attack hold look | take use help drop | ride drive call quiet
  "goals": [{"id", "text", "done", "at"}], "offers": [{"id", "label"}], "choice": null | {"id", "text", "answers": []} }

  "level": "easy|normal|hard", "goals": [{"id", "text", "done", "at": [x, z] or missing if nobody knows where}], "offers": [{"id", "label"}], "choice": null | {"id", "text", "answers": []} }
```
`snow` (0 to 1, in `seen` and `me`, may be missing) is how much lies on head and shoulders. Without it the Yard puts some on infected that stand still outside.
Further fields. `me.ability`: `{"id", "label", "hint", "state": "can|on|now|off"}`. `me.held`: how many hold on, `me.free`: 0 to 1 how nearly free (each `attack` pulls). `me.weapon.clip`, `me.weapon.reloading`. `sight.far` is already the one for where they stand (dark house, torch, scope). An entry in `seen` has `type` (kind of infected), `from` (metres from which this place can be seen at all, less in dark houses); `state` of an infected is `lying|rising|stand|awake|grab|dead`. `doors` have `barred` (only from inside). `choice` has `mine` (only then may this player answer) and `left` (seconds). An offer is taken with the wish `choose` and its `id`.

What is out of sight is simply not in `seen`. The screen keeps its own shaded copies with `rules/memory.gd`: `keep(view, ground.sees)` (without the second, copies behind walls go too early), then `stale() -> {id: {... as in seen, "age"}}`. A copy goes when its place is looked at and nobody is there.
The screen also shows these, where they are there: `me.car` null | `{"id", "kind", "health", "most", "loud", "seats": [ids or null, the driver first]}`, `me.ability` `{"state": "can|on|off", "why"}`, `me.level`, `choice.left` (seconds until nobody is asked any more), `choice.mine` (false: somebody else answers), `me.free` (0 to 1, while grabbed), `me.weapon.clip` and `reloading`, a friend's `most`. An answer is a text or `{"label"}`, a weapon's id shows the weapon's name.
What is out of sight is simply not in `seen`. The screen keeps its own shaded copies with `rules/memory.gd`: `keep(view)`, then `stale() -> {id: {... as in seen, "age"}}`. A copy goes when its place is looked at and nobody is there.

**Also in `me`:** `boot` (the open one: `{"id", "name", "holds"}`), `vest` (`{"id", "plates", "holds"}`), `holds_fire`, `watches` (the place somebody was told to keep looking at, or null). **News of a shot** carries `from`, `to`, the weapon and whether it was one of ours, and every picture draws the flash and the round from it (`body_yard/shots.gd`).

### Eyes
`view.eyes` is a list, `[{"who", "x", "z", "look", "width", "far", "ear"}]`: who it is, where, looking where, how wide the cone is and how far it goes, and the ring in which they notice everything. `look` and `width` in radians, the rest in metres. The first is always the player's own person, the same as `me.sight`. After it come those who see for this player, such as hired men, at most five in all (`eyes_most` in `data/numbers.json`). **In sight is what any of them sees**: `seen`, `spots`, `doors`, `things` and exact noises follow from the whole list. Players' own persons never see for each other.

- An entry in `seen` has `by` (id) when only somebody else sees it, not the player's own person. Whoever sees for a player is always in `seen` himself, by himself if nobody else sees him. An order to attack such a one is taken: the person turns there, walks nearer, and shoots once they see it themselves.
- **What the picture and the map have to draw:** cut a cone and a ring for each entry, all in the same light, and shade only what lies in none of them. What was ever seen (the map's memory) grows with all of them. Cast the walls for each from its own place (`look_around`, 0.35 ms each for 360 rays). The camera and the sounds stay with the first. `memory.keep(view, sees)` goes by the list, too. The Yard's picture and the map of the card do all this (see "How the Yard's picture works").
- **Who gives them:** a further part in `w.guests` with `eyes(player) -> Array` in the same form (`torch: true` lets one see further into dark houses). It gives only those who can see now and whose sight goes to this player: his own men, or all if the scene shares them. Width in radians here, so degrees have to be turned first. In a dark house `far` is cut by the rules.
- `w.sight.eyes_of(w, h)` gives the list to other rules, `w.sight.sees(w, eye, at)` asks one of them.

### Snow
- **On head and shoulders:** `me.snow` and `seen[id].snow`, 0 to 1 in steps of 0.05, for heroes, infected, people and cars. It settles on whoever stands still outside (about four minutes until all is white). The living shake it off as soon as they walk and it melts indoors. The dead keep it whatever they do, so a white one who moves isn't alive. Somebody bitten a minute ago has none: no snow proves nothing.
- **Tracks** come as news, only for ground that the player's eyes have looked at: `{"kind": "tracks", "points": [[number, x, z, way, what, left, lasts, gait, age], ...]}`. `what`: `steps|car|drag`. `way`: radians, where they went. `left`: 1 fresh, 0 full of snow again; it goes down by itself in `lasts` seconds, so the screen fades it without being told. `gait`: `""` until one has looked for about two seconds from near by, then `even` or `limps`. `age`: -1 until one has looked for about five, then seconds, rounded to 30.
- The same number again means that the player now knows more about it, so replace it. `"all": true` (after loading, or when a stretch begins again): forget all others first. Whose tracks they are isn't said, and infected who don't limp walk like people.
- Points are about 1.1 m apart (cars 3 m, one line for the whole car). Draw a pair of prints, a pair of wheel lines or a smear at each, along `way`. On roads they last a third as long. The 3,000 newest are kept, which in a full town square is a few minutes.
- A scene may say `"snow": {"falls": 1.0}` (0: no snow, no tracks) and begin with tracks: `"tracks": [{"what": "steps|limps|car|drag", "points": [[x, z], ...], "age": seconds}]`. An infected may have `"snow"` of its own (otherwise all of it outside, none inside), and `"look": {"limps": true}` makes it slower (`fight.limps`) and shows in its tracks.
- Another part in `w.guests` that has cars among its `ids()` says so by `is_car(id)`. Numbers: `snow` in `data/numbers.json`.

## News
`{"kind": "say", "who", "name", "how": "near|radio|text|over|typed", "text", "seconds", "at", "off"}`, `{"kind": "noise", "what", "at", "off", "loud"}`, `{"kind": "hit", "who", "at", "by"}`, `{"kind": "shot", "from", "to"}`, `{"kind": "blood", "at"}`, `{"kind": "found", "thing", "count"}`, `{"kind": "no", "text"}`, `{"kind": "down" | "up" | "dead", "who"}`, `{"kind": "left" | "came", "who"}` (a player, docs/TOGETHER.md), `{"kind": "goal", "id"}`, `{"kind": "break", "what", "at"}`.
Also `{"kind": "throw", "thing", "from", "to"}`, `{"kind": "safe", "what", "at"}` (a stove was reached for the first time: kept. Dead friends come back at any stove somebody reaches, at the earliest 12 s after they died), `{"kind": "back", "text"}` (everybody fell, all is as at the last stove: call `forget()` on the memory). `say` with `how: "text"` is told, not spoken.
Also `{"kind": "own", "what", "at", "far"}`: a noise the player made, heard as far as `far` metres.
`off` is how wrong the place may be, in metres. A place that was only heard never comes without it.

## People and cars
`rules/people.gd` (townspeople), `rules/traffic.gd` (cars) and `rules/roads.gd` (lanes) know nothing of the world. `rules/town.gd` joins them to it as one guest:
```
w.body.wheels = lib.of("body_yard/wheels")     # only the Yard's ground, before any car is put there
w.setup(...)
var town = lib.of("rules/town").new()
town.setup(w, seed, kept = {})                 # kept: what town.keep() of the scene before gave
town.keep() -> {id: "well" | "infected" | "dead" | "away"}      # how those with a name, or "keep", came through
```
`w.tick` does the rest. What the town keeps for a safe place it copies and puts back by itself, by noticing that `w.saved` or `w.s` is another one. Guests may have further functions for this, all optional: `wish(w, h, what)` (null: not mine, else "" or why not), `at_hand(w, h)`, `me(w, h)` (goes into `me`), `do(w, entry, who) -> bool` and `when(w, name, value)` (null: not mine) for the course. `prey` entries may have `loud`: whoever is loud seems nearer to the infected.

Without the world, for a try (`dev/tests/try_out.gd`): `people.setup(lib, parts, scene, seed, kept)`, then `traffic.setup(lib, parts, scene, seed)`, then each tick `people.tick(dt)`, `traffic.tick(dt)`. `parts`:
```
body
noise(kind, at, loud, by)
infected() -> {id: {"at", "up", "wild"}}       # wild: holds or hits somebody. Without it they only look odd, and people are uneasy, not afraid
heroes() -> [{"id", "at", "car"}]              # words are only said near them
rise({"id", "at", "facing", "look", "name", "limps"})       # make one of the infected of this person
say(news), struck(id, speed, way), dragged(who, car, by), bar(door, on, by)
```
Whoever moves the infected tells people: `people.grab(id, by) -> bool`, `people.let_go(id)`, `people.hurt(id, much, rises)`, `people.choose(from, prey, now) -> id` (nearest or loudest).

**A plain click on a car** (`{"do": "use", "target": car}` without `how`): puts in what the car lacks if one has it, or else takes the wheel if it is free, or else gets in. Whoever sits in a car without a driver and sends it somewhere takes the wheel.

### What cars ask of a body
```
put(id, "car", at, facing, look)       # look has "long" and "wide" in metres
drive(id, points, speed)               # a new call replaces the points and keeps the speed the car has. speed below 0: backwards along the points
stop(id)                               # brakes
pace(id, speed, hard)                  # optional: same points, another speed. hard: metres a second it may lose in a second
halt(id)                               # optional: stands at once
seat(who, car, at)                     # optional: sits in it from now on. car "": gets out at `at`
is_free(at) -> bool, shove(id, by)     # optional
```
Where the car really is comes from `where` and `facing`: traffic follows the body, never the other way round. Without `pace` every change of speed is a new `drive` (a few a second for each car), and without `halt` cars may touch in a crash. `dev/tests/other_body.gd` is such a body, slow to answer and 15 cm off, and traffic flows there too. Who sits in a car isn't in the body, unless it is a player.

### Scene: `roads`, `town`, `people`, `cars`
```
"roads": {
  "points": {"north": [x, z]},                              # where roads begin, end and meet
  "ways": [{"from", "to", "speed": 11}],                    # both directions. "one_way": true: only from -> to. "wide": 3.2 of a lane, "by": [[x, z]] for bends
  "in": [points], "out": [points],                          # where cars come from and go to: ends at the edge
  "dead_ends": [points],                                    # whoever drives there gets out and leaves the car
  "flee": point, "gate": {"point", "every": [s, s]},        # the one way out once the town breaks, and how slowly it lets cars through
  "moving": 12, "every": [s, s], "follow": 14,              # so many on the way, a new one so often, so many come through after the break
  "stops": [{"id", "at"}], "parking": [{"id", "at", "facing"}],                   # parking: 11 m from middle to middle, beside a lane
  "lines": [{"id", "car": "bus", "in", "out", "stops", "first", "every", "driver", "riders"}] },
"town": {
  "keep": 30,                                               # so many are about, new ones come from `away`
  "tension": 0,                                             # 0 calm, 25 uneasy from the start, as at OP Echo
  "places": {"square": [[x, z], ...]},                      # spots by name; two beside each other talk
  "homes": [{"id", "at", "facing", "room", "shop", "door"}],        # `at` is in front of the door. door: a real one of the scene, which they bar
  "queues": [{"id", "at", "along": [x, z], "gap", "serve": [s, s]}],
  "away": [[x, z]], "days": {name: [steps]} },
"people": [{"id", "name", "at", "facing", "look", "day": name or [steps], "count", "family", "home", "car", "keep", "fear", "nerve", "lines": [[Russian, English]]}],
"cars": [{"id", "kind", "at", "facing", "look", "state": "whole|damaged|burnt", "players", "fuel", "needs", "alarm", "owner", "doors", "engine", "driver", "goal"}]
```
A step of a day: `{"do", "at": place, "seconds": [a, b], "carry"}`, `do`: walk stand talk sit queue shop in load bus car leave. `day: []`: stays where the scene puts them. `players`: may be taken. `goal`: is on its way at the start. Kinds of cars are in `data/traffic.json`, days, moods and clothes in `data/people.json`, words in `data/people_words.json`, always `[Russian, English]`.

Ways need lanes with room: at least 7 m of road, crossings at least 25 m apart. `dev/make_square.py` writes the example `square_try.json`, and `dev/people_map.gd` draws it from above at any second.

**Long drives** (`rules/trips.gd`, part of `roads`): `"trips": {"count": 8, "every": [15, 40], "ways": [[from, to], ...], "lost": [[x, z, x, z, 0.35], ...]}`. So many cars are on their way between points of the net, with somebody at the wheel. Farther than 240 m from every player such a car is only a line in a list and costs nothing; 170 m from one it is a car like any other, with all that can happen to it, and goes on as a line afterwards. In `lost` land one never arrives with that chance a minute: it stands there damaged, doors open, at most eight on the whole land. They keep to roads with `main`. A road has to go on from each of the points, because whoever arrives beside a player drives on to another place. `dev/make_map_2.py` has those of the large land (`TRIPS`). Tried in our own tests only.

Course, `do`: `{"tell": id | "all", "what": {"fear", "floor", "walk", "act", "day", "says": [Russian, English], "falls": seconds}}`, `{"bring": n, "at", "day", "fear"}`, `{"flee": true}`, `{"car": id, "change": {"fuel", "needs", "players", "alarm", "goal"}}`. `when`: `"fled": true`, `"afraid": 0.0..1.0`, `"fate": [id, how]`, `"in_car": id | "any"`.

### In the view
- `seen`, a person: `{"kind": "person", "look": {"model", "coat", "legs", "hat"}, "act", "state": "up|held|down", "mood": 0..3, "name", "carries"}`. Whoever rises again is an infected with the same id and look, plus `look.limps` and `look.name`.
- `seen`, a car: `{"kind": "car", "look": {"model", "paint", "long", "wide"}, "speed", "state", "engine", "doors", "alarm", "horn", "sits": [ids], "players", "brakes"}`.
- `me.car`, only in one: `{"id", "name", "drives", "speed", "health", "state", "engine", "starting", "fuel", "seats", "sits"}`.
- `at_hand` beside a car has the verbs `drive` and `in`, inside `start`, `horn`, `off`, `out`. Wishes in a car: `go` drives there (straight if it is near, else by road, turning round if need be), `hold` brakes, `use` with one of these verbs.
- News `say` of townspeople has `under`, the English line to show below the Russian one, and `how: "shout"`. The font needs Cyrillic letters.
- Engines aren't told as news, there are too many. The car itself is in `seen`, and the infected do hear it.
## Screen: `screen/screen.gd`
```
var screen = lib.of("screen/screen").new()    # a full Control. Its header says how to use it
screen.setup(lib)       set_scene(scene)       show_view(view)       news(list)       set_text(100..150)       tell(sentence)
signal wished(wish)     signal wants_place(what)     signal map_pressed(at)
screen.asking           # "" or the order that waits for a click on the ground: place_given(at: Vector2, target := "")
screen.under_pointer(at_in_window) -> bool    # a plate is there, so the click isn't for the ground
screen.patch_of(id) -> "a" | "b" | "c"        # a friend's shape and colour, look.PATCH_COLOURS has them
```
Lines of `how` = `near` and `typed` hang above heads, so whoever draws the ground shows them. The screen shows `radio`, `over` and `text`.

- **For the hand:** `show_chosen(ids, follows)`: they stand on top of the list at the right. The paper in the bar is always one's own person, and a strip above it says when nobody is chosen. `own_pressed(id, twice, more)` is a click on a face, a name in the list, the strip or a mark at the edge: `twice` follows, `more` is Shift. `own.blink()` when an order was wanted and nobody is chosen. `top` is the card's upper edge and stays the same while nobody is chosen, so that the picture doesn't jump.
- **Keys and orders:** `hints.gd` is the paper with the keys, each always in its place, and the label beside one's person that says what F (or G) does now: set `screen.person_at` to where they are in the window, in each picture. All twelve orders are behind `K`: `fold_orders(yes)`, `folded(yes)`.
- **At the edge of the window:** call `edge.frame(camera, low, offset, way)` in each picture, after `way.frame`. It marks the goal there and the one of one's own who is down or held outside of the picture. `talk.under_goal()` says where the middle of the top is free below the line with the goal, and `talk.below` is where something else there ends.
- **New things:** the first time in a match that a thing is in a pocket, `fresh_thing.gd` says what it is for (`hint` in `data/things.json`). So each thing needs one.
- `map.show_camera(corners)` draws what the picture shows; north stays up, the thick side is the one on top of the window.

- **The backpack:** its place beside the six pockets shows an outline until somebody wears one. `pack.gd` is the open one: `B`, a click on its picture, `Esc`. The game goes on meanwhile. Drive has the key `P`.

**How it looks** ("Kit and papers", the user's choice): one's own things lie on cloth, what is between people on wood, lists are paper. `screen/kit.gd` draws all of that in units of a table 1920 x 1080 at the lower edge, `look.gd` has the colours and letters. The bar takes its places from `screen.bar` and its size from `screen.b`; both are worked out in `_lay`. In a small window or with larger letters it takes more of the window, because no letter may be under 14 pixels.

- `screen.show_less(yes)`: one low line instead of the bar. Whoever is down gets the whole bar all the same. The Yard has it among its settings, `stage.gd` doesn't call it yet.
- `screen/many.gd` counts the infected in `seen` twice a second. From 15 on it says about how many there are and where, and `close` has how many stand within reach of each of one's people.
- T trades with a friend who stands beside one, also a click on "Trade".

**The camera** is one for both bodies: `screen/steer.gd` has the keys, the wheel, how near and far, and who is followed. A body only sets its camera to what that says.

**`look_ahead(id)`** in both bodies lets go of the last `turn`, so that whoever walks looks where the way goes again.

## The hand: `screen/hand.gd`

Who is chosen, whom the camera follows and who gets an order. It is the same file for every body and knows no scene, camera or mouse. Its header has the functions, `dev/tests/hand.gd` tries every rule.

- **Camera:** it follows one's own person from the start and after a stove has brought them back. Only the player ends that (`freed`: WASD, arrows, the edge of the window, a click on the small map), and only the player brings it back (`double`: a double left click on one of one's own, their tab or the face; `back`: Space). No order, no grab and no wound does either. A body moves its camera only by `follows`.
- **Choosing:** a left click chooses one, a box several, Shift adds or takes out, empty ground lets go. It never moves the camera. Whom one follows and whom one orders are two things.
- **Orders:** every wish goes through `order(wish)`, which adds `who` where it is needed. `{}` means that nobody is chosen: let the rings of one's own people blink and say so. Struggling, pockets, quiet and talk need no choice.
- **The gaze** follows the pointer only while `looks()` is true. After that send `{"do": "look"}` once without `at`.
- **What is highlighted is soft** (the user found hard lines and dark edges far too bold, 29 December 2026). `halo.gdshader` lays a ring on whatever ground is there, `glow` in `body_yard/shaders.gd` puts a light around a body or a thing that fades outward, and `soft_line` in `kit.gd` does it for lines in the window. Infected in sight have a faint one (`FAINT` in `figure.gd`), the one under the pointer the full one. Draw no outline of your own.
- **Behind a wall** whoever the player leads shines through softly in the colour of their ring (`behind.gdshader`). `frame` in `rings.gd` says who: never an infected, a stranger or a dead one, it would give them away. It asks `sees` of the body five times a second whether a wall stands between them and the camera, so in the open nothing is drawn for it. The shader then sees whether at least two of three heights of the body are covered, so a fence up to the hip changes nothing. `behind` in `figure.gd` puts it on a figure, `_through_walls` in `view.gd` on a soldier of the game. A light body has no paint of its own, so whoever a player leads always gets the full figure. `dev/tests/through_walls.gd`, pictures with `dev/shine.gd`.
- **In the Yard:** `yard.gd` has mouse and keys, `rings.gd` the rings, `picture.gd` the camera (`follows`, `spot`, `yaw`, `go_to(at)`). `yaw` is how far it is turned to the left; `from_screen(way)` makes a way in the window one on the ground. Nothing may assume that north is up: ask the camera (`unproject_position`), or `from_screen`. Houses open by the way to the camera (`open_for` in `town.gd`). `dev/tests/choose.gd` tries all this without a window, `dev/press.gd` with a real mouse and keys.
- **The level** (`easy`, `normal`, `hard`) goes to `world.setup` as the last argument if it takes one, and in a match as the wish `{"do": "level", "to": ...}`, which only the host's page offers.

**Everybody who can join** wears backpacks and the plate carrier like the four players: `look.pack` and `look.vest`, on hired men, soldiers of both sides and townspeople. `<who>_pack.glb` is their body for that; what hung on chest and back is gone there (Timur's box, Kostya's bag, Zakhar's long case). It has no picture of its own and wears the one of `<who>` (`same_picture` in `packs.json`). `dev/tests/bodies.gd` tries all of them.

**The oldest infected:** `look.age` is `"old"`: starved, bent over for good, the coat a board of ice (`<who>_old.glb`, walks `old_coat` and `old_lame` in `people.json`). `"wind"` is the Windward Side: his right half is ice, and that arm stays stretched out (`_wind`). `"bound"` is the Bound: hood, rags, ropes and swollen feet (`semyon_bound.glb`), and seven pieces of blanket that follow him round corners (`_pull` in `figure.gd`, 6 microseconds a picture). They are slower, or the feet have to run: coming 0.75, 0.8 and 0.6 m a second, in a hurry 1.25, 1.3 and 1.05. `Figure.far_south(lib)` once before a place where they walk, so that `warm` makes them ready; otherwise the first of each costs about 35 ms when it comes into sight.

**Feet in a turn:** `_plant` in `figure.gd` holds a foot where it stands while the body turns over it, and lets it step after 0.2 m. It works only while somebody turns, never for the simple bodies far off and never at a run; about 8 microseconds a figure and picture. `dev/tests/feet.gd` measures it.

## How the Yard's picture works
- **Sight** is worked out in the paint of every surface (`body_yard/shaders/sight.gdshaderinc`), from one row of distances for each pair of eyes, at most five, that `body_yard/sight.gd` casts around it. New paint has to include that file, or it shines through the shade: `sight_live(place, reach)`, or `sight_all` for a wall that is only seen from one side. The own row is cast in each picture. The others take turns, two in a picture, and only when they moved.
- **What five pairs cost** (measured on 4 cores without a graphics card, 28 December 2026): 0.4 ms of a picture's time for one pair in Bondarnaya Street, 1.2 ms for five that all walk and turn, 0.3 ms for five in the camp of Echo. Drawing took about a tenth longer with five (559 instead of 512 ms, drawn by the processor). Not measured on a graphics card.
- **Behind the last wall** (`beyond.gd`): it works out where nobody can get to, and puts roofs, fences and trees there that fade away over 34 m, all in one mesh. They are only to look at, and never nearer to a place where one can walk than their height, or they would hide it. A shut door counts as a way, one with `stays` doesn't.
- **Who holds whom** (`grips.gd`, `_find_grips` in `picture.gd`): the view says who holds (`act` is `grab`) and who is held (`state` is `grabbed` or `held`), and the picture joins the nearest. It sets them an arm's length apart, turns them to each other, and gives them an edge (`edge` in `figure.gd`), jaws on the ground and a hand above. Only the picture does that: the rules' places and the person's sight stay as they are.
- **Tracks** (`tracks.gd`): one MultiMesh, the number of a track says its place in it. The shader lets them fade, so they cost something only when news come. `blend_mul` turns dark under OpenGL, so they are mixed in.
- Its values are shader globals. They stand in `project.godot`, and a body without that file has to add them itself.
- **Whoever moves** is a `figure.gd` or, for `kind: "car"`, a `car.gd`. Both have the same functions, so `picture.gd` treats them alike. `wear(scene)` in `figure.gd` puts a model with bones in place of the simple parts.
- **`reach`** of a mesh says how far into a wall it may be and still count as seen. Too much, and it lights up through the wall; -1 means always live, for what the rules only send while it is seen.
- **What the pointer is at** (`pick(on)` in `picture.gd`): `{"type": infected | hero | person | car | spot | thing | door | "", "id", "at", "label", "say", "verb", "why"}`. `verb`: take search open shut hit shoot help talk ride go no. `say` is the line beside the pointer ("Search: Ration crates"), `why` one or two words with `no`. The nearest in the window wins: 40 points around a thing or its drawn shape, 48 around somebody, at 1080 lines. An open door is only at its leaf, so that one can walk through. `reach` in `picture.gd` says how far one gets; "no way" is said only of what is plain to see, or it would tell what lies in the dark.
- **Whoever steers** does this in every picture: `picture.over = hit`, `pointer.show_shape(pointer.for_verb(hit.verb))` and `voices.hint(hit.say, on)`. Over plates and pages `over` is `{}` and the shape `arrow`. A click calls `effects.clicked(at, colour)`: the ring on the ground, and whatever lies exactly there blinks.
- **The pointer** (`pointer.gd`) is a cursor of the system with our picture, so it never lags. Its shapes and the signs are lines of SVG in `art/pointer.json`, sharp in every size. It isn't part of a picture taken of the window, unless `drawn` is on.
- **Things worth a click** (`signs.gd`): an edge in sight, a sign within 12 m, paler where it is only remembered. The edge is the same mesh a little larger (`hull` in `kit.gd`, with one direction for each corner, made once for each mesh), seen from behind, and a darker one behind that. Two paints for all of them, no value of a mesh's own, so OpenGL's limit isn't touched. A spot belongs to the nearest prop of the scene; without one it gets a ring on the ground.
- **The way** (`way.gd`): a goal in the view may have `at` `[x, z]`. The newest open one gets a flag over its place. Outside of the picture `spot` and `toward` say where the edge is, and `screen/edge.gd` marks it there with the distance, right however the camera is turned. `dev/pointer_shots.gd` takes pictures of all this.
- **While a page is open** the card is switched off (`_rest_screen` in `yard.gd`), because it takes keys, Enter among them.
- **Only what isn't seen is dark.** The sky is covered, so no light throws shadows. `unsharp.gdshader` lies over the picture and blurs whatever is out of sight. It reads the depth, which can come back empty with several samples a point (MSAA), so those stay off.
- **Snow** is in the paint: `snow` and `snow_from` in `solid.gdshader`, and whatever was walked away in `ground.gdshader`. Inside, set `snow` to 0, or `inside` for a floor.
- **A value of one mesh's own** goes through `put` in `kit.gd`, never `set_instance_shader_parameter`: OpenGL has room for 256 things with such values. Colours go through `from_given` and `to_give` in `sight.gdshaderinc`, because OpenGL wants them as the screen has them.
- **Weapons** in the hand and on the ground are `tool(id)` in `kit.gd`, out of `art/tools/<id>.json`. `dev/take_tool.py` makes such a file out of a `.glb`: one colour for each face, so that they wear `solid.gdshader` like everything else. Hand at the origin, barrel or blade along -Z, up is +Y. They are drawn 1.3 times as large in the hand and 1.5 to 2 times on the ground, or nobody would see them from above.
- **Marks** (`marks.gd`) show noises out of sight as a ring around the player's person: the thick core is the likeliest direction, the thin tails how far off that may be, thicker is louder, and the sign says what it may have been (`art/svg/sound-*.svg`, one colour, told apart by shape). `own` draws the line of one's own noise over the ground. They come only from the news, so they show nothing that the rules didn't tell. The setting `ears` turns all of it off, and later also hearing from there.
- **Beside** (`beside.gd`) finds a place for the window of verbs next to the thing, away from people.
- **Sounds:** every moment that wants one goes through `body_yard/sounds.gd`, which does nothing yet. In Defilade `body_defilade/sounds.gd` plays them until we have recordings of our own: sounds that the player's own game brings along, out of the installed game, never copied. `HEARD` there says which. Everything is heard from where the person stands (with `ears` off: from the middle of the picture) and comes from the news alone, so a new noise in the rules needs a line in `HEARD` and one in `KINDS` of `marks.gd`.

### The people: `art/people/`, `body_yard/people.gd`
- **Soldiers:** `look.clothes` `soldier` is the West, `soldier_east` the Russians, both also as infected. A living one holds a rifle with both hands unless `look.weapon` says something else (`machinegun`, `hands`).
- **What people say without words** (`movements_people.glb`, acts for `kind: "person"` and `hero` while they stand): `halt` palm out, `warn` weapon at the shoulder and the muzzle jerks (without a long weapon: palm out), `lower` weapon sinks and rests, `hands_up` with the weapon in the snow before them, `wave_off` go away, `beckon` come in. For a fistfight: `guard`, `punch` (right and left in turn), `reel` back, `held` straining against somebody, `part` holding two apart (stand beside the gap, facing it). `punch` and `reel` play once and go over into the guard; to have the same one again send `guard` in between. `look.slung` hangs a long weapon across the back, for whoever has `weapon` `hands`. Camps choose them in `_sign` (`rules/camps.gd`), quarrels in `rules/morale.gd`. `hands_up` isn't used by any rule yet.

`python3 dev/person.py <folder> <who>=<scale>` brings one new person with a body of their own in (`<who>.glb`, `_far`, `_pack`).
Whoever is called like a body in the list in `body_of` in `figure.gd` wears it, whatever the scene says about their coat.

`python3 dev/people.py <folder with the finished .glb>` brings new or changed people in: pictures of 512 pixels, and `people.json` with size, movements and what is held where. The files are read by our own loader (`importer="keep"`). Coats are coloured by the shader, so one body serves many people. If a file is missing, the figure made of simple parts stands there. `dev/gallery.gd` makes a picture of everybody.

### Light bodies: `body_yard/many.gd`
For crowds farther off. Each kind of body is one drawing order (and one for each skin of the red light), however many there are, and nobody has a node, a skeleton or a paint of their own. So they take none of Godot's 4,096 places for `instance uniform` either.
- **What belongs to whom:** `art/people/many.glb` has 23 bodies of 520 triangles, `many.jpg` the clothes of all of them (`many_rime.jpg` for Defilade). Who is in there goes by the name of the full body. `semyon_bound` isn't. A new or changed person needs a light one, too, or they keep the full body everywhere.
- **Movements** are read out of `movements.glb` when a battle is prepared (`warm`, 42 pieces, 0.1 s on a cloud computer) and lie in a picture. The shader takes two bones for each point. So a new gait in `people.json` needs nothing here.
- **The same as the full one:** gait, lean, size, coat, pace and where a stride begins follow `figure.gd`. Whoever changes one of them there changes `_come`, `_clip_now` and `_go_on` here; `dev/tests/many.gd` compares both. The shaders are made out of the text of `person`, `glow`, `glow_keep` and `spot` (`many` in `shaders.gd`), so what is changed in their colours holds here by itself.
- **Use:** once a step `show_one` for each, then `done`. In every picture only `share`. Whoever comes near: make the full figure, `give(id, figure)`. Whoever goes away: `show_one`, then `take(id, figure)`, and let the full one go. Both keep the foot that is in front, but not a blow, a grab or getting up: `can` says when somebody needs the full body.
- **What it costs** (cloud computer, no graphics card): 300 in Ostrel's avenue at night need 72 drawing orders instead of 677 beyond the empty street, and 1.1 million triangles instead of 6.1. The script takes 1.6 ms a step for them, 20 times a second, and 0.004 ms in each picture; the full ones take 4 ms whenever all of them move. Not measured in Defilade yet.
- **In Defilade** `body_defilade/crowd.gd` hands them out (`_is_light`, `_change`): `fig` is null in `_figures` for whoever is light, so ask before using it. The full body goes to the player and whoever they lead, whoever has the pointer on them, holds or is held, falls, gets up or was just struck, to the dead for their first 3 s, and to everybody near the own person. How near depends on the zoom (`LIGHT_FROM` at `WHILE` metres of land), because what counts is the size on the screen. No more than `AT_ONCE` change in a step. `light = false` gives everybody the full one. `dev/tests/near_far.gd` watches the change: same place, same stride, no second fall.
- **The old way beside the new one:** `quick = false` in `body.gd`, `crowd.gd`, `view.gd`, `rings.gd`, `town.gd` and `wire.gd` does it as before, for whoever compares. Both have to give the same.

### The vehicles: `art/vehicles/`, `body_yard/vehicles.gd`
`python3 dev/vehicles.py <folder with the finished .glb>` brings new or changed ones in, packed small. `vehicles.json` says how large each is, where its lamps are, how far its doors open, and which kind in the data shows which model: a `ladder_cart` shows the handcart, a `van` the army van, and so does an `estate` in the army's paint (`#59604a`). A kind without a model, or a file that is missing, gets the car made of simple shapes from `props.gd`. Size and place in the data count, the model is stretched to them.
- **One that stands** (a prop) is one node with one mesh, shared by all that stand the same way. `kit.gd` gets a closed, simpler shape for the edge with it.
- **One that may drive** (`car.gd`) has wheels and doors as nodes of their own. Wheels roll and steer by what it has moved.
- **Snow** lies as a cover on props outside and on cars still where the scene put them. It falls off when one drives. Burnt ones have only a little.
- **`needs`** in the scene's cars shows the model's state `open`, if it has one: the bonnet up, and the empty place of the battery to be seen, until the engine runs. Its nodes `engine` and `lid` get no snow.
- **Colours** of cars go through `coat_of` in `props.gd`: dull, and never red. Yellow is only for the post van.
- `shaders/vehicle.gdshader` treats sight, night and memory like `solid.gdshader`, so change those two together.

### Things that stand about: `art/things_3d/`, `body_yard/things.gd`
**After every new or changed model, run `godot --headless --path . --script dev/pictures.gd`.** It writes `<name>.dxt.gz` beside each model: its picture in the form that graphics cards keep it in. That needs an eighth of the memory and nothing is unpacked while loading (`body_yard/small.gd`). If one is missing or belongs to an older model, the picture inside the model counts, and `dev/tests/pictures.gd` says so. `dev/lean.py` takes the second copy out of what players download.

`python3 dev/things.py <folder with the finished .glb>` brings new or changed models in, packed small. `things.json` says which kind in the data shows which model, and how: `one` is stretched to the size in the data, a `row` puts several side by side (sandbags, wire, shelves), a `pile` stacks them (crates). The front looks away from the nearest wall, a stove to where its light is. A lamp post gets an arm as long as its light hangs beside it. Snow comes from the shader, so that the same crate can stand inside. A kind without an entry, or a file that is missing, is drawn by `props.gd` and `camp.gd` as before. Those draw every thing anyway, so that all later throws of the dice stay the same.

## Playing together: `together/`
The host runs `rules/world.gd` for everybody. A friend's computer runs no rules: it sends wishes and gets `view()` and `news()` of its own person, nothing else. So nobody can look up what their person doesn't know, not even with a changed program.
```
host.setup(lib, name, role)            host.send = func(to, bytes, sure)     host.drop = func(from)
host.joined(from)  host.came(from, bytes)  host.gone(from)                   # `from` is whatever the carrier calls somebody. Never in the middle of a step of the world
host.players() -> Array                # a new match: for world.setup
host.begin(world, scene_id)            # then host.tick(0.05) after every world.tick, and also while no match runs
host.finish()  host.leave()  host.remove(seat)  host.seats  host.all_ready()  signal changed
host.save(shades) -> {"match", "seats", "world"}       host.go_on(saved) -> ""       host.begin_saved(make) -> ""       # docs/TOGETHER.md, "A save"

guest.setup(lib, name, role)           guest.send = func(bytes, sure)        guest.came(bytes)  guest.gone()  guest.hello()
guest.seat(role, ready)  guest.leave()  guest.stage = "" | "room" | "match" | "over"  guest.why  signal changed
guest.seats  guest.players             # who is there now. Both change while a match runs
signal begins(scene, players)          # give guest.ground, if there is one, then call guest.loaded(scene)
guest.tick  guest.wish  guest.view  guest.news  guest.over          # as in rules/world.gd. view() is {} until the first has come
```
- **Who is who:** `docs/TOGETHER.md`. `host.seats` and `guest.seats` hold only who is there, the host first, `{"id", "name", "role", "ready", "fixed"}`. An id is `p1` to `p8`, so never count on `p2` being there, or on the second in a list being `p2`. `fixed`: goes on from a save and stays who they were.
- **Carriers** move packets of bytes and know nothing of them. `sure`: has to arrive, in order. The others may be lost, late or, if a carrier can't do that, sure as well. `together/lan.gd` is the one of the Yard, `together/door.gd` the one inside of Defilade. What a new one has to do: `joined` and `gone`, and `drop` only after what was sent has arrived.
- **What a crowd costs a friend.** `wire.gd` writes only what changed, names that both know as a number, small steps as steps, and somebody new as "like that one, but here". In a made-up town by day, four players, a line of 80 ms there and back: with 400 awake infected 8.4 KB a second at most and 11.9 in the worst second (before: 11.3 and 15.1). Telling the far ones' places less often was tried and left out: they jostle too much to be foretold, so it saved nothing and they walked less evenly.
- **Packets** begin with one letter. To the host: `H` hello (version), `E` enters (the mark for this match, name, role), `S` role and ready, `L` scene loaded, `W` a wish with its number, `A` which view arrived last and where the person looks, `P` still here, `Q` goes. To a friend: `m` which match this is, and it answers with `E`, `h` welcome, `n` no, and why, `r` the room, `b` begin, `v` a view, `e` news, `q` the host has ended it. Inside of Defilade also `N` and `X`, see TOGETHER.md.
- **Views** go out 10 times a second as the difference to the last one that arrived, places in centimetres. Every word in the files of the scene travels as a number, so both sides need the same files: `same.gd` compares a print of rules, data and this folder at the start.
- **A new field in a view or in news** needs nothing if it is plain data. If the screen would break on a wrong kind of value, give it a line in `shape.gd`. A field that has a line there and changes its kind is refused until the line is changed: `dev/tests/together.gd` notices.
- **A new question to `w` in `hero._speed`** needs its answer in `_like_w` in `guest.gd`: a friend's own person is walked by that function without a world. Without it nobody who joined can walk.
- **`view.eyes`** goes with the picture; `eyes_really` is where the host had them, for `memory.gd`. **`tracks`** come 25 prints at a time, and all of them once more after coming back.
- **A new wish** needs its line in `WISHES` in `host.gd`, or the host throws it away. `how` may have spaces, `who` commas, everything else that names something is an id.
- **Everything from another computer is hostile.** `wire.gd` reads it with an end to every size, `shape.gd` says how it has to look, the host lets nobody send more than 12 wishes a second. Whoever sends nonsense again and again is thrown out.
- **What the friend sees** runs 0.15 s behind, evenly between two views. The own person walks at once on `guest.ground`, and what the host says pulls it right. `view.me.really` is where the eyes were that saw `seen`; `rules/memory.gd` uses it.
- **Somebody who goes or comes** does so in the world: `coming.now` between two steps. Nobody waits for them, they aren't in `friends` any more, and the news are `{"kind": "left" | "came", "who"}` and a line of text with their name.
- **The names** that are shown come with the views and with the list of the room, but not inside of Defilade (`nameless`). They are in no save.
- With others the match doesn't stop for a break.

Tests: `together` (packets, room, bytes, smoothness, what two do for each other, going, coming and new ones, "Again", a save, every scene with all its guests, nonsense from both sides), `boxed_friends` (the same through The Scenario Box's door), `lan`, `programs` (two whole programs in one match, without windows), `together_bots` (test players through the whole street over a made-up bad line). `dev/tests/group.gd` and `line.gd` are their tools.
Further for `town`: `"zones": [{"name", "at", "reach", "floor", "words"}]`, parts of a scene with a mood of their own (`floor`: never calmer than that) and words of their own (a pool of `data/people_words.json`). Course, `do`: `{"tell": id or "all", "what": {"walk", "fear", "floor", "calm", "act", "falls", "day", "says"}, "near": [x, z, metres]}`, `{"silence": zone, "seconds"}`, `{"hush": true}` (ends every talk that goes on, such as the radio). Course, `when`: `"fled"`, `"afraid": share`, `"fate": [id, how]`, `"in_car": id or "any"`, `"person_at": [id, [x, z], metres]`. A line of a talk may have a fourth part, the small English under it: `[who, how, text, under]`, in the news as `under`.

A town, crew or refugees that aren't needed any more: `close()`, the last one first. They and the world hold on to each other.

## Night: `rules/light.gd`

Only scenes with `"light": {"night": true}`; everywhere else nothing of this changes anything. Picture and rules read the same list.

- **Scene, `lights`:** `[{"id", "kind": "lamp|window|lantern|fire|candle|flood", "at": [x, z], "high": m, "reach": m, "from": "echo"}]`. `from` is what the light hangs on (a generator, the town's current); all with the same one go out and on together. Without `from` it always burns.
- **What burns now:** `w.light.all(w)` gives the scene's lights, the torches (`look`, `wide` in radians) and the headlights of cars that are driven. `is_lit(w, at)` asks for one place, with walls in the way.
- **State:** `w.s.dark` has the sources that are off, so a save keeps them. In a view it is `dark: ["town"]`, and the news is `{"kind": "lights", "from", "on"}`. A player who comes later reads `dark`.
- **Course:** `do` `{"lights_out": from}`, `{"lights_on": from}`; `when` `{"dark": from}`.
- **What a player sees:** `numbers.json`, `night.far` metres without light, `night.lit` where light falls, `night.torch` in the torch's beam, `torch_wide` degrees wide. Hired men see `night.men` without light.
- **How the infected notice somebody,** times the usual distance: `shows_beam` when a torch shines at them, `shows_torch` seen from the side, `shows_lit` in the light of a lamp, `shows_dark` in the dark.
- **A crank** (`defence.crank`: `at`, `from`, `seconds`, `gives`): gives the light back for `gives` seconds, once it is out. Nobody has to.

**In the picture** (`body_yard/night.gd`, made by `picture.gd` only for such scenes): all light around the camera is drawn from above onto a map, with the shadows of walls, and every surface asks there (`night_light`, `night_shade` in `shaders/sight.gdshaderinc`). Four steps: lit is warm and clear; looked at without light keeps its own colours, dim and cool; remembered and never seen are drawn as by day. So no real lamp of the engine shines in a night scene, or what is only remembered would shine as well: whatever gives light belongs into `lights`. A new surface with `sight_shade` passes `night_shade(c, night_light(p))` as its second colour. `dev/night.gd` takes the pictures, with `day` the same ones to compare.

**In Defilade** (`body_defilade/`): always night, unless the scenario's part says `"night": false`. Lamps, windows, torches and headlights are the same map of light (`lights.gd`). The shadows of the game's sun are halved and given back on leaving.

Echo's evening: the town goes dark as the third wave begins, Echo's own lamps when the car hits the generator. In `echo_home` they are out until the job `generator` is done.

## From one scene into the next: `rules/onward.gd`
`"next"` in a scene names the one that follows (`day_before`, `echo_eve`, `echo_home`, `cooper_street`, `the_van`, `front`), and `w.over.next` hands it on. `keep(w)` before the guests are closed gives plain data: what everybody has on them, their health (70 at least), their purses and whoever comes along. The next scene gets it through `guests.add(w, seed, kept.crew)` and then `bring(w, kept)`; its own `kit` only fills in what somebody lacks. The Yard's last page has "Go on" for it, for the host or whoever plays alone; "Again" repeats the scene with what one came with, and the first page forgets it. A hired man who is down comes along with 20 health if a player is within 30 m, a dead one doesn't. A scene through which hired men come needs a part `"crew": {}`. `dev/tests/onward.gd -- play tell seed=1 level=easy` goes the whole way.

## The twenty, money, and what the dead have on them
- **Twenty in all** (`rules/hiring.gd`, `MOST`), for all players together and without them: hired at a counter, or won on the way with `crew.join(who, player)` and in a course `{"joins": who, "to": player}`. Who they are: `data/hired.json` (`faction`, `skill`, a `price` only for those at a counter), their words `data/recruits_words.json`.
- **The host says who goes with whom,** anywhere and at any time: `{"do": "squad", "how": "open|close|move|even", "target", "to"}`. `even`: numbers differ by one at most, what is left over goes to the host first, each skill of `SPREAD` is shared out for itself, and as few as possible change. Everybody hears of a change (news `handed`). Whoever is more than 20 m from their new player stays where they are until somebody calls them. If a player leaves the match, theirs are the host's.
- **Rubles and dollars** (`rules/purse.gd`): `h.purse`, one for each player. No rule, text or number says what one is worth in the other, and none ever may. Everything goes through `w.money(h, kind, more, why, from)`. `me.money` is `{"rub", "usd", "last"}`, `last` only while `{"do": "purse", "how": "open"}` holds. Pay is the same for all, with the rest for the host; hiring is paid by all alike, and whoever has less gives what they have. Money that lies somewhere is a thing, `rub` or `usd`.
- **Loyalty** (`rules/loyalty.gd`, numbers in `data/loyalty.json`): 0 to 100 for each, with the last reasons. `crew.loyalty.felt(what, by, about, who)` for something that happened, `who` being those who saw it. Nobody leaves without having said so, only among people of their own, and never in a fight. They stand there afterwards and can be won again.
- **Bodies** (`rules/loot.gd`, chances in `data/loot.json`) open like the boot of a car, `{"do": "use", "target", "how": "boot"}`. What is in there hangs on the match and the body, so it is the same for everybody and after loading. `me.boot.body`, and `me.boot.watched`: names of those who see it and mind. A guest answers `who_minds(h, what, at)` and `saw(h, what, at)`.
- **Somebody who trades** (`rules/trade.gd`): `"traders": {who: which}` in a scene, with goods and prices in `data/traders.json`. A price names a kind of money, and what it doesn't name isn't taken: `"line"` is what they say about the other kind. `lot` is how many go for one price, `most` how many they have, `back` the seconds until one more is there. They have a purse of their own, so they can run out of money. All players see the same goods. What is on the counter belongs to the player who put it there, and the first "Deal" gets the last one.
- **Trading between players:** `{"do": "trade", "how": "open", "target": player}` within a few metres, the other one gets an offer (`trade.<player>` for `choose`). Each lays out things and money, both see all of it, and it changes hands in one step once both said yes. Any change takes both back. What is in the hand isn't part of it, only what lies in bag, backpack and pouches. Guns keep their rounds.
- `{"do": "trade", "how": "open|close|give|want|pay|money|deal|yes|no", "target", "n", "to"}`. `n` is how many lots lie there, not how many more. In `money` the kind stands in `target` and the sum in `to`. `me.trade` is there while it goes on: `with`, `name`, `friend`, `mine`, `why` (why not, in words, or ""), at a merchant `goods`, `takes`, `pay`, `cost`, `worth`, `due`, `line`, and with a friend `rub`, `usd`, `yes`, `theirs`.
- **How a camp receives a group** (`rules/camps.gd`, `data/camps.json`): `"camps": {id: {"at", "men", "lines": {open, wary, others, on_edge, warning: [what, what it means]}}}` in the part `crew` of a scene. A camp counts the people it can SEE with one player: only its own kind or townspeople is `open`, fewer than half of the other army `wary`, half or more `on_edge`. Townspeople count weapons instead: more than four wary, ten or more shut. No dice, so the same group always gets the same answer. Each player's group is judged by itself.
- A step better: somebody who speaks their language stands still within 26 m for a moment (a player or a Western soldier at a Western camp, everybody else elsewhere), a white cloth is up, or that army was helped (`{"camp_helped": army}` in a course, infected ones shot before their eyes). After `camps.struck(man, player)` it never goes back to open for that player. A camp on edge warns once and fires only at whoever comes closer. Townspeople never fire.
- **Real soldiers in a camp:** `men` of a camp may name men of the part `soldiers` instead of `folk` (give them `"task": "defend"`). On edge they raise their weapons in earnest, and lower them once the group has gone. Whoever comes closer after the warning makes them all enemies, of every player and for good, also after a save. They never fire before that, and an infected one comes first. Tried in our tests with our own simple shooting, not in Defilade.
- `me.camps`: the two nearest within 120 m, with `is` ("" until they have seen somebody), `why`, and `would`: what everybody near the player would get, so that it can be known beforehand. News `camp` and `camp_heard`. `when`: `{"camp": [id, "open"]}`. A field with three camps to try it: `dev/make_try_camps.py`. By night they see 16 m, or whoever stands in light. Tests: `dev/tests/camps.gd`.
- **Mood and quarrels** (`rules/morale.gd`, `data/morale.json`, `data/quarrels.json`): `me.mood` is how all people of one player are, one word (`good`, `tired`, `on_edge`, `blows`) and why. Loyalty is what one person thinks of the player, this is something else. On edge or worse, a Western and a Russian one who have nothing else to do may go for each other: real dice once in five quiet minutes, never with an infected one near, in a car, or while a camp takes aim. First words, always about something that has happened, then fists: never a weapon, never more than a third of somebody's health, nobody goes down.
- `me.quarrel` `{who, names, step: "words" or "fists", at}` for every player within 45 m. A right click on the two goes there and does `use` with `part`; `help` or `go` for one of the other people sends them. Whoever is in it hears no order (`taken(man)`). News `mood` and `quarrel`. A stove for 40 s is sleep, a tin opened beside one's people is a meal for all of them. For a scene: `{"quarrel": [Western one, Russian one], "about": what has happened}` and `{"mood": 0 to 100}`. The body gets the movements `blow`, `hit` and `struggle`. Pictures: `dev/quarrel.gd`. Tests: `dev/tests/morale.gd`.
- **What each of them carries** (`rules/gear.gd`, `gear` in `data/hired.json`, state in `w.s.crew.gear`): a gun with its rounds, a plate carrier with two plates and pouches, a backpack, four pockets, by the rules of a player's things and in the same shapes. Rounds and plates are used up for real. `hired.m[man].rounds` only repeats how many there are. With another gun in hand somebody is good for what that gun can do. Scenes can lay out `rifle_rounds`, `belt` (machine guns) and `plate` for them.
- By themselves they load, put in a plate and a dressing once it is quiet, and take another gun they carry when theirs is empty. `me.men` and `me.squad` say what is lacking: `needs` is `gun`, `empty`, `low`, `plate` or "".
- Their things open as `me.boot` with a part `kit`: places 0 gun, 1 carrier, 2 and 3 plates, 4 backpack, then pockets, backpack, pouches. `{"do": "boot", "how": "open", "target": man}` calls somebody over from up to 45 m; only who leads them may. `n`, `into` as in a car's boot, `"how": "use"` has them use it, `"how": "mine"` changes the gun in the player's hand, the carrier or the backpack for theirs, with all that is in it. `{"do": "squad", "how": "share"}` shares out ammunition, plates and dressings within 30 m, not in a fight. `{"do": "use", "target": thing, "who"}` sends the nearest who can use it to a thing that lies there.
- What a dead one had lies on them: first `farewell` ("Close the eyes"), then `boot`. Taking without it costs trust and mood with those who see it, once. Tests: `dev/tests/gear.gd`. Nobody has played it, and it never ran in Defilade.
- A new kind of wish has to stand in `WISHES` in `together/host.gd`, too, or it works for the host only.
- On the screen: `purse.gd` (upper right corner), `squad.gd` (`U`) and `trade.gd` (a right click on a friend's plate asks them). Tried by tests only: `dev/tests/recruits.gd`, `trade.gd`, and `_trading` in `together.gd` over a made-up line.

### What nobody may miss: `rules/important.gd`
`data/important.json` lists it once: `each` for everybody, `store` once for the group, `store_each` once for each player. A scene with `"important": true` sees to it. Whoever comes without having played the beginning, also hours later, wears and carries all of `each`. Whoever played it keeps what they have, and what they lack lies in the store, with a line that says so. Compared by kind: any gun is a pistol, any backpack a satchel, a crowbar is as good as a spade. `h.outfitted` and `w.s.stocked` remember it, so nothing comes twice. So the beginning is left out by beginning with the scene after it.

**The store** is a spot with `"store": true` and `"boot"` places (up to 54), opened and used like the boot of a car. It goes along in `kept.store`; a scene without one only hands it on (`w.s.stored`). One opens it with `lib.of("rules/important").store_of(w)`. `dev/tests/important.gd` tries all this, and `first_night.gd` whether map 1 has everything on the list.

## The crew: safehouse, hired men, posts
`rules/crew.gd` joins jobs, rubles, hiring, orders, triage, soldiers who stand around, posts with stances and thin ice, for a scene with a part `crew`:
```
var crew = lib.of("rules/crew").new()
crew.setup(w, kept = {})                       # after w.setup. kept: what crew.keep() of the scene before gave (who comes along with whom, and what they think and carry)
"crew": {
  "sight": "owner" | "all",                    # who gets the eyes of hired men
  "points": {name: [x, z]}, "jobs": "jobs_echo",                  # data/<jobs>.json
  "folk": {id: {"at", "side": "west|ru", "facing", "look", "talks": false}},      # soldiers. They shoot at the infected near them
  "posts": {id: {...}}, "ice": [x, z, wide, deep], "deck": [...] }                # as in data/scenes/front.json
```
- **At hand:** target `crew`, with the verbs that fit (`how` is a key such as `take soup`, `counter`, `post raise`). A man who is down: his id, verb `triage`, needs a `triage_kit`.
  Verbs with `only_click` (put down, give a job up) are only on the button, never on a key, so that nobody does it by the usual press.
- **Kept by itself:** pay and a hired man are kept like at a stove as soon as nobody is in trouble (`_is_calm`).
- **Leaving Echo** is an offer at the south gate (`leave`), because jobs lead through it, too.
- **Wishes:** `{"do": "counter", "how": "pick|drop|give|buy|close", "target": man, "to": player}`; only the host picks and buys.
- **Several units, one wish:** every order takes `who`, the ids of the chosen ones with commas between: `{"do": "go", "at", "run", "who": "p1,timur,yegor"}`. Without `who`, or with one's own id alone, it is for one's own person as ever. Ids that aren't one's own are left out without a word. Their order counts: the first one gets the place that was clicked, the others places beside and behind, and nobody has to cross over.

| `do` | Hired men |
|---|---|
| `go` `at` `run` | Each to his place, and he stays there. |
| `follow` (only with `who`) | Behind one's own person again. A right click on that person, too: `{"do": "follow", "who"}`. |
| `attack` `target` | Goes near enough, shoots until it falls, or strikes it if he was told not to shoot. |
| `attack` `at` | Goes there and fights whatever comes in sight on the way. |
| `hold` | Stops where he is. |
| `look` `at` | Looks there from where he stands, until he gets another order. This is the order Look, sent once. What the pointer sends all the time goes without `who`, only while one's own person is chosen; when they are chosen no more, send `{"do": "look"}` once without `at`, and they look where they go. |
| `help` `target` | The nearest one gets a player up. For a hired man who is down it takes one's own person and a triage kit. |
| `use` `target` (a car), `how: "ride"` | Only for one's own person. Hired men who follow get in by themselves when their player sits in a car that stands, as long as there are seats, and get out with them. Any order that sends one somewhere takes him out, if the car stands. |
| `fire`, `hold_fire` (only with `who`) | May shoot, or not. |

  The answer is "" if anybody can do it. Whoever is more than 40 m away doesn't hear it: news `not_heard`. Choosing, the box and the camera belong to the window, the rules know nothing of them.
- **`me`:** `men` [{id, name, does, fire, health, is, trust, ...}], `squad` (while the list is open), `hands` (what one carries), `counter` (null: not there; `host` in it is who may hire), `cloth`. `boot.kind` is the kind of car, for its name and picture.
- **`eyes(player)`:** [{at, facing, ...}] of the men whose eyes this player gets.
- **`me.signs`:** [[place, words, whether it is next]], what is shown over places: who has work, men for hire, and a spot of the scene with `"sign": "words"` until this player has what lies there. `body_yard/crew_screen.gd` draws them, and with them what somebody carries in both hands and the counter. The hired men themselves are tabs on the card (`screen/own.gd`).
- **Levels:** `"levels": {"easy": {...}}` in the part `crew`, and in the part `defence` with `rounds`, change numbers of the scene. What holds everywhere is in `w.lv`.
- **Course, `when`:** `"job": id`, `"hired": n`, `"post": [post, "may_pass|truce|post_fell|warning_shot|called_out"]`, `"peace": true`. **`do`:** `{"happened": event}`, `{"give": thing, "near": [x, z, metres]}`, `{"send": n, "each_more", "from": [[x, z]], "to", "within": seconds}` for infected who come.
- **News:** kinds `hands`, `money`, `handed` {who, name, to: "" if they stay behind, from}, `trust` {who, band}, `job`, `nod`, `called`, `no`. What hired men say is a `say` with `under`, and with `answers`: he says the English himself, so it gets a box of its own. Without it the English is a translation in the same box.
- **A click on a place means the work there** (`rules/errand.gd`, for crew and defence): both hand it their places as `[x, z]` or `[[x, z], metres around it that count]`. A `go` near one is remembered, and once the player has come there, the work begins by itself.
- **Posts** with `"asks": true` halt whoever they call out to. `Answer him` begins the talk (`listens`, and `listens_no_more` if one comes closer). Nobody shoots at a player who holds up the white cloth. What they want is said to those they see, as news `no`.
- **Jobs:** `"no_jobs": [ids]` in the scene leaves some out. `job_steps`, `job_holds` and `job_spots` in the words say what to do now, with what one carries, and which part is meant.
- `crew.listener`: a Callable(what, more) that hears all of it, for tests.

`rules/refugees.gd` (`setup(w, town)`, scene part `refugees`, see its top) brings people to a gate. Course, `when`: `"refugees": ["in|round|lost", n]`.

Scenes: `dev/make_day.py`, `dev/make_echo.py` and `dev/make_front.py` write `day_before`, `echo_home`, `echo_eve` and `front`. Change them there. `scene_with_all` in `dev/tests/kit.gd` sets up a scene with everything it asks for.

### Map 1 in one scene: `first_night`
`dev/make_first_night.py` takes what `make_day.py` and `make_echo.py` make, puts it on one land of 990 by 970 m, and adds the road between them (1,360 m from the barrier of OP North to the first corner of Ostrel) with what happens on it. It writes the scene, its words, and the scenario for Defilade. Change the old two scenes in their own files: `first_night` follows when it is written anew.
- **Places.** The table `PLACES` has each place's origin on the map, its turn (0, 90, 180 or 270 degrees, because everything that blocks is square to the map) and its outline. All in it is measured from that origin. Somebody may move the places in The Scenario Box's editor: `--moved` then reads `at` from the scenario, brings houses, people, things and events after it, leads the roads there, and keeps woods, water and everything else that was drawn. Roads are always made anew. Leave the place `middle` where it is. The Yard's trees along the road come from the table `WOODS`, not from woods drawn in the editor.
- The scene says where its places are: `"parts": {id: {"name", "at", "turn", "rect"}}`.
- A `sign` at a spot and the word at the boxes of a held place show only within 90 m, or the first minute at OP North would point to Echo.
- `"land": true` on a piece of ground or a prop: on the map of the game it is there by itself, because the scenario draws it.
- What a scene may say since then: `their_boot` [{thing, count}] lies in the players' own car. `town.walks`: nobody in town chooses a place, a home or a way out further away than so many metres. `refugees.since` (an entry of the course from which their groups count) and `refugees.near` [x, z, metres] (only townspeople from there come).
- Course, `when`: `before` an entry (that one hasn't come yet), `rides` [person, true or false]. Course, `do`: `offer_gone` offer, `joins` {id, car}, `gets_out` {id, to, day}, `drives` {kind, from, to, flash}, `no_more_cars`.
- `dev/tests/first_night.gd` plays all of it, alone and with four. `dev/scenes.gd -- <folder> n1_road n1_gate ...` takes pictures.

**What to know about a scene of this size** (one computer with four cores, others at work on it): setting up the ground takes 0.4 s and 310 MB. A tick of rules and ground is 2 to 3 ms on average alone and 3.5 to 5 with four, but a way of 400 m costs about 20 ms and one of a kilometre 190 ms, both in one tick. The longest tick was 124 ms, when the last wave plans around Echo's shut wire. The paper map of the screen has 250,000 cells for the whole land, about 2 m each. In Defilade what was seen is kept with 4 points a metre, on a picture of about 4,000 by 3,900.

## A place that is held

`rules/defence.gd` (`setup(w, town, crew)`, scene part `defence`, see its top), after town, crew and refugees: sides with something in front of them, soldiers with so many rounds, ammunition boxes that somebody carries, a horn that calls more, a medic who is bitten and hides it, a car that goes through the wire, and those who come running.
- **Doors** may have `"hides": false` (wire: one sees and shoots through it, shut or not), `"strength"` (seconds of beating, at most four beat at once) and `"swings": [seconds to open, to shut]`. Kind `wire` is a door that nobody opens by hand, only the infected break it.
- **What a player does there** comes like a thing within reach: `at_hand` with target `defence` and the verbs `box`, `leave <side>`, `rounds <side>`, `horn`, `tell`. Whoever carries a box has `"hands": "rounds"` in the view and doesn't run.
- **The gate:** while they come (`press`), a `go` within 1.6 m of an open side gate shuts it, and a far click on a shut one only leads there. The view's `me.post` has `horn` while it sounds, `flee` and `run`: places of people from the town and of soldiers who come running, only those in sight.
- `{"come": [{"id", "at", "to"}]}`: with `"to": "player"` it goes for whoever is nearest just then.
- **Course:** `do` and `when` are listed above the functions `do` and `when` in the file. `{"keep": true}` lets everybody begin again here after they all fell.
- `dev/tests/waves.gd` plays Echo's evening with test players. `-- runner 1 2` (habit, players, seed) tells what happened when; the habits are in `dev/tests/holder.gd`.

## The van

Scene `the_van` (`dev/make_van.py`), after town: `rules/tied.gd` (`setup(w)`, scene part `tied`, see its top).
- **Whoever is tied** looks at the only lamp of a house. The course's `{"lamp_out": true}` puts it out. From then on he calls, each call wakes whoever hears it and gives the Tide one more, until a blow ends it or somebody leaves him a torch (verb `leave_torch`). `when`: `{"tied": "calls" | "torch" | "ended"}`. The view's `me.lamps_out` names the house, for the picture.
- **A car that lacks something:** `"needs": "battery"` (a thing) and `"cold": 20` (seconds to start, heard again and again) in `cars`. Beside it, the verb `fit` puts the thing in. `when`: `{"fitted": car}`, `{"runs": car}`. A player's car with some way on it breaks a shut gate.
- **Backpacks:** a thing with `"pack": 3` in `things.json` is one with so many places (`rules/pack.gd`). It is worn, never carried in a pocket: `h.pack`. A friend's shows as `look.pack`. On the ground it keeps what is in it (`holds`) and whose it is (`mine` for that player only). In the Yard `art/people/packs.json` says where it hangs on whom; `python3 dev/packs.py <folder>` brings new ones in. More than half full it costs what `laden` and `laden_loud` say in `numbers.json`.
- **Heavy things:** `"places": 2` in `things.json`. The bag shows the thing twice, the second time with a count of 0. Whoever carries the battery walks at `walk.heavy`.
- **The Liar** (`rules/liar.gd`, kind `liar` in `infected.json`): the view shows him as a dead `stander` with the movement `fall` until he crawls beside somebody. `"dead": true` puts real dead ones into a scene. They can be struck once, to be sure, so whoever may be one or not has `"doubt": true` in `seen`, and the screen allows an attack on them.
- `"kit": [things]` in a scene is what everybody has at the beginning.
- `dev/tests/van.gd` plays it, `-- strikes 1 2` (habit, players, seed) tells what happened when. The habits are in `dev/tests/driver.gd`.

## Saving in the middle
`docs/SAVING.md` has all of it, also what a body and a guest have to do for it.

## In a battle of Defilade: `body_defilade/`
State of 29 December 2026: `README.md` says what ran in the real game. What came after that hasn't yet, only in a made-up stand-in. With friends only in the stand-in, too (TOGETHER.md, "Inside of Defilade").

`main.gd` waits for The Scenario Box. A scenario that has the part below gets a stage over its battle, on every way out it goes again and gives back what it borrowed. With `"saved_as": "notes"` beside it, the Box can save in the middle and go on.
```
"with_mods": {"dead_ground": {"scene": "try_yard",          # data/scenes/<it>.json
                "at": "yard",                 # a place of the scenario: where the scene's 0, 0 lies on the map
                "heroes": {"<seat>": "<group>"},      # the first soldier of that group
                "infected": "<group>",        # enough soldiers for all of them, and a few spare for a new beginning
                "role": "driver", "seed": 1,  # alone. With friends: "roles": {"<seat>": "<role>"}
                "level": "normal",            # easy, normal or hard. Without it, easy
                "tells": "dead_ground_done"}  # a switch of the scenario, set when the scene is over
```
A switch `dead_ground_runs`, if there is one, is set once the stage stands. The scenario needs `"wiped_out": "goes_on"` and `"ends_by": "events"`.

- `box.gd` is the only file that reaches into The Scenario Box, `names.gd` lists every name of the game that is called. A new call goes in there first. Without one of `MUST` nothing starts, without one of `PARTS` only that part stays off (`names.can`).
- `stage.gd` joins the parts, as `body_yard/yard.gd` does. `body.gd` is the body, `man.gd` one soldier under our rules, with `hero.gd` or `infected.gd` for what is different. `view.gd` has camera, marks and what the pointer is at, `sight.gd` the remembered picture, `ghosts.gd` whoever was seen last. `match.gd` makes the world for a scene and takes it down.
- **On a friend's computer** `body.far` is true: `match.far_land` and `match.join` make a body without rules, `far_man.gd` stands in for `man.gd`, and `body.hear(view)` tells it what the view says. So what is only looks goes into `dress`, `keep_dressed` and `undress` of `hero.gd` and `infected.gd`, which run everywhere; whatever moves, hurts or arms somebody goes into the others, which run on the host only.
- `scene_from_map.gd` adds the houses and shut doors that stand on the map inside the scene's `size`, as `map_<n>` and `map_door_<n>`. Walls and windows needn't be written down: sight and rounds ask the game.
- Somebody deleted: ask `man.body_of()`, never keep a soldier. The order is `is_instance_valid` first, then everything else.
- Scripts are compiled one by one from text. So a script can't `extends` another one of ours, and what an art or shader file is needed for is read as text from `lib.folder`.
- `dev/tests/battle.gd` tries what works without the game.

**Two ways in.** A Box with companions gets `together/box_link.gd` (`"with_mods"`, see SAVING.md): `match.land(scene, data)` adds what stands on the map or says why not, `match.make(scene, players, seed, level)` gives the world or says why not, and the link steps it. A save of ours goes on that way. An older Box is read by `box.gd`, and `stage.begin` uses the same two functions. The part in the scenario is the same for both. Scenes with townspeople, crews and cars need `"models": true` in the part, and are refused in a sentence without it.

**Our own people and cars** (`"models": true` in the part). Infected, townspeople and cars then have no soldier of the game.
- `walker.gd` is where one of them is and goes, by the game's own ways. A car drives by `body_yard/wheels.gd`. `crowd.gd` shows them from the view alone, with `figure.gd` and `car.gd` of the Yard, so it is the same on every computer. `body_yard/shaders.gd` puts `bare.gdshaderinc` into their paint: the game's sun lights them, and sight and night are laid over afterwards. A picture with more than `far_from` metres of land uses the bodies with few triangles (`*_far.glb`).
- `parked.gd` bends ways around cars that have stood for a second. As in the Yard, cars stop feet only, not sight or shots. `dev/tests/parked.gd` tries it.
- Whoever sits in a car (`body.seat`) isn't shown. A hero's soldier stays in the game, at the car's place.
- Players are drawn by our models, too, in winter clothes (`<role>_civil`, `"wears": "civil"` in the look). The soldier goes below them unseen: the game moves him, and its shots find him.
- `lights.gd` has lamps, fires, torches and headlights: the map of light of `body_yard/night.gd`, with shadows from the game's walls.

**Our own houses** (`"homes": true` in the part, only with `"models": true`). The scene's houses, walls and things stand in the battle as in the Yard, on level ground: `match.gd` calls `body.build(scene)`.
- `homes.gd` puts what is in the way into the game's own list of solid things (`solids`, without the game, for tests), so feet, eyes and shots of everybody ask one place. The picture is `body_yard/town.gd` with `in_game`: no sky and no ground of its own beyond the scene, and `shift` says where it lies on the map. Roofs open for whoever the player follows.
- Ways, `clear` and `nearest` come from the Yard's own `ground.gd` then (`plan` in `body.gd`), because all that stands there is ours and the game looks only some 250 m around for a way. The soldier gets the corners one by one.
- `homes.missing` counts parts that found no place, `homes.took` the seconds it took.
- `dev/make_cooper_street.py` makes the scenario *Cooper Street* with its land. Run it again after a change to the scene's size.

**The remembered picture.** Looks like the Yard's, with its own tones and edges (`body_yard/shaders/sight.gdshaderinc` is put into both paints as text).
- `sight.gd` casts 480 rays for each pair of eyes, 80 in one step, looks closer where two of them hit different things, and lets one round go over into the next. It paints what was ever seen on a map that is never wiped. `shade.gdshader` lies over the finished picture: live is left alone, seen before gets the cool tone, never seen is dark. It is drawn before smoke, glass and marks, so those stay bright.
- `ghosts.gd` leaves a copy where somebody was last in sight, in the pose they had, painted by `copy.gdshader`. Doors that opened out of sight are drawn shut until the view says otherwise (`body.show_doors`).
- `sight.has(place)` tells the signs what is in sight. The rules decide by themselves who is seen, never this.
- `xvfb-run -a godot --path . --resolution 1280x720 --script dev/remembered.gd -- <folder> [night] [crowd]` makes pictures of the same moments beside the Yard's, without the game. `crowd` measures it with 60 people.

**The hand** is `screen/hand.gd`, wired in `stage.gd` as in `body_yard/yard.gd`; change both together. `view.gd` gives `pick` as the Yard's picture does, and borrows rings, marks, way and pointer from there. `low` in `marks.gd` and `way.gd` is the height of the ground, which is 0 only in the Yard. `pointer.drawings` has to be filled first, because nothing of ours is at `res://` in the game.

### What a scene in Defilade needs
What `first_night` needed that the street didn't, and what it still lacks.
- **The land comes from the scenario.** `map.country` draws roads with their bends, woods, water and starts, `map.across` the size. In a battle `scene_from_map.gd` therefore leaves out every piece of ground and every prop with `"land": true`. What the scene draws and what the scenario draws have to come from one table, or cars drive beside the road.
- **Only the places are cleared.** `homes.gd` takes the map's trees away inside the `rect` of each of the scene's `parts`. Without `parts` it is the whole `size`, as in the street.
- **The place that `at` names lies at 0, 0** (`middle`), so that the scene's metres are the map's.
- **Water stops nobody of ours.** Our own ways come from the scene (`plan` in `body.gd`), which knows no water: in the Yard the lake is ice. Nothing leads there, but whoever sends somebody across it in Defilade walks on water. The same goes for the map's trees and hills: houses and ways count on level ground.
- **Cars and people who leave** go at the end of the scene's own roads, which the scenario draws on to the edge of the map. They vanish there, 340 m from the edge.
- **The defence.** Echo's men still fire by the rules: `_guard` in `rules/crew.gd` looks for the nearest infected in reach, asks `may_fire` (rounds and "hold your fire", `rules/defence.gd`), rolls whether it hits, and calls `world.hit`. To let Defilade's own soldiers do that, set `crew.guards_shoot` to false. Whoever does it then asks `crew.may_fire.call(man, infected)` before each round, which also counts it, and answers a hit with `crew.world.hit(infected, harm, man)`. The men are `crew.world.men`, who stands at which side is in the scene's `defence.sides`, and noise for the infected goes through `crew.world.noise`. Nothing of that is built.
- **Not there yet:** the scene as a whole was only played in the made-up game, which can't draw land. So the road, the woods and the lake with everything on them wait for the real one.

### Faces
Every portrait lies in `art/faces` (300 x 360), its worn photo in `art/photos`, and where head and eye are in `art/faces/where.json`. A whole new set, in another style for example, goes in with one command: `python3 dev/faces.py <folder with <who>.png> --page look.jpg`. It makes the photos, moves the marks with the heads and says who still has an old face. Black eyes are worked out while playing. Then run `dev/tests/screen.gd`.

### Beside a road
`wayside` in `dev/posts.py` strews shrubs, dead grass, snow fences, felled trunks and kilometre posts along an open road, and `road(..., heaps="snow_ridge")` gives heaps with ends of their own. Kinds in `WAYSIDE` (`body_yard/town.gd`) are drawn together, one node for each shape in a square of 90 m, because Defilade has room for only 4,096 things with values of their own. So nobody can choose or bump into one, and it isn't in `props`. What should be in the way (`snow_fence`, `felled_trunk`) isn't in that list.
