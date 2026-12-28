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

`w.view(seat)` is `{}` and `w.wish` says no for a seat that nobody plays. News: `{"kind": "left" | "came", "who": seat}`.

## What happens to a person

- **Their player is gone:** they leave the world and wait in `w.s.away` with what they carry. Whoever held or dragged them lets go, a car they drove stops, hired men follow whoever is nearest, a question to them goes to the host. Things the others may need (`shared` in `data/things.json`: a key, the spade, parts, the battery) stay where they stood.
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
4. Each screen gets its own shade, `keeping.shade(d, seat)`, and no other: it says where that player has been. Friends' shades lie on their own computers and don't travel yet, so a friend who goes on from a save sees no grey copies at first.

In the room everybody who was in the match has their role, and it stays. Friends may be there before the host opens the save, come afterwards, or while it runs.

Fewer, more or other players than before are always fine, one to four at once. What the scene worked out by the number of players at its start (how many infected are left, what lies where) stays as it was.

## What is kept of a player

The mark, the role and the seat. The mark is another one in every match and can't be turned back into a Steam number or a name. Names are shown while somebody plays and are never in a save. The secret behind the marks lies in `user://dead_ground/mark` on each player's own computer and is never sent. Several Yards on one computer need several: `party.gd` takes a second one for whoever joins the computer they sit at, and `dev/two.py` gives each its own.

Tried in `dev/tests/coming.gd`, in the Yard, without a network: seats, marks, going and coming with things, held, dragged and driving, a save of four that goes on with one to four, and coming and going at random. With real packets over made-up lines in `dev/tests/together.gd`, and joining a running match through the pages in `dev/tests/pages.gd`. All of that on one computer: not yet between two houses.
