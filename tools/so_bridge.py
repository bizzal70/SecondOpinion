#!/usr/bin/env python3
"""SO Bridge for the Steam Deck and Linux: SecondOpinion's report to the
clipboard and your AI's answer back into the game, with no keyboard.
(On Windows, use so_bridge.ps1: this does the same.)

Run it beside the game and leave it running:

    python3 so_bridge.py "/path/to/World of Warcraft/_forever_"

In the game, "Copy for me" saves the report and reloads; this puts it on the
clipboard. Copy your AI's answer, and this writes it where "Load answer"
finds it. It looks at the clipboard only for 2 hours after a copy, keeps
nothing from it but an SO-PLAN answer, and sends nothing anywhere.

It uses whichever clipboard tool is there: KDE's own (the Steam Deck's
Desktop Mode), wl-clipboard, xclip or xsel.
"""
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import time

ARMED = 2 * 3600      # how long after a copy the clipboard is watched
FRESH = 600           # a request older than this is left alone
STAMP_EVERY = 1800    # the game counts the helper as running for 40 minutes
START = re.compile(r"^[^\w\n]*SO-PLAN\s+\d", re.M)
FINISH = re.compile(r"^[^\w\n]*END\b", re.M)

STATE = pathlib.Path(os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local" / "state") / "so-bridge.json"


def write_whole(path, text):
    """Written whole or not at all: the game may reload at any moment."""
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(text, encoding="utf-8")
    os.replace(tmp, path)


TOC = """## Interface: 16001
## Title: SecondOpinion Plan
## Notes: Your AI's answers for SecondOpinion.
## Dependencies: SecondOpinion
"""


class Clipboard:
    """The first clipboard tool that works here."""

    def __init__(self):
        self.get, self.put, self.stdin, self.name = None, None, True, None
        qdbus = shutil.which("qdbus6") or shutil.which("qdbus")
        tools = []
        if qdbus:
            klipper = [qdbus, "org.kde.klipper", "/klipper"]
            tools.append(("KDE", klipper + ["getClipboardContents"], klipper + ["setClipboardContents"], False))
        tools += [
            ("wl-clipboard", ["wl-paste", "--no-newline"], ["wl-copy"], True),
            ("xclip", ["xclip", "-selection", "clipboard", "-o"], ["xclip", "-selection", "clipboard", "-i"], True),
            ("xsel", ["xsel", "--clipboard", "--output"], ["xsel", "--clipboard", "--input"], True),
        ]
        for name, get, put, stdin in tools:
            if not shutil.which(get[0]):
                continue
            if name == "KDE" and self.run(get) is None:
                continue        # Gaming Mode: KDE's clipboard isn't running
            self.name, self.get, self.put, self.stdin = name, get, put, stdin
            return

    @staticmethod
    def run(command, text=None):
        # Copy tools stay behind to hold the text, so their output isn't
        # waited for.
        out = subprocess.PIPE if text is None else subprocess.DEVNULL
        try:
            done = subprocess.run(command, input=None if text is None else text.encode(),
                                  stdout=out, stderr=subprocess.DEVNULL, timeout=5)
        except (OSError, subprocess.TimeoutExpired):
            return None
        return (done.stdout or b"").decode("utf-8", "replace") if done.returncode == 0 else None

    def read(self):
        return self.run(self.get) or ""

    def write(self, text):
        if self.stdin:
            return self.run(self.put, text) is not None
        return self.run(self.put + [text], "") is not None


def unlua(text):
    def one(match):
        code = match.group(1)
        if code.isdigit():
            return chr(int(code))
        return {"n": "\n", "t": "\t", "r": ""}.get(code, code)
    return re.sub(r"\\(\d{1,3}|.)", one, text)


def read_clip(path):
    """SecondOpinionDB.clip: (when, character, report) or None."""
    depth, clip, inside = 0, None, None
    at, char, lines = 0, None, []
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = line.strip()
        if clip is None:
            if depth == 1 and line == '["clip"] = {':
                clip = depth + 1
        elif inside is not None:
            found = re.match(r'"(.*)",(\s*-- \[\d+\])?$', line)
            if depth == inside and found:
                lines.append(unlua(found.group(1)))
        elif depth == clip:
            if line == '["lines"] = {':
                inside = depth + 1
            elif re.match(r'\["at"\] = \d+', line):
                at = int(re.search(r"= (\d+)", line).group(1))
            elif re.match(r'\["char"\] = "(.*)",', line):
                char = unlua(re.match(r'\["char"\] = "(.*)",', line).group(1))
        if line.endswith("{"):
            depth += 1
        if re.match(r"\},?(\s*-- \[\d+\])?$", line):
            depth -= 1
            if inside is not None and depth < inside:
                inside = None
            if clip is not None and depth < clip:
                break
    return (at, char, "\n".join(lines)) if char and lines else None


def is_answer(text):
    """Whether text ends in a finished answer, not the report's empty example."""
    starts = list(START.finditer(text))
    if not starts:
        return False
    last = text[starts[-1].start():]
    return bool(FINISH.search(last)) and "by: (your name" not in last


def digest(text):
    return hashlib.sha256(text.replace("\r", "").strip().encode()).hexdigest()


def game_running():
    for entry in pathlib.Path("/proc").glob("[0-9]*/cmdline"):
        try:
            if re.search(rb"[\\/]wow\.exe", entry.read_bytes(), re.I):
                return True
        except OSError:
            pass
    return False


class Bridge:
    def __init__(self, folder, clipboard, running=game_running):
        self.folder = pathlib.Path(folder)
        self.addons = self.folder / "Interface" / "AddOns"
        self.plan = self.addons / "SecondOpinionPlan"
        self.clipboard, self.running = clipboard, running
        self.stamped, self.seen_write = 0, None
        self.clip_at, self.armed_until, self.char = 0, 0, None
        self.known = set()      # texts already dealt with
        self.load_state()

    # Kept between runs: started again, it mustn't put an old report back
    # over an answer you've copied.
    def load_state(self):
        try:
            saved = json.loads(STATE.read_text(encoding="utf-8"))
            self.clip_at, self.armed_until = int(saved.get("clip_at", 0)), int(saved.get("armed_until", 0))
            self.char, self.known = saved.get("char"), set(saved.get("known", []))
        except (OSError, ValueError, TypeError, AttributeError):
            pass

    def save_state(self):
        try:
            STATE.parent.mkdir(parents=True, exist_ok=True)
            STATE.write_text(json.dumps({"clip_at": self.clip_at, "armed_until": self.armed_until,
                                         "char": self.char, "known": sorted(self.known)[-20:]}), encoding="utf-8")
        except OSError:
            pass

    def ensure_files(self, stamp):
        self.plan.mkdir(exist_ok=True)
        toc = self.plan / "SecondOpinionPlan.toc"
        listed = toc.read_text(encoding="utf-8") if toc.exists() else TOC
        missing = [name for name in ("Bridge.lua", "Paste.lua") if name not in listed.split()]
        if missing or not toc.exists():
            write_whole(toc, listed.rstrip("\n") + "\n" + "".join(name + "\n" for name in missing))
        paste = self.plan / "Paste.lua"
        if not paste.exists():
            write_whole(paste, "SecondOpinionPlanPaste = SecondOpinionPlanPaste or {}\n")
        if stamp or not (self.plan / "Bridge.lua").exists():
            write_whole(self.plan / "Bridge.lua",
                        "-- Written by SO Bridge while it runs on this computer.\n"
                        f"SecondOpinionBridge = {{ version = 1, seen = {stamp} }}\n")

    def saved_file(self):
        found = (self.folder / "WTF" / "Account").glob("*/SavedVariables/SecondOpinion.lua")
        return max(found, key=lambda path: path.stat().st_mtime, default=None)

    def write_answer(self, text, now):
        text, level = text.replace("\r", ""), 1
        while "]" + "=" * level + "]" in text:
            level += 1
        eq = "=" * level
        name = self.char.replace("\\", "\\\\").replace('"', '\\"')
        write_whole(self.plan / "Paste.lua",
                    "-- Your AI's answer, brought in by SO Bridge from the clipboard.\n"
                    "SecondOpinionPlanPaste = SecondOpinionPlanPaste or {}\n"
                    f'SecondOpinionPlanPaste["{name}"] = {{ at = {now}, text = [{eq}[\n{text}\n]{eq}] }}\n')

    def step(self):
        """One look. Returns what it did, or ""."""
        now, running = int(time.time()), self.running()
        stamp = 0
        if not running:
            self.stamped = 0
        elif now - self.stamped > STAMP_EVERY:
            self.stamped = stamp = now
        self.ensure_files(stamp)
        did = ""
        path = self.saved_file()
        written = path and (path, path.stat().st_mtime_ns)
        if written and written != self.seen_write:
            clip = read_clip(path)
            self.seen_write = written
            if clip and clip[0] > self.clip_at:
                copied = True
                if running and now - clip[0] < FRESH:
                    copied = self.clipboard.write(clip[2])
                    if copied:
                        self.known.add(digest(clip[2]))
                        self.char, self.armed_until = clip[1], now + ARMED
                        did = f"report for {self.char} put on the clipboard"
                    else:
                        self.seen_write = None      # the next look tries again
                        did = "couldn't put the report on the clipboard: trying again"
                if copied:
                    self.clip_at = clip[0]
                    self.save_state()
        if now < self.armed_until:
            text = self.clipboard.read()
            if is_answer(text) and digest(text) not in self.known:
                self.write_answer(text, now)
                self.known.add(digest(text))
                self.save_state()
                did = f"answer for {self.char} is ready: press Load answer in the game"
        return did


def main():
    if len(sys.argv) != 2 or not (pathlib.Path(sys.argv[1]) / "Interface" / "AddOns" / "SecondOpinion").is_dir():
        sys.exit('Say where the game is, the folder with SecondOpinion in Interface/AddOns:\n'
                 '  python3 so_bridge.py "/path/to/World of Warcraft/_forever_"')
    clipboard = Clipboard()
    if not clipboard.name:
        sys.exit("No clipboard tool found. On a Steam Deck run this in Desktop Mode; elsewhere install wl-clipboard or xclip.")
    print(f"SO Bridge is running (clipboard: {clipboard.name}). Leave this open; Ctrl+C stops it.")
    bridge = Bridge(sys.argv[1], clipboard)
    while True:
        try:
            did = bridge.step()
            if did:
                print(time.strftime("%H:%M:%S"), did, flush=True)
        except OSError as problem:
            print(time.strftime("%H:%M:%S"), problem, flush=True)
        time.sleep(2)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
