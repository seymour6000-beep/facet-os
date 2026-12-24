#!/usr/bin/python3 -I
"""Vertex Big screen (4.1): a game controller's buttons as words, one per line:
left right up down ok back options prev next pad (a controller is there) nopad

Runs only while Big screen is open. Reads game controllers and nothing else: a
device counts only if it has both a south button (A) and a stick, so keyboards
and mice are never opened for reading. Steam shows a second, made-up copy of a
controller next to the real one; the same press from both within a moment is
one press.
"""
import select
import sys
import time

BUTTONS = {304: "ok", 305: "back", 307: "options", 308: "options", 310: "prev", 311: "next",
           544: "up", 545: "down", 546: "left", 547: "right"}
SAME = 0.09                 # seconds: the same word again this fast is the same press
FIRST, AGAIN = 0.42, 0.14   # holding a direction


class Pads:
    def __init__(self, say):
        self.say = say
        self.last = {}          # word -> when
        self.held = {}          # (device, axis) -> word
        self.repeat = None      # (word, when next)

    def press(self, word, now):
        if now - self.last.get(word, -9) < SAME:
            return
        self.last[word] = now
        self.say(word)

    def key(self, code, value, now, dev=""):
        word = BUTTONS.get(code)
        if not word:
            return
        if word in ("left", "right", "up", "down"):
            self.direction((dev, code), word if value else None, now)
        elif value == 1:
            self.press(word, now)

    def axis(self, dev, code, value, lo, hi, now):
        """code 0/1 the left stick, 16/17 the D-pad."""
        mid, half = (lo + hi) / 2, max(1e-6, (hi - lo) / 2)
        v = (value - mid) / half
        words = ("left", "right") if code in (0, 16) else ("up", "down")
        old = self.held.get((dev, code))
        # past 60% counts; it has to come back under 40% before it's let go
        limit = 0.4 if old else 0.6
        self.direction((dev, code), words[0] if v < -limit else words[1] if v > limit else None, now)

    def direction(self, src, word, now):
        if self.held.get(src) == word:
            return
        if word is None:
            self.held.pop(src, None)
        else:
            self.held[src] = word
            self.press(word, now)
        if not self.held:
            self.repeat = None
        elif word is not None:
            self.repeat = (word, now + FIRST)

    def tick(self, now):
        if self.repeat and self.repeat[0] not in self.held.values():
            self.repeat = None
        if self.repeat and now >= self.repeat[1]:
            self.say(self.repeat[0])
            self.last[self.repeat[0]] = now
            self.repeat = (self.repeat[0], now + AGAIN)

    def gone(self, dev):
        for k in [k for k in self.held if k[0] == dev]:
            self.held.pop(k)
        self.tick(time.monotonic())


def is_pad(caps):
    """caps: {event type: [codes]} (EV_KEY 1, EV_ABS 3)"""
    absc = [c[0] if isinstance(c, tuple) else c for c in caps.get(3, [])]
    return 304 in caps.get(1, []) and 0 in absc and 1 in absc and 330 not in caps.get(1, [])     # 330: touchpads


def main():
    try:
        import evdev
    except ImportError:
        return 0

    def say(w):
        print(w, flush=True)

    pads, devs, ends, looked, shown = Pads(say), {}, {}, -9.0, None
    while True:
        now = time.monotonic()
        if now - looked > 2:                    # plugged in or switched on since
            looked = now
            for p in evdev.list_devices():
                if p in devs:
                    continue
                try:
                    d = evdev.InputDevice(p)
                    caps = d.capabilities()
                    if is_pad(caps):
                        devs[p] = d
                        ends[p] = {c[0]: (c[1].min, c[1].max) for c in caps[3] if isinstance(c, tuple)}
                    else:
                        d.close()
                except OSError:
                    pass
        if bool(devs) != shown:
            shown = bool(devs)
            say("pad" if shown else "nopad")
        wait = 2.0 if not pads.repeat else max(0.0, min(2.0, pads.repeat[1] - now))
        # (stdin closes when Big screen, or all of Vertex, goes away)
        ready, _, _ = select.select(list(devs.values()) + [sys.stdin], [], [], wait)
        now = time.monotonic()
        for d in ready:
            if d is sys.stdin:
                if not sys.stdin.buffer.raw.read(64):
                    return 0
                continue
            try:
                for e in d.read():
                    if e.type == 1:
                        pads.key(e.code, e.value, now, d.path)
                    elif e.type == 3 and e.code in (0, 1, 16, 17) and e.code in ends[d.path]:
                        pads.axis(d.path, e.code, e.value, *ends[d.path][e.code], now)
            except OSError:
                devs.pop(d.path, None)
                pads.gone(d.path)
        pads.tick(time.monotonic())


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
