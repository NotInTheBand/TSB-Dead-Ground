# Who plays which person

Players leave, come back, or go on from a save with other friends. Three files say what happens then. None of them knows a network: whoever builds the connection tells them what happened and passes on what they answer.

| File | Where it runs | What it knows |
| --- | --- | --- |
| `together/mark.gd` | on every player's own computer | a secret of its own, by which a match knows this player again |
| `together/seats.gd` | at the host | which mark has which seat, `p1` to `p8` |
| `rules/coming.gd` | at the host | what happens to a person whose player is gone, back or new |

## What the connection has to say

1. **A new match:** the host makes `match_id = mark.new_match()` and keeps it with the save. The host takes the first seat: `seats.enter(mark.of(match_id), role, true)`.
2. **Somebody joins:** the host sends them `match_id`. Their own computer answers with `mark.of(match_id)` and the role they would like. The host asks `seats.enter(their_mark, role)` and gets `{"seat", "role", "how": "back" | "new"}` or `{"no": why}`, a sentence to show.
3. **Somebody is gone:** `seats.leave(their_mark)`.
4. **After 2 and 3, while a match runs:** `coming.now(w, seats.players(names))`, between two steps of the world. `names` is `{"p1": "..."}`, the names that are shown right now. Before the first step `w.setup` gets the same list.

A wish counts only for the seat of the mark that this connection gave when it joined. Never take a seat's name out of a message.

`w.view(seat)` is `{}` and `w.wish` says no for a seat that nobody plays. News: `{"kind": "left" | "came", "who": seat}`.

## What happens to a person

- **Their player is gone:** they leave the world and wait in `w.s.away` with what they carry. Whoever held or dragged them lets go, a car they drove stops, hired men follow whoever is nearest, a question to them goes to the host. Things the others may need (`shared` in `data/things.json`: a key, the spade, parts, the battery) stay where they stood.
- **They are back:** beside a friend on their feet, or else at the last stove, with their things. Who was down is up again with 30 of 100 health. The dead stay dead until a friend reaches a stove.
- **Somebody new:** a new person with a role that nobody has, fresh, beside a friend. They never get the person of somebody else, who may come back.
- **The last one never leaves.** If the host is gone, the match is over for all, and goes on from the save.
- If everybody falls and the last stove had others at it, those who play now are there one step later.

## A save

The host's computer holds it, for all. In it, beside `keeping.save(w, shades)`: `match_id` and `seats.save()`. Going on:

1. `keeping.why_not(d, scene)`, then `seats.load_state(...)`, then everybody enters as above. The host is known even on another computer or after a new installation, because it is their save.
2. Set the world up with `keeping.seats(d)`, whoever is there now, and `keeping.load_state(w, d)`.
3. `coming.now(w, seats.players(names))`. Who is missing waits, who is new gets a person.
4. Each screen gets its own shade, `keeping.shade(d, seat)`, and no other: it says where that player has been.

Fewer, more or other players than before are always fine, one to four at once. What the scene worked out by the number of players at its start (how many infected are left, what lies where) stays as it was.

## What is kept of a player

The mark, the role and the seat. The mark is another one in every match and can't be turned back into a Steam number or a name. Names are shown while somebody plays and are never in a save. The secret behind the marks lies in `user://dead_ground/mark` on each player's own computer and is never sent.

Tried in `dev/tests/coming.gd`, in the Yard, without a network: seats, marks, going and coming with things, held, dragged and driving, a save of four that goes on with one to four, and coming and going at random.
