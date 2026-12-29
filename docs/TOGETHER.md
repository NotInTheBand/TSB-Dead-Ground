# Who plays which person

Players leave, come back, or go on from a save with other friends. Three files say what happens then. None of them knows a network: the connection tells them what happened and passes on what they answer. In the Yard that is `together/host.gd`.

| File | Where it runs | What it knows |
| --- | --- | --- |
| `together/mark.gd` | on every player's own computer | a secret of its own, by which a match knows this player again |
| `together/seats.gd` | at the host | which mark has which seat, `p1` to `p8` |
| `rules/coming.gd` | at the host | what happens to a person whose player is gone, back or new |

## What the connection says

1. **A new match:** `host.players()` gives everybody who is there a seat, the host the first one, for `w.setup`. A host has a number for each match (`match_id`). For "Again" there is a new one, and everybody is asked for another mark. The match doesn't wait for the answers.
2. **Somebody joins,** in the room or in the middle of a match. They say which version they have (`H`), the host says which match this is (`m`), their own computer answers with its mark for it, a name and the role they would like (`E`). `seats.enter(mark, role)` says who they are: `"how": "back"` or `"new"`.
3. **Somebody is gone,** or says nothing for 8 seconds: `seats.leave(mark)`. In a room without a save `forget`, as if they had never been there. Their name goes at once.
4. **After 2 and 3, while a match runs:** `coming.now(w, seats.players(names))`, between two steps of the world. A seat that was given to somebody new because eight had one goes through `coming.forget` first, so that nobody inherits a person.

What the host doesn't let through:

- a mark that is none, one before the version was right, or the host's own. The same mark from another line takes the place of the old one, because a line that is gone isn't noticed at once.
- more than four at a time, eight at the door, or 5 seconds there without an answer.
- more than four new persons in a row in a running match, then one every 20 seconds. Otherwise somebody with ever new marks could push out the persons of friends who are only away. Whoever has a seat always gets in.
- whom the host took out, and whoever sent nonsense again and again, for the rest of this match. It goes by the mark, so with another installation they could come as somebody new.

A host could ask for the mark of another match whose number they know, and pass there for the friend who gave it. A mark is worth one person in one match, so nothing more is done about it.

A wish counts only for the seat of the mark that this connection gave when it joined. Never take a seat's name out of a message.

`w.view(seat)` is `{}` and `w.wish` says no for a seat that nobody plays. A backpack on the ground is open to everybody: two who want the same thing out of it get it in the order in which the host hears them, and the second one is told no. News: `{"kind": "left" | "came", "who": seat}`.

## What happens to a person

- **Their player is gone:** they leave the world and wait in `w.s.away` with what they carry. Whoever held or dragged them lets go, a car they drove stops, their people are the host's and wait where they are, a question to them goes to the host. Things the others may need (`shared` in `data/things.json`: a key, the spade, parts, the battery) stay where they stood.
- **They are back:** beside a friend on their feet, or else at the last stove, with their things. Who was down is up again with 30 of 100 health. The dead stay dead until a friend reaches a stove.
- **Somebody new:** a new person with a role that nobody has, fresh, beside a friend. They never get the person of somebody else, who may come back.
- **The last one never leaves.** If the host is gone, the match is over for all, and goes on from the save.
- If everybody falls and the last stove had others at it, those who play now are there one step later.

## A save

The host's computer holds it, for all. `host.save(shades)` gives `{"match": match_id, "seats": seats.save(), "world": keeping.save(w, shades)}`, `rules/keep.gd` makes a text of it. `host.go_on(saved)` in the room, then `host.begin_saved(make)` in place of `players` and `begin`, where `make(scene, players, seed)` sets up the world with its body and every guest. Both give "" or a sentence why not, and then the room is as it was. No button does this yet. If `begin_saved` says no, close the guests that `make` made.

What happens in there, also for a body without this connection:

1. `keeping.why_not(d, scene)`, then `seats.load_state(...)`, then everybody enters as above. The host is known even on another computer or after a new installation, because it is their save.
2. Set the world up with `keeping.seats(d)`, whoever is there now, and `keeping.load_state(w, d)`.
3. `coming.now(w, seats.players(names))`. Who is missing waits, who is new gets a person.
4. Each screen gets its own shade, `keeping.shade(d, seat)`, and no other: it says where that player has been. Friends' shades lie on their own computers and don't travel yet, so a friend who goes on from a save sees no grey copies at first. The map they have seen does travel ([SAVING.md](SAVING.md), "The map").

In the room everybody who was in the match has their role, and it stays. Friends may be there before the host opens the save, come afterwards, or while it runs.

Fewer, more or other players than before are always fine, one to four at once. What the scene worked out by the number of players at its start (how many infected are left, what lies where) stays as it was.

## What is kept of a player

The mark, the role and the seat. The mark is another one in every match and can't be turned back into a Steam number or a name. Names are shown while somebody plays and are never in a save. The secret behind the marks lies in `user://dead_ground/mark` on each player's own computer and is never sent. Several Yards on one computer need several: `party.gd` takes a second one for whoever joins the computer they sit at, and `dev/two.py` gives each its own.

Tried in `dev/tests/coming.gd`, in the Yard, without a network: seats, marks, going and coming with things, held, dragged and driving, a save of four that goes on with one to four, and coming and going at random. With real packets over made-up lines in `dev/tests/together.gd`, and joining a running match through the pages in `dev/tests/pages.gd`. All of that on one computer: not yet between two houses.

## Inside of Defilade

There is no connection of our own there. `together/box_link.gd` uses `host.gd` and `guest.gd` like the Yard does, with `together/door.gd` as the carrier: packets go through The Scenario Box's door (its `docs/companions.md`, "Talking"), over the connection that the match has anyway. The Box also says who is there, compares the mods, and has the lobby. So our room is never seen: everybody counts as ready, and whoever has which role was decided in the lobby.

- **Roles.** The scenario's part has `"roles": {"<seat>": "<role of ours>"}` and `"heroes": {"<seat>": "<group>"}`, one soldier for each. `dead_ground_missions/scenarios/try_yard_friends.json` is an example. Four can play, with a Scenario Box that has roles instead of the game's three seats a side (in its main since 29 December 2026). Soldiers of roles without a player wait out of sight and are there for whoever comes later.
- **The beginning.** The Box starts the battle on the host's computer and tells us which seats have a player. A person is kept for each (`host.expect`), and the rules' clock stands until all of them have said who they are, 15 seconds at the most (`PATIENCE`). Whoever comes later still gets in.
- **A save** holds the marks of everybody, as everywhere. Going on, all of them stand there until the clock goes: whoever comes with the right mark is who they were, whoever is new gets a new person, and whoever is missing leaves as if their line had gone.
- **Names never go through the Box's door,** because the game's recording of a match has all that mods send. The world calls people `‹p2›`, and each screen puts the name there that its own Box knows, or else the role (`names()`, `_named` in `stage.gd`). Never put a name into a packet, a save or a log.
- **Soldiers.** The game itself moves them on every computer. The host says by which number each of our people is found there (packet `N`: numbers, where the scene lies, who waits out of sight, who has which seat), once before everything else and again when it changes. On a friend's computer `far_man.gd` only dresses and shows them. No rule runs there, and nobody's soldier is touched otherwise.
- **The land** is the same on every computer, so a friend's `scene_from_map.gd` finds the same houses and doors. Which door is open comes with the view.
- **Until the first view** a dark page lies over a friend's battle, or they would see soldiers in daylight. It goes by itself after 20 seconds. If something keeps us from showing the match there, the page says what.
- Packets that the Box doesn't take now wait in line in `door.gd`, if they have to arrive. `X` tells friends that the battle is over.
- A pause stops the rules, never the talking.

`dev/tests/boxed_friends.gd` tries all of it with a made-up door. Whole matches, once as host and once as a friend, ran in a made-up copy of the game with the whole Box. **Two real computers, Steam and the real game haven't been tried** (28 December 2026).

## What the views cost, and a line that is too narrow

No view is made for somebody while something for them still waits at the carrier (`is_free`, asked by `host.gd`, answered by `door.gd`), or while more than `AHEAD` of them got no answer: then one goes out each second until an answer comes. So nobody gets a row of old pictures, and the next one is always the newest. Orders and news are never left out, and stay in order.

Measured by `dev/tests/slow_line.gd` on a made-up line, four players with 20 recruits at the safehouse, 15 seconds each, everybody awake (29 December 2026):

| Infected | KB a second for each friend | Worst second | In sight at most |
| --- | --- | --- | --- |
| 100 | 3.8 to 4.3 | 5.7 | 49 |
| 200 | 3.7 to 4.6 | 5.3 | 42 |
| 400 | 4.9 to 7.1 | 7.8 | 74 |

Before the shorter views and the newer ways of the infected it was up to 14.8 with 400, and 18.5 in the worst second.

In that older version, with 100 infected and a line that lets through only 6 KB a second, the picture was 2 s old at most. Before, it was 5.7 s after a quarter of a minute, and it went on growing. The own packets of The Scenario Box and Steam aren't in these numbers.

## The host's own window behind the same line

So that the battle can run in a program of its own one day, the host's window can sit behind a line like a friend's. `together/own_window.gd` does that inside of one program: the battle has the rules and a ground, the window has `guest.gd` and a ground for the own steps, and only bytes go between them. **It is off.** In the Yard `--own-window` switches it on, alone or as the host of a shared match.

- `host.window(to_it)` gives the first seat a line. Its number is `WINDOW` and never comes from a carrier, so nobody else can speak for it. It needs no mark, can't be sent away for silence or nonsense, and gets a view in every step instead of every second one. A window that breaks calls it again, in the middle of a match, and begins with a whole view.
- The others are shown `LATE_HERE` behind (0.05 s, a friend's 0.15).
- What goes along into the next scene stays with the battle (`keep()`). The window only says that it goes on.
- `yard.truth()` is the rules' world, wherever it is. Only tries may use it.

For two programs only `_carry` in `own_window.gd` has to become a real line, and `begins` tells the window when to load.

Inside of Defilade, for somebody who plays alone (`box_link.gd`, `main.gd`). **Also off:** `can_be_apart()` says no (`TRIED_APART`), and `mod.json` has no `battle_process`. Both wait for a try in the real game.

- `about.window == false`: the battle's half makes no stage (`began_unseen`). Rules and soldiers run, `match.gd` keeps the game's own fists down (`hush`) and tells the story how it ended.
- `about.leader`: the player's window is a guest like a friend's (`far`), but the battle is theirs (`leads`), so they may stop the time.
- `window_save` and `window_back`: the remembered picture and what was open stay with the window, 40,000 letters at most. If it is more, the map is left out.
- **Progress is written by the window only.** What goes along into the next scene comes to it in a packet of its own (`CARRIED`), again if it was away. If the window never comes back, it is lost.

`dev/tests/apart.gd` tries all of this through a made-up door. The team that built the Box's side also tried a small yard with two real programs in the cloud. Cooper Street, crowds and the real game haven't been tried with it.

Tried in the Yard only (`dev/tests/own_window.gd`; `pointer.gd` and `choose.gd` with the switch; Cooper Street and a recruit's things in the real window with made-up clicks), in one program. Two programs, Defilade and a person at the mouse haven't been tried.
