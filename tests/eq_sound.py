#!/usr/bin/env python3
"""eq_sound.py [--link]: does the equalizer really change the sound, and by the right amount?
Plays tones to the device in use and measures what comes out. Needs PipeWire, WirePlumber
and eq.py running (tests/smoke-core.sh). --link: join it up by hand (old WirePlumber)."""
import json
import math
import os
import struct
import subprocess
import sys
import tempfile
import time
import wave

EQ = os.environ.get("EQ", "/usr/libexec/facet/eq.py")
LINK = "--link" in sys.argv
SINK = "test_speakers"
tmp = tempfile.mkdtemp()


def tone(f, left=1, right=1):
    p = os.path.join(tmp, "%d%s%s.wav" % (f, left, right))
    with wave.open(p, "wb") as w:
        w.setnchannels(2), w.setsampwidth(2), w.setframerate(48000)
        w.writeframes(b"".join(struct.pack("<hh", int(left * 3000 * math.sin(2 * math.pi * f * i / 48000)), int(right * 3000 * math.sin(2 * math.pi * f * i / 48000))) for i in range(48000 * 3)))
    return p


def loud(f, left=1, right=1, side=0):
    """how loud f comes out (dB), on the left or (side=1) the right"""
    rec = os.path.join(tmp, "out.wav")
    target = "vertex.equalizer" if LINK else None
    play = subprocess.Popen(["pw-play"] + (["--target", target] if target else []) + [tone(f, left, right)], stderr=subprocess.DEVNULL)
    time.sleep(1.0)
    if LINK:
        for c in ("FL", "FR"):
            subprocess.run(["pw-link", "vertex.equalizer.out:output_" + c, SINK + ":playback_" + c], stderr=subprocess.DEVNULL)
    # joined to the speakers' own monitor by hand: asked for by name, newer WirePlumbers hand
    # over the sound from before the equalizer
    r = subprocess.Popen(["pw-record", "-P", '{ node.autoconnect = false node.name = "eqtest" }', "--rate", "48000", "--channels", "2", "--format", "s16", rec], stderr=subprocess.DEVNULL)
    for c in ("FL", "FR"):
        for _ in range(40):
            if subprocess.run(["pw-link", SINK + ":monitor_" + c, "eqtest:input_" + c], stderr=subprocess.DEVNULL).returncode == 0:
                break
            time.sleep(0.05)
    time.sleep(1.3)
    r.send_signal(2)
    r.wait(5)
    play.terminate()
    play.wait()
    raw = open(rec, "rb").read()[44:]
    raw = raw[:len(raw) // 4 * 4]
    s = struct.unpack("<%dh" % (len(raw) // 2), raw)[side::2][-24000:]
    # just this tone, so nothing else counts
    a = sum(v * math.cos(2 * math.pi * f * i / 48000) for i, v in enumerate(s)) / len(s) * 2
    b = sum(v * math.sin(2 * math.pi * f * i / 48000) for i, v in enumerate(s)) / len(s) * 2
    return 20 * math.log10(max(1e-6, math.hypot(a, b)) / 3000)


def eq(*a):
    return subprocess.run([EQ, *a], capture_output=True, text=True, timeout=20)


bad = 0
for use in (["bass"] if LINK else ["off", "bass", "footsteps", "off"]):
    r = eq("use", use)
    time.sleep(2.5)
    st = json.loads(eq("status").stdout)
    print(use, "exit", r.returncode, r.stderr.strip(), "device", st["device"], "cut", st["cut"])
    for f in (62, 1000, 4000):
        sys.path.insert(0, os.path.dirname(EQ))
        import eq as m
        want = m.response(st["bands"], f) + m.cut(st["bands"]) if st["on"] else 0.0
        got = loud(f)
        ok = abs(got - want) < 0.7
        bad += not ok
        print("  %5d Hz: %+.1f dB, should be %+.1f %s" % (f, got, want, "" if ok else "WRONG"))
if True:                        # while it plays: a dragged slider is heard without a gap
    e = subprocess.Popen([EQ, "edit"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    e.stdin.write('{"use": "flat"}\n{"band": 5, "gain": -6}\n'); e.stdin.flush()
    print("edit", e.stdout.readline()[:60], json.loads(e.stdout.readline())["custom"])
    time.sleep(1.5)
    got = loud(1000)
    print("  after a drag: %+.1f dB, should be -6.0" % got)
    bad += abs(got + 6) > 0.7
    # 2.1: the two sides. What each comes out as, by the same sums eq.py uses
    def ask(**q):
        e.stdin.write(json.dumps(q) + "\n"); e.stdin.flush()
        r = json.loads(e.stdout.readline())
        time.sleep(1.2)
        return r
    ask(use="flat")
    for q in (dict(balance=-50), dict(balance=0, width=0), dict(width=160), dict(width=100, feed=True)):
        r = ask(**q)
        for side in (0, 1):
            own, other, turned, low = m.sides(r)[side]
            here, there = ((1, 0) if side == 0 else (0, 1))            # a tone on the left only, high enough that the lows don't count
            want = 20 * math.log10(max(1e-6, abs(here * own + there * (other - turned))))
            got = loud(4000, 1, 0, side)
            ok = abs(got - want) < 0.7 or (want < -22 and got < -22)
            bad += not ok
            print("  %s %s: %+.1f dB, should be %+.1f %s" % (q, "right" if side else "left", got, want, "" if ok else "WRONG"))
    ask(feed=False); ask(band=5, gain=-9)
    e.stdin.write('{"hold": true}\n'); e.stdin.flush(); e.stdout.readline(); time.sleep(1)
    held = loud(1000)
    e.stdin.write('{"hold": false}\n'); e.stdin.flush(); e.stdout.readline(); time.sleep(1)
    back = loud(1000)
    print("  comparing: %+.1f dB, then %+.1f" % (held, back))
    bad += held < -5 or abs(back + 9) > 0.7
    # the bars: what comes out, band by band
    play = subprocess.Popen(["pw-play"] + (["--target", "vertex.equalizer"] if LINK else []) + [tone(1000)], stderr=subprocess.DEVNULL)
    time.sleep(0.5)
    p = subprocess.Popen([EQ, "meter"], stdout=subprocess.PIPE, text=True)
    time.sleep(2)
    p.terminate()
    rows = [json.loads(x) for x in p.communicate()[0].splitlines()]
    play.terminate()
    row = max(rows, key=max) if rows else []
    print("  bars:", len(rows), row)
    bad += not LINK and (len(rows) < 5 or row.index(max(row)) != 5 or max(row) < 0.2)
    e.stdin.close()
print("EQ-SOUND-OK" if not bad else "EQ-SOUND-BAD")
sys.exit(bool(bad))
