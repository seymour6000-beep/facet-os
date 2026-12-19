"""BandBox (2.1.0): the music engine and how the app is put into the system.

Runs with the standard library only. When FluidSynth and a General MIDI
soundfont are installed (they are in the image; CI's test runner may not have
them), real takes are rendered and checked too.
"""
import importlib.util
import json
import os
import struct
import subprocess
import sys
import tempfile
import unittest
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HELPER = os.path.join(ROOT, "system_files/usr/libexec/facet/bandbox.py")
QS = os.path.join(ROOT, "system_files/usr/share/vertex/quickshell")
spec = importlib.util.spec_from_loader("bandbox", loader=None)
bb = importlib.util.module_from_spec(spec)
exec(compile(open(HELPER).read(), "bandbox.py", "exec"), bb.__dict__)


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return f.read()


def run(args, song=None, home=None):
    env = dict(os.environ)
    if home:
        env.update(HOME=home, XDG_CACHE_HOME=os.path.join(home, "cache"), XDG_CONFIG_HOME=os.path.join(home, "config"))
    r = subprocess.run([sys.executable, "-I", HELPER] + args, input=json.dumps(song) if song is not None else "",
                       capture_output=True, text=True, env=env, timeout=300)
    return json.loads(r.stdout)


class Chords(unittest.TestCase):
    def test_names_musicians_type(self):
        want = {
            "C": [0, 4, 7], "Cm": [0, 3, 7], "C-7": [0, 3, 7, 10], "Cm7": [0, 3, 7, 10], "C7": [0, 4, 7, 10],
            "Cmaj7": [0, 4, 7, 11], "CΔ": [0, 4, 7, 11], "C^7": [0, 4, 7, 11], "CM7": [0, 4, 7, 11],
            "Cm7b5": [0, 3, 6, 10], "Cø": [0, 3, 6, 10], "Cdim7": [0, 3, 6, 9], "Co7": [0, 3, 6, 9], "C°": [0, 3, 6],
            "Caug": [0, 4, 8], "C+": [0, 4, 8], "C6": [0, 4, 7, 9], "Cm6": [0, 3, 7, 9], "C6/9": [0, 4, 7, 9, 14],
            "C9": [0, 4, 7, 10, 14], "C13": [0, 4, 7, 10, 14, 21], "Cm9": [0, 3, 7, 10, 14], "Cmaj9": [0, 4, 7, 11, 14],
            "C7b9": [0, 4, 7, 10, 13], "C7#9": [0, 4, 7, 10, 15], "C7(b9)": [0, 4, 7, 10, 13], "C7#11": [0, 4, 7, 10, 18],
            "C7sus4": [0, 5, 7, 10], "Csus4": [0, 5, 7], "Csus2": [0, 2, 7], "Cadd9": [0, 4, 7, 14], "C5": [0, 7],
            "CmMaj7": [0, 3, 7, 11], "Cm(maj7)": [0, 3, 7, 11], "C7b5": [0, 4, 6, 10], "C7#5": [0, 4, 8, 10],
        }
        for name, tones in want.items():
            c = bb.parse_chord(name)
            self.assertIsNotNone(c, name)
            self.assertEqual(c.tones, tones, name)

    def test_roots_and_slash_bass(self):
        self.assertEqual(bb.parse_chord("Bb7").root, 10)
        self.assertEqual(bb.parse_chord("F#m7").root, 6)
        c = bb.parse_chord("G/B")
        self.assertEqual((c.root, c.bass), (7, 11))
        self.assertTrue(bb.parse_chord("N.C.").rest)

    def test_scales_fit_the_chord(self):
        self.assertEqual(bb.parse_chord("G7alt").scale, "altered")
        self.assertEqual(bb.parse_chord("A7b9").scale, "hwdim")
        self.assertEqual(bb.parse_chord("Dm7").scale, "dorian")
        self.assertEqual(bb.parse_chord("F#m7b5").scale, "locrian")
        self.assertEqual(bb.parse_chord("Cmaj7#11").scale, "lydian")

    def test_nonsense_is_refused(self):
        for bad in ("Xyz", "H7", "C7zz", "", "7", "Cmaj7/Q"):
            self.assertIsNone(bb.parse_chord(bad), bad)

    def test_transposing_the_chart(self):
        song = bb.normalise(dict(bb.DEMOS[0]))           # F blues
        out = bb.do_transpose(song, -3)
        self.assertEqual(out["key"], "D")
        self.assertEqual(out["bars"][:4], ["D7", "G7", "D7", "Am7 D7"])
        out = bb.do_transpose(song, 5)                   # to Bb: flats, not sharps
        self.assertEqual(out["key"], "Bb")
        self.assertEqual(out["bars"][1], "Eb7")
        self.assertEqual(bb.transpose_token("G/B", 2, False), "A/C#")
        self.assertEqual(out["transpose"], 0)


class Arranging(unittest.TestCase):
    def check_song(self, demo, mode="play"):
        song, style, parts, mix, bars, bad, total = bb.arrange(demo, mode)
        self.assertEqual(bad, [])
        names = {p.name for p in parts}
        for p in bb.PARTS:
            if song["parts"][p]["on"]:
                self.assertIn(p, names, "%s: %s is silent" % (demo["title"], p))
        for p in parts:
            notes = [e for e in p.ev if e[0] == "n"]
            self.assertTrue(notes, "%s: %s has no notes" % (demo["title"], p.name))
            for _, t, dur, pitch, vel in notes:
                self.assertTrue(0 <= t <= total + bb.TPB * 4, (p.name, t, total))
                self.assertGreater(dur, 0)
                self.assertTrue(0 <= pitch <= 127 and 1 <= vel <= 127)
            if p.name == "bass":
                self.assertTrue(all(24 <= e[3] <= 60 for e in notes), "bass out of range in " + demo["title"])
            if p.name == "soloist":
                lo, hi = bb.SOLO_RANGE[mix["soloist"][0]]
                self.assertTrue(all(lo - 2 <= e[3] <= hi + 2 for e in notes), "soloist out of range in " + demo["title"])
        return song, style, parts, bars, total

    def test_every_example_song_and_style(self):
        styles = set()
        for d in bb.DEMOS:
            song, style, parts, bars, total = self.check_song(bb.normalise(dict(d)))
            styles.add(style["id"])
            chorus_bars = [b for b in bars if b["section"] == "chorus"]
            self.assertEqual(len(chorus_bars), len(d["bars"]) * d["choruses"])
        self.assertEqual(styles, {s["id"] for s in bb.STYLES}, "every style has an example song")
        self.assertEqual(len(bb.STYLES), 17)
        self.assertEqual(len(bb.DEMOS), 18)

    def test_style_instruments_are_on_the_lists(self):
        for st in bb.STYLES:
            self.assertIn(st["kit"], [g for _, g in bb.INSTRUMENTS["drums"]], st["id"])
            for p, prog in st["inst"].items():
                self.assertIn(prog, [g for _, g in bb.INSTRUMENTS[p]], (st["id"], p))
        for _, prog in bb.INSTRUMENTS["soloist"]:
            self.assertIn(prog, bb.SOLO_RANGE)

    def test_any_chart_in_any_style(self):
        chart = ["Cmaj7", "Am7", "Dm7 G7", "C/E Ebdim7", "Dm7", "G7b9", "C6", "/"]
        for st in bb.STYLES:
            self.check_song(bb.normalise(dict(title="t", style=st["id"], bars=chart, choruses=2)))

    def test_new_take_changes_the_playing_not_the_melody(self):
        d = bb.normalise(dict(bb.DEMOS[0], choruses=3))
        a = bb.arrange(d, "export")[2]
        b = bb.arrange(dict(d, seed=99), "export")[2]
        pa = {p.name: p.ev for p in a}
        pb = {p.name: p.ev for p in b}
        self.assertNotEqual(pa["bass"], pb["bass"])
        head = lambda ev: [e[3] for e in ev if e[0] == "n"][:12]
        self.assertEqual(head(pa["soloist"]), head(pb["soloist"]), "the tune stays the same")

    def test_mute_solo_and_click(self):
        d = bb.normalise(dict(bb.DEMOS[10]))
        d["parts"]["bass"]["solo"] = True
        names = [p.name for p in bb.arrange(d, "play")[2]]
        self.assertEqual(names, ["bass"])
        d = bb.normalise(dict(bb.DEMOS[10], click=True))
        d["parts"]["drums"]["on"] = False
        parts = bb.arrange(d, "play")[2]
        drums = [p for p in parts if p.name == "drums"][0]
        self.assertTrue(any(e[3] in (76, 77) for e in drums.ev if e[0] == "n"), "the click still plays")

    def test_loop_section(self):
        d = bb.normalise(dict(bb.DEMOS[0]))
        song, style, parts, mix, bars, bad, total = bb.arrange(d, ("loop", 4, 7))
        self.assertEqual([b["idx"] for b in bars], [4, 5, 6, 7] * 3)

    def test_count_in_intro_and_ending(self):
        d = bb.normalise(dict(bb.DEMOS[0]))
        bars = bb.arrange(d, "play")[4]
        self.assertEqual([b["section"] for b in bars[:3]], ["count", "intro", "intro"])
        self.assertEqual([b["section"] for b in bars[-2:]], ["ending", "ending"])
        self.assertTrue(bars[-1]["final"])
        fast = bb.arrange(dict(d, tempo=220), "play")[4]
        self.assertEqual([b["section"] for b in fast[:2]], ["count", "count"])
        plain = bb.arrange(dict(d, countIn=False, intro=False, ending=False), "export")[4]
        self.assertEqual({b["section"] for b in plain}, {"chorus"})

    def test_empty_bars_and_slashes(self):
        d = bb.normalise(dict(title="t", style="pop-rock", bars=["C", "", "F G", "/ /", "Am / / G"]))
        chart, bad = bb.parse_chart(d, 4, 0)
        self.assertEqual(bad, [])
        self.assertEqual(chart[1][0][2].root, 0)                          # empty bar repeats C
        self.assertEqual([(b, l) for b, l, _ in chart[2]], [(0, 2), (2, 2)])
        self.assertEqual([(b, l) for b, l, _ in chart[4]], [(0, 3), (3, 1)])

    def test_bad_chords_are_reported(self):
        d = bb.normalise(dict(title="t", style="funk", bars=["E9", "Q7", "A9 Zz"]))
        bad = bb.arrange(d, "export")[5]
        self.assertEqual(bad, [dict(bar=1, chord="Q7"), dict(bar=2, chord="Zz")])

    def test_junk_settings_are_tidied(self):
        s = bb.normalise(dict(style="nope", tempo=9999, bars="x", choruses=99, parts=dict(bass="loud"), soloist=7, format="bandbox"))
        self.assertEqual(s["style"], "jazz-swing")
        self.assertEqual(s["tempo"], 320)
        self.assertEqual(s["choruses"], 12)
        self.assertTrue(s["bars"])
        self.assertNotIn("format", s)
        self.assertEqual(set(s["parts"]), set(bb.PARTS))

    def test_midi_file(self):
        d = bb.normalise(dict(bb.DEMOS[12]))
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "x.mid")
            bb.export_midi(d, path)
            data = open(path, "rb").read()
        self.assertEqual(data[:4], b"MThd")
        fmt, ntracks, tpb = struct.unpack(">HHH", data[8:14])
        self.assertEqual((fmt, tpb), (1, bb.TPB))
        self.assertEqual(ntracks, 1 + sum(1 for p in bb.PARTS if d["parts"][p]["on"]))
        self.assertEqual(data.count(b"MTrk"), ntracks)


class Files(unittest.TestCase):
    def test_save_open_remember(self):
        with tempfile.TemporaryDirectory() as home:
            song = bb.normalise(dict(bb.DEMOS[4]))
            song["parts"]["piano"]["inst"] = 4
            path = os.path.join(home, "My song.bbox")
            self.assertTrue(run(["save", path], song, home)["ok"])
            back = run(["load", path], None, home)["song"]
            self.assertEqual(back["bars"], song["bars"])
            self.assertEqual(back["parts"]["piano"]["inst"], 4)
            self.assertTrue(run(["save", path], back, home)["ok"], "an opened song saves again")
            self.assertEqual(json.load(open(path))["format"], "bandbox")
            self.assertIsNone(run(["last"], None, home)["song"])
            self.assertTrue(run(["remember"], back, home)["ok"])
            self.assertEqual(run(["last"], None, home)["song"]["title"], song["title"])
            self.assertFalse(run(["load", os.path.join(home, "missing.bbox")], None, home)["ok"])
            open(os.path.join(home, "junk.bbox"), "w").write("[1, 2]")
            self.assertFalse(run(["load", os.path.join(home, "junk.bbox")], None, home)["ok"])

    def test_info(self):
        info = run(["info"])
        self.assertTrue(info["ok"])
        self.assertEqual(len(info["styles"]), 17)
        self.assertEqual(len(info["keys"]), 24)
        self.assertEqual([p["id"] for p in info["parts"]], bb.PARTS)


@unittest.skipUnless(bb.sound_ok()[0], "FluidSynth or the soundfont isn't installed here")
class Sound(unittest.TestCase):
    def test_render_a_take(self):
        with tempfile.TemporaryDirectory() as home:
            r = run(["render"], bb.normalise(dict(bb.DEMOS[6])), home)
            self.assertTrue(r["ok"], r)
            with wave.open(r["wav"]) as w:
                secs = w.getnframes() / w.getframerate()
            self.assertAlmostEqual(secs, r["duration"] + 2.5, delta=0.6)
            self.assertEqual(len(r["bars"]), 2 + 2 + 8 * 4 + 2)       # 190 bpm: a two-bar count-in
            again = run(["render"], bb.normalise(dict(bb.DEMOS[6])), home)
            self.assertTrue(again["cached"])

    def test_loop_is_exactly_the_loop(self):
        with tempfile.TemporaryDirectory() as home:
            s = bb.normalise(dict(bb.DEMOS[0]))
            s["loop"] = [8, 11]
            r = run(["render"], s, home)
            self.assertTrue(r["loop"])
            with wave.open(r["wav"]) as w:
                secs = w.getnframes() / w.getframerate()
            self.assertAlmostEqual(secs, 4 * 4 * 60 / s["tempo"], delta=0.01)
            self.assertEqual([b[1] for b in r["bars"]], [8, 9, 10, 11])

    def test_export_wav(self):
        with tempfile.TemporaryDirectory() as home:
            out = os.path.join(home, "Song.wav")
            r = run(["export-wav", out], bb.normalise(dict(bb.DEMOS[9])), home)
            self.assertTrue(r["ok"], r)
            self.assertGreater(os.path.getsize(out), 1_000_000)


class Packaging(unittest.TestCase):
    def test_app_files(self):
        for p in ("usr/bin/facet-bandbox", "usr/libexec/facet/bandbox.py",
                  "usr/share/vertex/quickshell/facet-bandbox/shell.qml", "usr/share/vertex/quickshell/facet-bandbox/BandBox.qml",
                  "usr/share/icons/hicolor/scalable/apps/facet-bandbox.svg", "usr/share/icons/Facet/scalable/apps/facet-bandbox.svg",
                  "usr/share/icons/Facet/scalable/mimetypes/application-x-bandbox.svg", "usr/share/mime/packages/vertex-bandbox.xml"):
            self.assertTrue(os.path.isfile(os.path.join(ROOT, "system_files", p)), p)
        self.assertTrue(os.access(os.path.join(ROOT, "system_files/usr/bin/facet-bandbox"), os.X_OK))
        self.assertTrue(os.access(HELPER, os.X_OK))

    def test_start_menu_and_file_type(self):
        d = read("system_files/usr/share/applications/facet-bandbox.desktop")
        self.assertIn("Name=BandBox", d)
        self.assertIn("Exec=facet-bandbox %f", d)
        self.assertIn("band in a box", d)
        self.assertIn("MimeType=application/x-bandbox;", d)
        self.assertIn('<glob pattern="*.bbox"/>', read("system_files/usr/share/mime/packages/vertex-bandbox.xml"))
        self.assertIn("application/x-bandbox=facet-bandbox.desktop", read("system_files/usr/share/facet/mimeapps-facet.list"))

    def test_image_build(self):
        b = read("build_files/build.sh")
        self.assertIn("dnf5 -y install fluidsynth fluid-soundfont-gm", b)
        self.assertIn("/usr/share/vertex/quickshell/facet-bandbox/$f.qml", b)
        self.assertIn("update-mime-database /usr/share/mime", b)
        self.assertIn("/usr/libexec/facet/bandbox.py render", b)
        self.assertIn("/usr/bin/facet-bandbox", b)
        self.assertIn("qml_lint.mjs facet-bandbox", read("tests/run-all.sh"))
        self.assertIn("FACET-BANDBOX", read("tests/smoke-shell.sh"))

    def test_shared_qml_it_needs(self):
        q = read("system_files/usr/share/vertex/quickshell/facet-bandbox/BandBox.qml") + \
            read("system_files/usr/share/vertex/quickshell/facet-bandbox/Strip.qml")
        b = read("build_files/build.sh")
        line = [l for l in b.splitlines() if "facet-bandbox/$f.qml" in l or ("for f in" in l and "FSwitch" in l)]
        self.assertTrue(line)
        for comp in ("FButton", "FSlider", "FSwitch", "Glass"):
            if comp + " {" in q:
                self.assertIn(comp, " ".join(line + [b[b.index("BandBox (2.1.0)"):b.index("BandBox (2.1.0)") + 800]]), comp)


if __name__ == "__main__":
    unittest.main(verbosity=1)
