"""What stands about at OP North, along the open road and at OP Echo, for every scene that shows them. Measured from the
place itself, so that it can lie anywhere on a map: `op_north` from the way in between its two rows of sandbags, `echo` from
the stove. Each gives {"props", "lights", "worn"}; `put` adds that to a scene.

Nothing here stands where somebody has to walk, shoot or stand, so a post plays as before.
"""
import math

H = 1.571
FLAT = ("duckboards", "snow_bank", "road_stake", "power_line", "sign_board", "barrier_up", "snow_ridge", "bush", "dry_grass", "km_post")        # nobody bumps into these


class Place:
    def __init__(self, name, x, z):
        self.name, self.x, self.z, self.n = name, x, z, 0
        self.props, self.lights, self.worn = [], [], []

    def add(self, kind, x, z, w, d, high, blocks=None, turn=0.0, **more):
        self.n += 1
        self.props.append(dict(id=f"{self.name}_{kind}_{self.n}", kind=kind, at=[round(self.x + x, 2), round(self.z + z, 2)], size=[round(w, 2), d], height=high, turn=round(turn, 3),
                               blocks=blocks or ("none" if kind in FLAT else "walk"), **more))

    def light(self, kind, x, z, high, reach, of=None):
        self.lights.append(dict(id=f"{self.name}_{kind}_{len(self.lights) + 1}", kind=kind, at=[round(self.x + x, 1), round(self.z + z, 1)], high=high, reach=reach, **({"from": of} if of else {})))

    def fire(self, x, z):
        self.add("fire_drum", x, z, 0.6, 0.6, 0.9)
        self.light("fire", x, z, 1.0, 6)

    def walked(self, x, z, wide, much=0.55):
        self.worn.append([round(self.x + x, 1), round(self.z + z, 1), wide, much])


def op_north(x=-44.5, z=-208):
    """A yard 46 m wide and 32 m deep north of the road, open in the middle, where Hollis stands."""
    p = Place("north", x, z)
    p.add("gabions", 0.5, -31.2, 44, 1.1, 1.35)                                   # its back, where there was nothing
    p.add("lookout", -18.4, -3.6, 3.6, 2.8, 2.1, front=[-1, 0])                   # looks up the road
    p.add("lookout", 21.8, -4.6, 3.6, 2.8, 2.1, front=[1, 0])                     # and down the road
    p.add("roof_net", 20.4, -25.4, 5.2, 7, 3.0, "none", front=[0, 1])
    p.add("truck", 20.4, -25.0, 2.4, 6.4, 2.6, turn=0, open=False)
    p.add("van", 13.0, -26.2, 1.95, 4.8, 1.9, turn=0.12, open=False)
    p.add("generator", 6.2, -28.2, 1.9, 1.2, 1.1)
    p.add("fuel_cans", 8.4, -28.2, 1.2, 0.5, 0.5, front=[0, 1])
    p.add("mast", -3.4, -27.6, 0.4, 0.4, 12.3)
    p.add("tarp_heap", -19.4, -11.4, 2.0, 1.5, 1.1, turn=0.1, front=[1, 0])
    p.add("tarp_heap", -19.6, -14.4, 2.2, 1.5, 1.2, turn=-0.08, front=[1, 0])
    p.add("crates", -17.4, -13.0, 1.8, 1.2, 1.1)
    p.add("tarp_heap", 15.6, -13.6, 2.0, 1.5, 1.1, turn=0.2, front=[0, 1])
    p.add("mess_table", -12.6, -12.4, 2.5, 1.8, 0.8, turn=0.06)
    p.fire(-6.6, -5.4)
    p.add("duckboards", -3.4, -15.7, 24, 0.9, 0.07, turn=0.0)                     # in front of the tents
    p.add("snow_bank", -14.5, 0.9, 12, 1.2, 0.5)                                  # what was shovelled off the road
    p.add("snow_bank", 21, 1.0, 9, 1.3, 0.6)
    p.add("snow_bank", 23.0, -14, 12, 1.3, 0.55, turn=H)
    p.add("snow_bank", -4, -29.6, 15, 1.4, 0.6)
    p.add("barrier_up", 27.0, 8.0, 5.9, 1.0, 1.1, turn=H, front=[0, 1])           # across the road to the town, up while everything is still in order
    p.add("sandbags", 26.8, 2.4, 4, 0.8, 1.0)
    p.add("sign_board", -40, 2.6, 1.9, 0.4, 2.2, front=[-1, 0])
    for at in ((-2, -6, 6.5), (3, -10, 6), (12.5, -4, 4.5), (-12, -10, 4)):
        p.walked(*at)
    return p


def road(line, name="road", stakes=25.0, power=6.5, banks=0.55, side=5.0, leave=(), seed=5, heaps="snow_bank"):
    """A road in open country, along [[x, z], ...]: stakes on both sides, snow banks that the plough left, a power line beside it.
    `leave`: [x, z, metres] where nothing of it stands. `power`: how far beside it on its left, 0 for none."""
    import random
    dice = random.Random(seed)
    p = Place(name, 0, 0)
    free = lambda x, z, more=0.0: all(math.dist((x, z), l[:2]) > l[2] + more for l in leave)
    gone = 0.0
    for (x0, z0), (x1, z1) in zip(line, line[1:]):
        long = math.dist((x0, z0), (x1, z1))
        u, turn = ((x1 - x0) / long, (z1 - z0) / long), math.atan2(z1 - z0, x1 - x0)
        spot = lambda t, off: (x0 + u[0] * t - u[1] * off, z0 + u[1] * t + u[0] * off)
        t = (stakes - gone % stakes) % stakes
        while t < long:
            for s in (-1, 1):
                x, z = spot(t + (3 if s > 0 else 0), s * (side - 0.3))
                if free(x, z):
                    p.add("road_stake", x, z, 0.3, 0.3, 1.5)
            t += stakes
        for s in (-1, 1):
            t = dice.uniform(3, 12)
            while t < long - 6:
                l = 3.0 * dice.randint(2, 6)
                x, z = spot(t + l / 2, s * (side + 0.7))
                if t + l < long - 2 and free(x, z, l / 2) and dice.random() < banks + 0.25:
                    wide, high = round(dice.uniform(1.1, 1.6), 1), round(dice.uniform(0.4, 0.7), 2)
                    n = 1 if heaps == "snow_bank" else max(1, round(l / 8.4))
                    for k in range(n):        # whole heaps with ends of their own, or the same three metres again and again
                        o = (k - (n - 1) / 2) * l / n
                        p.add(heaps, round(x + u[0] * o, 2), round(z + u[1] * o, 2), l / n, wide * (1 if n == 1 and heaps == "snow_bank" else 1.35), high, turn=turn)
                t += l + dice.uniform(4, 26 * (1.2 - banks))
        n = int((long + 6) // 40) if power else 0
        for i in range(n):
            each = long / n
            x, z = spot((i + 0.5) * each, -power)
            if free(x, z, each / 2):
                p.add("power_line", x, z, each, 1.0, 8.4, turn=turn)
        gone += long
    return p


def wayside(line, name="side", seed=8, every=(9, 24), first_km=0):
    """What one sees beside an open road: shrubs and dead grass in small groups, fences against the drifting snow, felled trunks, a post for
    each kilometre (here every 250 m). Whoever calls it leaves out what stands in the way."""
    import random
    dice = random.Random(seed)
    p = Place(name, 0, 0)
    gone, next_km = 0.0, float(first_km)
    for (x0, z0), (x1, z1) in zip(line, line[1:]):
        long = math.dist((x0, z0), (x1, z1))
        u, turn = ((x1 - x0) / long, (z1 - z0) / long), math.atan2(z1 - z0, x1 - x0)
        spot = lambda t, off: (x0 + u[0] * t - u[1] * off, z0 + u[1] * t + u[0] * off)
        while next_km < gone + long:
            p.add("km_post", *spot(next_km - gone, 5.6), 0.8, 0.8, 2.0, turn=turn + H)
            next_km += 250
        for s in (-1, 1):
            t, fence = dice.uniform(4, 16), dice.uniform(25, 170)
            while t < long - 4:
                if t > fence:
                    n = dice.randint(3, 6)
                    p.add("snow_fence", *spot(t + 1.5 * n, s * dice.uniform(12.5, 15.0)), 3.0 * n, 1.9, 1.55, turn=turn + dice.uniform(-0.05, 0.05))
                    t, fence = t + 3 * n, t + dice.uniform(170, 300)
                elif dice.random() < 0.09:
                    p.add("felled_trunk", *spot(t + 2.5, s * dice.uniform(8.0, 12.0)), 5.0, 1.2, 0.6, turn=turn + dice.uniform(-0.7, 0.7))
                else:
                    kind, off = ("bush" if dice.random() < 0.42 else "dry_grass"), dice.uniform(6.6, 13.0)
                    for _ in range(dice.randint(1, 3) if kind == "bush" else dice.randint(2, 4)):
                        at = spot(t + dice.uniform(-3.4, 3.4), s * (off + dice.uniform(-1.6, 2.6)))
                        if kind == "bush":
                            p.add("bush", *at, 1.9, 1.9, round(dice.uniform(1.5, 2.9), 1), turn=dice.uniform(0, 6))
                        else:
                            p.add("dry_grass", *at, 2.2, 1.5, round(dice.uniform(0.8, 1.35), 2), turn=dice.uniform(0, 6))
                t += dice.uniform(*every)
        gone += long
    return p


def echo(x=0, z=0, truck=True):
    """Around the stove. The gate, the corner, the gap and the south gate stay as they were: there people fight."""
    p = Place("echo", x, z)
    if truck:
        p.add("roof_net", 2.0, 19.2, 5.2, 7, 3.0, "none", front=[0, -1])
        p.add("truck", 2.0, 19.0, 2.4, 6.4, 2.6, open=False)
    p.add("lookout", 29.2, 3.6, 3.4, 2.8, 2.1, front=[1, 0])                      # at the road to the south
    p.add("gabions", 29.6, -3.2, 5.4, 1.1, 1.35, turn=1.571)                       # beside the south road. Never at the town gate: whoever holds it has to get to the gap in the wire
    p.add("tarp_heap", 15.2, 20.6, 2.2, 1.5, 1.1, turn=0.05, front=[0, -1])
    p.add("tarp_heap", 12.6, 21.0, 2.0, 1.5, 1.2, turn=-0.1, front=[0, -1])
    p.add("fuel_cans", -21.6, 19.9, 1.2, 0.5, 0.5, front=[0, 1])
    p.add("mess_table", -4.6, -9.4, 2.5, 1.8, 0.8, turn=-0.05)
    p.add("mess_table", -0.6, -9.7, 2.5, 1.8, 0.8, turn=0.08)
    p.add("duckboards", -2.6, -12.6, 14, 0.9, 0.07)
    p.add("snow_bank", 0.5, -21.4, 45, 1.3, 0.6)                                  # shovelled against the wire
    p.add("snow_bank", 31.0, -5.6, 9, 1.2, 0.5, turn=1.45)
    p.add("snow_bank", -12.5, 23.2, 15, 1.1, 0.45)
    p.add("snow_bank", 9.5, 23.2, 9, 1.1, 0.5)
    for at in ((-10, 3, 5.0), (-2, 7, 5.0), (-20, -3.5, 6.0)):
        p.walked(*at)
    return p


def home(x=0, z=0):
    """What Echo gets once it is a home, on top of echo(truck=False): seats around the stove, tea, a cup for everybody, the store with
    the bench beside it, a place for the car (no net, one wants to see it), washing, the roll of names at the gate."""
    p = Place("home", x, z)
    for i, turn in enumerate((0.35, 1.75, 2.75, 4.0)):                           # around the stove, open toward the gates and to the yard
        a = turn
        p.add("log_seat", 2.7 * math.cos(a), 2.7 * math.sin(a), 1.7, 0.4, 0.48, turn=a + math.pi / 2)
    p.add("tea_table", 3.5, -1.5, 0.98, 0.74, 1.25, front=[-1, 0])
    p.add("cup_board", -11.6, -4.7, 1.56, 0.25, 1.45, front=[0, 1])
    p.add("store_rack", 8.2, -11.4, 3.2, 0.7, 1.75, front=[0, 1])
    p.add("workbench", 12.2, -11.3, 1.9, 0.8, 0.9, front=[0, 1])
    p.add("car_place", 2.0, 19.3, 4.86, 6.72, 1.24, "none", front=[0, -1])
    p.add("notice_board", -25.6, -9.8, 1.72, 0.65, 1.95, front=[0, 1])
    p.add("clothes_line", -21.0, 8.8, 5.5, 0.4, 1.95, turn=0.12)
    for at in ((0, 0, 5.5), (9.8, -9.4, 3.5), (2, 14, 3.5)):
        p.walked(*at)
    return p


def ditch_car(x, z, facing, id="ditch_car"):
    """For `cars`: slid off the road with its nose down, lights on, engine running, only the driver's door open."""
    return dict(id=id, kind="small_car", at=[x, z], facing=facing, doors=True, lights=True, engine=True,
                look=dict(paint="#7d8b94", lean=[9, 13, 0.22], doors=["door_fl"]))


def family_car(x, z, facing, id="family_car"):
    """For `cars`: a mattress, a rolled carpet and a suitcase tied on its roof."""
    return dict(id=id, kind="small_car", at=[x, z], facing=facing, look=dict(paint="#c8b88f", on_roof="roof_load", stood=True))


def put(scene, place, lights=True):
    scene["props"] = scene["props"] + place.props
    if lights and place.lights:
        scene["lights"] = scene.get("lights", []) + place.lights
    if place.worn:
        scene["worn"] = scene.get("worn", []) + place.worn
    return scene
