#!/usr/bin/env python3
"""Writes dead_ground/data/plans.json: the houses that the cities, villages and farms are made of. A house on the land is
only "this plan, here, turned so, with this number"; rules/plots.gd makes walls, doors and things to find out of it.

Places are measured from the middle of the house. The front, where the street is, lies at the EAST (+x), because the
picture of a house (body_yard/town.gd) paints its door there. A turn is a quarter each: 0 front to the east, 1 to the south,
2 to the west, 3 to the north.

    python3 dev/plans.py
"""
import json, os
import houses as h
from houses import door, house, line, prop, spot, E, S, W, N

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "dead_ground", "data", "plans.json")
plans = {}


def plan(id, name, deep, wide, look, height, floors, rooms, east=(), south=(), west=(), north=(), enter=True, room=(3, 6), **more):
    """`room`: metres of ground kept free before the front and behind the house. Gaps are (from, to, "door"|"window")."""
    for l in (h.walls, h.windows, h.buildings, h.doors, h.props, h.spots, h.infected, h.ground):
        l.clear()
    h.n_prop[0] = 0
    x, z = deep / 2, wide / 2
    house("h", name, -x, -z, x, z, enter=enter, height=height, look=look, floors=floors, front="e" if look != "shed" else None, rooms=[{"id": r[0], "rect": list(r[1:])} for r in rooms],
          gaps={k: v for k, v in (("e", east), ("s", south), ("w", west), ("n", north)) if v})
    plans[id] = {"name": name, "size": [deep, wide], "room": list(room), **more}


def done(id):
    p = plans[id]
    b = h.buildings[0]
    p.update({k: b[k] for k in ("look", "height", "floors", "enter", "rooms")})
    # what stands inside: walls of rooms, everything around it `house` has made
    p.update(walls=list(h.walls), windows=list(h.windows), doors=list(h.doors), props=list(h.props), spots=list(h.spots))


def front(z, **more): door("front", plans[now[0]]["size"][0] / 2, z, 1.2, "z", label="Front door", **more)
def back(z, **more): door("back", -plans[now[0]]["size"][0] / 2, z, 1.2, "z", label="Back door", **more)


now = [""]


def begin(id, *a, **k):
    now[0] = id
    plan(id, *a, **k)


D, WI = "door", "window"
# `spot(..., table=...)`: what is found there comes from data/finds.json, by how long ago the place was lost

begin("cottage", "Cottage", 10, 8, "wood", 5.4, 1, [("kitchen", -5, -4, 5, 8), ("parlour", 0, -4, 5, 8)],
      east=[(-2.6, -1.4, D), (0.8, 2.2, WI)], west=[(1.4, 2.6, D)], south=[(-3.2, -1.8, WI), (1.8, 3.2, WI)])
front(-2); back(2)
line(0, -4, 0, 4, "inner", 2.8, gaps=[(-0.2, 1.4)])
prop("stove", -0.9, -3.1, 1, 1, 1.3); prop("table", -3.2, -0.6, 1.0, 1.8, 0.8); prop("cupboard", -3.4, -3.6, 1.8, 0.7, 2.0, blocks="both")
prop("bed", 1.2, 2.8, 2.2, 1.4, 0.6); prop("wardrobe", 0.6, -3.4, 0.8, 1.2, 2.1, blocks="both")
spot("cupboard", "search", -3.4, -3.4, "Cupboard", 4, table="kitchen"); spot("bed", "search", 1.2, 2.8, "Under the bed", 4, table="bedroom", loud=5)
done("cottage")

begin("log_house", "House", 12, 10, "wood", 6.5, 2, [("kitchen", -6, -5, 6, 5), ("back_room", -6, 0, 6, 5), ("parlour", 0, -5, 6, 10)],
      east=[(-0.6, 0.6, D), (-3.6, -2.0, WI), (2.0, 3.6, WI)], west=[(-3.1, -1.9, D)], north=[(-4.4, -3.0, WI)], south=[(1.8, 3.4, WI)])
front(0); back(-2.5)
line(0, -5, 0, 5, "inner", 2.8, gaps=[(-3.2, -1.8), (2.0, 3.2)]); line(-6, 0, 0, 0, "inner", 2.8, gaps=[(-4.6, -3.4)])
prop("stove", -0.8, -4.2, 1, 1, 1.3); prop("table", -3.0, -2.2, 1.6, 1.0, 0.8); prop("cupboard", -5.0, -4.6, 1.8, 0.7, 2.0, blocks="both")
prop("bed", -4.9, 4.1, 2.0, 1.4, 0.6); prop("wardrobe", -1.0, 4.5, 1.4, 0.8, 2.1, blocks="both")
prop("sideboard", 2.8, -4.5, 2.4, 0.7, 1.0); prop("table", 3.0, 3.0, 1.2, 1.8, 0.8); prop("chair", 1.8, 2.6, 0.6, 0.6, 0.9, blocks="none")
spot("cupboard", "search", -5.0, -4.4, "Cupboard", 4, table="kitchen"); spot("sideboard", "search", 2.8, -4.3, "Sideboard", 3, table="parlour")
spot("wardrobe", "search", -1.0, 4.3, "Wardrobe", 4, table="bedroom")
done("log_house")

begin("house", "House", 13, 12, "plaster", 6.5, 2, [("kitchen", -6.5, -6, 6.5, 6), ("bedroom", -6.5, 0, 6.5, 6), ("hall", 0, -1.2, 6.5, 2.4), ("parlour", 0, 1.2, 6.5, 4.8), ("study", 0, -6, 6.5, 4.8)],
      east=[(-0.6, 0.6, D), (-4.4, -2.6, WI), (2.6, 4.4, WI)], west=[(-3.6, -2.4, D), (2.4, 4.0, WI)])
front(0); back(-3)
line(0, -6, 0, 6, "inner", 2.8, gaps=[(-0.7, 0.7)]); line(0, -1.2, 6.5, -1.2, "inner", 2.8, gaps=[(1.6, 2.8)]); line(0, 1.2, 6.5, 1.2, "inner", 2.8, gaps=[(1.6, 2.8)])
line(-6.5, 0.8, 0, 0.8, "inner", 2.8, gaps=[(-5.2, -4.0)])
prop("stove", -0.9, -5.3, 1, 1, 1.3); prop("table", -3.4, -2.6, 1.0, 1.8, 0.8); prop("cupboard", -5.4, -5.6, 1.8, 0.7, 2.0, blocks="both")
prop("bed", -1.6, 4.9, 2.2, 1.5, 0.6); prop("wardrobe", -5.8, 5.4, 1.2, 0.8, 2.1, blocks="both")
prop("sideboard", 3.6, 5.6, 2.4, 0.7, 1.0); prop("table", 3.8, 3.4, 1.8, 1.0, 0.8); prop("shelf", 0.4, -3.8, 0.7, 2.6, 2.0, blocks="both"); prop("table", 4.6, -4.4, 1.0, 1.8, 0.8)
spot("cupboard", "search", -5.4, -5.4, "Cupboard", 4, table="kitchen"); spot("sideboard", "search", 3.6, 5.4, "Sideboard", 3, table="parlour")
spot("wardrobe", "search", -5.8, 5.2, "Wardrobe", 4, table="bedroom"); spot("desk", "search", 4.6, -4.4, "Desk", 3, table="parlour")
done("house")

begin("town_house", "House", 14, 16, "brick", 6.5, 2, [("front", 0, -8, 7, 9), ("shop", 0, 1, 7, 7), ("middle", -7, -8, 7, 8), ("last", -7, 0, 7, 8)],
      east=[(-3.6, -2.4, D), (-6.4, -4.8, WI), (2.4, 4.0, WI), (5.2, 6.8, WI)], west=[(-5.2, -4.0, D)], south=[(-4.6, -3.0, WI)])
front(-3); back(-4.6)
line(0, -8, 0, 8, "inner", 2.8, gaps=[(-3.7, -2.3), (3.4, 4.6)]); line(0, 1, 7, 1, "inner", 2.8, gaps=[(2.6, 3.8)]); line(-7, 0, 0, 0, "inner", 2.8, gaps=[(-4.2, -3.0)])
prop("table", 3.4, -5.6, 1.4, 2.2, 0.8); prop("cupboard", 1.2, -7.5, 1.8, 0.7, 2.0, blocks="both"); prop("sideboard", 4.6, 0.5, 2.4, 0.7, 1.0)
prop("bed", -5.8, 1.3, 2.0, 1.5, 0.6); prop("bed", -5.8, 6.9, 2.0, 1.5, 0.6); prop("wardrobe", -1.2, 7.4, 1.4, 0.8, 2.1, blocks="both")
prop("stove", -0.9, -7.2, 1, 1, 1.3); prop("table", -4.0, -6.6, 1.8, 1.0, 0.8); prop("shelf", 0.5, 6.2, 0.7, 2.6, 2.0, blocks="both")
spot("cupboard", "search", 1.2, -7.3, "Cupboard", 4, table="kitchen"); spot("sideboard", "search", 4.6, 0.3, "Sideboard", 3, table="parlour")
spot("bed", "search", -5.8, 1.3, "Under the bed", 4, table="bedroom", loud=5); spot("wardrobe", "search", -1.2, 7.2, "Wardrobe", 4, table="bedroom")
spot("shelf", "search", 0.6, 6.2, "Shelf", 4, table="kitchen")
done("town_house")

begin("shop", "Shop", 13, 11, "plaster", 6.5, 2, [("shop", -1.5, -5.5, 8, 11), ("store", -6.5, -5.5, 5, 11)],
      east=[(-3.8, -2.6, D), (-0.8, 4.2, WI)], west=[(1.6, 2.8, D)])
front(-3.2); back(2.2)
line(-1.5, -5.5, -1.5, 5.5, "inner", 2.8, gaps=[(-3.6, -2.4)])
prop("counter", 1.4, 1.4, 0.9, 5.0, 1.05); prop("shelf", -1.0, 1.6, 0.7, 5.0, 2.2, blocks="both"); prop("shelf", 3.6, -5.0, 4.0, 0.7, 2.0, blocks="both")
prop("shelf", -6.0, -3.0, 0.7, 4.0, 2.0, blocks="both"); prop("crates", -3.0, 4.6, 1.8, 1.4, 1.2)
spot("shelf", "search", -0.8, 1.6, "Shelf behind the counter", 5, table="shop"); spot("counter", "search", 1.4, 2.6, "Under the counter", 3, table="shop")
spot("store", "search", -5.8, -3.0, "Shelf in the store", 5, table="shop"); spot("crates", "search", -3.0, 4.4, "Crates", 4, table="shop", loud=4)
done("shop")

begin("workshop", "Workshop", 15, 14, "shed", 4.5, 1, [("hall", -3, -7, 10.5, 14), ("store", -7.5, -7, 4.5, 14)],
      east=[(-1.5, 1.5, D), (3.6, 5.6, WI)], west=[(3.4, 4.6, D)])
door("front", 7.5, 0, 3, "z", kind="gate", label="The gate"); back(4)
line(-3, -7, -3, 7, "inner", 2.8, gaps=[(2.2, 3.4)])
prop("workbench", 1.6, -6.2, 3.2, 1.2, 0.95); prop("stove", -2.2, -6.2, 1, 1, 1.3); prop("saw_table", 2.0, 1.4, 2.2, 1.3, 0.9); prop("boards", 5.0, 6.2, 2.6, 1.0, 0.8)
prop("shelf", -7.0, -3.0, 0.7, 5.0, 2.0, blocks="both"); prop("crates", -4.2, -5.8, 1.6, 1.6, 1.4, blocks="both")
spot("shelf", "search", -6.8, -3.0, "Shelf in the store", 4, table="workshop"); spot("bench", "search", 1.6, -6.0, "Workbench drawers", 3, table="workshop", loud=4)
done("workshop")

begin("garage", "Garage", 10, 8, "shed", 4.0, 1, [("hall", -5, -4, 10, 8)], east=[(-1.5, 1.5, D)], room=(4, 3))
door("front", 5, 0, 3, "z", kind="gate", label="The gate")
prop("workbench", -4.2, 1.6, 1.2, 3.2, 0.95); prop("shelf", 0.0, -3.5, 4.0, 0.7, 2.0, blocks="both"); prop("drums", 3.6, 3.2, 1.6, 0.8, 0.9)
spot("shelf", "search", 0.0, -3.3, "Tins and rags", 4, table="workshop")
done("garage")

begin("flats", "Flats", 13, 30, "flat", 6.6, 2,
      [("stairs", 0, -2, 6.5, 4), ("flat_1", 0, -15, 6.5, 13), ("flat_1b", -6.5, -15, 6.5, 15), ("flat_2", 0, 2, 6.5, 13), ("flat_2b", -6.5, 0, 6.5, 15)],
      east=[(-0.7, 0.7, D), (-12.6, -11.0, WI), (-7.0, -5.4, WI), (5.4, 7.0, WI), (11.0, 12.6, WI)], west=[(-0.6, 0.6, D), (-9.0, -7.4, WI), (7.4, 9.0, WI)], room=(5, 8))
door("front", 6.5, 0, 1.4, "z", label="Front door"); door("back", -6.5, 0, 1.2, "z", label="Cellar door")
line(0, -2, 6.5, -2, "inner", 2.8, gaps=[(2.6, 3.8)]); line(0, 2, 6.5, 2, "inner", 2.8, gaps=[(2.6, 3.8)])
door("flat_1", 3.2, -2, 1.2, "x", label="No. 1"); door("flat_2", 3.2, 2, 1.2, "x", label="No. 2")
line(0, -15, 0, -2, "inner", 2.8, gaps=[(-9.2, -8.0)]); line(0, 2, 0, 15, "inner", 2.8, gaps=[(8.0, 9.2)]); line(0, -2, 0, 2, "inner", 2.8, gaps=[(-0.7, 0.7)])
line(-6.5, -1.2, 0, -1.2, "inner", 2.8); line(-6.5, 1.2, 0, 1.2, "inner", 2.8)
for s in (-1, 1):
    n = "1" if s < 0 else "2"
    prop("table", 3.2, s * 6.2, 1.0, 1.8, 0.8); prop("cupboard", 5.2, s * 14.6, 1.8, 0.7, 2.0, blocks="both"); prop("stove", 0.9, s * 14.3, 1, 1, 1.3)
    prop("bed", -5.4, s * 13.8, 2.0, 1.5, 0.6); prop("wardrobe", -1.2, s * 14.5, 1.4, 0.8, 2.1, blocks="both"); prop("sideboard", -3.6, s * 1.75, 2.4, 0.7, 1.0)
    spot("cupboard_" + n, "search", 5.2, s * 14.4, "Cupboard", 4, table="kitchen"); spot("bed_" + n, "search", -5.4, s * 13.8, "Under the bed", 4, table="bedroom", loud=5)
    spot("sideboard_" + n, "search", -3.6, s * 1.95, "Sideboard", 3, table="parlour")
done("flats")

begin("office", "Office", 15, 18, "official", 7.5, 2, [("hall", 0, -9, 7.5, 18), ("back", -7.5, -9, 7.5, 18)],
      east=[(-0.8, 0.8, D), (-6.6, -4.2, WI), (4.2, 6.6, WI)], west=[(-6.6, -5.4, D), (3.4, 5.0, WI)])
door("front", 7.5, 0, 1.6, "z", bar=True, label="Front door"); back(-6)
line(0, -9, 0, 9, "inner", 2.8, gaps=[(-1.6, 1.6)]); line(-7.5, 1.0, 0, 1.0, "inner", 2.8, gaps=[(-3.0, -1.8)])
prop("counter", 3.2, 5.6, 0.9, 5.0, 1.05); prop("shelf", 0.5, 5.6, 0.7, 5.0, 2.0, blocks="both"); prop("street_bench", 4.0, -8.4, 2.4, 0.6, 0.5)
prop("stove", -0.9, -8.1, 1, 1, 1.3); prop("table", -4.4, -3.4, 1.8, 1.0, 0.8); prop("table", -4.6, 5.4, 1.8, 1.0, 0.8); prop("cupboard", -6.4, 8.5, 1.8, 0.7, 2.0, blocks="both")
spot("shelf", "search", 0.7, 5.6, "Shelf", 4, table="office"); spot("desk", "search", -4.4, -3.4, "Desk", 3, table="office"); spot("cupboard", "search", -6.4, 8.3, "Steel cupboard", 6, table="office", loud=6)
done("office")

begin("barn", "Barn", 18, 11, "shed", 5.0, 1, [("hall", -9, -5.5, 18, 11)], east=[(-1.5, 1.5, D)], west=[(-1.5, 1.5, D)], room=(4, 4))
door("front", 9, 0, 3, "z", kind="gate", label="The gate"); door("back", -9, 0, 3, "z", kind="gate", label="The back gate")
prop("boards", 4, -4.8, 4.0, 1.0, 0.8); prop("crates", -4, 4.4, 2.4, 1.6, 1.4, blocks="both"); prop("handcart", 1, 3.6, 2.2, 1.3, 0.9); prop("drums", -7.6, -4.6, 1.6, 0.8, 0.9)
spot("crates", "search", -4, 4.2, "Crates", 5, table="workshop", loud=4); spot("boards", "search", 4, -4.6, "Under the boards", 4, table="barn", loud=5)
done("barn")

# ---------------------------------------------------------------- large ones: each stands once, at a fixed spot (LARGE in make_city.py)
begin("hospital", "Hospital", 16, 58, "official", 9.6, 3,
      [("hall", 1.5, -5, 6.5, 10), ("corridor", -1.5, -29, 3, 58), ("store", -8, 20, 6.5, 9)]
      + [("ward_%d" % i, x, z, 6.5, w) for i, (x, z, w) in enumerate([(1.5, -29, 12), (1.5, -17, 12), (1.5, 5, 12), (1.5, 17, 12), (-8, -29, 12), (-8, -17, 12), (-8, -5, 13), (-8, 8, 12)])],
      east=[(-1.0, 1.0, D)] + [(z, z + 2.0, WI) for z in (-24, -12, 10, 22)], west=[(-1.6, -0.4, D), (23.6, 24.8, D)] + [(z, z + 2.0, WI) for z in (-24, -12, 13)], room=(12, 10))
door("front", 8, 0, 2, "z", bar=True, label="Main door"); door("back", -8, -1, 1.2, "z", bar=True, label="Side door"); door("store", -8, 24.2, 1.2, "z", label="Medicine store")
line(1.5, -29, 1.5, 29, "inner", 2.8, gaps=[(-23.6, -22.4), (-11.6, -10.4), (-1.2, 1.2), (10.4, 11.6), (22.4, 23.6)])
line(-1.5, -29, -1.5, 29, "inner", 2.8, gaps=[(-23.6, -22.4), (-11.6, -10.4), (-1.6, -0.4), (13.4, 14.6)])
for z in (-17, -5, 5, 17): line(1.5, z, 8, z, "inner", 2.8)
for z in (-17, -5, 8, 20): line(-8, z, -1.5, z, "inner", 2.8)
for x, zs in ((6.6, (-27.5, -19, -15.5, -7, 6.5, 15, 18.5, 27.5)), (-6.6, (-27.5, -19, -15.5, -7, 9.5, 18.5))):
    for z in zs: prop("bed", x, z, 2.0, 1.1, 0.7)
prop("counter", 3.0, 3.4, 0.9, 2.6, 1.05); prop("street_bench", 4.6, -4.5, 2.4, 0.6, 0.5); prop("stretcher", 0.9, -8.6, 0.7, 2.0, 0.6, blocks="none"); prop("cupboard", -7.5, 4.4, 0.7, 1.8, 2.0, blocks="both")
prop("shelf", -2.1, 26.0, 0.7, 5.0, 2.2, blocks="both"); prop("shelf", -5.0, 20.6, 4.0, 0.7, 2.2, blocks="both"); prop("crates", -7.0, 28.0, 1.6, 1.4, 1.2)
spot("store_1", "search", -2.3, 26.0, "Medicine shelf", 6, table="medicine"); spot("store_2", "search", -5.0, 20.8, "Dressings", 5, table="medicine"); spot("crates", "search", -7.0, 27.8, "Crates", 4, table="medicine", loud=4)
spot("desk", "search", 3.0, 2.8, "Under the desk", 3, table="office"); spot("cupboard", "search", -7.3, 4.4, "Steel cupboard", 5, table="medicine", loud=5)
done("hospital")

begin("market_hall", "Market hall", 24, 42, "brick", 8.0, 1, [("hall", -12, -21, 24, 36), ("cold_store", -12, 15, 24, 6)],
      east=[(-1.5, 1.5, D)] + [(z, z + 2.4, WI) for z in (-17, -10, 6)], west=[(-1.5, 1.5, D), (17.4, 18.6, D)], north=[(-1.5, 1.5, D)], room=(10, 10))
door("front", 12, 0, 3, "z", kind="gate", label="The gate"); door("back", -12, 0, 3, "z", kind="gate", label="The back gate"); door("side", 0, -21, 3, "x", kind="gate", label="The side gate"); door("cold", -12, 18, 1.2, "z", label="Cold store")
line(-12, 15, 12, 15, "inner", 2.8, gaps=[(5.4, 6.6)])
for x in (-7.5, 0, 7.5):
    for z in (-16, -8, 8): prop("counter", x, z, 1.1, 4.6, 1.05)
prop("shelf", -2, 20.5, 8.0, 0.7, 2.2, blocks="both"); prop("crates", 9.8, 19.4, 2.4, 1.8, 1.4, blocks="both"); prop("crates", -9.8, 12.8, 2.4, 1.6, 1.2); prop("drums", 10.6, -19.6, 1.6, 0.8, 0.9)
spot("stall_1", "search", -7.5, -14.4, "Under the stall", 3, table="shop"); spot("stall_2", "search", 7.5, 9.0, "Under the stall", 3, table="shop"); spot("stall_3", "search", 0, -9.0, "Till", 3, table="shop")
spot("cold_1", "search", -2, 20.3, "Shelves in the cold store", 6, table="shop"); spot("cold_2", "search", 9.8, 19.2, "Crates", 5, table="shop", loud=4)
done("market_hall")

begin("factory", "Bottle factory", 26, 54, "brick", 9.0, 2, [("hall", -4, -27, 17, 40), ("loading", -4, 13, 17, 14), ("furnace", -13, -27, 9, 26), ("office", -13, -1, 9, 14), ("lodge", -13, 13, 9, 14)],
      east=[(-1.5, 1.5, D), (18.5, 21.5, D)] + [(z, z + 3.0, WI) for z in (-22, -14, 6)], west=[(19.4, 20.6, D), (-15.5, -12.5, D)], room=(10, 10))
door("front", 13, 0, 3, "z", kind="gate", label="The gate"); door("loading", 13, 20, 3, "z", kind="gate", label="Loading gate"); door("lodge", -13, 20, 1.2, "z", label="Porter's lodge"); door("back", -13, -14, 3, "z", kind="gate", label="The furnace gate")
line(-4, -27, -4, 27, "inner", 2.8, gaps=[(-15.4, -12.6), (5.4, 6.6), (19.4, 20.6)]); line(-4, 13, 13, 13, "inner", 2.8, gaps=[(3.0, 6.0)]); line(-13, -1, -4, -1, "inner", 2.8, gaps=[(-9.1, -7.9)]); line(-13, 13, -4, 13, "inner", 2.8, gaps=[(-9.1, -7.9)])
for z in (-22, -8, 7): prop("workbench", 1.0, z, 1.2, 6.0, 0.95); prop("workbench", 8.0, z, 1.2, 6.0, 0.95)
prop("copper_boiler", -10.4, -22, 3.0, 3.0, 2.6, blocks="both"); prop("copper_boiler", -10.4, -6, 3.0, 3.0, 2.6, blocks="both"); prop("coal_heap", -6.6, -24.6, 3.0, 2.4, 0.9)
prop("crates", 0, 25.4, 4.0, 1.8, 1.6, blocks="both"); prop("crates", 9.6, 25.2, 3.0, 2.0, 1.6, blocks="both"); prop("handcart", 5.0, 17.4, 2.2, 1.3, 0.9)
prop("table", -11.4, 3.6, 1.0, 1.8, 0.8); prop("cupboard", -12.5, 10.6, 0.7, 1.8, 2.0, blocks="both"); prop("table", -11.4, 24.0, 1.0, 1.8, 0.8); prop("shelf", -4.6, 24.4, 0.7, 4.0, 2.0, blocks="both")
spot("bench_1", "search", 1.0, -19.5, "Tool drawer", 3, table="workshop", loud=4); spot("bench_2", "search", 8.0, 9.0, "Tool drawer", 3, table="workshop", loud=4); spot("crates", "search", 0, 25.2, "Crates", 5, table="workshop", loud=5)
spot("desk", "search", -11.4, 3.6, "Desk", 3, table="office"); spot("cupboard", "search", -12.3, 10.6, "Steel cupboard", 6, table="office", loud=6); spot("lodge", "search", -4.8, 24.4, "The porter's shelf", 4, table="workshop")
done("factory")

begin("town_hall", "Town hall", 18, 30, "official", 11.0, 3, [("hall", -1, -7, 10, 14), ("registry", -1, -15, 10, 8), ("cashier", -1, 7, 10, 8), ("council", -9, -15, 8, 18), ("archive", -9, 3, 8, 12)],
      east=[(-1.2, 1.2, D), (-12.6, -10.4, WI), (10.4, 12.6, WI)], west=[(5.4, 6.6, D), (-10, -8, WI)], room=(12, 6))
door("front", 9, 0, 2.4, "z", bar=True, label="Main door"); back(6)
line(-1, -15, -1, 15, "inner", 2.8, gaps=[(-3.8, -2.2), (5.4, 6.6)]); line(-1, -7, 9, -7, "inner", 2.8, gaps=[(2.4, 3.6)]); line(-1, 7, 9, 7, "inner", 2.8, gaps=[(4.4, 5.6)]); line(-9, 3, -1, 3, "inner", 2.8, gaps=[(-4.6, -3.4)])
prop("counter", 1.6, 11.2, 0.9, 5.0, 1.05); prop("shelf", 4, -14.5, 6.0, 0.7, 2.2, blocks="both"); prop("table", -5.4, -8.0, 1.6, 7.0, 0.8); prop("street_bench", 0, 3.0, 0.6, 2.4, 0.5)
prop("shelf", -5.4, 9.4, 0.7, 6.0, 2.2, blocks="both"); prop("shelf", -5.0, 14.5, 6.0, 0.7, 2.2, blocks="both"); prop("cupboard", -8.5, -13.4, 0.7, 1.8, 2.0, blocks="both")
spot("registry", "search", 4, -14.3, "Card index", 4, table="office"); spot("cashier", "search", 1.6, 9.6, "The cashier's drawer", 5, table="office", loud=4); spot("archive", "search", -5.0, 14.3, "Files", 5, table="office"); spot("council", "search", -8.3, -13.4, "Cupboard", 4, table="parlour")
done("town_hall")

begin("theatre", "Theatre", 24, 34, "official", 11.0, 3, [("foyer", 5, -17, 7, 34), ("house", -5, -17, 10, 34), ("stage", -12, -17, 7, 24), ("dressing_room", -12, 7, 7, 10)],
      east=[(-1.5, 1.5, D), (-9.5, -8.3, D), (8.3, 9.5, D)], west=[(11.4, 12.6, D), (-1.5, 1.5, D)], room=(14, 8))
door("front", 12, 0, 3, "z", label="Main door"); door("left", 12, -8.9, 1.2, "z", label="Side door"); door("right", 12, 8.9, 1.2, "z", label="Side door"); door("back", -12, 12, 1.2, "z", label="Stage door"); door("scenery", -12, 0, 3, "z", kind="gate", label="Scenery gate")
line(5, -17, 5, 17, "inner", 2.8, gaps=[(-13.0, -11.4), (-0.8, 0.8), (11.4, 13.0)]); line(-5, -17, -5, 17, "inner", 2.8, gaps=[(-12.0, 4.0), (13.4, 14.6)]); line(-12, 7, -5, 7, "inner", 2.8, gaps=[(-9.1, -7.9)])
for x in (-2.6, -0.4, 1.8):
    for z in (-7.0, 7.0): prop("street_bench", x, z, 0.6, 9.0, 0.5)
prop("counter", 7.4, 14.6, 2.6, 0.9, 1.05); prop("wardrobe", 5.6, 5.6, 0.8, 4.0, 2.1, blocks="both"); prop("table", -8.4, -8.0, 1.4, 1.4, 0.8); prop("crates", -10.8, -15.4, 1.8, 2.0, 1.4, blocks="both"); prop("wardrobe", -9.4, 16.4, 3.0, 0.8, 2.1, blocks="both"); prop("table", -11.4, 9.2, 0.8, 2.0, 0.8)
spot("cloakroom", "search", 5.8, 5.6, "Coats", 5, table="bedroom"); spot("bar", "search", 7.4, 14.4, "Behind the bar", 4, table="shop"); spot("stage", "search", -8.4, -8.0, "The table on the stage", 4, table="armoury"); spot("props", "search", -10.8, -15.2, "Stage crates", 5, table="armoury", loud=4); spot("dressing", "search", -9.4, 16.2, "Costumes", 4, table="bedroom")
done("theatre")

begin("railway_station", "Railway station", 16, 44, "official", 9.0, 2, [("hall", -8, -8, 16, 16), ("waiting", -8, -22, 16, 14), ("luggage", 0, 8, 8, 14), ("staff", -8, 8, 8, 14)],
      east=[(-1.5, 1.5, D), (-16, -13, WI), (13.6, 15.8, WI)], west=[(-1.5, 1.5, D), (-15.6, -14.4, D), (14.4, 15.6, D)], room=(10, 14))
door("front", 8, 0, 3, "z", label="Main door"); door("platform", -8, 0, 3, "z", label="To the trains"); door("waiting", -8, -15, 1.2, "z", label="To the trains"); door("staff", -8, 15, 1.2, "z", label="Staff only")
line(-8, -8, 8, -8, "inner", 2.8, gaps=[(-0.8, 0.8)]); line(-8, 8, 8, 8, "inner", 2.8, gaps=[(-4.6, -3.4), (3.4, 4.6)]); line(0, 8, 0, 22, "inner", 2.8, gaps=[(17.4, 18.6)])
for x in (-4.4, 4.4):
    for z in (-19, -12): prop("street_bench", x, z, 4.0, 0.6, 0.5)
prop("counter", 5.6, 5.4, 2.6, 0.9, 1.05); prop("shelf", 7.5, 19.0, 0.7, 5.0, 2.2, blocks="both"); prop("suitcases", 3.0, 20.6, 2.4, 1.4, 0.9); prop("table", -4.4, 19.6, 1.8, 1.0, 0.8); prop("cupboard", -7.5, 20.6, 0.7, 1.8, 2.0, blocks="both"); prop("stove", 0, -21.3, 1, 1, 1.3)
spot("tickets", "search", 5.6, 5.6, "Ticket desk", 4, table="office"); spot("luggage_1", "search", 3.0, 20.4, "Suitcases", 5, table="bedroom"); spot("luggage_2", "search", 7.3, 19.0, "Left luggage", 6, table="parlour"); spot("staff", "search", -7.3, 20.6, "Steel cupboard", 5, table="workshop", loud=5)
done("railway_station")

begin("chapel", "Chapel", 12, 8, "wood", 5.4, 1, [("nave", -6, -4, 12, 8)], east=[(-0.8, 0.8, D)], south=[(-2.4, -1.2, WI), (1.6, 2.8, WI)], north=[(-2.4, -1.2, WI), (1.6, 2.8, WI)])
door("front", 6, 0, 1.6, "z", label="Chapel door")
prop("table", -4.6, 0, 0.9, 2.2, 1.0)
for x in (-1.8, 0.2, 2.2):
    prop("street_bench", x, -2.2, 0.6, 2.4, 0.5); prop("street_bench", x, 2.2, 0.6, 2.4, 0.5)
spot("altar", "search", -4.6, 0, "Under the altar cloth", 4, table="bedroom")
done("chapel")

begin("barracks", "Barracks", 13, 42, "flat", 6.6, 2, [("hall", 0, -3, 6.5, 6), ("mess", -6.5, -3, 6.5, 6), ("dormitory_1", -6.5, -21, 13, 18), ("dormitory_2", -6.5, 3, 13, 12), ("arms", -6.5, 15, 13, 6)],
      east=[(-1.0, 1.0, D)] + [(z, z + 1.6, WI) for z in (-17, -9, 8)], west=[(-0.6, 0.6, D), (17.4, 18.6, D), (-13, -11.4, WI)], room=(8, 6))
door("front", 6.5, 0, 2, "z", bar=True, label="Main door"); door("back", -6.5, 0, 1.2, "z", label="Kitchen door"); door("arms", -6.5, 18, 1.2, "z", label="Armoury")
line(-6.5, -3, 6.5, -3, "inner", 2.8, gaps=[(2.6, 3.8)]); line(-6.5, 3, 6.5, 3, "inner", 2.8, gaps=[(2.6, 3.8)]); line(0, -3, 0, 3, "inner", 2.8, gaps=[(-0.7, 0.7)]); line(-6.5, 15, 6.5, 15, "inner", 2.8)
for z in (-19.4, -16.2, -13.0, -9.8, -6.6, 6.4, 9.6, 12.8):
    prop("bed", -5.3, z, 2.0, 1.0, 1.6); prop("bed", 5.3, z, 2.0, 1.0, 1.6)
prop("table", -3.6, 2.2, 1.8, 1.0, 0.8); prop("stove", -5.8, -2.3, 1, 1, 1.3); prop("shelf", 0, 20.5, 9.0, 0.7, 2.2, blocks="both"); prop("crates", 5.2, 16.6, 1.8, 2.0, 1.2, blocks="both")
spot("bunk_1", "search", -5.3, -16.2, "Locker by the bunk", 3, table="bedroom"); spot("bunk_2", "search", 5.3, 9.6, "Locker by the bunk", 3, table="bedroom"); spot("rack", "search", 0, 20.3, "Rifle racks", 6, table="armoury"); spot("crates", "search", 5.0, 16.6, "Ammunition crates", 6, table="armoury", loud=5)
done("barracks")

# Nobody gets in, and one sees why: every opening is boarded up, or it has burnt out. Few, and never two side by side
begin("boarded", "House", 13, 12, "brick", 6.5, 2, [], enter=False); done("boarded")

if __name__ == "__main__":
    for p in plans.values():
        for l in ("walls", "windows", "doors", "props", "spots"):
            for e in p[l]:
                e.pop("building", None); e.pop("for_each_two", None)
                if l == "spots" and "table" in e: e.pop("holds", None)
                if l == "doors":
                    for k in ("open", "locked", "bar"):
                        if not e.get(k): e.pop(k, None)
                    if not e.get("key"): e.pop("key", None)
    with open(OUT, "w", encoding="utf-8") as f:
        f.write("{\n" + ",\n".join('"%s": %s' % (k, json.dumps(v)) for k, v in plans.items()) + "\n}\n")
    print(len(plans), "plans;", sum(p["enter"] for p in plans.values()), "to go into")
