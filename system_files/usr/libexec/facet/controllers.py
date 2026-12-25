#!/usr/bin/python3 -I
"""Settings > Controllers (5.2): game controllers, wheels and joysticks, live.

  controllers.py            a line of JSON whenever something moves (at most 25 a second):
                            [{id, name, kind: pad|wheel|stick, down: [button…], axes: {name: -1..1 or 0..1}, battery, rumble}]
                            Ends when stdin closes. A line "rumble ID" on stdin shakes that one.

Only devices that are controllers are opened: one needs a joystick or controller button
AND an axis, so keyboards and mice are never read.
"""
import json
import os
import re
import select
import sys
import time

PAD = {304: "a", 305: "b", 307: "x", 308: "y", 310: "lb", 311: "rb", 312: "lt", 313: "rt", 314: "back", 315: "start", 316: "guide", 317: "ls", 318: "rs",
       544: "up", 545: "down", 546: "left", 547: "right"}
# PlayStation's and Nintendo's drivers go by where the button is (307 is the top one);
# Xbox's and most others go by the letter on it.
BY_PLACE = {307: "y", 308: "x"}
PAD_AXES = {0: "lx", 1: "ly", 3: "rx", 4: "ry", 2: "lt", 5: "rt", 16: "dx", 17: "dy"}
WHEEL_AXES = {0: "Steering", 1: "Clutch", 2: "Accelerator", 5: "Brake", 16: "D-pad across", 17: "D-pad up and down"}
NAMES = {0: "X", 1: "Y", 2: "Z", 3: "X turn", 4: "Y turn", 5: "Z turn", 6: "Throttle", 7: "Rudder", 8: "Wheel", 9: "Gas", 10: "Brake", 16: "D-pad across", 17: "D-pad up and down"}


def kind(caps, name):
    """pad, wheel, stick or "" (not a controller). caps: {type: [codes]}"""
    keys = set(caps.get(1, []))
    axes = {c[0] if isinstance(c, tuple) else c for c in caps.get(3, [])}
    if 0 not in axes or 330 in keys or 325 in keys or 320 in keys:        # touchpads, tablets
        return ""
    if re.search(r"wheel|racing|G(25|27|29|920|923)\b|driving force", name, re.I) and keys & set(range(288, 320)) | (keys & {336, 337}):
        return "wheel"
    if 304 in keys and 1 in axes:
        return "pad"
    if keys & set(range(288, 304)) and 1 in axes:
        return "stick"
    return ""


def level(v, lo, hi, trigger):
    if hi <= lo:
        return 0.0
    k = (v - lo) / (hi - lo)
    return round(max(0.0, min(1.0, k)) if trigger else max(-1.0, min(1.0, k * 2 - 1)), 3)


class Device:
    def __init__(self, d, k, caps):
        self.d, self.kind = d, k
        self.names = dict(PAD, **BY_PLACE) if d.info.vendor in (0x054C, 0x057E) else PAD
        self.down = set(d.active_keys())
        self.info = {c[0]: c[1] for c in caps.get(3, []) if isinstance(c, tuple)}
        self.raw = {c: i.value for c, i in self.info.items()}
        # a pedal that rests at its highest number counts the other way round
        self.flip = {c for c, i in self.info.items() if self.kind == "wheel" and c in (1, 2, 5) and i.max > i.min and (i.value - i.min) / (i.max - i.min) > 0.75}
        self.rumble = bool(caps.get(21))
        self.effect = None

    def battery(self):
        base = "/sys/class/input/%s/device/device" % os.path.basename(self.d.path)
        for d in (base + "/power_supply",):
            try:
                for n in os.listdir(d):
                    with open(os.path.join(d, n, "capacity")) as f:
                        return int(f.read())
            except (OSError, ValueError):
                pass
        return -1

    def state(self):
        axes = {}
        for c, i in self.info.items():
            if c > 17:
                continue
            if self.kind == "pad":
                n = PAD_AXES.get(c)
                if n:
                    # triggers rest at their lowest; on some pads 2 and 5 are the right stick
                    trig = n in ("lt", "rt") and i.min >= 0
                    axes[n] = level(self.raw[c], i.min, i.max, trig)
            else:
                n = (WHEEL_AXES if self.kind == "wheel" else NAMES).get(c, "Axis %d" % c)
                pedal = self.kind == "wheel" and c in (1, 2, 5)
                v = level(self.raw[c], i.min, i.max, pedal)
                axes[n] = round(1 - v, 3) if c in self.flip else v
        down = sorted(self.names.get(c, "") if self.kind == "pad" else str(c - 287 if c < 320 else c - 320 + 33) for c in self.down if c >= 288)
        return {"id": self.d.path, "name": self.d.name, "kind": self.kind, "down": [x for x in down if x], "axes": axes, "battery": self.battery(), "rumble": self.rumble}

    def shake(self):
        from evdev import ecodes, ff
        if not self.rumble:
            return
        try:
            if self.effect is None:
                r = ff.Rumble(strong_magnitude=0x9000, weak_magnitude=0xC000)
                self.effect = self.d.upload_effect(ff.Effect(ecodes.FF_RUMBLE, -1, 0, ff.Trigger(0, 0), ff.Replay(450, 0), ff.EffectType(ff_rumble_effect=r)))
            self.d.write(ecodes.EV_FF, self.effect, 1)
        except (OSError, AttributeError):
            self.rumble = False


def main():
    try:
        import evdev
    except ImportError:
        print("[]", flush=True)
        return 0
    devs, looked, said, sent, dirty, buf = {}, -9.0, None, 0.0, True, b""
    while True:
        now = time.monotonic()
        if now - looked > 2:
            looked = now
            for p in evdev.list_devices():
                if p in devs:
                    continue
                try:
                    d = evdev.InputDevice(p)
                    caps = d.capabilities()
                    k = kind(caps, d.name)
                    # Steam's made-up copy of a controller isn't one you can hold
                    if k and d.info.vendor != 0x28DE:
                        devs[p] = Device(d, k, caps)
                        dirty = True
                    else:
                        d.close()
                except OSError:
                    pass
        if dirty and now - sent >= 0.04:
            t = json.dumps([d.state() for d in devs.values()])
            if t != said:
                print(t, flush=True)
                said = t
            dirty, sent = False, now
        ready, _, _ = select.select([d.d for d in devs.values()] + [sys.stdin], [], [], 0.04 if dirty else 1.0)
        for r in ready:
            if r is sys.stdin:
                b = os.read(0, 256)
                if not b:
                    return 0
                buf += b
                *lines, buf = buf.split(b"\n")
                for line in lines:
                    w = line.decode("utf-8", "replace").split(" ", 1)
                    if len(w) == 2 and w[0] == "rumble" and w[1] in devs:
                        devs[w[1]].shake()
                continue
            d = devs[r.path]
            try:
                for e in r.read():
                    if e.type == 1:
                        (d.down.add if e.value else d.down.discard)(e.code)
                        dirty = True
                    elif e.type == 3 and e.code in d.raw:
                        d.raw[e.code] = e.value
                        dirty = True
            except OSError:
                devs.pop(r.path, None)
                dirty = True


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
