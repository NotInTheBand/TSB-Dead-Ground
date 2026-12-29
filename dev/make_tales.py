#!/usr/bin/env python3
"""Houses on the large map that tell who lived there, and people who stand somewhere out of doors: writes dead_ground/data/tales.json
and the texts into data/scenes/map_2.words.json. Which house gets which story is thrown with a fixed number, each story once.
   python3 dev/make_tales.py"""
import json, pathlib, random
HERE = pathlib.Path(__file__).resolve().parent.parent / "dead_ground" / "data"
load = lambda n: json.loads((HERE / n).read_text(encoding="utf-8"))
HOMES = ("cottage", "log_house", "house")

# id, kind, lost from and to, label of what one looks at, where ("door" or a prop of the plan), text, how many live there,
# lines [Russian, English], what lies in the first cupboard besides
TALES = [
    ("milk", "farm", 0, 0.35, None, None, None, 1, [["Молоко? Кружку свою давайте.", "Milk? Give me your own cup."]], []),
    ("nobody_home", "farm", 0, 0.4, None, None, None, 2, [["Никого нет.", "There's nobody here."]], []),
    ("firewood", "farm", 0, 0.5, "The stove", "stove", "The stove is nearly out. The logs beside it are too heavy for her.", 1, [["Дров занеси. Раз уж пришёл.", "Bring in some wood, since you're here."]], []),
    ("two_notes", "farm", 0.05, 0.5, "Two notes", "door", "\"Gone to town for Mama. Back by nine.\" Below, in another hand: \"I came home. You weren't here. Gone to look for you.\"", 0, [], []),
    ("stretcher_lane", "farm", 0.1, 0.6, "A bed frame", "door", "A bed frame with two poles tied to it. The lane is cleared of snow all the way to the road.", 0, [], [["dressing", 1]]),
    ("birthday", "farm", 0.1, 0.7, "A cake", "table", "A cake with an eight and a zero in sugar. The matches lie beside it.", 0, [], []),
    ("radio_man", "farm", 0.3, 0.9, "A log book", "table", "Forty-one calls. Forty times \"no answer\". The last one: \"Somebody! He asks what the weather is like.\"", 0, [], [["battery", 1]]),
    ("honesty", "farm", 0.2, 0.8, "A book", "table", "\"Two loaves, will pay. Ivanych.\" \"Eggs, will pay. Tonya.\" The last line: \"Everything. Sorry.\"", 0, [], []),
    ("hunters_hut", "farm", 0.4, 1, "A board", "door", "\"Take wood. Leave wood. Shut the door.\" Wood lies ready.", 0, [], [["rifle_rounds", 8]]),
    ("ordinary_farm_1", "farm", 0, 1, "Felt boots", "door", "Felt boots by the door, a calendar with a horse. The clock has stopped.", 0, [], []),
    ("ordinary_farm_2", "farm", 0, 1, "Jars", "cupboard", "Jars on every shelf. Beans, beans, cucumbers, beans.", 0, [], [["tin", 1]]),
    ("polinas_flat", "flat", 0.15, 0.2, "The door frame", "door", "Two names, two rows of pencil marks. Polina stopped growing first. On the table: \"I've gone to the bus stop to meet you.\"", 0, [], []),
    ("water", "flat", 0.2, 0.8, "Pots and bowls", "table", "Every pot, bowl and vase is full of water. Seven of them have names of days. Monday is empty.", 0, [], []),
    ("boots", "flat", 0.2, 0.4, "Boots", "door", "Thirty-one pairs of boots, side by side. Behind the door it is quiet.", 1, [["Тише. Они наконец уснули.", "Quiet. They've finally fallen asleep."]], []),
    ("jacket", "flat", 0.15, 0.5, "A jacket", "door", "A jacket of ours on the hook, a woman's coat beside it. Both still wet from the snow.", 0, [], [["rifle_rounds", 30]]),
    ("boxes", "flat", 0.1, 0.8, "Moving boxes", "table", "Still taped. \"Kitchen\". \"Books\". \"Don't open before New Year\".", 0, [], []),
    ("ordinary_flat", "flat", 0, 1, "The sink", "cupboard", "Two cups in the sink. A cactus that somebody has watered.", 0, [], []),
]
# One house of a village, chosen by hand.
HERE_LIVES = {
    "vzim_9": (3, [], None),
    "vlip_chapel": (1, [["Пока звонит, они там. Час я, час сестра.", "As long as it rings, they stay there. An hour me, an hour my sister."]], None),
    "vled_12": (1, [], ("Chalk", "\"Waiting.\"")),
}
# Small things to look at that only fit together at the end of the story (Story's hints-west.json). Nothing marks them: each looks
# like any other thing that one can read. House, label, where, text.
QUIET = {
    "weather_book": ("owea_1", "The station's book", "table", "Both armies write in it. Twelve days ago, in English: \"Bright light in the west, 03:10. Yours?\" Below, in Russian: \"No. Yours?\" Below that, both: \"Clouds.\""),
    "line_seven": ("opow_1", "The shift log", "table", "\"Line 7, west. The greatest consumer we have. Dead since 03:10, twelve days ago. Nobody has complained.\""),
    "photograph": ("ores_1", "A photograph", "sideboard", "Nine days ago: eleven officers at one table, ours and theirs. Nobody smiles, and somebody has filled everybody's glass with tea."),
    "hospital_form": ("hos_1", "Forms", "counter", "One line was added by typewriter: \"Have you been to the station in the last three days?\" Dozens of people have written: \"Yes, to meet my sister.\""),
    "row_five": ("the_1", "Row five", "street_bench", "Every seat is taken but for row five. A card lies on each seat there: \"Reserved for the station.\" The coats of row four lie across them."),
}
BUS = "They told us to wait for the bus. We waited two days."
DOORS = {"vled_11": BUS, "vled_13": BUS, "vled_14": BUS, "vled_1": "Didn't wait."}
BELL = {"what": "bell", "every": 4.0, "loud": 150}       # as long as somebody in there is alive
# A lamp means that somebody is there and wants to be found. All other homes stay dark. House of which story: kind of light, where.
# "out": it goes out as soon as somebody comes near.
LAMPS = {"milk": {"kind": "lamp", "by": "table"}, "nobody_home": {"kind": "lamp", "by": "table", "out": True}, "firewood": {"kind": "fire", "by": "stove"},
    "boots": {"kind": "candle", "by": "table"}, "vzim_9": {"kind": "lamp", "by": "table"}}
# What one looks at out of doors
SIGNS = [{"id": "white_bus", "at": [-938.2, 1501.2], "label": "Two timetables", "reads": "tale_white_bus"}]
SIGN_TEXTS = {"tale_white_bus": "Bus No. 4, every forty minutes. Beside it hangs a second one without a number: Mondays, one run, no stops."}
LEFT = "Who left, when, with whom. All on the same day, eleven days ago."
# Out of doors: who, how they stand (metres from `at`), what stands there
OUTSIDE = [
    {"id": "kamenka_stop", "at": [-943.5, 1503.5], "spread": [6, 5], "count": 11, "lines": [["Он придёт. Снег, вот и опаздывает.", "He'll come. It's the snow, that's why he's late."]]},
    {"id": "tikhaya_fisher", "at": [-427, 534], "spread": [0.4, 0.4], "count": 1, "sits": -1.57, "look": {"clothes": "sheepskin"}, "lines": [["Молчать умеете. Это редкость.", "You know how to be quiet. That's rare."]]},
    {"id": "zarechye_washer", "at": [890, 2336.2], "spread": [2, 0.5], "count": 1, "look": {"model": "woman_a"}, "lines": [["Висят, и ладно. Они своих не трогают.", "Let them hang. They don't touch their own."]]},
]
PROPS = [
    {"id": "tale_bench", "kind": "street_bench", "at": [-938.6, 1503.5], "size": [0.6, 2.4], "height": 0.5},
    {"id": "tale_case_0", "kind": "suitcases", "at": [-945.6, 1507.3], "size": [1.2, 0.9], "height": 0.8},
    {"id": "tale_case_1", "kind": "suitcases", "at": [-941.4, 1507.6], "size": [1.2, 0.9], "height": 0.8},
    {"id": "tale_case_2", "kind": "suitcases", "at": [-944.6, 1502.6], "size": [1.2, 0.9], "height": 0.8},
    {"id": "tale_fisher_seat", "kind": "crates", "at": [-427, 534.1], "size": [0.6, 0.5], "height": 0.45, "blocks": "none"},
    {"id": "tale_fisher_hole", "kind": "ice_hole", "at": [-427, 532.7], "size": [0.9, 0.9], "height": 0.04, "blocks": "none"},
    {"id": "tale_fisher_planks_0", "kind": "duckboards", "at": [-435.5, 535.5], "size": [6, 0.9], "height": 0.07, "blocks": "none"},
    {"id": "tale_fisher_planks_1", "kind": "duckboards", "at": [-430.3, 535.5], "size": [4, 0.9], "height": 0.07, "blocks": "none"},
] + [{"id": "tale_reeds_%d" % i, "kind": "reeds", "at": [x, z], "size": [w, d], "height": 1.6, "blocks": "none"} for i, (x, z, w, d) in enumerate((
    (-438.5, 521, 2.4, 6), (-437, 517.5, 5, 2), (-422, 517, 7, 2), (-415.5, 524, 2.2, 8), (-416, 545, 2.4, 9), (-425, 554.5, 9, 2.2), (-437, 551, 3, 6)))
] + [{"id": "tale_wash_%d" % i, "kind": "laundry_line", "at": [890, 2347 - 4 * i], "size": [11, 0.15], "height": 1.9, "turn": 0, "hangs": True} for i in range(3)]


def main():
    dice = random.Random(2412)
    plots = {n: load(f"land/{n}.json")["plots"] for n in ("country", "ostrel", "studyonsk")}
    fits = {
        "farm": [p for p in plots["country"] if p["quarter"].startswith("farm_") and p["plan"] in HOMES],
        "flat": [p for p in plots["ostrel"] + plots["studyonsk"] if p["plan"] in ("flats", "town_house")],
    }
    plans, houses, texts = load("plans.json"), {}, {}
    for t in sorted(TALES, key=lambda t: t[3] - t[2]):        # whoever fits in few places first
        name, kind, low, high, label, by, text, who, lines, finds = t
        free = [p for p in fits[kind] if low <= p["lost"] <= high and p["id"] not in houses]
        flats = [p for p in free if p["plan"] == "flats"]
        p = dice.choice(flats or free)
        one = {"tale": name, "who": who, "lines": lines, "holds": [{"thing": a, "count": n} for a, n in finds], "looks": []}
        if label:
            one["looks"].append({"label": label, "by": by, "reads": "tale_" + name})
            texts["tale_" + name] = text
        if by and by != "door": assert any(x["kind"] == by for x in plans[p["plan"]]["props"]), (name, p["plan"])
        houses[p["id"]] = one
    for i, (who, lines, look) in HERE_LIVES.items():
        houses[i] = {"tale": i, "who": who, "lines": lines, "holds": [], "looks": [{"label": look[0], "by": "door", "reads": "tale_" + i}] if look else []}
        if look: texts["tale_" + i] = look[1]
    for p in plots["country"]:
        if p["quarter"] == "ledvino" and p["plan"] in HOMES and p["id"] not in houses:
            houses[p["id"]] = {"tale": "ledvino", "who": 0, "lines": [], "holds": [], "looks": [{"label": "Chalk", "by": "door", "reads": "tale_ledvino"}]}
    texts["tale_ledvino"] = LEFT
    for i, text in DOORS.items():
        houses[i]["looks"].append({"label": "Chalk", "by": "door", "reads": "tale_door_" + i})
        houses[i]["looks"] = houses[i]["looks"][-1:]
        texts["tale_door_" + i] = text
    for name, (i, label, by, text) in QUIET.items():
        assert i not in houses, i
        houses[i] = {"tale": name, "who": 0, "lines": [], "holds": [], "looks": [{"label": label, "by": by, "reads": "tale_" + name}]}
        texts["tale_" + name] = text
    # a door that is nailed shut from outside. Thrown after all others, so that those stay where they are
    p = random.Random(77).choice([p for p in fits["farm"] if 0.3 <= p["lost"] and p["id"] not in houses])
    houses[p["id"]] = {"tale": "nails", "who": 0, "lines": [], "holds": [], "nailed": True, "looks": [{"label": "A hammer", "by": "door", "reads": "tale_nails"}]}
    texts["tale_nails"] = "The nails are on this side."
    texts |= SIGN_TEXTS
    for h in houses.values():
        if h["tale"] in LAMPS: h["lamp"] = LAMPS[h["tale"]]
    for l in PROPS: l.setdefault("blocks", "both" if l["kind"] == "laundry_line" else "walk")
    houses["vlip_chapel"]["rings"] = BELL
    out = {"note": "Made by dev/make_tales.py: houses (by plot) that tell something, and people out of doors. who: how many live there.",
           "houses": houses, "outside": OUTSIDE, "props": PROPS, "signs": SIGNS}
    (HERE / "tales.json").write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    words = load("scenes/map_2.words.json")
    words["looked_at"] = {k: v for k, v in words.get("looked_at", {}).items() if not k.startswith("tale_")} | texts
    (HERE / "scenes" / "map_2.words.json").write_text(json.dumps(words, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(len(houses), "houses,", {h["tale"]: i for i, h in houses.items() if h["tale"] != "ledvino"})


main()
