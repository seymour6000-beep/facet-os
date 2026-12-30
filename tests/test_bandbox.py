"""BandBox (2.2.0): the music engine and how the app is put into the system.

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
        self.assertEqual(len(bb.STYLES), 32)
        self.assertEqual(len(bb.DEMOS), 33)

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


class Upgrade(unittest.TestCase):
    """2.2: parts, key changes, the speed-up loop, harmony, written songs, charts and tracks."""

    def song(self, **kw):
        return bb.normalise(dict(dict(title="t", style="pop-rock", key="C", choruses=2, bars=["C", "Am", "F", "G"] * 4), **kw))

    def test_old_songs_still_open(self):
        s = bb.normalise(dict(title="Old", style="funk", bars=["E9"], soloist=dict(mode="solo", intensity=0.2)))
        self.assertEqual((s["marks"], s["keys"], s["tune"], s["soloist"]["harmony"]), ({}, "same", 0, "none"))
        s = bb.normalise(dict(bars=["C"] * 4, marks={"2": "B", "9": "B", "x": "A", "1": "Z", "-1": "B"}, keys="sideways"))
        self.assertEqual((s["marks"], s["keys"]), ({"2": "B"}, "same"))

    def test_parts(self):
        s = self.song(marks={"8": "B", "12": "A"})
        parts, _, bars = bb.arrange(s, "export")[2:5]
        chorus = [b for b in bars if b["section"] == "chorus" and b["chorus"] == 1]
        self.assertEqual("".join(b["part"] for b in chorus), "A" * 8 + "B" * 4 + "A" * 4)
        self.assertTrue(chorus[7]["fill"] and chorus[8]["crash"] and chorus[11]["fill"])
        drums = [p for p in parts if p.name == "drums"][0]
        a, b = chorus[4], chorus[9]
        inside = lambda x: {e[3] for e in drums.ev if x["start"] + 60 <= e[1] < x["start"] + x["ticks"] - 60}
        self.assertIn(bb.HHC, inside(a))
        self.assertIn(bb.RIDE, inside(b))
        self.assertNotIn(bb.HHC, inside(b))

    def test_key_changes(self):
        for how, want in (("same", [0, 0, 0]), ("last", [0, 0, 1]), ("step", [0, 1, 2]), ("fourths", [0, 5, 10])):
            bars = bb.arrange(self.song(keys=how, choruses=3), "export")[4]
            self.assertEqual([b["pieces"][0][2].root for b in bars if b["idx"] == 0], want, how)
            self.assertEqual(bars[-1]["pieces"][0][2].root, want[-1], "the ending is in the last key")
        s = self.song(keys="fourths", choruses=12)
        self.assertEqual(len({b["shift"] for b in bb.arrange(s, "export")[4] if b["idx"] == 0}), 12)

    def test_tune_moves_with_the_key(self):
        s = self.song(keys="last", choruses=2, intro=False, ending=False)
        s["soloist"]["mode"] = "melody"
        solo = [p for p in bb.arrange(s, "export")[2] if p.name == "soloist"][0]
        n = [e[3] % 12 for e in sorted(solo.ev, key=lambda e: e[1]) if e[0] == "n"]
        half = len(n) // 2
        self.assertEqual([(x + 1) % 12 for x in n[:half]], n[half:])

    def test_harmony_and_new_tune(self):
        s = self.song(intro=False, ending=False)
        s["soloist"]["mode"] = "melody"
        count = lambda x: len([e for p in bb.arrange(x, "export")[2] if p.name == "soloist" for e in p.ev if e[0] == "n"])
        notes = lambda x: [e[3] for p in bb.arrange(x, "export")[2] if p.name == "soloist" for e in p.ev if e[0] == "n"]
        for h in ("thirds", "octave"):
            two = bb.normalise(dict(s, soloist=dict(s["soloist"], harmony=h)))
            self.assertEqual(count(two), 2 * count(s), h)
        self.assertNotEqual(notes(s), notes(bb.normalise(dict(s, tune=5))))

    def test_speed_up_loop(self):
        s = self.song(tempo=120)
        bars = bb.arrange(s, ("train", 0, 1, 80))[4]
        self.assertEqual([b["speed"] for b in bars if b["idx"] == 0], [80, 85, 90, 95, 100, 100])
        tm = bb.tempo_map(s, bars)
        self.assertEqual([round(b) for _, b in tm], [96, 102, 108, 114, 120])
        self.assertAlmostEqual(bb.clock(tm, bars[1]["start"]), 4 * 60 / 96)
        self.assertAlmostEqual(bb.clock([(0, 120)], bb.TPB * 8), 4.0)

    def test_new_styles_keep_to_the_chord(self):
        for sid in bb.RECIPES:
            sid = [x["id"] for x in bb.STYLES if x["feel"] == sid][0]
            for chart in (["Cmaj7", "Am7 D7", "Dm7b5", "G7"], ["C5", "Ebdim7", "Fsus4", "Gaug"]):
                song, style, parts, mix, bars, bad, total = bb.arrange(bb.normalise(dict(title="t", style=sid, bars=chart, choruses=2)), "export")
                flat = [(b["start"] + beat * bb.TPB, c) for b in bars for beat, _, c in b["pieces"]]
                bass = [e for p in parts if p.name == "bass" for e in p.ev if e[0] == "n"]
                hits = 0
                for e in bass:
                    c = [c for t, c in flat if t <= e[1] + 40][-1]
                    hits += (e[3] - c.root) % 12 in {i % 12 for i in c.tones} | {9, 10, (c.bass - c.root) % 12}
                self.assertGreater(hits / len(bass), 0.8, (sid, chart))

    def test_a_chord_in_the_middle_of_a_bar_is_heard(self):
        for sid in bb.RECIPES:
            sid = [x["id"] for x in bb.STYLES if x["feel"] == sid][0]
            parts, _, bars = bb.arrange(bb.normalise(dict(style=sid, bars=["C F#"] * 4, choruses=1, intro=False, ending=False)), "export")[2:5]
            bass = [e for p in parts if p.name == "bass" for e in p.ev if e[0] == "n"]
            for b in bars:
                self.assertTrue(any(abs(e[1] - b["start"] - 960) < 40 and e[3] % 12 == 6 for e in bass), sid)

    def test_written_songs(self):
        for st in bb.STYLES:
            for seed in range(4):
                s = bb.compose(dict(style=st["id"], bars=["C"]), seed)
                self.assertEqual(s["style"], st["id"])
                self.assertIn(len(s["bars"]), (12, 16, 32))
                self.assertEqual(bb.arrange(s, "export")[5], [], (st["id"], s["bars"]))
                home = bb.parse_chord(s["bars"][-1].split()[0]) if st["group"] != "Blues" else bb.parse_chord(s["bars"][0])
                self.assertIsNotNone(home)

    def test_names_on_screen(self):
        c = bb.parse_chord("Am7/G").transposed(1)
        self.assertEqual((c.shown(False), c.shown(True)), ("A#m7/G#", "Bbm7/Ab"))
        self.assertEqual(bb.parse_chord("N.C.").shown(True), "N.C.")

    def test_chord_chart_pdf(self):
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, "c.pdf")
            bb.export_pdf(self.song(title="Caf\u00e9 (live) \u2603", bars=["C#m7b5 F#7(b9)", ""] * 60, marks={"8": "B"}), out)
            data = open(out, "rb").read()
            self.assertTrue(data.startswith(b"%PDF-1.4") and data.endswith(b"%%EOF\n"))
            self.assertIn(b"/Count 3", data)
            self.assertIn(b"F#7\\(b9\\)", data)
            at = int(data.rsplit(b"startxref", 1)[1].split()[0])
            self.assertEqual(data[at:at + 4], b"xref")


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
        self.assertEqual(len(info["styles"]), 32)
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


@unittest.skipUnless(bb.sound_ok()[0], "FluidSynth or the soundfont isn't installed here")
class Sound22(unittest.TestCase):
    def test_no_style_distorts(self):
        with tempfile.TemporaryDirectory() as home:
            for sid in ("synthwave", "house", "metal"):
                d = [x for x in bb.DEMOS if x["style"] == sid][0]
                r = run(["render"], bb.normalise(dict(d, choruses=1)), home)
                self.assertTrue(r["ok"], r)
                self.assertLess(bb.peak_of(r["wav"]), 0.99, sid)

    def test_speed_up_loop_plays_as_long_as_it_says(self):
        with tempfile.TemporaryDirectory() as home:
            s = bb.normalise(dict(bb.DEMOS[0]))
            s.update(loop=[0, 1], trainer=80)
            r = run(["render"], s, home)
            self.assertTrue(r["train"] and not r["loop"])
            with wave.open(r["wav"]) as w:
                self.assertAlmostEqual(w.getnframes() / w.getframerate(), r["duration"] + 0.4, delta=0.05)
            self.assertEqual(r["bars"][1][2], "80% speed")
            self.assertEqual(len(r["chords"]), 12)
            self.assertTrue(all(0 <= n[0] < n[1] for n in r["solo"]))

    def test_tracks_line_up(self):
        with tempfile.TemporaryDirectory() as home:
            r = run(["export-stems", os.path.join(home, "Song - tracks"), "new"], bb.normalise(dict(bb.DEMOS[12], choruses=1)), home)
            self.assertTrue(r["ok"], r)
            sizes = set()
            for f in r["files"]:
                with wave.open(os.path.join(r["path"], f)) as w:
                    sizes.add(w.getnframes())
                self.assertGreater(bb.peak_of(os.path.join(r["path"], f)), 0.01, f)
            self.assertEqual(len(sizes), 1)
            self.assertIn("Bass.wav", r["files"])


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
