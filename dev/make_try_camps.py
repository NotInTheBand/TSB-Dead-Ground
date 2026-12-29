#!/usr/bin/env python3
"""Writes the scene "Try camps": a Western, a Russian and a town camp around a farm, and eight people who go with the host, to
see how each camp receives which group. Change it here, not in the .json.

    python3 dev/make_try_camps.py
"""
import json, math, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
H = round(math.pi / 2, 3)
WEST = dict(clothes="soldier")
EAST = dict(clothes="soldier_east", model="man_b", coat="#5c5a46", legs="#4b4a3a", hat="#4a3f35")


def at(x, z, side, name="", look=None, facing=0.0):
    return dict(at=[x, z], side=side, facing=facing, name=name, look=look or (WEST if side == "west" else EAST))


def house(id, x, z, w, d):
    corners = [[x, z], [x + w, z], [x + w, z + d], [x, z + d]]
    return [dict([("from", corners[i]), ("to", corners[(i + 1) % 4])], height=5, kind="house", hides=True, stops=True) for i in range(4)], \
        dict(id=id, name="", rect=[x, z, w, d], enter=False, height=5, rooms=[])


houses = [house("farm", -8, 2, 16, 8), house("blocks", -118, 14, 10, 16)]
scene = dict(id="try_camps", name="Try camps", size=[-130, -115, 130, 80], light=dict(hour=20, dark=0.5, night=True), kit=["pistol", "torch"],
    lights=[dict(id=f"camp_{n}", kind="lamp", at=p, high=4, reach=18) for n, p in enumerate([[3, -78], [92, 18], [-92, 20]])]
        + [dict(id=f"fire_{n}", kind="fire", at=p, high=0.8, reach=9) for n, p in enumerate([[-3, -84], [98, 25], [-98, 25]])],
    start=[[-1, 45, -H], [1, 45, -H], [-1, 47, -H], [1, 47, -H]], yaw=0,
    ground=[dict(kind="grass", rect=[-130, -115, 260, 195]), dict(kind="road", rect=[-3.5, -115, 7, 195]), dict(kind="road", rect=[-130, 28, 260, 6])],
    walls=[w for walls, _ in houses for w in walls], windows=[], buildings=[b for _, b in houses], doors=[],
    props=[dict(id=f"bags_{n}", kind="sandbags", at=p, size=s, height=1.0, turn=0, blocks="walk") for n, (p, s) in enumerate([([-7, -74], [6, 0.8]), ([7, -74], [6, 0.8]), ([86, 12], [0.8, 6]), ([86, 28], [0.8, 6])])],
    spots=[dict(id="crate", kind="search", at=[3, 42], label="Crate", seconds=2, for_each_two=False,
        holds=[dict(thing=t, count=n) for t, n in (("white_cloth", 1), ("rub", 400), ("usd", 40), ("dressing", 2))])],
    infected=[],
    crew=dict(sight="owner", words="echo_words", points={}, folk=dict(
        halt_1=at(-2, -80, "west", facing=H), cook=at(3, -82, "west", "The cook", facing=H), halt_3=at(-5, -77, "west", facing=H), halt_4=at(5, -77, "west", facing=H), halt_5=at(0, -86, "west", facing=H),
        tower_1=at(92, 21, "ru", facing=math.pi), lapin=at(95, 24, "ru", "Lapin", facing=math.pi), tower_3=at(90, 16, "ru", facing=math.pi), tower_4=at(96, 17, "ru", facing=math.pi),
        blocks_1=at(-92, 23, "town", look=dict(clothes="coat_grey")), blocks_2=at(-95, 18, "town", look=dict(clothes="coat_brown", model="woman_b")), blocks_3=at(-97, 27, "town", look=dict(clothes="sheepskin"))),
        camps=dict(
            halt=dict(at=[0, -80], shift=0, men=["halt_1", "cook", "halt_3", "halt_4", "halt_5"], lines=dict(
                open=["Come on in. Mind the wire."], wary=["That's far enough. Who are they?"], on_edge=["Halt! You're ours. Who are they?"], others=["They can wait out there."], warning=["That's your last step."])),
            lookout=dict(at=[93, 20], men=["tower_1", "lapin", "tower_3", "tower_4"], lines=dict(
                open=["Проходите.", "Come in."], wary=["Стой! А эти кто?", "Halt! And who are those?"], on_edge=["Стоять! Кто идёт?", "Stop! Who goes there?"], others=["Эти пусть ждут.", "Those can wait."],
                warning=["Ещё шаг, и стреляем!", "One more step and we shoot!"])),
            new_blocks=dict(at=[-94, 22], men=["blocks_1", "blocks_2", "blocks_3"], lines=dict(
                open=["Заходите, холодно.", "Come in, it's cold."], wary=["Четверо поднимутся. Остальные внизу.", "Four may come up. The rest stay down."], on_edge=["Уходите. Пожалуйста.", "Go away. Please."],
                others=["Остальные внизу!", "The rest stay down!"], warning=["Уходите!", "Go away!"])))),
    traders=dict(cook="cook", lapin="lapin"),
    places=dict(field=dict(rect=[-130, -115, 260, 195], name="Between three fires")), tide=dict(budget=0),
    course=[dict(id="begin", when=dict(start=True), do=[dict(joins=who) for who in ("amory", "dacre", "mayhew", "timur", "lyosha", "kostya", "remizov", "polina")]
        + [dict(goal="halt", text="See how they receive you", at=[0, -70])])])
(root / "dead_ground/data/scenes/try_camps.json").write_text("{\n" + ",\n".join(f" {json.dumps(k)}: {json.dumps(v, ensure_ascii=False)}" for k, v in scene.items()) + "\n}\n", encoding="utf-8")
