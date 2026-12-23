#!/usr/bin/env python3
# BandBox (Vertex OS 2.1.0): the music engine behind the BandBox app.
#
# Type chords into a grid, pick a style, and a six-piece band (drums, bass,
# piano, guitar, strings and a soloist) plays along. This helper writes the
# band's parts as a MIDI file and turns it into sound with FluidSynth and the
# FluidR3 General MIDI soundfont. It only uses Python's standard library.
#
# Commands (song = JSON on stdin, answers = JSON on stdout):
#   info                     styles, instruments, demo songs, whether sound works
#   render                   song -> {"wav", "bars": [[seconds, chartBar, label], ...], ...}
#                            song may carry "loop": [fromBar, toBar] (chart bars, 0-based)
#   transpose SEMITONES      song -> song with the chart rewritten in the new key
#   load FILE                a .bbox file -> song
#   save FILE [new]          song -> .bbox file
#   export-midi FILE [new]   song -> MIDI file
#   export-wav FILE [new]    song -> WAV file
#                            "new": never over an existing file, use "FILE (2)" and so on
#   remember / last          keep / bring back the song you had open
import glob
import hashlib
import json
import os
import random
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import wave

TPB = 480                       # MIDI ticks per beat
RATE = 44100
FORMAT_VERSION = 1

# ---------------------------------------------------------------- notes and chords

LETTER = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
SHARPS = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
FLATS = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]
FLAT_KEYS = {"F", "Bb", "Eb", "Ab", "Db", "Gb", "Dm", "Gm", "Cm", "Fm", "Bbm", "Ebm"}

SCALES = {
    "ionian": [0, 2, 4, 5, 7, 9, 11], "lydian": [0, 2, 4, 6, 7, 9, 11],
    "dorian": [0, 2, 3, 5, 7, 9, 10], "aeolian": [0, 2, 3, 5, 7, 8, 10],
    "melodic": [0, 2, 3, 5, 7, 9, 11], "mixolydian": [0, 2, 4, 5, 7, 9, 10],
    "lyddom": [0, 2, 4, 6, 7, 9, 10], "mixob6": [0, 2, 4, 5, 7, 8, 10],
    "hwdim": [0, 1, 3, 4, 6, 7, 9, 10], "whdim": [0, 2, 3, 5, 6, 8, 9, 11],
    "altered": [0, 1, 3, 4, 6, 8, 10], "wholetone": [0, 2, 4, 6, 8, 10],
    "locrian": [0, 1, 3, 5, 6, 8, 10],
}


def parse_root(s):
    """'Bb7' -> (10, '7'); None if it doesn't start with a note name."""
    if not s or s[0].upper() not in LETTER:
        return None
    pc = LETTER[s[0].upper()]
    i = 1
    while i < len(s) and s[i] in "#b♯♭":
        pc += 1 if s[i] in "#♯" else -1
        i += 1
    return pc % 12, s[i:]


class Chord:
    __slots__ = ("root", "bass", "tones", "scale", "kind", "name", "ok", "rest")

    def __init__(self, root, bass, tones, scale, kind, name, ok=True, rest=False):
        self.root, self.bass, self.tones, self.scale = root, bass, tones, scale
        self.kind, self.name, self.ok, self.rest = kind, name, ok, rest

    def pcs(self, ivs):
        return [(self.root + i) % 12 for i in ivs]

    def has(self, iv):
        return iv in self.tones

    def third(self):
        for i in (4, 3, 5, 2):
            if i in self.tones:
                return i
        return 7

    def seventh(self):
        for i in (10, 11, 9):
            if i in self.tones:
                return i
        return None

    def transposed(self, n):
        return Chord((self.root + n) % 12, (self.bass + n) % 12, self.tones, self.scale,
                     self.kind, self.name, self.ok, self.rest)


def parse_quality(q):
    """Chord suffix -> (intervals, scale, kind), or None if it can't be read."""
    s = q.strip().replace("(", "").replace(")", "").replace(",", "").replace(" ", "")
    for a, b in (("−", "-"), ("♯", "#"), ("♭", "b"), ("Δ", "maj7"), ("°", "dim"), ("ø", "m7b5"),
                 ("min", "m"), ("mi", "m"), ("Maj", "maj"), ("MA", "maj"), ("Ma", "maj")):
        s = s.replace(a, b)
    s = s.replace("m7b5", "\x01")
    if s.startswith("^"):
        s = "maj" + (s[1:] if s[1:2].isdigit() else "7" + s[1:])
    s = s.replace("^", "maj")
    if s.startswith("M") and not s.startswith("Maj"):
        s = "maj" + s[1:]
    if s.startswith("-"):
        s = "m" + s[1:]
    if s.startswith("o"):
        s = "dim" + s[1:]
    if s.startswith("+"):
        s = "aug" + s[1:]
    s = s.replace("\x01", "m7b5").replace("7sus", "7sus").lower()

    third, fifth, seventh, ext = 4, 7, None, []
    kind = "maj"
    if s == "5":
        return [0, 7], "aeolian", "pow"
    if s.startswith("mmaj"):
        third, seventh, kind, s = 3, 11, "min", s[4:]
        if not s or s in ("7",):
            s = ""
    elif s.startswith("maj"):
        s = s[3:]
        if s[:1].isdigit() or s == "":
            seventh = 11 if s[:1] in ("7", "9", "1") else None
            if s.startswith("7"):
                s = s[1:]
            elif s[:1] in ("9", "1"):
                pass
            if seventh == 11 and s.startswith("9"):
                ext.append(14); s = s[1:]
            elif seventh == 11 and s.startswith("13"):
                ext += [14, 21]; s = s[2:]
            elif seventh == 11 and s.startswith("11"):
                ext += [14, 18]; s = s[2:]
        kind = "maj"
    elif s.startswith("m7b5"):
        third, fifth, seventh, kind, s = 3, 6, 10, "hdim", s[4:]
    elif s.startswith("dim"):
        s = s[3:]
        third, fifth, kind = 3, 6, "dim"
        if s.startswith("7"):
            seventh, s = 9, s[1:]
    elif s.startswith("aug"):
        s = s[3:]
        fifth, kind = 8, "aug"
    elif s.startswith("m") and not s.startswith("maj"):
        third, kind, s = 3, "min", s[1:]
        if s.startswith("maj7"):
            seventh, s = 11, s[4:]

    # numbers: 6, 69, 7, 9, 11, 13
    if s.startswith("69") or s.startswith("6/9"):
        ext += [9, 14]; s = s[3:] if s.startswith("6/9") else s[2:]
    elif s.startswith("6"):
        ext.append(9); s = s[1:]
    elif s.startswith("13"):
        seventh = seventh or (10 if kind != "maj" or third == 4 else 10)
        if kind == "maj" and seventh is None:
            seventh = 10
        ext += [14, 21]; s = s[2:]
        if kind == "maj":
            kind = "dom"
    elif s.startswith("11"):
        seventh = seventh or 10
        if kind == "maj":
            kind, third = "sus", 5
            ext += [14]
        else:
            ext += [14, 17]
        s = s[2:]
    elif s.startswith("9"):
        seventh = seventh or 10
        ext.append(14); s = s[1:]
        if kind == "maj":
            kind = "dom"
    elif s.startswith("7"):
        if seventh is None:
            seventh = 9 if kind == "dim" else 10
        s = s[1:]
        if kind == "maj":
            kind = "dom"
    if kind == "aug" and seventh == 10:
        kind = "dom"

    alt = False
    while s:
        for tok, fn in (("sus4", "s4"), ("sus2", "s2"), ("sus", "s4"), ("add9", "a9"), ("add2", "a9"),
                        ("add11", "a11"), ("alt", "alt"), ("b5", "b5"), ("#5", "#5"), ("+5", "#5"),
                        ("b9", "b9"), ("#9", "#9"), ("#11", "#11"), ("+11", "#11"), ("b13", "b13"),
                        ("2", "s2"), ("4", "s4"), ("+", "#5")):
            if s.startswith(tok):
                s = s[len(tok):]
                if fn == "s4":
                    third = 5; kind = "sus" if kind in ("maj", "dom") else kind
                elif fn == "s2":
                    third = 2; kind = "sus" if kind in ("maj", "dom") else kind
                elif fn == "a9":
                    ext.append(14)
                elif fn == "a11":
                    ext.append(17)
                elif fn == "alt":
                    alt = True; seventh = seventh or 10; kind = "dom"
                    ext = [e for e in ext if e not in (14, 21)] + [13, 15, 20]
                elif fn == "b5":
                    fifth = 6
                elif fn == "#5":
                    fifth = 8
                elif fn == "b9":
                    ext = [e for e in ext if e != 14] + [13]
                elif fn == "#9":
                    ext = [e for e in ext if e != 14] + [15]
                elif fn == "#11":
                    ext.append(18)
                elif fn == "b13":
                    ext = [e for e in ext if e != 21] + [20]
                break
        else:
            return None

    tones = [0]
    if third is not None:
        tones.append(third)
    tones.append(fifth)
    if seventh is not None:
        tones.append(seventh)
    for e in ext:
        if e not in tones:
            tones.append(e)

    # the scale a soloist or walking bass uses over it
    if kind == "maj":
        scale = "lydian" if 18 in tones else "ionian"
    elif kind == "min":
        scale = "melodic" if seventh == 11 else ("aeolian" if 20 in tones else "dorian")
    elif kind == "hdim":
        scale = "locrian"
    elif kind == "dim":
        scale = "whdim"
    elif kind == "aug":
        scale = "wholetone"
    elif kind == "sus":
        scale = "mixolydian"
    else:  # dominant
        if alt or (15 in tones and (20 in tones or 13 in tones)) or (fifth == 8 and 13 in tones):
            scale = "altered"
        elif 15 in tones:
            scale = "altered"
        elif 13 in tones:
            scale = "hwdim"
        elif 18 in tones:
            scale = "lyddom"
        elif fifth == 8 or fifth == 6:
            scale = "wholetone"
        elif 20 in tones:
            scale = "mixob6"
        else:
            scale = "mixolydian"
    return tones, scale, kind


def parse_chord(tok):
    """'Ebmaj7/G' -> Chord, or None when it isn't a chord name."""
    tok = tok.strip()
    if tok.upper() in ("NC", "N.C.", "N.C"):
        return Chord(0, 0, [0], "ionian", "rest", tok, rest=True)
    bass = None
    if "/" in tok and not tok.endswith("/9") and "6/9" not in tok:
        tok, b = tok.rsplit("/", 1)
        pb = parse_root(b)
        if pb is None or pb[1]:
            return None
        bass = pb[0]
    r = parse_root(tok)
    if r is None:
        return None
    root, suffix = r
    q = parse_quality(suffix)
    if q is None:
        return None
    tones, scale, kind = q
    return Chord(root, root if bass is None else bass, tones, scale, kind, tok)


def spell(pc, flats):
    return (FLATS if flats else SHARPS)[pc % 12]


def transpose_token(tok, n, flats):
    if tok in ("/", "%", "") or tok.upper().startswith("N.C") or tok.upper() == "NC":
        return tok
    main, slash = tok, ""
    if "/" in tok and "6/9" not in tok:
        main, slash = tok.rsplit("/", 1)
    r = parse_root(main)
    if r is None:
        return tok
    out = spell(r[0] + n, flats) + r[1]
    if slash:
        rb = parse_root(slash)
        out += "/" + (spell(rb[0] + n, flats) + rb[1] if rb else slash)
    return out


def parse_key(k):
    k = (k or "C").strip()
    minor = k.endswith("m") and len(k) > 1 and k[-2] != "a"
    r = parse_root(k[:-1] if minor else k)
    return (r[0] if r else 0), minor


def key_name(pc, minor):
    name = spell(pc, False) + ("m" if minor else "")
    flat = spell(pc, True) + ("m" if minor else "")
    return flat if flat in FLAT_KEYS else name


# ---------------------------------------------------------------- styles

# Parts and their MIDI channels. Drums are on the General MIDI drum channel.
PARTS = ["drums", "bass", "piano", "guitar", "strings", "soloist"]
CHANNEL = {"bass": 0, "piano": 1, "guitar": 2, "strings": 3, "soloist": 4, "drums": 9}
PAN = {"bass": 64, "piano": 50, "guitar": 80, "strings": 44, "soloist": 66, "drums": 64}
LABEL = {"drums": "Drums", "bass": "Bass", "piano": "Keys", "guitar": "Guitar", "strings": "Strings", "soloist": "Soloist"}

INSTRUMENTS = {
    "drums": [("Standard kit", 0), ("Room kit", 8), ("Power kit", 16), ("Jazz kit", 32), ("Brushes", 40), ("Electronic kit", 24)],
    "bass": [("Acoustic bass", 32), ("Fingered bass", 33), ("Picked bass", 34), ("Fretless bass", 35), ("Slap bass", 36), ("Synth bass", 38)],
    "piano": [("Grand piano", 0), ("Bright piano", 1), ("Electric piano", 4), ("Electric piano 2", 5), ("Honky-tonk piano", 3),
              ("Clavinet", 7), ("Jazz organ", 16), ("Percussive organ", 17), ("Rock organ", 18), ("Vibraphone", 11)],
    "guitar": [("Nylon guitar", 24), ("Steel acoustic", 25), ("Jazz guitar", 26), ("Clean electric", 27), ("Muted electric", 28),
               ("Overdrive guitar", 29), ("Distortion guitar", 30), ("Banjo", 105)],
    "strings": [("Strings", 48), ("Slow strings", 49), ("Synth strings", 50), ("Choir", 52), ("Warm pad", 89), ("Brass section", 61), ("Jazz organ", 16), ("Church organ", 19)],
    "soloist": [("Alto sax", 65), ("Tenor sax", 66), ("Soprano sax", 64), ("Trumpet", 56), ("Muted trumpet", 59), ("Trombone", 57),
                ("Flute", 73), ("Clarinet", 71), ("Vibraphone", 11), ("Harmonica", 22), ("Accordion", 21), ("Fiddle", 110),
                ("Clean guitar", 27), ("Overdrive guitar", 29), ("Distortion guitar", 30), ("Grand piano", 0), ("Brass section", 61), ("Synth lead", 81)],
}

# Where each soloist instrument sounds good (lowest, highest MIDI note).
SOLO_RANGE = {65: (61, 84), 66: (54, 79), 64: (62, 86), 56: (57, 82), 59: (57, 81), 57: (46, 72), 73: (65, 91), 71: (52, 84),
              11: (55, 84), 22: (60, 84), 21: (55, 81), 110: (60, 88), 27: (52, 81), 29: (52, 81), 30: (52, 81), 0: (55, 86), 61: (55, 81), 81: (55, 84)}
LEGATO = {11: 0.75, 0: 0.8, 27: 0.85, 29: 0.9, 30: 0.9}

STYLES = [
    # id, name, beats per bar, tempo, swing (8ths), swing16, kit, instruments, parts on, reverb
    dict(id="jazz-swing", name="Jazz Swing", group="Jazz", meter=4, tempo=160, swing=0.64, kit=32,
         inst=dict(bass=32, piano=0, guitar=26, strings=48, soloist=66), on=dict(strings=False), reverb=40, feel="swing"),
    dict(id="jazz-ballad", name="Jazz Ballad", group="Jazz", meter=4, tempo=66, swing=0.6, kit=40,
         inst=dict(bass=32, piano=0, guitar=26, strings=49, soloist=65), on=dict(guitar=False), reverb=60, feel="ballad"),
    dict(id="bebop", name="Bebop", group="Jazz", meter=4, tempo=230, swing=0.58, kit=32,
         inst=dict(bass=32, piano=0, guitar=26, strings=48, soloist=56), on=dict(strings=False, guitar=False), reverb=35, feel="bebop"),
    dict(id="jazz-waltz", name="Jazz Waltz", group="Jazz", meter=3, tempo=150, swing=0.62, kit=32,
         inst=dict(bass=32, piano=0, guitar=26, strings=48, soloist=11), on=dict(strings=False, guitar=False), reverb=45, feel="jwaltz"),
    dict(id="bossa-nova", name="Bossa Nova", group="Latin", meter=4, tempo=132, swing=0.5, kit=0,
         inst=dict(bass=32, piano=0, guitar=24, strings=49, soloist=73), on=dict(), reverb=45, feel="bossa"),
    dict(id="salsa", name="Salsa", group="Latin", meter=4, tempo=190, swing=0.5, kit=0,
         inst=dict(bass=33, piano=0, guitar=24, strings=61, soloist=56), on=dict(guitar=False, strings=False), reverb=35, feel="salsa"),
    dict(id="pop-ballad", name="Pop Ballad", group="Pop & Rock", meter=4, tempo=72, swing=0.5, kit=8,
         inst=dict(bass=33, piano=0, guitar=25, strings=49, soloist=27), on=dict(), reverb=55, feel="pballad"),
    dict(id="pop-rock", name="Pop Rock", group="Pop & Rock", meter=4, tempo=120, swing=0.5, kit=0,
         inst=dict(bass=34, piano=1, guitar=29, strings=48, soloist=30), on=dict(strings=False), reverb=30, feel="poprock"),
    dict(id="hard-rock", name="Hard Rock", group="Pop & Rock", meter=4, tempo=132, swing=0.5, kit=16,
         inst=dict(bass=34, piano=18, guitar=30, strings=48, soloist=30), on=dict(piano=False, strings=False), reverb=28, feel="hardrock"),
    dict(id="blues-shuffle", name="Blues Shuffle", group="Blues", meter=4, tempo=116, swing=0.67, kit=0,
         inst=dict(bass=33, piano=0, guitar=27, strings=16, soloist=22), on=dict(strings=False), reverb=35, feel="shuffle"),
    dict(id="slow-blues", name="Slow Blues", group="Blues", meter=4, tempo=58, swing=0.5, kit=8, triplet=True,
         inst=dict(bass=33, piano=0, guitar=27, strings=16, soloist=29), on=dict(guitar=False, strings=False), reverb=45, feel="slowblues"),
    dict(id="funk", name="Funk", group="Groove", meter=4, tempo=100, swing=0.5, swing16=0.54, kit=0,
         inst=dict(bass=36, piano=7, guitar=28, strings=61, soloist=65), on=dict(strings=False), reverb=25, feel="funk"),
    dict(id="disco", name="Disco", group="Groove", meter=4, tempo=120, swing=0.5, kit=0,
         inst=dict(bass=33, piano=4, guitar=28, strings=48, soloist=61), on=dict(), reverb=35, feel="disco"),
    dict(id="neo-soul", name="R&B / Neo Soul", group="Groove", meter=4, tempo=84, swing=0.5, swing16=0.6, kit=8,
         inst=dict(bass=33, piano=4, guitar=27, strings=89, soloist=65), on=dict(strings=False), reverb=45, feel="neosoul"),
    dict(id="reggae", name="Reggae", group="Groove", meter=4, tempo=76, swing=0.56, kit=0,
         inst=dict(bass=33, piano=17, guitar=28, strings=16, soloist=65), on=dict(strings=False), reverb=40, feel="reggae"),
    dict(id="country", name="Country", group="Country & Folk", meter=4, tempo=112, swing=0.5, kit=0,
         inst=dict(bass=33, piano=3, guitar=25, strings=48, soloist=110), on=dict(strings=False), reverb=30, feel="country"),
    dict(id="folk-waltz", name="Folk Waltz", group="Country & Folk", meter=3, tempo=120, swing=0.5, kit=40,
         inst=dict(bass=32, piano=0, guitar=25, strings=48, soloist=21), on=dict(), reverb=45, feel="fwaltz"),
]
STYLE = {s["id"]: s for s in STYLES}

DEMOS = [
    dict(title="Blue Monday Blues", style="jazz-swing", key="F", tempo=160, choruses=4,
         bars=["F7", "Bb7", "F7", "Cm7 F7", "Bb7", "Bdim7", "F7", "Am7 D7", "Gm7", "C7", "F7 D7", "Gm7 C7"]),
    dict(title="Amber Avenue", style="jazz-swing", key="Gm", tempo=132, choruses=3,
         bars=["Cm7", "F7", "Bbmaj7", "Ebmaj7", "Am7b5", "D7", "Gm7", "Gm7",
               "Am7b5", "D7", "Gm7", "Gm7", "Cm7 F7", "Bbmaj7 Ebmaj7", "Am7b5 D7", "Gm7"]),
    dict(title="Late Lamp", style="jazz-ballad", key="Eb", tempo=64, choruses=3,
         bars=["Ebmaj7 Cm7", "Fm7 Bb7", "Gm7 C7", "Fm7 Bb7", "Ebmaj7 Ab7", "Gm7 C7", "Fm7 Bb7", "Ebmaj7 Bb7"]),
    dict(title="Rhythm in Bb", style="bebop", key="Bb", tempo=220, choruses=3,
         bars=["Bb G7", "Cm7 F7", "Bb G7", "Cm7 F7", "Fm7 Bb7", "Eb Edim7", "Bb G7", "Cm7 F7",
               "Bb G7", "Cm7 F7", "Bb G7", "Cm7 F7", "Fm7 Bb7", "Eb Edim7", "Bb F7", "Bb",
               "D7", "D7", "G7", "G7", "C7", "C7", "F7", "F7",
               "Bb G7", "Cm7 F7", "Bb G7", "Cm7 F7", "Fm7 Bb7", "Eb Edim7", "Bb F7", "Bb"]),
    dict(title="Sunday Waltz", style="jazz-waltz", key="F", tempo=150, choruses=3,
         bars=["Fmaj7", "Gm7", "Am7", "Bbmaj7", "Gm7", "C7", "Fmaj7", "C7",
               "Fmaj7", "Bbmaj7", "Am7", "D7", "Gm7", "C7", "Fmaj7", "Gm7 C7"]),
    dict(title="Lagoa", style="bossa-nova", key="Dm", tempo=132, choruses=3,
         bars=["Dm7", "Dm7", "Em7b5", "A7b9", "Dm7", "Gm7 C7", "Fmaj7", "Em7b5 A7",
               "Bbmaj7", "Gm7", "Em7b5", "A7", "Dm7", "G7", "Em7b5", "A7b9"]),
    dict(title="Calle Ocho", style="salsa", key="Am", tempo=190, choruses=4,
         bars=["Am", "Dm", "G7", "Cmaj7", "Fmaj7", "Dm", "E7", "Am"]),
    dict(title="Paper Boats", style="pop-ballad", key="C", tempo=72, choruses=2,
         bars=["C", "G/B", "Am", "F", "C", "G", "F", "G", "Am", "F", "C", "G", "Am", "F", "Gsus4", "G"]),
    dict(title="Open Road", style="pop-rock", key="G", tempo=122, choruses=3,
         bars=["G", "D", "Em", "C", "G", "D", "C", "C", "Em", "C", "G", "D", "Em", "C", "D", "D"]),
    dict(title="Iron Sky", style="hard-rock", key="Em", tempo=134, choruses=3,
         bars=["E5", "E5", "G5 A5", "E5", "C5 D5", "E5", "G5 A5", "B5"]),
    dict(title="Saturday Shuffle", style="blues-shuffle", key="A", tempo=116, choruses=4,
         bars=["A7", "D7", "A7", "A7", "D7", "D7", "A7", "A7", "E7", "D7", "A7", "E7"]),
    dict(title="Midnight Train", style="slow-blues", key="G", tempo=58, choruses=3,
         bars=["G7", "C7", "G7", "G7", "C7", "C7", "G7", "E7", "Am7", "D7", "G7 E7", "Am7 D7"]),
    dict(title="Get Up Groove", style="funk", key="E", tempo=100, choruses=3,
         bars=["E9", "E9", "E9", "E9", "A9", "A9", "E9", "E9", "B7#9", "A9", "E9", "B7#9"]),
    dict(title="Mirror Ball", style="disco", key="Am", tempo=120, choruses=3,
         bars=["Am7", "D9", "Am7", "D9", "Fmaj7", "E7", "Am7", "E7"]),
    dict(title="Velvet Hour", style="neo-soul", key="Eb", tempo=82, choruses=3,
         bars=["Ebmaj9", "Dm7 G7#9", "Cm9", "Fm9 Bb13", "Ebmaj9", "Abmaj9", "Gm7 C7", "Fm9 Bb13"]),
    dict(title="Dusty Boots", style="country", key="G", tempo=112, choruses=3,
         bars=["G", "G", "C", "G", "G", "D", "D7", "G", "G", "C", "G", "Em", "D", "D7", "G", "G"]),
    dict(title="Harbour Lights", style="folk-waltz", key="D", tempo=120, choruses=3,
         bars=["D", "D", "G", "D", "Bm", "Em", "A7", "D", "D", "G", "D", "Bm", "G", "A7", "D", "D"]),
    dict(title="Island Morning", style="reggae", key="C", tempo=76, choruses=3,
         bars=["C", "F", "G", "F", "Am", "F", "G", "G"]),
]


def default_song():
    d = DEMOS[0]
    return normalise(dict(d))


def normalise(song):
    """Fill in anything missing so every song has every setting."""
    s = dict(song or {})
    st = STYLE.get(s.get("style")) or STYLE["jazz-swing"]
    s["style"] = st["id"]
    s["title"] = str(s.get("title") or "Untitled song")[:80]
    s["key"] = str(s.get("key") or "C")
    try:
        s["tempo"] = max(30, min(320, int(s.get("tempo") or st["tempo"])))
    except (TypeError, ValueError):
        s["tempo"] = st["tempo"]
    bars = s.get("bars")
    if not isinstance(bars, list) or not bars:
        bars = ["C"] * 8
    s["bars"] = [str(b)[:60] for b in bars][:256]
    s["choruses"] = max(1, min(12, int(s.get("choruses") or 3)))
    for k, dv in (("intro", True), ("ending", True), ("countIn", True), ("click", False)):
        s[k] = bool(s.get(k, dv))
    s["seed"] = int(s.get("seed") or 1)
    s["transpose"] = max(-11, min(11, int(s.get("transpose") or 0)))
    parts = s.get("parts") if isinstance(s.get("parts"), dict) else {}
    out = {}
    for p in PARTS:
        o = parts.get(p) if isinstance(parts.get(p), dict) else {}
        default_inst = st["kit"] if p == "drums" else st["inst"][p]
        inst = o.get("inst")
        valid = [prog for _, prog in INSTRUMENTS[p]]
        out[p] = dict(on=bool(o.get("on", st["on"].get(p, True))),
                      solo=bool(o.get("solo", False)),
                      vol=max(0.0, min(1.0, float(o.get("vol", 0.8)))),
                      inst=inst if inst in valid else None,
                      default=default_inst)
    s["parts"] = out
    so = s.get("soloist") if isinstance(s.get("soloist"), dict) else {}
    mode = so.get("mode") if so.get("mode") in ("head-solo", "melody", "solo") else "head-solo"
    s["soloist"] = dict(mode=mode, intensity=max(0.0, min(1.0, float(so.get("intensity", 0.5)))))
    keep = ("title", "style", "key", "tempo", "bars", "choruses", "intro", "ending", "countIn", "click",
            "seed", "transpose", "parts", "soloist")
    return {k: s[k] for k in keep}


# ---------------------------------------------------------------- the chart

def parse_chart(song, meter, shift):
    """Bars of text -> list of bars, each a list of (beat, beats, Chord); plus bad spots."""
    bars, bad = [], []
    tonic_pc, tonic_minor = parse_key(song["key"])
    prev = Chord(tonic_pc, tonic_pc, [0, 3, 7] if tonic_minor else [0, 4, 7],
                 "dorian" if tonic_minor else "ionian", "min" if tonic_minor else "maj", "")
    for i, text in enumerate(song["bars"]):
        toks = text.replace("|", " ").split()
        if not toks or toks == ["%"]:
            bars.append([(0, meter, prev)])
            continue
        toks = toks[:meter]
        n = len(toks)
        if n == 1:
            lens = [meter]
        elif n == meter:
            lens = [1] * n
        elif meter == 4 and n == 2:
            lens = [2, 2]
        elif meter == 4 and n == 3:
            lens = [2, 1, 1]
        elif meter == 3 and n == 2:
            lens = [2, 1]
        else:
            lens = [1] * n
        pieces, beat = [], 0
        for tok, ln in zip(toks, lens):
            if tok in ("/", ".", "-", "%"):
                if pieces:
                    b0, l0, c0 = pieces[-1]
                    pieces[-1] = (b0, l0 + ln, c0)
                else:
                    pieces.append((beat, ln, prev))
            else:
                c = parse_chord(tok)
                if c is None:
                    bad.append(dict(bar=i, chord=tok))
                    c = prev
                pieces.append((beat, ln, c))
                prev = c
            beat += ln
        bars.append(pieces)
    if shift:
        bars = [[(b, l, c.transposed(shift)) for b, l, c in bar] for bar in bars]
    return bars, bad


def first_chord(bars):
    return bars[0][0][2]


def intro_bars(chart, style, meter):
    """Two bars that lead into the song: a ii-V for jazz and Latin styles, a vamp otherwise."""
    c = first_chord(chart)
    if style["group"] in ("Jazz", "Latin") and not c.rest:
        two = Chord((c.root + 2) % 12, (c.root + 2) % 12, [0, 3, 7, 10], "dorian", "min", "")
        if c.kind == "min":
            two = Chord((c.root + 2) % 12, (c.root + 2) % 12, [0, 3, 6, 10], "locrian", "hdim", "")
        five = Chord((c.root + 7) % 12, (c.root + 7) % 12, [0, 4, 7, 10, 13 if c.kind == "min" else 14],
                     "hwdim" if c.kind == "min" else "mixolydian", "dom", "")
        if meter == 4:
            return [[(0, 4, c)], [(0, 2, two), (2, 2, five)]] if style["feel"] != "bossa" else [[(0, 4, two)], [(0, 4, five)]]
        return [[(0, 3, two)], [(0, 3, five)]]
    return [[(0, meter, c)], [(0, meter, c)]]


def build_timeline(song, style, mode):
    """Every bar the band will play, in order, with where fills and cymbal crashes go.

    mode: "play" (count-in, intro, choruses, ending), "export" (no count-in or click),
    or ("loop", a, b)."""
    meter = style["meter"]
    chart, bad = parse_chart(song, meter, song["transpose"])
    bars = []

    def add(pieces, section, idx, chorus):
        bars.append(dict(pieces=pieces, section=section, idx=idx, chorus=chorus, fill=False, crash=False, final=False))

    if isinstance(mode, tuple):
        a, b = max(0, mode[1]), min(len(chart) - 1, mode[2])
        if b < a:
            a, b = b, a
        for rep in range(3):                     # three copies; the middle one is kept
            for i in range(a, b + 1):
                add(chart[i], "loop", i, 1)
            bars[-1]["fill"] = (b - a) >= 1
            bars[-(b - a + 1)]["crash"] = True
    else:
        if mode == "play" and song["countIn"]:
            n = 2 if song["tempo"] >= 180 else 1
            for k in range(n):
                add([(0, meter, first_chord(chart))], "count", -1, 0)
                bars[-1]["countPart"] = k if n == 2 else 1
        if song["intro"]:
            for p in intro_bars(chart, style, meter):
                add(p, "intro", -1, 0)
            bars[-1]["fill"] = True
        for ch in range(1, song["choruses"] + 1):
            start = len(bars)
            for i, p in enumerate(chart):
                add(p, "chorus", i, ch)
                if (i + 1) % 8 == 0 and i != len(chart) - 1:
                    bars[-1]["fill"] = True
            bars[start]["crash"] = True
            bars[-1]["fill"] = True
        tonic = first_chord(chart)
        if song["ending"]:
            add([(0, meter, tonic)], "ending", -1, 99)
            bars[-1]["crash"] = True
            bars[-1]["fill"] = True
            add([(0, meter, tonic)], "ending", -1, 99)
            bars[-1]["final"] = True
            bars[-1]["crash"] = True
    t = 0
    for b in bars:
        b["start"] = t
        b["ticks"] = meter * TPB
        t += meter * TPB
    # Each piece gets an absolute start, length and the next chord.
    flat = []
    for bi, b in enumerate(bars):
        for beat, ln, c in b["pieces"]:
            flat.append(dict(t=b["start"] + beat * TPB, len=ln * TPB, chord=c, bar=bi, beat=beat))
    for i, p in enumerate(flat):
        p["next"] = flat[i + 1]["chord"] if i + 1 < len(flat) else p["chord"]
        p["nextT"] = flat[i + 1]["t"] if i + 1 < len(flat) else p["t"] + p["len"]
    by_bar = {}
    for p in flat:
        by_bar.setdefault(p["bar"], []).append(p)
    for bi, b in enumerate(bars):
        b["flat"] = by_bar.get(bi, [])
    return bars, flat, bad, t


# ---------------------------------------------------------------- helpers for parts

class Part:
    def __init__(self, name, rng):
        self.name = name
        self.ev = []           # ("n", t, dur, pitch, vel) | ("cc", t, num, val) | ("pb", t, val)
        self.rng = rng

    def note(self, t, dur, pitch, vel):
        if dur <= 0 or not 0 <= pitch <= 127:
            return
        self.ev.append(("n", int(t), int(dur), int(pitch), max(1, min(127, int(vel)))))

    def chord(self, t, dur, pitches, vel, roll=0, up=True):
        ps = sorted(pitches) if up else sorted(pitches, reverse=True)
        for i, p in enumerate(ps):
            self.note(t + i * roll, dur - i * roll, p, vel - (i * 3 if not up else 0))


def nearest(pc, ref, lo, hi):
    """The pitch with pitch class pc closest to ref, inside lo..hi."""
    best = None
    for p in range(lo, hi + 1):
        if p % 12 == pc % 12:
            if best is None or abs(p - ref) < abs(best - ref):
                best = p
    if best is None:
        best = lo + ((pc - lo) % 12)
    return best


def voice(pcs, lo, hi, prev, rng=None):
    """Stack the pitch classes into a close voicing inside lo..hi, moving as little as possible."""
    pcs = list(dict.fromkeys(p % 12 for p in pcs))
    cands = []
    for rot in range(len(pcs)):
        order = pcs[rot:] + pcs[:rot]
        for base in range(lo, hi + 1):
            if base % 12 != order[0]:
                continue
            notes = [base]
            for pc in order[1:]:
                n = notes[-1] + 1
                while n % 12 != pc:
                    n += 1
                notes.append(n)
            if notes[-1] <= hi:
                cands.append(notes)
    if not cands:
        return sorted(nearest(p, (lo + hi) // 2, lo - 6, hi + 6) for p in pcs)
    mid = (lo + hi) / 2

    def score(v):
        if prev:
            s = sum(min(abs(n - q) for q in prev) for n in v) + abs(sum(v) / len(v) - sum(prev) / len(prev)) * 0.5
            s += abs(sum(v) / len(v) - mid) * 0.25          # drift back toward the middle
        else:
            s = abs(sum(v) / len(v) - mid)
        return s + (rng.random() * 0.6 if rng else 0)
    return min(cands, key=score)


def colours(c, rich):
    """Which notes of a chord the keys and guitar play (intervals from the root)."""
    t = c.tones
    if c.kind == "pow":
        return [0, 7]
    if not rich:
        base = [i for i in t if i < 12]
        ext = [i for i in t if i >= 12]
        if len(base) < 4 and ext:
            base.append(ext[0])
        return base[:4]
    third = c.third()
    sev = c.seventh()
    if c.kind == "dim":
        return [0, 3, 6, 9]
    if c.kind == "hdim":
        return [3, 6, 10, 17]
    if c.kind == "aug" and sev is None:
        return [0, 4, 8, 14]
    nine = 13 if 13 in t else (15 if 15 in t else 14)
    if c.kind == "sus":
        return [5, 10, 14, 19] if sev else [0, 5, 7, 14]
    if sev is None:                               # triads become 6/9 sounds
        return [third, 7, 9, 14] if c.kind == "maj" else [third, 7, 9, 14]
    if c.kind == "dom":
        top = 20 if 20 in t else (21 if 21 in t or nine == 14 else 19)
        fifth = 8 if 8 in t else (6 if 6 in t else None)
        if fifth is not None:
            return [third, fifth, sev, nine]
        if 18 in t:
            return [third, sev, nine, 18]
        return [third, sev, nine, top]
    return [third, 7, sev, nine] if c.kind == "maj" or sev == 11 else [third, 7, sev, nine]


def scale_pitches(c, lo, hi, scale=None, root=None):
    sc = SCALES[scale or c.scale]
    r = c.root if root is None else root
    return [p for p in range(lo, hi + 1) if (p - r) % 12 in sc]


def chord_pitches(c, lo, hi):
    pcs = {(c.root + i) % 12 for i in c.tones}
    return [p for p in range(lo, hi + 1) if p % 12 in pcs]


# ---------------------------------------------------------------- drums

KICK, SIDE, SNARE, CLAP, HHC, HHP, HHO, CRASH, RIDE, BELL = 36, 37, 38, 39, 42, 44, 46, 49, 51, 53
TOMS = [50, 48, 47, 45, 43, 41]
VEL = {"X": 118, "x": 96, "o": 70, "g": 38, "-": 26}

# Patterns: one string per drum, one character per step (16 steps in 4/4,
# 12 in 3/4 and in the 12/8 slow blues). Two-bar patterns use "|".
DRUMS = {
    "swing": {RIDE: "x...x.o.x...x.o.", HHP: "....x.......x...", KICK: "-...-...-...-..."},
    "bebop": {RIDE: "x...x.o.x...x.o.", HHP: "....x.......x...", KICK: "-.......-......."},
    "ballad": {SNARE: "o.g.o.g.o.g.o.g.", HHP: "....x.......x...", KICK: "o.......-......."},
    "jwaltz": {RIDE: "x...x.o.x.o.", HHP: "....x...x...", KICK: "o..........."},
    "bossa": {SIDE: "x..x..x...x..x..|..x..x...x..x...", HHC: "o.g.o.g.o.g.o.g.", KICK: "x..xx..xx..xx..x"},
    "salsa": {56: "x.o.x.o.x.o.x.o.", 75: "....x...x.......|x.....x.....x...", 63: "..............xx",
              62: "....x.......x...", 64: "g.g.....g.g.....", KICK: "......x.....x..."},
    "pballad": {KICK: "x.......x.x.....", SNARE: "....x.......x...", HHC: "o.g.o.g.o.g.o.g."},
    "poprock": {KICK: "x.....x.x.x.....", SNARE: "....x.......x...", HHC: "x.o.x.o.x.o.x.o."},
    "hardrock": {KICK: "x.x...x.x.x...x.", SNARE: "....X.......X...", HHO: "x.o.x.o.x.o.x.o."},
    "shuffle": {KICK: "x.....o.x.....o.", SNARE: "....x.......x...", HHC: "x.o.x.o.x.o.x.o."},
    "slowblues": {RIDE: "xggxggxggxgg", SNARE: "...x.....x..", KICK: "x.....x....g"},
    "funk": {KICK: "x.x....x..x.....", SNARE: "....X..g.g..X..g", HHC: "xgogxgogxgogxgog"},
    "disco": {KICK: "x...x...x...x...", CLAP: "....x.......x...", SNARE: "....o.......o...", HHO: "..x...x...x...x.", HHC: "g.g.g.g.g.g.g.g."},
    "neosoul": {KICK: "x......x..x..g..", SIDE: "....x.......x...", HHC: "ogxgogxgogxgogxg"},
    "country": {KICK: "x.......x.......", SNARE: "gggxgggggggxgggg", HHC: "o.o.o.o.o.o.o.o."},
    "fwaltz": {KICK: "x...........", SNARE: "....g...g...", HHP: "....o...o..."},
    "reggae": {KICK: "........x.......", SIDE: "........x.......", HHC: "o.g.o.g.o.g.o.g."},
}


def step_ticks(style):
    steps = 12 if (style["meter"] == 3 or style.get("triplet")) else 16
    return steps, style["meter"] * TPB // steps


def drums_part(bars, style, song, rng, mode):
    part = Part("drums", rng)
    feel = style["feel"]
    pat = DRUMS[feel]
    steps, st = step_ticks(style)
    swing_jazz = feel in ("swing", "bebop", "jwaltz", "ballad")
    for bi, b in enumerate(bars):
        t0 = b["start"]
        if b["section"] == "count":
            beats = style["meter"]
            if b.get("countPart") == 0:
                for k in range(0, beats, 2):
                    part.note(t0 + k * TPB, 100, SIDE, 90)
            else:
                for k in range(beats):
                    part.note(t0 + k * TPB, 100, SIDE, 96 if k == 0 else 84)
            continue
        if b["final"]:
            part.note(t0, TPB * 4, CRASH, 112)
            part.note(t0, TPB, KICK, 110)
            if feel not in ("ballad",):
                part.note(t0, TPB, SNARE, 90)
            continue
        fill_steps = 0
        if b["fill"]:
            fill_steps = steps // (2 if rng.random() < 0.45 else 4)
            if b["section"] == "ending":
                fill_steps = steps // 2
        which = (b.get("idx", bi) if b.get("idx", -1) >= 0 else bi) % 2
        for drum, s in pat.items():
            line = s.split("|")[which if "|" in s else 0]
            for i, ch in enumerate(line[:steps]):
                if ch == "." or (fill_steps and i >= steps - fill_steps and drum not in (HHP, RIDE)):
                    continue
                v = VEL[ch] + rng.randint(-6, 6)
                # sections get a bit louder through the solos
                if b["section"] == "chorus" and 1 < b["chorus"] < song["choruses"]:
                    v += 4
                part.note(t0 + i * st, st, drum, v)
        # jazz: the drummer "comps" with snare and kick accents
        if swing_jazz and feel != "ballad" and not fill_steps:
            for k in range(style["meter"] * 2):
                if rng.random() < (0.13 if feel == "bebop" else 0.09):
                    part.note(t0 + k * 240 + (0 if k % 2 == 0 else 0), 120, SNARE if rng.random() < 0.7 else KICK,
                              rng.randint(46, 78))
        if feel in ("funk", "neosoul") and rng.random() < 0.3 and not fill_steps:
            part.note(t0 + 14 * st, st, SNARE, 34)
        if b["crash"]:
            part.note(t0, TPB * 2, CRASH, 100 if feel not in ("ballad", "pballad", "fwaltz") else 76)
            part.note(t0, TPB, KICK, 100)
        if fill_steps:
            drum_fill(part, t0 + (steps - fill_steps) * st, fill_steps, st, style, rng)
        if song.get("_click"):
            for k in range(style["meter"]):
                part.note(t0 + k * TPB, 80, 76 if k == 0 else 77, 100 if k == 0 else 80)
    return part


def drum_fill(part, t, n, st, style, rng):
    feel = style["feel"]
    if feel in ("ballad", "fwaltz", "pballad"):
        for i in range(0, n, 2):
            part.note(t + i * st, st, SNARE, 50 + i * 4)
        return
    if style.get("triplet") or style["meter"] == 3:
        sub = st
    elif feel in ("swing", "bebop", "shuffle", "jwaltz", "reggae"):
        sub = TPB // 3                      # triplets in swing styles
        n = n * st // sub
    else:
        sub = st
    kind = rng.random()
    for i in range(n):
        if kind < 0.4:
            drum = SNARE if i < n // 2 else TOMS[min(len(TOMS) - 1, (i - n // 2) * 2 // 2)]
        elif kind < 0.75:
            drum = TOMS[min(len(TOMS) - 1, i * len(TOMS) // max(1, n))]
        else:
            drum = SNARE if i % 2 == 0 else TOMS[(i // 2) % 3]
        if feel in ("swing", "bebop", "jwaltz") and rng.random() < 0.35:
            continue                            # jazz fills breathe
        part.note(t + i * sub, sub, drum, 70 + int(40 * i / max(1, n)) + rng.randint(-5, 5))
    if feel in ("salsa",):
        part.note(t + n * sub - sub, sub, 65, 100)


# ---------------------------------------------------------------- bass

def bass_part(bars, flat, style, song, rng):
    part = Part("bass", rng)
    feel = style["feel"]
    lo, hi = 28, 55
    prev = 40
    for p in flat:
        b = bars_by_index(bars, p["bar"])
        if b["section"] == "count" or p["chord"].rest:
            continue
        c, nc, t, ln = p["chord"], p["next"], p["t"], p["len"]
        if b["final"]:
            part.note(t, TPB * 3, nearest(c.bass, prev, 28, 45), 100)
            continue
        beats = ln // TPB
        two_feel = (feel == "swing" and b["section"] in ("intro",)) or \
                   (feel == "swing" and b["chorus"] == 1 and song["choruses"] > 2 and b["section"] == "chorus") or \
                   (feel == "ballad" and not (1 < b.get("chorus", 0) < song["choruses"]))
        if feel in ("swing", "bebop", "jwaltz", "ballad") and not two_feel and not (feel == "jwaltz" and b["chorus"] == 1):
            prev = walk(part, t, beats, c, nc, prev, rng, lo, hi, swing=True)
        elif feel in ("swing", "ballad", "jwaltz"):
            # two-feel: half notes (dotted half + walk-up in waltz)
            r = nearest(c.bass, prev, lo, hi)
            if style["meter"] == 3:
                part.note(t, ln - 40, r, 96)
            else:
                k = 0
                while k < beats:
                    if k == 0:
                        pitch = r
                    else:
                        pitch = approach(nc, r, rng, lo, hi) if k + 2 >= beats else nearest((c.root + 7) % 12, r, lo, hi)
                    part.note(t + k * TPB, min(2, beats - k) * TPB - 30, pitch, 94)
                    k += 2
            prev = r
        elif feel in ("shuffle", "slowblues"):
            r = nearest(c.bass, prev, 33, 48)
            third = c.third()
            seq = [0, third, 7, 9, 10, 9, 7, third] if c.kind in ("dom", "maj") else [0, 3, 7, 10, 12, 10, 7, 3]
            start_k = (p["beat"] + (b.get("idx", 0) % 2) * style["meter"]) % 8
            for k in range(beats):
                iv = seq[(start_k + k) % 8]
                part.note(t + k * TPB, TPB - 40, r + iv, 98 if k % 2 == 0 else 88)
                if feel == "slowblues" and k == beats - 1 and rng.random() < 0.5:
                    part.note(t + k * TPB + 320, 150, approach(nc, r, rng, lo, hi), 80)
            prev = r
        elif feel == "bossa":
            r = nearest(c.bass, prev, 31, 50)
            f = r + 7 if r + 7 <= 52 else r - 5
            for k in range(0, beats, 2):
                part.note(t + k * TPB, 700, r, 96)
                part.note(t + k * TPB + 720, 220 + (TPB if k + 2 < beats else 0), f, 86)
            prev = r
        elif feel == "salsa":
            r = nearest(c.bass, prev, 31, 50)
            nr = nearest(nc.bass, r, 31, 50)
            if beats >= 4:
                part.note(t + 720, 700, nearest((c.root + 7) % 12, r, 31, 52), 96)
                part.note(t + 1440, 720, nr, 100)             # anticipates the next chord
            else:
                part.note(t + 240, 200, r, 92)
                part.note(t + 480 * (beats - 1) + 240 if beats > 1 else t + 360, 240, nr, 96)
            prev = r
        elif feel in ("poprock", "hardrock"):
            r = nearest(c.bass, prev, 28, 47)
            for k in range(beats * 2):
                pitch = r
                if k == beats * 2 - 1 and nc.root != c.root and rng.random() < 0.5:
                    pitch = approach(nc, r, rng, 28, 52)
                part.note(t + k * 240, 200, pitch, 102 if k % 2 == 0 else 90)
            prev = r
        elif feel == "pballad":
            r = nearest(c.bass, prev, 31, 50)
            part.note(t, ln - (TPB if beats >= 4 and nc.root != c.root else 0) - 30, r, 92)
            if beats >= 4 and nc.root != c.root:
                part.note(t + ln - TPB, TPB - 30, approach(nc, r, rng, 31, 52) if rng.random() < 0.6 else nearest((c.root + 7) % 12, r, 31, 52), 82)
            prev = r
        elif feel == "funk":
            r = nearest(c.bass, prev, 28, 45)
            sev = c.seventh() or 7
            pats = [[(0, 0, 3, 115), (3, 0, 1, 50), (6, 12, 1, 100), (7, sev, 1, 90), (10, 0, 2, 105), (13, 12, 1, 95), (14, 7, 2, 85)],
                    [(0, 0, 2, 115), (2, 0, 1, 50), (4, 12, 1, 100), (7, 0, 2, 100), (10, 7, 1, 90), (11, sev, 1, 92), (12, 12, 2, 104), (15, 0, 1, 60)]]
            pat = pats[(b.get("idx", 0) + (1 if rng.random() < 0.3 else 0)) % 2]
            for step, iv, dur, v in pat:
                if step * 120 < ln:
                    part.note(t + step * 120, dur * 120 - 20, r + iv, v + rng.randint(-6, 4))
            prev = r
        elif feel == "disco":
            r = nearest(c.bass, prev, 28, 45)
            for k in range(beats * 2):
                part.note(t + k * 240, 180, r + (12 if k % 2 else 0), 100 if k % 2 == 0 else 92)
            prev = r
        elif feel == "neosoul":
            r = nearest(c.bass, prev, 28, 47)
            sev = c.seventh() or 7
            part.note(t, 580, r, 96)
            if beats >= 4:
                part.note(t + 7 * 120, 200, r + 12 if rng.random() < 0.5 else r + 7, 84)
                part.note(t + 10 * 120, 220, r + sev, 80)
                part.note(t + 14 * 120, 230, approach(nc, r, rng, 28, 50), 76)
            else:
                part.note(t + 600, 200, r + 7, 80)
            prev = r
        elif feel == "country":
            r = nearest(c.bass, prev, 31, 48)
            f = r + 7 if r + 7 <= 50 else r - 5
            for k in range(0, beats, 2):
                part.note(t + k * TPB, TPB - 40, r if k % 4 == 0 else f, 98)
            # walk up into a new chord
            if beats >= 4 and nc.root != c.root and rng.random() < 0.55:
                target = nearest(nc.bass, r, 31, 50)
                part.ev = [e for e in part.ev if not (e[0] == "n" and e[1] >= t + 2 * TPB and e[1] < t + ln)]
                steps_ = scale_pitches(c, 31, 52)
                path = [x for x in steps_ if (r < x < target) or (target < x < r)]
                path = path[:3] if target > r else list(reversed(path))[:3]
                part.note(t + 2 * TPB, TPB - 40, f, 96)
                for k, x in enumerate(path[-2:]):
                    part.note(t + (2 + k) * TPB, TPB - 40, x, 90)
            prev = r
        elif feel == "fwaltz":
            r = nearest(c.bass, prev, 31, 50)
            alt = (b.get("idx", 0) % 2 == 1)
            part.note(t, TPB * 2 - 40, r + 7 if alt and r + 7 <= 52 else r, 94)
            prev = r
        elif feel == "reggae":
            r = nearest(c.bass, prev, 28, 47)
            third = c.third()
            part.note(t, 640, r, 100)
            if beats >= 4:
                part.note(t + 720, 220, r + third, 86)
                part.note(t + 960, 220, r + 7, 90)
                part.note(t + 1440, 300, r + (12 if rng.random() < 0.5 else 7), 86)
            prev = r
        else:
            r = nearest(c.bass, prev, lo, hi)
            part.note(t, ln - 40, r, 95)
            prev = r
    return part


def bars_by_index(bars, i):
    return bars[i]


def approach(nc, cur, rng, lo, hi):
    target = nearest(nc.bass, cur, lo + 1, hi - 1)
    r = rng.random()
    if r < 0.45:
        return target + (1 if cur > target else -1)          # chromatic from the side we're coming from
    if r < 0.7:
        return target - 1 if target - 1 >= lo else target + 1
    five = nearest((nc.root + 7) % 12, target, lo, hi)
    return five if five != target else target + 2


def walk(part, t, beats, c, nc, prev, rng, lo, hi, swing=True):
    """Walking bass: root on the downbeat, chord and scale notes, then an approach note."""
    if beats <= 0:
        return prev
    root = nearest(c.bass, prev, lo + 2, hi - 2)
    if abs(root - prev) > 7:
        root = nearest(c.bass, (prev + 40) // 2, lo + 2, hi - 2)
    line = [root]
    if beats >= 2:
        target = approach(nc, root, rng, lo, hi) if nc is not c else None
        pool = scale_pitches(c, lo, hi)
        ct = set(chord_pitches(c, lo, hi))
        cur = root
        direction = 1 if root < 42 else -1
        if rng.random() < 0.3:
            direction = -direction
        inner = beats - (2 if target is not None else 1)
        for k in range(inner):
            cands = [p for p in pool if 0 < abs(p - cur) <= 5 and p != cur]
            if not cands:
                cands = [cur + direction * 2]

            def sc(p):
                s = 0
                if (p - cur) * direction < 0:
                    s += 3
                if p in ct and (k + 1) % 2 == 0:
                    s -= 2
                if p in ct:
                    s -= 1
                s += abs(p - cur) * 0.35
                if target is not None:
                    s += abs(p - target) * 0.08 * (k + 1)
                return s + rng.random() * 1.5
            cur = min(cands, key=sc)
            line.append(cur)
        if target is not None:
            if abs(target - line[-1]) > 7:
                target = line[-1] + (1 if target > line[-1] else -1)
            line.append(target)
    for k, p in enumerate(line[:beats]):
        v = 100 if k == 0 else (90 if k % 2 == 0 else 86)
        part.note(t + k * TPB, TPB - 30, max(lo, min(hi, p)), v + rng.randint(-5, 5))
        if swing and k > 0 and rng.random() < 0.06:
            part.note(t + k * TPB - 160, 120, max(lo, min(hi, p + rng.choice([-1, 1]))), 60)   # a skip note
    return line[min(len(line), beats) - 1]


# ---------------------------------------------------------------- keys, guitar, strings

def comp_part(name, bars, flat, style, song, rng):
    part = Part(name, rng)
    feel = style["feel"]
    prev = None
    lo, hi = 50, 74
    rich = feel in ("swing", "bebop", "ballad", "jwaltz", "bossa", "neosoul")
    for p in flat:
        b = bars[p["bar"]]
        if b["section"] == "count" or p["chord"].rest:
            continue
        c, t, ln = p["chord"], p["t"], p["len"]
        beats = ln // TPB
        v = voice(c.pcs(colours(c, rich)), lo, hi, prev, rng)
        prev = v
        solo_chorus = b["section"] == "chorus" and 1 < b["chorus"] < song["choruses"]
        if b["final"]:
            low = [nearest(c.root, 40, 36, 47)] if name == "piano" else []
            part.chord(t, TPB * 4, v + low, 82, roll=12)
            continue
        if feel in ("swing", "bebop", "jwaltz"):
            # Charleston-ish comping figures, sometimes pushed ahead of the beat
            figs4 = [[0], [1.5], [0, 2.5], [1.5, 3], [2.5], [0, 1.5], [0.5, 2], [3.5], [0, 2], [1, 2.5]]
            figs2 = [[0], [0.5], [1.5], [0, 1.5], []]
            figs3 = [[1, 2], [0], [1.5], [0, 2], [2], [1]]
            if style["meter"] == 3 and beats == 3:
                fig = rng.choice(figs3)
            else:
                fig = rng.choice(figs4 if beats >= 4 else figs2)
            if feel == "bebop" and rng.random() < 0.3:
                fig = fig[:1]
            density_skip = 0.15 if solo_chorus else 0.3
            for pos in fig:
                if rng.random() < density_skip and len(fig) > 1:
                    continue
                if pos >= beats:
                    continue
                dur = rng.choice([200, 260, 420]) if pos % 1 else rng.choice([300, 460, 700])
                part.chord(t + int(pos * TPB), dur, v, rng.randint(58, 76), roll=4)
        elif feel == "ballad":
            part.chord(t, ln - 20, v, 62, roll=18)
            if name == "piano":
                part.note(t, ln - 20, nearest(c.root, 43, 36, 50), 58)
                if beats >= 4 and rng.random() < 0.5:
                    arp = sorted(v)
                    for k, x in enumerate(arp[1:] + [arp[0] + 12]):
                        part.note(t + 2 * TPB + k * 240, 240, x + 12, 44)
        elif feel == "bossa":
            hits = [(0, 300), (720, 600), (1200, 220)] if (b.get("idx", 0) % 2 == 0) else [(240, 400), (960, 300), (1440, 400)]
            if name == "guitar":
                hits = [(0, 380), (720, 240), (1200, 240), (1680, 220)] if (b.get("idx", 0) % 2 == 0) else [(240, 240), (720, 240), (1200, 380), (1680, 240)]
                v = voice(c.pcs(colours(c, True)), 48, 67, None, None)
            for at, dur in hits:
                if at < ln:
                    part.chord(t + at, dur, v, 60 if name == "guitar" else 54, roll=5)
        elif feel == "salsa":
            # montuno: an octave-doubled two-bar figure in eighths
            base = nearest(c.root, 62, 57, 68)
            cyc = [7, 12, c.third() + 12, 7, 12 + 7, c.third() + 12, 12, 7] if b.get("idx", 0) % 2 == 0 else \
                  [c.third(), 7, 12, c.third() + 12, 7, 12, c.third(), 7]
            for k in range(beats * 2):
                x = base + cyc[k % 8] - 12
                part.note(t + k * 240, 200, x, 84 if k % 2 else 76)
                part.note(t + k * 240, 200, x + 12, 70)
        elif feel == "pballad":
            if name == "piano":
                low = nearest(c.bass, 40, 36, 48)
                part.note(t, ln - 30, low, 66)
                part.note(t, ln - 30, low + 12 if low + 12 < min(v) else low + 7, 54)
                arp = sorted(v)
                seq = arp + [arp[-1] + 3 if False else arp[0] + 12] + list(reversed(arp))[1:3]
                for k in range(beats * 2):
                    part.note(t + k * 240, 300, seq[k % len(seq)], 56 + (6 if k % 4 == 0 else 0))
            else:
                strum(part, t, beats, c, "D.DU.UDU", rng, 58)
        elif feel == "poprock":
            if name == "piano":
                for k in range(0, beats, 2):
                    part.chord(t + k * TPB, 2 * TPB - 40, v, 70)
            else:
                power_or_strum(part, t, beats, c, rng, "DDDDDDDD", 84)
        elif feel == "hardrock":
            if name == "guitar":
                r = nearest(c.root, 40, 38, 49)
                for k in range(beats * 2):
                    ring = (k == 0 and p["beat"] == 0)
                    dur = 400 if ring else 150
                    vel = 104 if k % 4 == 0 else 86
                    part.chord(t + k * 240, dur, [r, r + 7, r + 12], vel, roll=3)
            else:
                part.chord(t, ln - 30, v, 64)
        elif feel == "shuffle":
            if name == "guitar":
                r = nearest(c.root, 42, 38, 49)
                six = 9
                for k in range(beats):
                    top = 7 if (k + p["beat"]) % 2 == 0 else six
                    part.chord(t + k * TPB, 300, [r, r + top], 84, roll=2)
                    part.chord(t + k * TPB + 240, 200, [r, r + top], 70, roll=2)
            else:
                for k in range(beats):
                    if k % 2 == 1 or rng.random() < 0.2:
                        part.chord(t + k * TPB, 200, v, 66 + rng.randint(-4, 6))
                    if k == beats - 1 and rng.random() < 0.5:
                        part.chord(t + k * TPB + 240, 160, v, 60)
        elif feel == "slowblues":
            for k in range(beats):
                for j in range(3):
                    if name == "piano" or j == 0:
                        part.chord(t + k * TPB + j * 160, 150, v, 52 + (10 if j == 0 else 0), roll=2)
        elif feel == "funk":
            if name == "guitar":
                hv = voice(c.pcs(colours(c, True)), 60, 76, None, None)
                stabs = {2, 6, 10, 14} if b.get("idx", 0) % 2 == 0 else {2, 5, 10, 13}
                for k in range(beats * 4):
                    if k in stabs:
                        part.chord(t + k * 120, 90, hv, 92, roll=3)
                    else:
                        part.chord(t + k * 120, 30, hv[:2], 40, roll=2)      # muted scratch
            else:
                for at in ([240, 720, 1080, 1440] if b.get("idx", 0) % 2 == 0 else [0, 360, 960, 1320]):
                    if at < ln:
                        part.chord(t + at, 110, v, 84)
        elif feel == "disco":
            if name == "guitar":
                hv = voice(c.pcs(colours(c, False)), 62, 76, None, None)
                for k in range(beats * 4):
                    acc = k % 4 == 2
                    part.chord(t + k * 120, 60 if not acc else 100, hv if acc else hv[:2], 90 if acc else 46, roll=2)
            else:
                for k in range(beats):
                    part.chord(t + k * TPB + 240, 180, v, 70)
        elif feel == "neosoul":
            if name == "piano":
                part.chord(t, ln - 80, v, 60, roll=14)
                if beats >= 4 and rng.random() < 0.55:
                    part.chord(t + 3 * TPB + 240, 220, v, 52, roll=10)
            else:
                if rng.random() < 0.6:
                    hv = voice(c.pcs([c.third(), c.seventh() or 7]), 62, 76, None, None)
                    part.chord(t + 720, 220, hv, 58)
                    part.chord(t + 1440 if beats >= 4 else t + 960, 200, hv, 52)
        elif feel == "country":
            if name == "guitar":
                strum(part, t, beats, c, "B.DUb.DU", rng, 72)
            else:
                for k in range(beats):
                    if k % 2 == 1:
                        part.chord(t + k * TPB, 180, v, 70)
                    else:
                        part.note(t + k * TPB, 200, nearest(c.root, 48, 40, 52) + (7 if k % 4 == 2 else 0), 72)
                if rng.random() < 0.3:
                    top = max(v)
                    for j, x in enumerate([top + 2, top, top - 3]):
                        part.note(t + (beats - 1) * TPB + j * 160, 150, x + 12, 56)
        elif feel == "fwaltz":
            if name == "guitar":
                strum(part, t, beats, c, "B.D.DU", rng, 62)
            else:
                low = nearest(c.bass, 45, 38, 50)
                arp = sorted(v)
                part.note(t, ln - 30, low, 58)
                for k, x in enumerate((arp + arp)[:beats * 2][1:]):
                    part.note(t + (k + 1) * 240, 260, x, 50)
        elif feel == "reggae":
            hv = voice(c.pcs(colours(c, False)), 60, 74, None, None)
            if name == "guitar":
                for k in (1, 3):
                    if k < beats:
                        part.chord(t + k * TPB, 110, hv, 86, roll=2)
            else:                          # organ bubble
                lv = voice(c.pcs(colours(c, False)), 50, 64, None, None)
                for k in range(beats * 2):
                    if k % 2 == 1:
                        part.chord(t + k * 240, 150, lv if (k // 2) % 2 == 0 else hv, 60)
        else:
            part.chord(t, ln - 30, v, 64)
    return part


def strum(part, t, beats, c, pattern, rng, vel):
    """Guitar strumming: D = down, U = up, B/b = bass note (root / fifth), . = rest."""
    low = nearest(c.bass, 45, 40, 52)
    upper = voice(c.pcs(colours(c, False)), 52, 69, None, None)
    full = [low] + [x for x in upper if x > low + 4]
    slots = beats * 2
    pat = (pattern * 4)[:slots]
    for k, ch in enumerate(pat):
        at = t + k * 240
        if ch == "D":
            part.chord(at, 360, full, vel + rng.randint(-5, 5), roll=9)
        elif ch == "U":
            part.chord(at, 220, full[2:], vel - 14 + rng.randint(-5, 5), roll=7, up=False)
        elif ch == "B":
            part.note(at, 320, low, vel + 4)
        elif ch == "b":
            part.note(at, 320, low + 7 if low + 7 <= 55 else low - 5, vel)


def power_or_strum(part, t, beats, c, rng, pattern, vel):
    """Rock rhythm guitar: power chords in eighths, the off-beats a little lighter."""
    r = nearest(c.root, 43, 40, 51)
    for k in range(beats * 2):
        part.chord(t + k * 240, 200 if k % 2 else 230, [r, r + 7, r + 12], vel - (12 if k % 2 else 0), roll=3)


def strings_part(bars, flat, style, song, rng):
    part = Part("strings", rng)
    prev = None
    feel = style["feel"]
    for p in flat:
        b = bars[p["bar"]]
        if b["section"] == "count" or p["chord"].rest:
            continue
        c, t, ln = p["chord"], p["t"], p["len"]
        v = voice(c.pcs(colours(c, feel in ("ballad", "bossa", "neosoul", "jwaltz", "swing"))), 55, 79, prev, rng)
        prev = v
        vel = 50 if b["section"] != "chorus" or b["chorus"] in (1, song["choruses"]) else 58
        if b["final"]:
            part.chord(t, TPB * 4, v + [nearest(c.root, 48, 43, 54)], 64)
            continue
        if feel == "disco" and rng.random() < 0.25 and ln >= 4 * TPB:
            for k, x in enumerate(range(min(v), min(v) + 12, 2)):
                part.note(t + 3 * TPB + k * 80, 80, x + 12, 70)
        part.chord(t, ln + 20, v, vel)
    return part


# ---------------------------------------------------------------- soloist

def solo_scale(style, song, c, key_pc, key_minor):
    """Pitch classes a soloist uses over chord c."""
    feel = style["feel"]
    if feel in ("shuffle", "slowblues"):
        return [(key_pc + i) % 12 for i in (0, 3, 5, 6, 7, 10)], {(key_pc + 3) % 12, (key_pc + 6) % 12}
    if feel in ("poprock", "hardrock"):
        return [(key_pc + i) % 12 for i in ((0, 3, 5, 7, 10) if key_minor or c.kind == "pow" else (0, 2, 4, 7, 9))], {(key_pc + 3) % 12}
    if feel == "country":
        return [(key_pc + i) % 12 for i in (0, 2, 3, 4, 7, 9)], {(key_pc + 3) % 12}
    if feel in ("funk", "disco") and c.kind in ("dom", "min", "sus"):
        return [(c.root + i) % 12 for i in (0, 3, 4, 5, 7, 9, 10)], {(c.root + 3) % 12}
    return [(c.root + i) % 12 for i in SCALES[c.scale]], set()


def soloist_part(bars, flat, style, song, rng, prog, melody_seed):
    part = Part("soloist", rng)
    lo, hi = SOLO_RANGE.get(prog, (60, 84))
    legato = LEGATO.get(prog, 0.95)
    key_pc, key_minor = parse_key(song["key"])
    key_pc = (key_pc + song["transpose"]) % 12
    mode = song["soloist"]["mode"]
    inten = song["soloist"]["intensity"]
    bend_ok = prog in (22, 27, 29, 30, 110) and style["feel"] in ("shuffle", "slowblues", "poprock", "hardrock", "country")

    def chord_at(t):
        best = flat[0]
        for p in flat:
            if p["t"] <= t:
                best = p
            else:
                break
        return best["chord"]

    # Which bars get the melody, which get solos.
    sections = []
    cur = None
    for b in bars:
        if b["section"] in ("count", "intro") or b["final"]:
            kind = None
        elif b["section"] == "ending":
            kind = "end"
        elif b["section"] == "loop":
            kind = "solo" if mode != "melody" else "melody"
        else:
            ch, n = b["chorus"], song["choruses"]
            if mode == "melody":
                kind = "melody"
            elif mode == "solo":
                kind = "solo"
            elif n == 1:
                kind = "melody"
            elif ch == 1 or (ch == n and n >= 3):
                kind = "melody"
            else:
                kind = "solo"
        if cur is None or kind != cur[0] or (kind == "melody" and b["section"] == "chorus" and b["idx"] == 0):
            cur = [kind, b["start"], b["start"] + b["ticks"], []]
            sections.append(cur)
        else:
            cur[2] = b["start"] + b["ticks"]
        cur[3].append(b)

    mel = None
    for kind, t0, t1, sbars in sections:
        if kind == "melody":
            if mel is None:
                mel = make_melody(sbars, flat, style, song, random.Random(melody_seed), lo, hi, key_pc, key_minor, chord_at)
            base = sbars[0]["start"]
            for (dt, dur, pitch, vel) in mel:
                if base + dt < t1:
                    part.note(base + dt, int(dur * legato), pitch, vel)
        elif kind == "solo":
            improvise(part, t0, t1, style, song, rng, lo, hi, key_pc, key_minor, chord_at, inten, legato, bend_ok)
        elif kind == "end":
            # hold a pretty note over the last chord
            fb = [b for b in bars if b["final"]]
            if fb:
                c = fb[0]["pieces"][0][2]
                pitch = nearest((c.root + (c.third() if rng.random() < 0.5 else 0)) % 12, (lo + hi) // 2, lo, hi)
                part.note(fb[0]["start"], TPB * 4, pitch, 88)
                pre = sbars[-1]
                pitch2 = nearest((c.root + 7) % 12, pitch, lo, hi)
                part.note(pre["start"] + TPB * 2, TPB * 2 - 20, pitch2, 80)
    return part


def make_melody(sbars, flat, style, song, rng, lo, hi, key_pc, key_minor, chord_at):
    """A singable melody for one chorus, built from repeating two-bar ideas."""
    meter = style["meter"]
    if meter == 4:
        cells = [[(0, 2), (2, 2)], [(0, 1), (1, 1), (2, 2)], [(0, 1.5), (1.5, 0.5), (2, 2)], [(0, 3), (3, 1)],
                 [(0.5, 1), (1.5, 0.5), (2, 1), (3, 1)], [(0, 1), (1, 0.5), (1.5, 0.5), (2, 2)], [(1, 1), (2, 1), (3, 1)],
                 [(0, 0.5), (0.5, 0.5), (1, 1), (2, 1.5), (3.5, 0.5)]]
        ends = [[(0, 3)], [(0, 2), (2, 1)], [(0, 1), (1, 2.5)], [(0, 4)]]
    else:
        cells = [[(0, 2), (2, 1)], [(0, 1), (1, 1), (2, 1)], [(0, 1.5), (1.5, 0.5), (2, 1)], [(1, 1), (2, 1)], [(0, 3)]]
        ends = [[(0, 3)], [(0, 2)], [(0, 1), (1, 2)]]
    if style["feel"] in ("funk", "disco", "neosoul", "salsa", "reggae"):
        cells += [[(0.5, 0.5), (1, 0.5), (1.5, 1), (3, 0.5), (3.5, 0.5)][:5]] if meter == 4 else []
    ideas = [(rng.choice(cells), rng.choice(ends), [rng.choice([-2, -1, 1, 2, 0, 1, -1]) for _ in range(12)]) for _ in range(3)]
    plan = [0, 0, 1, 2]
    n = len(sbars)
    notes = []
    pitch = nearest(key_pc + (4 if not key_minor else 3), (lo + hi) // 2, lo, hi)
    base = sbars[0]["start"]
    for ph in range(0, n, 2):
        cell, end, contour = ideas[plan[(ph // 2) % 4]]
        last_phrase = ph + 2 >= n
        rhythm = [(o, d) for o, d in cell] + [(o + meter, d) for o, d in (ends[0] if last_phrase else end)]
        if ph + 1 >= n:
            rhythm = [(o, d) for o, d in end]
        bar_t = sbars[ph]["start"] - base
        for k, (o, d) in enumerate(rhythm):
            t = bar_t + int(o * TPB)
            c = chord_at(base + t)
            if c.rest:
                continue
            strong = (o % 2 == 0) if meter == 4 else (o % 3 == 0)
            pool = scale_pitches(c, lo, hi)
            if strong or d >= 2:
                pool = chord_pitches(c, lo, hi) or pool
            want = pitch + contour[k % len(contour)] * 2
            if last_phrase and k == len(rhythm) - 1:
                pool = [p for p in range(lo, hi + 1) if p % 12 == key_pc] or pool
            pitch = min(pool, key=lambda p: abs(p - want) + (0.5 if p == pitch else 0) + rng.random() * 0.4)
            # pull back toward the middle so it never climbs out of range
            mid = (lo + hi) / 2
            if abs(pitch - mid) > 9:
                pitch = min(pool, key=lambda p: abs(p - (pitch + (mid - pitch) * 0.5)))
            notes.append((t, int(d * TPB), pitch, 92 + rng.randint(-6, 6) + (6 if strong else 0)))
    return notes


def improvise(part, t0, t1, style, song, rng, lo, hi, key_pc, key_minor, chord_at, inten, legato, bend_ok):
    feel = style["feel"]
    if style.get("triplet"):
        units = [160, 160, 320, 480]
    elif feel in ("funk", "neosoul", "ballad", "pballad"):
        units = [240, 120, 120, 480] if inten > 0.4 else [240, 480, 240]
    elif feel in ("swing", "bebop", "jwaltz", "shuffle"):
        units = [240, 240, 240, 480, 160] if inten > 0.3 else [240, 480, 480]
    else:
        units = [240, 240, 480, 120] if inten > 0.5 else [240, 480, 480, 960]
    t = t0 + rng.choice([0, 240, 480])
    mid = (lo + hi) // 2
    pitch = nearest(key_pc, mid, lo, hi)
    direction = rng.choice([-1, 1])
    while t < t1 - 240:
        # one phrase, then a breath
        phrase_len = int(TPB * rng.uniform(2, 4 + 5 * inten))
        end = min(t1 - 120, t + phrase_len)
        unit = rng.choice(units)
        if feel == "bebop":
            unit = 240
        triplet_run = unit == 160 and not style.get("triplet")
        while t < end:
            c = chord_at(t)
            if c.rest:
                t += TPB
                continue
            pcs, blue = solo_scale(style, song, c, key_pc, key_minor)
            pool = [p for p in range(lo, hi + 1) if p % 12 in pcs]
            ct = chord_pitches(c, lo, hi)
            on_beat = t % TPB == 0
            if on_beat and rng.random() < 0.6 and ct and feel not in ("shuffle", "slowblues", "poprock", "hardrock"):
                cands = [p for p in ct if 0 < abs(p - pitch) <= 4] or [min(ct, key=lambda p: abs(p - pitch))]
                nxt = min(cands, key=lambda p: ((p - pitch) * direction < 0) * 2 + abs(p - pitch) * 0.3 + rng.random())
            else:
                steps_ = [p for p in pool if 0 < (p - pitch) * direction <= 4]
                if not steps_ or rng.random() < 0.12:
                    direction = -direction
                    steps_ = [p for p in pool if 0 < (p - pitch) * direction <= 4] or pool
                if rng.random() < 0.15 * (1 + inten):
                    steps_ = [p for p in pool if 4 < abs(p - pitch) <= 9] or steps_     # a leap
                nxt = rng.choice(steps_[:2]) if steps_ else pitch
            if nxt >= hi - 2:
                direction = -1
            elif nxt <= lo + 2:
                direction = 1
            # bebop enclosure into chord tones on the beat
            last_on = max((e[1] for e in part.ev if e[0] == "n"), default=-10 ** 9)
            if feel in ("bebop", "swing") and on_beat and rng.random() < 0.15 * inten and t - 240 >= t0 and last_on < t - 240:
                part.note(t - 240, 110, nxt + 1, 70)
                part.note(t - 120, 110, nxt - 1, 70)
            pitch = nxt
            dur = unit
            if triplet_run:
                dur = 160
            if rng.random() < 0.12:
                dur = unit * 2
            vel = 82 + int(inten * 16) + rng.randint(-8, 8) + (8 if pitch > mid + 5 else 0) + (6 if not on_beat and feel in ("swing", "bebop") else 0)
            if bend_ok and pitch % 12 in blue and rng.random() < 0.5:
                part.ev.append(("pb", t, -4096))
                for k, val in enumerate((-2900, -1600, -500, 0)):
                    part.ev.append(("pb", t + 25 * (k + 1), val))
                part.note(t, int(dur * legato), pitch, vel)
                part.ev.append(("pb", t + dur, 0))
            else:
                part.note(t, int(dur * legato), pitch, vel)
            t += dur
            if triplet_run and (t - t0) % TPB == 0 and rng.random() < 0.5:
                triplet_run = False
                unit = 240
        # land the phrase on a long note
        c = chord_at(max(t0, t - 1))
        ct = chord_pitches(c, lo, hi)
        if ct and part.ev:
            for i in range(len(part.ev) - 1, -1, -1):
                e = part.ev[i]
                if e[0] == "n":
                    land = min(ct, key=lambda p: abs(p - e[3]))
                    part.ev[i] = ("n", e[1], max(e[2], int(TPB * 1.4)), land, e[4])
                    pitch = land
                    t = e[1] + max(e[2], int(TPB * 1.4))
                    break
        t += int(TPB * rng.uniform(1.0, 3.0 - 1.5 * inten))
        t = (t // 240) * 240


# ---------------------------------------------------------------- timing: swing and feel

def make_groove(style):
    s8 = style.get("swing", 0.5)
    s16 = style.get("swing16", 0.5)
    triplet = style.get("triplet")

    def sw(t):
        beat, r = divmod(t, TPB)
        if not triplet and s8 > 0.5:
            sp = TPB * s8
            r = r * sp / 240 if r <= 240 else sp + (r - 240) * (TPB - sp) / 240
        elif not triplet and s16 > 0.5:
            half, rr = divmod(r, 240)
            sp = 240 * s16
            rr = rr * sp / 120 if rr <= 120 else sp + (rr - 120) * (240 - sp) / 120
            r = half * 240 + rr
        return int(round(beat * TPB + r))
    return sw


def finish(part, sw, rng, loose, lay_back=0):
    out = []
    for e in part.ev:
        if e[0] == "n":
            _, t, dur, p, v = e
            on = sw(t)
            off = sw(t + dur)
            if part.name != "drums" or loose:
                j = rng.randint(-loose, loose) if loose else 0
                on += j + lay_back
                off += j + lay_back
            on = max(0, on)
            out.append(("n", on, max(20, off - on), p, v))
        else:
            out.append((e[0], max(0, sw(e[1])), e[2]) if e[0] == "pb" else (e[0], max(0, sw(e[1])), e[2], e[3]))
    part.ev = out


# ---------------------------------------------------------------- MIDI file

def vlq(n):
    out = [n & 0x7F]
    n >>= 7
    while n:
        out.append((n & 0x7F) | 0x80)
        n >>= 7
    return bytes(reversed(out))


def track_bytes(events):
    """events: (tick, order, bytes). Returns an MTrk chunk."""
    events.sort(key=lambda e: (e[0], e[1]))
    data = bytearray()
    last = 0
    for t, _, msg in events:
        data += vlq(max(0, t - last)) + msg
        last = max(last, t)
    data += vlq(0) + b"\xFF\x2F\x00"
    return b"MTrk" + struct.pack(">I", len(data)) + bytes(data)


def write_midi(path, parts, song, style, mix, end_ticks):
    tracks = []
    tempo = int(60_000_000 / song["tempo"])
    meta = [(0, 0, b"\xFF\x51\x03" + tempo.to_bytes(3, "big")),
            (0, 0, b"\xFF\x58\x04" + bytes([style["meter"], 2, 24, 8])),
            (0, 0, b"\xFF\x03" + vlq(len(song["title"].encode()[:60])) + song["title"].encode()[:60])]
    meta.append((end_ticks, 0, b"\xFF\x01\x00"))
    tracks.append(track_bytes(meta))
    for part in parts:
        ch = CHANNEL[part.name]
        prog, vol = mix[part.name]
        ev = [(0, 0, bytes([0xB0 | ch, 0, 0])),
              (0, 0, bytes([0xC0 | ch, prog & 0x7F])),
              (0, 0, bytes([0xB0 | ch, 7, vol])),
              (0, 0, bytes([0xB0 | ch, 10, PAN[part.name]])),
              (0, 0, bytes([0xB0 | ch, 91, min(127, style["reverb"] + (15 if part.name in ("strings", "soloist") else 0))])),
              (0, 0, bytes([0xB0 | ch, 93, 18 if part.name in ("strings", "piano", "guitar") else 0])),
              (0, 0, bytes([0xE0 | ch, 0, 64]))]
        for e in part.ev:
            if e[0] == "n":
                _, t, dur, p, v = e
                ev.append((t, 2, bytes([0x90 | ch, p, v])))
                ev.append((t + dur, 1, bytes([0x80 | ch, p, 0])))
            elif e[0] == "pb":
                val = max(0, min(16383, e[2] + 8192))
                ev.append((e[1], 1, bytes([0xE0 | ch, val & 0x7F, val >> 7])))
            elif e[0] == "cc":
                ev.append((e[1], 1, bytes([0xB0 | ch, e[2], e[3]])))
        tracks.append(track_bytes(ev))
    with open(path, "wb") as f:
        f.write(b"MThd" + struct.pack(">IHHH", 6, 1, len(tracks), TPB))
        for t in tracks:
            f.write(t)


# ---------------------------------------------------------------- putting it together

def arrange(song, mode):
    """song -> (parts, mixer settings, bars, bad chords, total ticks)."""
    song = normalise(song)
    style = STYLE[song["style"]]
    bars, flat, bad, total = build_timeline(song, style, mode)
    if not flat:
        raise ValueError("The song has no bars.")
    song["_click"] = song["click"] and mode == "play" or (song["click"] and isinstance(mode, tuple))
    seed = song["seed"]
    melody_seed = int(hashlib.sha256(("|".join(song["bars"]) + song["style"]).encode()).hexdigest()[:8], 16)
    any_solo = any(song["parts"][p]["solo"] for p in PARTS)
    mix, parts = {}, []
    for i, name in enumerate(PARTS):
        o = song["parts"][name]
        prog = o["inst"] if o["inst"] is not None else o["default"]
        mix[name] = (prog, int(round(127 * (o["vol"] ** 0.8))))
        audible = o["on"] and (o["solo"] or not any_solo)
        if name == "drums" and song["_click"] and not audible:
            audible = True                      # the click still plays when the drums are muted
            only_click = True
        else:
            only_click = False
        if not audible:
            continue
        rng = random.Random(seed * 7919 + i * 104729)
        if name == "drums":
            p = drums_part(bars, style, song, rng, mode)
            if only_click:
                p.ev = [e for e in p.ev if e[0] == "n" and (e[3] in (76, 77) or bars_for_tick(bars, e[1]) == "count")]
        elif name == "bass":
            p = bass_part(bars, flat, style, song, rng)
        elif name in ("piano", "guitar"):
            p = comp_part(name, bars, flat, style, song, rng)
        elif name == "strings":
            p = strings_part(bars, flat, style, song, rng)
        else:
            p = soloist_part(bars, flat, style, song, rng, prog, melody_seed)
        loose = {"drums": 4, "bass": 6, "soloist": 10}.get(name, 8)
        lay = 12 if style["feel"] in ("neosoul",) and name != "drums" else 0
        finish(p, make_groove(style), random.Random(seed + i), loose, lay)
        parts.append(p)
    return song, style, parts, mix, bars, bad, total


def bars_for_tick(bars, t):
    for b in bars:
        if b["start"] <= t < b["start"] + b["ticks"]:
            return b["section"]
    return ""


def find_soundfont():
    for p in (os.environ.get("BANDBOX_SOUNDFONT", ""),
              "/usr/share/soundfonts/FluidR3_GM.sf2", "/usr/share/soundfonts/default.sf2",
              "/usr/share/sounds/sf2/FluidR3_GM.sf2", "/usr/share/sounds/sf2/default-GM.sf2",
              "/usr/share/soundfonts/FluidR3_GS.sf2"):
        if p and os.path.isfile(p):
            return p
    for p in sorted(glob.glob("/usr/share/soundfonts/*.sf2") + glob.glob("/usr/share/sounds/sf2/*.sf2")):
        return p
    return None


def sound_ok():
    if not shutil.which("fluidsynth"):
        return False, "The sound engine (FluidSynth) isn't installed."
    if not find_soundfont():
        return False, "The instrument sounds (FluidR3 soundfont) aren't installed."
    return True, ""


def cache_dir():
    base = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    d = os.path.join(base, "vertex-bandbox")
    os.makedirs(d, exist_ok=True)
    return d


def config_dir():
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    d = os.path.join(base, "vertex", "bandbox")
    os.makedirs(d, exist_ok=True)
    return d


def fluid_render(mid, wav, gain=0.42):
    sf = find_soundfont()
    cmd = ["fluidsynth", "-ni", "-q", "-g", str(gain), "-r", str(RATE), "-O", "s16", "-T", "wav",
           "-o", "synth.polyphony=512", "-F", wav, sf, mid]
    r = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=300)
    if r.returncode != 0 or not os.path.isfile(wav):
        # some builds don't know -q
        cmd.remove("-q")
        r = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=300)
    if r.returncode != 0 or not os.path.isfile(wav):
        raise RuntimeError("FluidSynth couldn't make the sound: " + r.stderr.decode(errors="replace")[-300:])


def trim_wav(src, dst, start_s, end_s, fade_s=0.0):
    with wave.open(src, "rb") as w:
        params = w.getparams()
        a = max(0, int(start_s * params.framerate))
        b = min(params.nframes, int(end_s * params.framerate)) if end_s else params.nframes
        w.setpos(a)
        data = w.readframes(max(0, b - a))
    with wave.open(dst, "wb") as o:
        o.setparams(params)
        o.writeframes(data)


def seconds(ticks, tempo):
    return ticks / TPB * 60.0 / tempo


def render(song, out_wav=None, mode="play"):
    ok, why = sound_ok()
    if not ok:
        return dict(ok=False, message=why)
    loop = song.get("loop") if isinstance(song.get("loop"), list) and len(song.get("loop")) == 2 else None
    m = ("loop", int(loop[0]), int(loop[1])) if loop and mode == "play" else mode
    song, style, parts, mix, bars, bad, total = arrange(song, m)
    tail = TPB * 4
    d = cache_dir()
    for left in glob.glob(os.path.join(d, "tmp*")):          # from a take that was cut short (the app was closed)
        if os.path.isdir(left) and time.time() - os.path.getmtime(left) > 3600:
            shutil.rmtree(left, ignore_errors=True)
    key = hashlib.sha256(json.dumps([song, m], sort_keys=True, default=str).encode()).hexdigest()[:16]
    wav = out_wav or os.path.join(d, "take-%s.wav" % key)
    bar_list = []
    labels = {"count": "Count-in", "intro": "Intro", "ending": "Ending", "loop": "Loop"}
    if isinstance(m, tuple):
        n = (len(bars)) // 3
        first = bars[n]["start"]
        last = bars[2 * n]["start"]
        for b in bars[n:2 * n]:
            bar_list.append([round(seconds(b["start"] - first, song["tempo"]), 4), b["idx"], "Loop"])
        length = seconds(last - first, song["tempo"])
    else:
        for b in bars:
            label = labels.get(b["section"]) or ("Chorus %d" % b["chorus"])
            bar_list.append([round(seconds(b["start"], song["tempo"]), 4), b["idx"], label])
        length = seconds(total, song["tempo"]) + (seconds(TPB * 2, song["tempo"]) if song["ending"] else 0)
    if out_wav is None and os.path.isfile(wav):
        return dict(ok=True, wav=wav, bars=bar_list, duration=round(length, 3), bad=bad, loop=bool(loop), cached=True)
    with tempfile.TemporaryDirectory(dir=d) as tmp:
        mid = os.path.join(tmp, "song.mid")
        write_midi(mid, parts, song, style, mix, total + tail)
        raw = os.path.join(tmp, "raw.wav")
        fluid_render(mid, raw)
        if isinstance(m, tuple):
            trim_wav(raw, wav + ".part", seconds(first, song["tempo"]), seconds(last, song["tempo"]))
        else:
            trim_wav(raw, wav + ".part", 0, length + 2.5)
        os.replace(wav + ".part", wav)
    if out_wav is None:
        # keep the cache small: the newest 6 takes
        takes = sorted(glob.glob(os.path.join(d, "take-*.wav")), key=os.path.getmtime, reverse=True)
        for old in takes[6:]:
            try:
                os.remove(old)
            except OSError:
                pass
    return dict(ok=True, wav=wav, bars=bar_list, duration=round(length, 3), bad=bad, loop=bool(loop), cached=False)


def export_midi(song, path):
    song, style, parts, mix, bars, bad, total = arrange(song, "export")
    write_midi(path, parts, song, style, mix, total + TPB * 4)
    return dict(ok=True, path=path)


def do_transpose(song, n):
    song = normalise(song)
    pc, minor = parse_key(song["key"])
    new_key = key_name(pc + n, minor)
    flats = new_key in FLAT_KEYS or (len(new_key) > 1 and new_key[1] == "b")
    bars = []
    for b in song["bars"]:
        bars.append(" ".join(transpose_token(t, n, flats) for t in b.split()))
    song["bars"] = bars
    song["key"] = new_key
    song["transpose"] = 0
    return song


def info():
    ok, why = sound_ok()
    return dict(
        ok=True, sound=ok, soundMessage=why,
        styles=[dict(id=s["id"], name=s["name"], group=s["group"], meter=s["meter"], tempo=s["tempo"],
                     kit=s["kit"], inst=s["inst"], on={p: s["on"].get(p, True) for p in PARTS}) for s in STYLES],
        instruments={p: [dict(name=n, prog=g) for n, g in v] for p, v in INSTRUMENTS.items()},
        parts=[dict(id=p, name=LABEL[p]) for p in PARTS],
        demos=[normalise(dict(d)) for d in DEMOS],
        keys=[key_name(i, False) for i in range(12)] + [key_name(i, True) for i in range(12)],
    )


def load(path):
    with open(path, encoding="utf-8") as f:
        try:
            data = json.load(f)
        except ValueError:
            raise ValueError("That isn't a BandBox song, or the file is damaged.")
    if not isinstance(data, dict) or not isinstance(data.get("bars"), list):
        raise ValueError("That isn't a BandBox song.")
    try:
        return normalise(data)
    except (TypeError, ValueError, OverflowError):
        raise ValueError("That isn't a BandBox song, or the file is damaged.")


def last_song():
    """The song you had open, which file it's from, and whether it had unsaved changes."""
    p = os.path.join(config_dir(), "last.bbox")
    if not os.path.isfile(p):
        return dict(ok=True, song=None)
    song = load(p)
    with open(p, encoding="utf-8") as f:
        was = json.load(f).get("session")
    was = was if isinstance(was, dict) else {}
    return dict(ok=True, song=song, path=str(was.get("path") or ""), modified=bool(was.get("modified")))


def free_name(path):
    stem, ext = os.path.splitext(path)
    n = 2
    while os.path.lexists(path):
        path = "%s (%d)%s" % (stem, n, ext)
        n += 1
    return path


def save(song, path, **extra):
    s = normalise(song)
    for p in s["parts"].values():
        p.pop("default", None)
    s = dict(format="bandbox", version=FORMAT_VERSION, **s, **extra)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(s, f, indent=1)
    os.replace(tmp, path)
    return dict(ok=True, path=path)


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "info"

    def song_in():
        raw = sys.stdin.read()
        return json.loads(raw) if raw.strip() else default_song()
    try:
        target = argv[2] if len(argv) > 2 else ""
        if argv[3:] == ["new"]:
            target = free_name(target)
        if cmd == "info":
            out = info()
        elif cmd == "render":
            out = render(song_in())
        elif cmd == "transpose":
            out = dict(ok=True, song=do_transpose(song_in(), int(argv[2])))
        elif cmd == "load":
            out = dict(ok=True, song=load(argv[2]))
        elif cmd == "save":
            out = save(song_in(), target)
        elif cmd == "export-midi":
            out = export_midi(song_in(), target)
        elif cmd == "export-wav":
            out = render(song_in(), out_wav=target, mode="export")
            if out.get("ok"):
                out["path"] = target
        elif cmd == "remember":
            song = song_in()
            was = song.get("session") if isinstance(song.get("session"), dict) else {}
            out = save(song, os.path.join(config_dir(), "last.bbox"), session=was)
        elif cmd == "last":
            out = last_song()
        else:
            out = dict(ok=False, message="Unknown command: " + cmd)
    except FileNotFoundError:
        out = dict(ok=False, message="That file isn't there any more.")
    except (ValueError, json.JSONDecodeError) as e:
        out = dict(ok=False, message=str(e) or "That file couldn't be read.")
    except Exception as e:                      # never leave the app without an answer
        out = dict(ok=False, message="Something went wrong: %s" % e)
    sys.stdout.write(json.dumps(out))
    sys.stdout.flush()
    return 0 if out.get("ok") else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
