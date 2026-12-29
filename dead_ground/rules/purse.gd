extends RefCounted
## Money. Rubles and dollars, side by side: nobody knows what one is worth in the other, and nothing here or anywhere may say
## so. A trader names one price in each kind that they take, and that is all.
## Everybody has a purse of their own, `h.purse`: {"rub", "usd", "last": [the last changes, the newest first]}. It weighs
## nothing and fills no place. Each change says what it was for:
##   {"kind": "rub" | "usd", "more": so many, "why": a word of WHY, "from": whom or what, "at": seconds of the match}
## Money that lies somewhere (on a body, in a boot, in a store) is a thing like others: "rub" or "usd" with a count.
## Knows no world, so that every rule can ask it.

const KINDS := ["rub", "usd"]
const WHY := ["job", "found", "hire", "given", "bought", "sold", "traded", "stored", "before"]
const LAST := 20
const RICHEST := 900000


static func is_money(thing: String) -> bool:
	return thing in KINDS


static func fresh() -> Dictionary:
	return {"rub": 0, "usd": 0, "last": []}


## False, and nothing changed, if there isn't that much. Nobody has debts.
static func change(purse: Dictionary, kind: String, more: int, why: String, from: String, at: float) -> bool:
	if kind not in KINDS or int(purse[kind]) + more < 0:
		return false
	more = mini(more, RICHEST - int(purse[kind]))
	if more == 0:
		return true
	purse[kind] = int(purse[kind]) + more
	purse.last.push_front({"kind": kind, "more": more, "why": why, "from": from, "at": snappedf(at, 0.1)})
	if purse.last.size() > LAST:
		purse.last.resize(LAST)
	return true


static func holds(purse: Dictionary, price: Dictionary) -> bool:
	return KINDS.all(func(k): return int(purse.get(k, 0)) >= int(price.get(k, 0)))


## So much for each. What can't be shared goes to the first ones, and the host is the first of all.
static func shares(total: int, ids: Array) -> Dictionary:
	var out := {}
	for i in ids.size():
		out[ids[i]] = total / ids.size() + (1 if i < total % ids.size() else 0)
	return out


## Who pays how much of a price that all share: the same for each. Whoever has less gives what they have, and the others
## the rest. {} if all together haven't that much. `has`: {id: so much}, the host first.
static func costs(total: int, has: Dictionary) -> Dictionary:
	var out := {}
	var sum := 0
	for id in has:
		out[id] = 0
		sum += int(has[id])
	if sum < total:
		return {}
	while total > 0:
		var able: Array = has.keys().filter(func(id): return int(has[id]) > out[id])
		var each := total / able.size()
		for id in able:
			var now := mini(mini(maxi(each, 1), int(has[id]) - out[id]), total)
			out[id] += now
			total -= now
	return out


## Rubles for a price of 500, dollars for one with its own word: {"rub": 500}.
static func price_of(one: Dictionary) -> Dictionary:
	return {one.get("money", "rub"): int(one.get("price", 0))} if int(one.get("price", 0)) > 0 else {}


static func add(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	for k in KINDS:
		var n := int(a.get(k, 0)) + int(b.get(k, 0))
		if n > 0:
			out[k] = n
	return out


## A purse out of a save or a file, or null.
static func whole(from):
	if not from is Dictionary or not from.get("last") is Array:
		return null
	var out := fresh()
	for k in KINDS:
		if not from.get(k) is int or from[k] < 0 or from[k] > RICHEST:
			return null
		out[k] = from[k]
	for x in from.last.slice(0, LAST):
		# what is only to be read is left out if it makes no sense
		if x is Dictionary and x.get("kind") in KINDS and x.get("more") is int and x.get("why") in WHY and x.get("from") is String and x.from.length() <= 60 and (x.get("at") is float or x.get("at") is int):
			out.last.append({"kind": x.kind, "more": x.more, "why": x.why, "from": x.from, "at": float(x.at)})
	return out
