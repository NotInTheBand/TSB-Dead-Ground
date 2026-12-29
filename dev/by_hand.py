#!/usr/bin/env python3
"""Plays the Yard like somebody at the desk: real mouse and keys, and nothing to go by but pictures. For an AI that is to
play without knowing anything. The program runs in a window that nobody sees. Between two commands its time stands still.

    python3 dev/by_hand.py start <session> [--repo <folder>]   a fresh program at its first page
    python3 dev/by_hand.py <command> [-s <session>]            without -s: the session started last

    move x y                        click x y [left|right|middle|double] [--shift] [--ctrl]
    hold left|right x y seconds     drag x1 y1 x2 y2 [left|right]
    key W [seconds]                 also Shift+W, Escape, Enter, Tab, Space, F1, Up ...
    type "some text"                wheel up|down [times] [x y]
    wait seconds                    look
    stop

Every command writes one picture, 1280x720 (BY_HAND_SIZE=1920x1080 for another size) with the pointer in it, and prints only where it is. `--every 0.5` with any
command also takes pictures on the way, one each half second. `--then 2` lets 2 more seconds go by before the picture.
Needs Linux, Xvfb, xdotool and ffmpeg. For whoever tests: private.jsonl beside the pictures holds what was true.
"""
import argparse, json, os, pathlib, re, shutil, signal, subprocess, sys, time

HERE = pathlib.Path(__file__).resolve().parent
OUT = pathlib.Path(os.environ.get("BY_HAND", HERE.parent.parent / "w/hand"))
FPS = 40            # frames in a game second
WIDE, HIGH = map(int, os.environ.get("BY_HAND_SIZE", "1280x720").split("x"))
BUTTONS = {"left": "1", "middle": "2", "right": "3", "double": "1"}
KEYS = {"enter": "Return", "return": "Return", "esc": "Escape", "escape": "Escape", "space": "space", "tab": "Tab", "shift": "Shift_L",
        "ctrl": "Control_L", "control": "Control_L", "alt": "Alt_L", "up": "Up", "down": "Down", "left": "Left", "right": "Right",
        "backspace": "BackSpace", "delete": "Delete", "home": "Home", "end": "End", "pageup": "Prior", "pagedown": "Next"}


def end(text):
    sys.exit(text)


def alive(pid):
    try:
        return pathlib.Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()[0] != "Z"
    except OSError:
        return False


class Session:
    def __init__(self, folder):
        self.folder = folder
        self.io = folder / "io"
        try:
            self.d = json.loads((self.io / "session.json").read_text())
        except OSError:
            end("There is no such session. Begin with: start <name>")
        self.env = dict(os.environ, DISPLAY=self.d["display"])
        self.every = 0
        self.since = 0      # frames since the last picture on the way
        self.paths = []

    def x(self, *what):
        subprocess.run(["xdotool", *map(str, what)], env=self.env, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def keep(self):
        (self.io / "session.json").write_text(json.dumps(self.d))

    def run(self, seconds, last=False):
        """Lets game time go by. Only what is looked at gets drawn."""
        frames = max(1, round(seconds * FPS))
        while frames > 0:
            n, picture = frames, last
            if self.every:
                n = min(frames, max(1, self.every - self.since))
                self.since += n
                picture = last and n == frames or self.since >= self.every
            self.ask(n, 2 if picture else 0)
            frames -= n
            if picture:
                self.since = 0
                self.picture()

    def ask(self, frames, drawn):
        if not alive(self.d["godot"]):
            end("The program is closed.")
        self.d["asked"] += 1
        self.keep()
        done = self.io / f"done{self.d['asked']}"
        part = self.io / "ask.part"
        part.write_text(f"{self.d['asked']} {frames} {drawn}")
        time.sleep(0.015)       # what was pressed has to have reached the window
        part.rename(self.io / "ask")
        self.wait_for(done)

    def wait_for(self, done, most=600):
        until = time.time() + most
        while not done.exists():
            if not alive(self.d["godot"]):
                end("The program is closed.")
            if time.time() > until:
                end("The program doesn't answer.")
            time.sleep(0.003)
        done.unlink()

    def picture(self):
        self.d["n"] += 1
        self.keep()
        to = self.folder / f"{self.d['n']}.png"
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "x11grab", "-draw_mouse", "1", "-video_size", f"{WIDE}x{HIGH}",
                        "-i", self.d["display"], "-frames:v", "1", "-compression_level", "3", str(to)], env=self.env, check=True)
        self.paths.append(to)

    # ---- the hand

    def move(self, x, y):
        """On a short way over the window, so that what lies between notices the pointer as well."""
        if not (0 <= x < WIDE and 0 <= y < HIGH):
            end(f"The window goes from 0 0 to {WIDE - 1} {HIGH - 1}.")
        a = self.d["mouse"]
        if a != [x, y]:
            for i in range(1, 5):
                self.x("mousemove", round(a[0] + (x - a[0]) * i / 4), round(a[1] + (y - a[1]) * i / 4))
                self.run(0.05)
        self.d["mouse"] = [x, y]

    def button(self, b, seconds):
        self.x("mousedown", b)
        self.run(seconds)
        self.x("mouseup", b)


def start(a):
    if not re.fullmatch(r"[\w-]{1,60}", a.name):
        end("A session's name has letters, digits, - and _ only.")
    folder = OUT / a.name
    if (folder / "io/session.json").exists():
        s = Session(folder)
        if alive(s.d["godot"]):
            end("This session is still running. Take another name, or stop it first.")
    if folder.exists():
        shutil.move(folder, OUT / f"{a.name}.{time.strftime('%H%M%S')}")
    io = folder / "io"
    io.mkdir(parents=True)
    log = open(folder / "private.log", "wb")
    if not (pathlib.Path(a.repo) / ".godot/imported").exists():
        subprocess.run([a.godot, "--headless", "--path", a.repo, "--import"], stdout=log, stderr=log)
    # -r: a key held in slow motion would repeat itself. -terminate: goes when the program goes.
    r, w = os.pipe()
    xvfb = subprocess.Popen(["Xvfb", "-displayfd", str(w), "-screen", "0", f"{WIDE}x{HIGH}x24", "-nolisten", "tcp", "-r", "-terminate"],
                            pass_fds=[w], stdin=subprocess.DEVNULL, stdout=log, stderr=log, start_new_session=True)
    os.close(w)
    number = os.read(r, 20).decode().strip()
    if not number:
        end("Xvfb doesn't start.")
    # its own folders: a first page as on the first day, and nobody else's settings
    env = dict(os.environ, DISPLAY=f":{number}", XDG_DATA_HOME=str(io / "home"), XDG_CONFIG_HOME=str(io / "home"), XDG_CACHE_HOME=str(io / "home"))
    env.pop("WAYLAND_DISPLAY", None)
    godot = subprocess.Popen([a.godot, "--path", a.repo, "--rendering-driver", "opengl3", "--audio-driver", "Dummy", "--resolution", f"{WIDE}x{HIGH}",
                              "--position", "0,0", "--disable-vsync", "--fixed-fps", str(FPS), "--script", str(HERE / "by_hand.gd"), "--", str(io)],
                             env=env, stdin=subprocess.DEVNULL, stdout=log, stderr=log, start_new_session=True)
    (io / "session.json").write_text(json.dumps({"display": f":{number}", "godot": godot.pid, "xvfb": xvfb.pid, "asked": 0, "n": 0, "mouse": [640, 360]}))
    (OUT / "last").write_text(a.name)
    s = Session(folder)
    s.wait_for(io / "done", 120)
    window = subprocess.run(["xdotool", "search", "--onlyvisible", "--name", "."], env=s.env, capture_output=True, text=True).stdout.split()
    if window:
        s.x("windowfocus", window[-1])
    s.x("mousemove", 640, 360)
    s.run(0.2, True)
    return s


def stop(s):
    if alive(s.d["godot"]):
        (s.io / "ask").write_text("0 0 0")
        for _ in range(100):
            if not alive(s.d["godot"]):
                break
            time.sleep(0.05)
        else:
            os.kill(s.d["godot"], signal.SIGKILL)
    if alive(s.d["xvfb"]) and "Xvfb" in pathlib.Path(f"/proc/{s.d['xvfb']}/cmdline").read_text():
        os.kill(s.d["xvfb"], signal.SIGTERM)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    how = p.add_subparsers(dest="do", required=True, metavar="command")

    def command(name, *fields):
        c = how.add_parser(name)
        c.add_argument("-s", "--session", default="")
        c.add_argument("--every", type=float, default=0.0)
        c.add_argument("--then", type=float, default=0.0)
        for f, more in fields:
            c.add_argument(f, **more)
        return c

    xy = [("x", {"type": int}), ("y", {"type": int})]
    command("start", ("name", {}), ("--repo", {"default": str(HERE.parent)}), ("--godot", {"default": os.environ.get("GODOT", "godot")}))
    command("move", *xy)
    command("click", *xy, ("button", {"nargs": "?", "default": "left", "choices": list(BUTTONS)}),
            ("kind", {"nargs": "?", "choices": ["double"]}), ("--shift", {"action": "store_true"}), ("--ctrl", {"action": "store_true"}))
    command("hold", ("button", {"choices": ["left", "right", "middle"]}), *xy, ("seconds", {"type": float}))
    command("drag", *xy, ("x2", {"type": int}), ("y2", {"type": int}), ("button", {"nargs": "?", "default": "left", "choices": ["left", "right", "middle"]}))
    command("key", ("key", {}), ("seconds", {"nargs": "?", "type": float, "default": 0.075}))
    command("type", ("text", {}))
    command("wheel", ("way", {"choices": ["up", "down"]}), ("times", {"nargs": "?", "type": int, "default": 1}), ("x", {"nargs": "?", "type": int}), ("y", {"nargs": "?", "type": int}))
    command("wait", ("seconds", {"type": float}))
    command("look")
    command("stop")
    a = p.parse_args()

    if a.do == "start":
        print(start(a).paths[-1])
        return
    if not a.session and (OUT / "last").exists():
        a.session = (OUT / "last").read_text()
    if not re.fullmatch(r"[\w-]{1,60}", a.session):
        end("Which session? Begin with: start <name>")
    s = Session(OUT / a.session)
    if a.do == "stop":
        stop(s)
        return
    if not alive(s.d["godot"]):
        end("The program is closed.")
    with open(s.folder / "private.jsonl", "a") as f:
        f.write(json.dumps({"command": sys.argv[1:], "after_picture": s.d["n"]}) + "\n")
    s.every = round(a.every * FPS)
    after = 0.15
    if a.do == "look":
        s.picture()
    elif a.do == "wait":
        s.run(a.seconds + a.then, True)
    else:
        if a.do == "move":
            s.move(a.x, a.y)
        elif a.do == "click":
            s.move(a.x, a.y)
            also = [k for k, on in [("Shift_L", a.shift), ("Control_L", a.ctrl)] if on]
            for k in also:
                s.x("keydown", k)
                s.run(0.05)
            for i in range(2 if "double" in (a.button, a.kind) else 1):
                if i:
                    s.run(0.075)
                s.button(BUTTONS[a.button], 0.075)
            if also:
                s.run(0.05)
            for k in also:
                s.x("keyup", k)
        elif a.do == "hold":
            s.move(a.x, a.y)
            s.button(BUTTONS[a.button], a.seconds)
        elif a.do == "drag":
            s.move(a.x, a.y)
            s.x("mousedown", BUTTONS[a.button])
            s.run(0.1)
            s.move(a.x2, a.y2)
            s.run(0.1)
            s.x("mouseup", BUTTONS[a.button])
        elif a.do == "key":
            keys = [KEYS.get(k.lower(), k.lower() if len(k) == 1 else k) for k in (a.key.split("+") if len(a.key) > 1 else [a.key])]
            for k in keys:
                s.x("keydown", k)
            s.run(a.seconds)
            for k in reversed(keys):
                s.x("keyup", k)
        elif a.do == "type":
            for c in a.text:
                s.x("type", "--delay", "0", "--", c)
                s.run(0.05)
        elif a.do == "wheel":
            if a.y is not None:
                s.move(a.x, a.y)
            for _ in range(a.times):
                s.x("click", "4" if a.way == "up" else "5")
                s.run(0.05)
        s.run(after + a.then, True)
    s.keep()
    print("\n".join(map(str, s.paths)))


main()
