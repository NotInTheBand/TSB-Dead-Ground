#!/usr/bin/env python3
"""Looks for what may never be in this public repository (see CLAUDE.md).

    python3 dev/clean.py [--history] [--repo <folder>] [--words <file>] [--game <folder with the game's scripts>]

Without --history it looks at the files that git has or would take. With it, also at every commit that HEAD builds on: its addresses, its
words, and every version of every file. --words has one private word on each line, --game finds passages that stand in the game's own
scripts, too. Neither may be in the repository. It says where something is, never what, because GitHub shows its output to everybody.
"""
import argparse, gzip, io, re, subprocess, sys
from pathlib import Path

MOST = 8_000_000
TEXT_MOST = 1_000_000
KINDS = {".pck", ".exe", ".dll", ".dylib", ".so", ".zip", ".7z", ".rar", ".log", ".jsonl", ".avi", ".mp4", ".mkv", ".webm", ".res", ".scn", ".ctex", ".gdc"}
BINARY = {".png", ".jpg", ".jpeg", ".webp", ".glb", ".ttf", ".otf", ".woff2", ".ogg", ".wav", ".mp3"}
SIGNS = {
    "a Steam number": r"\b7656119\d{10}\b|\[U:1:\d{5,}\]|\bSTEAM_[01]:[01]:\d+",
    "a mail address": r"[\w.+-]+@[\w-]+(?:\.[\w-]+)*\.(?!png\b|svg\b|webp\b|jpg\b)[a-z]{2,}\b",
    "a key or token": r"\bgh[pousr]_\w{20,}|\bgithub_pat_\w{20,}|\bsk-[\w-]{20,}|\bAKIA[0-9A-Z]{16}\b|\bxox[abp]-[\w-]{10,}|PRIVATE KEY-{5}|\bey[\w-]{20,}\.ey[\w-]{20,}\.",
    "64 letters like a key": r"(?<![0-9a-fA-F])[0-9a-fA-F]{64}(?![0-9a-fA-F])",
    "an id of a thread or session": r"\b(?:cmsg|chan|session|cse|env)_[0-9A-Za-z]{16,}",
    "a path of somebody's computer": r"\b[A-Za-z]:\\{1,2}(?:Users|Claude|Steam)|/home/[a-z]\w*/|/Users/[A-Za-z]\w*/|/mnt/[p]roject-files",
}
NOREPLY = re.compile(r"(?:.+@users\.noreply\.github\.com|noreply@(?:anthropic|github)\.com)")
# The line that says which session made a commit. It stays out. Commits up to this one were public with it before that was noticed.
SESSION_LINE = re.compile(r"^Claude-Session: https://claude\.ai/code/session_\w+$", re.M)
PUBLIC_WITH_IT = "f318f65112543406ef0ed7bf6119493d965f7cdb"


def git(repo, *what):
    return subprocess.run(["git", "-C", str(repo), *what], capture_output=True, check=True).stdout


def tight(line):
    return re.sub(r"\s+", "", line)


def runs(text):
    """Three lines in a row, without blanks and very short lines."""
    lines = [(n, t) for n, t in ((n, tight(l)) for n, l in enumerate(text.split("\n"), 1)) if len(t) > 3]
    for a, b, c in zip(lines, lines[1:], lines[2:]):
        if len(a[1]) + len(b[1]) + len(c[1]) >= 60:
            yield a[0], (a[1], b[1], c[1])


def png_notes(data):
    """Whether a .png has notes in it, which can name programs, people and folders."""
    at = 8
    while at + 8 <= len(data):
        if data[at + 4:at + 8] in (b"tEXt", b"iTXt", b"zTXt", b"eXIf"):
            return True
        at += 12 + int.from_bytes(data[at:at + 4], "big")
    return False


class Look:
    def __init__(self, words, game):
        self.words = re.compile("|".join(map(re.escape, words)), re.I) if words else None
        self.game = game
        self.bad = []

    def text(self, where, text):
        for what, sign in SIGNS.items():
            for m in re.finditer(sign, text):
                if what == "a mail address" and (NOREPLY.fullmatch(m[0]) or "-OFL.txt" in where):  # the maker's own, in the licence of a font
                    continue
                self.say(where, text, m.start(), what)
        if self.words:
            for m in self.words.finditer(text):
                self.say(where, text, m.start(), "a private word")
        for line, three in runs(text) if self.game else ():
            if three in self.game:
                self.bad.append(f"{where}:{line}: like the game's {self.game[three]}")

    def say(self, where, text, at, what):
        self.bad.append(f"{where}:{text.count(chr(10), 0, at) + 1}: {what}")

    def file(self, where, name, data):
        kind = Path(name).suffix.lower()
        if name.lower().endswith(".glb.gz"):         # our vehicles: look at what is in it
            data = gzip.GzipFile(fileobj=io.BytesIO(data)).read(MOST + 1)
            kind = ".glb"
        elif name.lower().endswith(".dxt.gz"):       # our pictures for the graphics card, see dev/pictures.gd
            data = gzip.GzipFile(fileobj=io.BytesIO(data)).read(MOST + 1)
            if data[:4] == b"DGS1":
                kind = ".png"
        if self.words and self.words.search(name):
            self.bad.append(f"{where}: a private word in its name")
        if kind in KINDS:
            self.bad.append(f"{where}: this kind of file stays out")
        elif len(data) > (MOST if kind in BINARY else TEXT_MOST):
            self.bad.append(f"{where}: too large, {len(data)} bytes")
        elif kind in BINARY:
            if kind == ".png" and data[:4] != b"DGS1" and png_notes(data):
                self.bad.append(f"{where}: has notes in it, save it without")
            if self.words and self.words.search(data.decode("latin-1")):
                self.bad.append(f"{where}: a private word in it")
        else:
            try:
                self.text(where, data.decode("utf-8"))
            except UnicodeDecodeError:
                self.bad.append(f"{where}: neither text nor a known kind of file")


def main():
    ask = argparse.ArgumentParser()
    ask.add_argument("--history", action="store_true")
    ask.add_argument("--repo", type=Path, default=Path(__file__).resolve().parent.parent)
    ask.add_argument("--words", type=Path)
    ask.add_argument("--game", type=Path)
    a = ask.parse_args()
    words = [w.strip() for w in a.words.read_text(encoding="utf-8").splitlines() if w.strip()] if a.words else []
    if a.words and not words:
        sys.exit("No words in " + str(a.words))
    game = {}
    if a.game:
        for f in a.game.rglob("*.gd"):
            for _, three in runs(f.read_text(encoding="utf-8", errors="replace")):
                game[three] = f.name
        if not game:
            sys.exit("No scripts in " + str(a.game))
    look, files, commits = Look(words, game), 0, 0
    if git(a.repo, "rev-parse", "--is-bare-repository").strip() != b"true":
        for name in filter(None, git(a.repo, "ls-files", "-z", "--cached", "--others", "--exclude-standard").decode().split("\0")):
            f = a.repo / name
            if f.is_symlink():
                look.bad.append(f"{name}: a link")
            elif f.is_file():
                files += 1
                look.file(name, name, f.read_bytes())
    elif not a.history:
        sys.exit("This repository has no files of its own to look at, so use --history")
    if a.history:
        if git(a.repo, "rev-parse", "--is-shallow-repository").strip() == b"true":
            sys.exit("Only a part of the history is here, so it can't be looked through")
        seen = set()
        old = set(subprocess.run(["git", "-C", str(a.repo), "rev-list", PUBLIC_WITH_IT], capture_output=True).stdout.decode().split())
        for commit in git(a.repo, "rev-list", "HEAD").decode().split():
            commits += 1
            who, _, said = git(a.repo, "show", "-s", "--format=%ae%n%ce%x00%an%n%cn%n%B", commit).decode("utf-8", "replace").partition("\0")
            if not all(NOREPLY.fullmatch(address) for address in who.split("\n")):
                look.bad.append(f"commit {commit[:12]}: an address that isn't a noreply one")
            look.text(f"commit {commit[:12]}, its words", SESSION_LINE.sub("", said) if commit in old else said)
            for line in filter(None, git(a.repo, "ls-tree", "-r", "-z", commit).decode().split("\0")):
                (mode, kind, blob), name = line.split("\t", 1)[0].split(), line.split("\t", 1)[1]
                if (blob, name) in seen:
                    continue
                seen.add((blob, name))
                if mode == "120000" or kind != "blob":
                    look.bad.append(f"{commit[:12]}:{name}: a link")
                    continue
                look.file(f"{commit[:12]}:{name}", name, git(a.repo, "cat-file", "blob", blob))
    print("\n".join(look.bad) if look.bad else f"{files} files and {commits} commits, nothing found that has to stay out")
    sys.exit(bool(look.bad))


main()
