# Dead Ground

A zombie survival mod for the Steam game Defilade, made with The Scenario Box. The user named it and asked for this repository on 28 December 2026.

**State (29 December 2026): being built, not published.** In the real game (0.1.277): an earlier *Cooper Street* played to its end by a person, the one of 29 December with the drawn pictures and an earlier *first_night* by a script in a separate copy, no crash. What came after it hasn't run there yet (two small mends in *Cooper Street*, quicker looks for hired men), nor have the large land and a match with others. `README.md` and `docs/BODY.md` say the same: change them together. Here are the rules, the scenes, the Yard, a town of our own in plain Godot to try them in, and the part that joins them to Defilade (`dead_ground/body_defilade/`).

`README.md` says what is where, `docs/BODY.md` how the parts talk to each other.

GitHub (`NotInTheBand/TSB-Dead-Ground`, branch `main`) is the source of truth (the user, 29 December 2026). Start each piece of work from the newest `main`, on a branch, and open a pull request.

The project is open source, so everything is public unless there is a reason against it (the user, 29 December 2026). The reasons are listed below. Story plans in code and data are no reason.

## This repository is public, with its whole history

Never commit any of these, or put them in an issue or pull request:

- Anything from inside the game's files: code, data, models, textures, sounds, or descriptions of how it works inside. The only names from the game allowed here are those the mod itself has to call. They stand in `dead_ground/body_defilade/names.gd`, and those of its sounds, which are played out of the installed game and never copied, in `sounds.gd` beside it.
- Private code names of our other projects, private planning notes, and our made-up game for tests.
- Pictures, models or text copied from other games or mods. Other games may give an idea, never a drawing.
- Steam names or numbers, logs from matches, ids of threads, paths of anybody's PC, keys, and private mail addresses.
- Faults of the game, DefiladeSE or other people's mods. Tell the user, who decides whom to tell.
- The plot, in `README.md` or anywhere a player reads before playing.

Commit with a noreply address, and leave the line `Claude-Session: ...` out of commit messages, also where a tool adds it by itself: it links to a session. `Co-Authored-By` may stay. Older commits have the line and stay as they are. `dev/clean.py --history` finds it in new ones.

Never rewrite what is public or push with force, unless the user asks for it.

Don't merge with GitHub's button, because it can write the account's own address into the commit: merge in a clone and push.

Something that was committed once stays in the history after it is deleted. So look before the push. If something slipped into a history that isn't public yet, push one clean commit instead.

A release, a tag, a download, or a page anywhere else needs the user's yes each time.

## Before every push

`python3 dev/check.py` runs every test, with Godot 4.7.1 in `GODOT` (many minutes on 4 cores). And:

```
python3 dev/clean.py --history --words <file> --game <folder with the game's scripts>
```

`--words` names a file with one private word on each line, `--game` the game's own scripts to compare with. Both are kept outside this repository, so GitHub's check runs without them. `--repo <folder>` looks at another repository, for work that is about to come in. It can't know everything: read what you add, and look at every picture and model.

## Rules for the mod

- The folder and the id are `dead_ground`. Its scenarios are a mod of their own, `dead_ground_missions`, which holds only data. `python3 dev/pack_mod.py` packs both.
- Its rules hold only in its own scenarios and only for those who play them. Normal matches stay as they are, and so do the game's own online checks.
- A player's Steam display name is only shown during play. It is never stored and never sent anywhere else.
- What a person can't see doesn't reach that player's computer, or limited sight could be read out of the network.
- No children among the infected. Invented towns, no real units or brands.
- Whatever we didn't make ourselves is named in `CREDITS.md`, with its source and licence, in the pull request that brings it.
- Texts say only what was tried, and where. A made-up town or a made-up game isn't the real game.

## Licence

GPL 3.0 only, like our other mods. Don't add anything from others unless its licence allows it here.
