"""The closing screen of our missions in Defilade: one goal, whether nobody went down, and what is told. No losses of soldiers,
because nobody of ours is one of the game's. dev/make_cooper_street.py has more goals and writes its own."""

COUNTS = dict(infected_down="killed", times_down="down", shots_fired="shots")


def ends_with(s: dict, goal: str, title: str, told: str) -> None:
    """`s` came from cooper_street.json. The three texts are keys of dead_ground_missions/text."""
    s["colours"] = "by_side"
    s["losses"] = False
    s["values"] = {n: v for n, v in s["values"].items() if n not in ("took_pistol", "said_her_name")}
    s["goals"] = dict(through=dict(do="story", waits=True, text=goal), on_your_feet=dict(do="story", waits=True, text="@cooper.goal.feet", optional=True))
    s["endings"] = dict(through=dict(result="won", title=title, text=told))
    s["events"]["through"]["do"] = [dict(start="through"), dict(finish="through"), dict(start="on_your_feet"),
        {"if": dict(value="times_down", equals=0), "then": [dict(finish="on_your_feet")], "else": [dict(fail="on_your_feet")]}, dict(end="through")]
    s["with_mods"]["dead_ground"]["counts"] = dict(COUNTS)
