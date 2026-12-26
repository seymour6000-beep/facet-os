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


def tone(f):
    p = os.path.join(tmp, "%d.wav" % f)
    with wave.open(p, "wb") as w:
        w.setnchannels(2), w.setsampwidth(2), w.setframerate(48000)
        w.writeframes(b"".join(struct.pack("<hh", *[int(3000 * math.sin(2 * math.pi * f * i / 48000))] * 2) for i in range(48000 * 3)))
    return p


def loud(f):
    rec = os.path.join(tmp, "out.wav")
    target = "vertex.equalizer" if LINK else None
    play = subprocess.Popen(["pw-play"] + (["--target", target] if target else []) + [tone(f)], stderr=subprocess.DEVNULL)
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
    s = struct.unpack("<%dh" % (len(raw) // 2), raw)[::2][-24000:]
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
if not LINK:                    # while it plays: a dragged slider is heard without a gap
    e = subprocess.Popen([EQ, "edit"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    e.stdin.write('{"use": "flat"}\n{"band": 5, "gain": -6}\n'); e.stdin.flush()
    print("edit", e.stdout.readline()[:60], json.loads(e.stdout.readline())["custom"])
    time.sleep(1.5)
    got = loud(1000)
    print("  after a drag: %+.1f dB, should be -6.0" % got)
    bad += abs(got + 6) > 0.7
    e.stdin.close()
print("EQ-SOUND-OK" if not bad else "EQ-SOUND-BAD")
sys.exit(bool(bad))
