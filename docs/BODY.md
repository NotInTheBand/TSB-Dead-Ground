# How the parts talk to each other

**Rules** decide what is true. A **body** is the place where it happens: the Yard, or a battle in Defilade. The **screen** shows one player's view and sends wishes. All three only meet through what is written here, so each can be tried alone. Whoever needs something new adds it here first.

Places are `Vector2(x, z)` in metres, x to the east, z to the south. Angles are radians, `Vector2.from_angle(a)` is the direction. Ids are Strings. Everything in a view, a wish or an event is plain data that JSON can hold (places as `[x, z]`), because it may travel to another computer.

Scripts have no `class_name` and no `preload`. `lib.gd` hands them out.

## Tests
`godot --headless --path . --script dev/tests/<name>.gd`, each ends with `all N ok`. `ground` the place, `pointer` what the pointer is at and how generous that is, `rules` one try for each rule, `leak` that nobody's view holds what they can't know, `rough` wishes without sense, `speed` how long a tick takes, `whole` that a loaded match goes on exactly like the one that was saved, `duels` a table of what fights cost, `bots` test players who see only a view and go through Bondarnaya Street (`-- players=1 habit=careful seeds=8 tell`). Run `duels` and `bots` after changing a number in `data/`.

`godot --headless --path . --script dev/tests/<name>.gd`, each ends with `all N ok`. `ground` the place, `rules` one try for each rule, `leak` that nobody's view holds what they can't know, `rough` wishes without sense, `speed` how long a tick takes, `whole` that a loaded match goes on exactly like the one that was saved, `duels` a table of what fights cost, `bots` test players who see only a view and go through Bondarnaya Street (`-- players=1 habit=careful seeds=8 tell`). `newcomer` somebody who plays for the first time (`-- level=easy,normal seeds=24 scene=cooper_street from=1 programs=2 day tell`): knows no place, reacts after 1.5 s, forgets F for 3 s, clicks beside one time in three. On Easy 23 of 24 have to get through. Run `duels`, `bots` and `newcomer` after changing a number in `data/`. `curious` follows the signs of the safehouse and does every job (`-- all tell seeds=2`). The newcomer finds no way round long walls and knows nothing about cars, so it says nothing about The van.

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

`body_yard/ground.gd` answers this from the scene's data alone, without a picture, so tests and test players need no window.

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

### What the pieces of a scene mean exactly
- **Walls already have their gaps.** Where a window or a door is, no wall is written, so nobody has to cut anything out. A window in a gap shuts it for walking only. A window with `"shut": true` (all upstairs ones, and those of houses nobody enters) is only painted on a whole wall. `"lamp": true` has light behind it.
- A prop's `at` is its middle, `size` is along x and z before it is turned, `turn` as in `Vector2.rotated`. `blocks`: `walk`, `both` (hides and stops rounds, too), `none`. Further words for the picture: `state` (whole, damaged, burnt), `light` (gives warm light and lets people see 14 m in that house), `hangs`, `number`.
- `look` of an infected is for the picture: `clothes`, `sheet`, `sits`, `blanket`, `tin`, `name`.
- Spots may have `loud` (metres), `for_each` (one portion for each player), `for_each_two`, `choose: n` (each player picks n of what is there, by `choice`), `more_from` + `more` (further things from so many players on), `after` (only there once this flag is set), `reads` (a key of `looked_at` in the words).
- Doors may have a `label`, and `stays`: a sentence why this one never opens in this scene (the gate behind you). `bar: true`: can be barred from inside the house. A `wedged` one has a chair under its handle, which has to be taken away.
- A place with `steps` makes every step in it at least so loud (broken glass). A place with a `name` is what `view.place` says.
- `tide`: see the top of `rules/tide.gd`. With a budget of 0 nobody comes.
- `course`, besides what stands above: any `do` may have `players` (left out if there are fewer). `talk` may have `at` and `hear` (metres): then only those near hear it, and it waits while nobody does. `noise` may have `loud`. `{"tide": n}` gives the tide more. Answers of a `choice` are `{"text", "do", "if": flag}`, with `seconds` until the last one counts by itself.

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
Other rules (people, traffic) join through `w.guests.append(part)`. All are optional: `tick(w, dt)` each tick; `ids() -> Array` who can be seen, and `shown(w, id) -> Dictionary` their entry in `seen`; `prey(w) -> [{"id", "at"}]` whom the infected may go for, and `caught(w, id, by)`; `hear(w, what, at, loud, by)` every noise; `eyes(player) -> Array` further eyes for a player, see "Eyes". They make noises with `w.noise.make(w, what, at, loud, by)` and new infected with `w.infected.add(w, {...})`. They keep nothing in `w.s` that isn't plain data, and what is there comes back when a stretch begins again.

## Wishes
| `do` | with | |
| --- | --- | --- |
| `go` | `at`, `run` | |
| `look` | `at` | where the pointer is, sent at most 10 times a second |
| `attack` | `target` or `at` | walks into reach first |
| `hold` | | drops everything |
| `stance` | `to`: walk, creep | |
| `use` | `target` (spot, door, thing on the ground), `how` (a verb from `at_hand`) | walks there first |
| `pocket` | `n` 0 to 5, `target` or `at` if it needs one | |
| `drop` | `n` | |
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
          "doing": null | {"what", "label", "share": 0..1, "target"},
          "sight": {"wide": radians, "far", "near"} },
  "friends": [{"id", "name", "role", "health", "state", "left", "seen": bool, "heard": null | {"at", "off": metres, "age"}}],
  "seen": { id: {"kind", "look", "at", "facing", "act", "since", "state"} },       # in sight now, friends too
  "spots": { id: {"kind", "at", "label", "searched"} },                             # seen at least once
  "things": { id: {"thing", "count", "at"} },                                      # lying about, in sight or remembered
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

- **For the hand:** `show_chosen(ids, follows)`: the first of them fills the card, none leaves only a thin strip, and four corners stand round whom the camera follows. `own_pressed(id, twice, more)` is a click on a face, a tab, the strip or a mark at the edge: `twice` follows, `more` is Shift. `own.blink()` when an order was wanted and nobody is chosen. `top` is the card's upper edge and stays the same while nobody is chosen, so that the picture doesn't jump.
- **Hints and orders:** `hints.gd` has at most four things that can be done now, each key always in its place. All twelve orders are behind `K` and a button: `fold_orders(yes)`, `folded(yes)`. For hired men alone the hints are their four orders, and `V` is whether they shoot. `Q` and `E` aren't the screen's: Move is `M`, Take is `C`, light is always `L`.
- **At the edge of the window:** call `edge.frame(camera, low, offset, way)` in each picture, after `way.frame`. It marks the goal there and the one of one's own who is down or held outside of the picture. `talk.under_goal()` says where the middle of the top is free below the line with the goal, and `talk.below` is where something else there ends.
- **New things:** the first time in a match that a thing is in a pocket, `fresh_thing.gd` says what it is for (`hint` in `data/things.json`). So each thing needs one.
- `map.show_camera(corners)` draws what the picture shows; north stays up, the thick side is the one on top of the window.

## The hand: `screen/hand.gd`

Who is chosen, whom the camera follows and who gets an order. It is the same file for every body and knows no scene, camera or mouse. Its header has the functions, `dev/tests/hand.gd` tries every rule.

- **Camera:** it follows one's own person from the start and after a stove has brought them back. Only the player ends that (`freed`: WASD, arrows, the edge of the window, a click on the small map), and only the player brings it back (`double`: a double left click on one of one's own, their tab or the face; `back`: Space). No order, no grab and no wound does either. A body moves its camera only by `follows`.
- **Choosing:** a left click chooses one, a box several, Shift adds or takes out, empty ground lets go. It never moves the camera. Whom one follows and whom one orders are two things.
- **Orders:** every wish goes through `order(wish)`, which adds `who` where it is needed. `{}` means that nobody is chosen: let the rings of one's own people blink and say so. Struggling, pockets, quiet and talk need no choice.
- **The gaze** follows the pointer only while `looks()` is true. After that send `{"do": "look"}` once without `at`.
- **In the Yard:** `yard.gd` has mouse and keys, `rings.gd` the rings, `picture.gd` the camera (`follows`, `spot`, `yaw`, `go_to(at)`). `yaw` is how far it is turned to the left; `from_screen(way)` makes a way in the window one on the ground. Nothing may assume that north is up: ask the camera (`unproject_position`), or `from_screen`. Houses open by the way to the camera (`open_for` in `town.gd`). `dev/tests/choose.gd` tries all this without a window, `dev/press.gd` with a real mouse and keys.
- **The level** (`easy`, `normal`, `hard`) goes to `world.setup` as the last argument if it takes one, and in a match as the wish `{"do": "level", "to": ...}`, which only the host's page offers.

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
- **Sounds:** every moment that wants one goes through `body_yard/sounds.gd`, which does nothing yet.

### The people: `art/people/`, `body_yard/people.gd`
- **Soldiers:** `look.clothes` `soldier` is the West, `soldier_east` the Russians, both also as infected. A living one holds a rifle with both hands unless `look.weapon` says something else (`machinegun`, `hands`).
`python3 dev/people.py <folder with the finished .glb>` brings new or changed people in: pictures of 512 pixels, and `people.json` with size, movements and what is held where. The files are read by our own loader (`importer="keep"`). Coats are coloured by the shader, so one body serves many people. If a file is missing, the figure made of simple parts stands there. `dev/gallery.gd` makes a picture of everybody.

### The vehicles: `art/vehicles/`, `body_yard/vehicles.gd`
`python3 dev/vehicles.py <folder with the finished .glb>` brings new or changed ones in, packed small. `vehicles.json` says how large each is, where its lamps are, how far its doors open, and which kind in the data shows which model: a `ladder_cart` shows the handcart, a `van` the army van, and so does an `estate` in the army's paint (`#59604a`). A kind without a model, or a file that is missing, gets the car made of simple shapes from `props.gd`. Size and place in the data count, the model is stretched to them.
- **One that stands** (a prop) is one node with one mesh, shared by all that stand the same way. `kit.gd` gets a closed, simpler shape for the edge with it.
- **One that may drive** (`car.gd`) has wheels and doors as nodes of their own. Wheels roll and steer by what it has moved.
- **Snow** lies as a cover on props outside and on cars still where the scene put them. It falls off when one drives. Burnt ones have only a little.
- **`needs`** in the scene's cars shows the model's state `open`, if it has one: the bonnet up, and the empty place of the battery to be seen, until the engine runs. Its nodes `engine` and `lid` get no snow.
- **Colours** of cars go through `coat_of` in `props.gd`: dull, and never red. Yellow is only for the post van.
- `shaders/vehicle.gdshader` treats sight, night and memory like `solid.gdshader`, so change those two together.

### Things that stand about: `art/things_3d/`, `body_yard/things.gd`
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
- **Carriers** move packets of bytes and know nothing of them. `sure`: has to arrive, in order. The others may be lost, late or, if a carrier can't do that, sure as well. `together/lan.gd` is the one of the Yard. What a new one has to do: `joined` and `gone`, and `drop` only after what was sent has arrived.
- **Packets** begin with one letter. To the host: `H` hello (version), `E` enters (the mark for this match, name, role), `S` role and ready, `L` scene loaded, `W` a wish with its number, `A` which view arrived last and where the person looks, `P` still here, `Q` goes. To a friend: `m` which match this is, and it answers with `E`, `h` welcome, `n` no, and why, `r` the room, `b` begin, `v` a view, `e` news, `q` the host has ended it.
- **Views** go out 10 times a second as the difference to the last one that arrived, places in centimetres. Every word in the files of the scene travels as a number, so both sides need the same files: `same.gd` compares a print of rules, data and this folder at the start.
- **A new field in a view or in news** needs nothing if it is plain data. If the screen would break on a wrong kind of value, give it a line in `shape.gd`. A field that has a line there and changes its kind is refused until the line is changed: `dev/tests/together.gd` notices.
- **A new question to `w` in `hero._speed`** needs its answer in `_like_w` in `guest.gd`: a friend's own person is walked by that function without a world. Without it nobody who joined can walk.
- **`view.eyes`** goes with the picture; `eyes_really` is where the host had them, for `memory.gd`. **`tracks`** come 25 prints at a time, and all of them once more after coming back.
- **A new wish** needs its line in `WISHES` in `host.gd`, or the host throws it away. `how` may have spaces, `who` commas, everything else that names something is an id.
- **Everything from another computer is hostile.** `wire.gd` reads it with an end to every size, `shape.gd` says how it has to look, the host lets nobody send more than 12 wishes a second. Whoever sends nonsense again and again is thrown out.
- **What the friend sees** runs 0.15 s behind, evenly between two views. The own person walks at once on `guest.ground`, and what the host says pulls it right. `view.me.really` is where the eyes were that saw `seen`; `rules/memory.gd` uses it.
- **Somebody who goes or comes** does so in the world: `coming.now` between two steps. Nobody waits for them, they aren't in `friends` any more, and the news are `{"kind": "left" | "came", "who"}` and a line of text with their name.
- **The names** that are shown come with the views and with the list of the room. They are in no save.
- With others the match doesn't stop for a break.

Tests: `together` (packets, room, bytes, smoothness, what two do for each other, going, coming and new ones, "Again", a save, every scene with all its guests, nonsense from both sides), `lan`, `programs` (two whole programs in one match, without windows), `together_bots` (test players through the whole street over a made-up bad line). `dev/tests/group.gd` and `line.gd` are their tools.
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

**In Defilade** (`body_defilade/`): always night, unless the scenario's part says `"night": false`. There the shade itself works out the torches (`NIGHT_BY_TORCH` in `sight.gdshaderinc`, `_torches()` in `stage.gd`); lamps and windows of a scene give no light there yet. The shadows of the game's sun are halved and given back on leaving.

Echo's evening: the town goes dark as the third wave begins, Echo's own lamps when the car hits the generator. In `echo_home` they are out until the job `generator` is done.

## From one scene into the next: `rules/onward.gd`
`"next"` in a scene names the one that follows (`day_before`, `echo_eve`, `echo_home`, `cooper_street`, `the_van`, `front`), and `w.over.next` hands it on. `keep(w)` before the guests are closed gives plain data: what everybody has on them, their health (70 at least), rubles and hired men. The next scene gets it through `guests.add(w, seed, kept.crew)` and then `bring(w, kept)`; its own `kit` only fills in what somebody lacks. The Yard's last page has "Go on" for it, for the host or whoever plays alone; "Again" repeats the scene with what one came with, and the first page forgets it. A hired man who is down comes along with 20 health if a player is within 30 m, a dead one doesn't. A scene through which hired men come needs a part `"crew": {}`. `dev/tests/onward.gd -- play tell seed=1 level=easy` goes the whole way.

## The crew: safehouse, hired men, posts
`rules/crew.gd` joins jobs, rubles, hiring, orders, triage, soldiers who stand around, posts with stances and thin ice, for a scene with a part `crew`:
```
var crew = lib.of("rules/crew").new()
crew.setup(w, kept = {})                       # after w.setup. kept: what crew.keep() of the scene before gave (rubles, who comes along with whom)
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
- **`me`:** `men` [{id, name, does, fire, health, is, ...}], `rubles`, `hands` (what one carries), `counter` (null: not there), `cloth`.
- **`eyes(player)`:** [{at, facing, ...}] of the men whose eyes this player gets.
- **`me.signs`:** [[place, words, whether it is next]], what is shown over places: who has work, men for hire, and a spot of the scene with `"sign": "words"` until this player has what lies there. `body_yard/crew_screen.gd` draws them, and with them what somebody carries in both hands and the counter. The hired men themselves are tabs on the card (`screen/own.gd`).
- **Levels:** `"levels": {"easy": {...}}` in the part `crew`, and in the part `defence` with `rounds`, change numbers of the scene. What holds everywhere is in `w.lv`.
- **Course, `when`:** `"job": id`, `"hired": n`, `"post": [post, "may_pass|truce|post_fell|warning_shot|called_out"]`, `"peace": true`. **`do`:** `{"happened": event}`, `{"give": thing, "near": [x, z, metres]}`, `{"send": n, "each_more", "from": [[x, z]], "to", "within": seconds}` for infected who come.
- **News:** kinds `hands`, `rubles`, `job`, `nod`, `called`, `no`. What hired men say is a `say` with `under`, and with `answers`: he says the English himself, so it gets a box of its own. Without it the English is a translation in the same box.
- **A click on a place means the work there** (`rules/errand.gd`, for crew and defence): both hand it their places as `[x, z]` or `[[x, z], metres around it that count]`. A `go` near one is remembered, and once the player has come there, the work begins by itself.
- **Posts** with `"asks": true` halt whoever they call out to. `Answer him` begins the talk (`listens`, and `listens_no_more` if one comes closer). Nobody shoots at a player who holds up the white cloth. What they want is said to those they see, as news `no`.
- **Jobs:** `"no_jobs": [ids]` in the scene leaves some out. `job_steps`, `job_holds` and `job_spots` in the words say what to do now, with what one carries, and which part is meant.
- `crew.listener`: a Callable(what, more) that hears all of it, for tests.

`rules/refugees.gd` (`setup(w, town)`, scene part `refugees`, see its top) brings people to a gate. Course, `when`: `"refugees": ["in|round|lost", n]`.

Scenes: `dev/make_day.py`, `dev/make_echo.py` and `dev/make_front.py` write `day_before`, `echo_home`, `echo_eve` and `front`. Change them there. `scene_with_all` in `dev/tests/kit.gd` sets up a scene with everything it asks for.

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
- **Heavy things:** `"places": 2` in `things.json`. The bag shows the thing twice, the second time with a count of 0. Whoever carries the battery walks at `walk.heavy`.
- **The Liar** (`rules/liar.gd`, kind `liar` in `infected.json`): the view shows him as a dead `stander` with the movement `fall` until he crawls beside somebody. `"dead": true` puts real dead ones into a scene. They can be struck once, to be sure, so whoever may be one or not has `"doubt": true` in `seen`, and the screen allows an attack on them.
- `"kit": [things]` in a scene is what everybody has at the beginning.
- `dev/tests/van.gd` plays it, `-- strikes 1 2` (habit, players, seed) tells what happened when. The habits are in `dev/tests/driver.gd`.

## Saving in the middle
`docs/SAVING.md` has all of it, also what a body and a guest have to do for it.

## In a battle of Defilade: `body_defilade/`
State of 28 December 2026: two short automatic runs in the real game (`README.md` says what). Everything else was tried only outside the game, in a made-up stand-in. One player, no cars, no townspeople.

`main.gd` waits for The Scenario Box. A scenario that has the part below gets a stage over its battle, on every way out it goes again and gives back what it borrowed. With `"saved_as": "notes"` beside it, the Box can save in the middle and go on.
```
"with_mods": {"dead_ground": {"scene": "try_yard",          # data/scenes/<it>.json
                "at": "yard",                 # a place of the scenario: where the scene's 0, 0 lies on the map
                "heroes": {"<seat>": "<group>"},      # the first soldier of that group
                "infected": "<group>",        # enough soldiers for all of them, and a few spare for a new beginning
                "role": "driver", "seed": 1,
                "level": "normal",            # easy, normal or hard. Without it, easy
                "tells": "dead_ground_done"}  # a switch of the scenario, set when the scene is over
```
A switch `dead_ground_runs`, if there is one, is set once the stage stands. The scenario needs `"wiped_out": "goes_on"` and `"ends_by": "events"`.

- `box.gd` is the only file that reaches into The Scenario Box, `names.gd` lists every name of the game that is called. A new call goes in there first. Without one of `MUST` nothing starts, without one of `PARTS` only that part stays off (`names.can`).
- `stage.gd` joins the parts, as `body_yard/yard.gd` does. `body.gd` is the body, `man.gd` one soldier under our rules, with `hero.gd` or `infected.gd` for what is different. `view.gd` has camera, marks and what the pointer is at, `sight.gd` the remembered picture, `ghosts.gd` whoever was seen last. `match.gd` makes the world for a scene and takes it down.
- `scene_from_map.gd` adds the houses and shut doors that stand on the map inside the scene's `size`, as `map_<n>` and `map_door_<n>`. Walls and windows needn't be written down: sight and rounds ask the game.
- Somebody deleted: ask `man.body_of()`, never keep a soldier. The order is `is_instance_valid` first, then everything else.
- Scripts are compiled one by one from text. So a script can't `extends` another one of ours, and what an art or shader file is needed for is read as text from `lib.folder`.
- `dev/tests/battle.gd` tries what works without the game.

**Two ways in.** A Box with companions gets `together/box_link.gd` (`"with_mods"`, see SAVING.md): `match.land(scene, data)` adds what stands on the map or says why not, `match.make(scene, players, seed, level)` gives the world or says why not, and the link steps it. A save of ours goes on that way. An older Box is read by `box.gd`, and `stage.begin` uses the same two functions. The part in the scenario is the same for both. Scenes with a part of `rules/guests.gd` (townspeople, crews, cars) are refused in a sentence, because this body can't show them.

**The remembered picture.** Looks like the Yard's, with its own tones and edges (`body_yard/shaders/sight.gdshaderinc` is put into both paints as text).
- `sight.gd` casts 480 rays for each pair of eyes, 80 in one step, looks closer where two of them hit different things, and lets one round go over into the next. It paints what was ever seen on a map that is never wiped. `shade.gdshader` lies over the finished picture: live is left alone, seen before gets the cool tone, never seen is dark. It is drawn before smoke, glass and marks, so those stay bright.
- `ghosts.gd` leaves a copy where somebody was last in sight, in the pose they had, painted by `copy.gdshader`. Doors that opened out of sight are drawn shut until the view says otherwise (`body.show_doors`).
- `sight.has(place)` tells the signs what is in sight. The rules decide by themselves who is seen, never this.
- `xvfb-run -a godot --path . --resolution 1280x720 --script dev/remembered.gd -- <folder> [night] [crowd]` makes pictures of the same moments beside the Yard's, without the game. `crowd` measures it with 60 people.

**The hand** is `screen/hand.gd`, wired in `stage.gd` as in `body_yard/yard.gd`; change both together. `view.gd` gives `pick` as the Yard's picture does, and borrows rings, marks, way and pointer from there. `low` in `marks.gd` and `way.gd` is the height of the ground, which is 0 only in the Yard. `pointer.drawings` has to be filled first, because nothing of ours is at `res://` in the game.
