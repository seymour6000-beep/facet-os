#!/usr/bin/env python3
"""Vertex accent colours: one list, written into every place that needs it.

    python3 tools/make_accents.py        # rewrite the files
    python3 tools/make_accents.py --check

Each accent is a matched pair (a, b). The lighter and deeper shades are worked
out from the pair, except for the original seven (3.1.0) and the two holiday
themes, whose hand-picked shades are kept exactly.

Writes:
  system_files/usr/share/vertex/quickshell/facet/Theme.qml   (accents, accentOrder)
  system_files/usr/share/vertex/browser/Theme.qml            (accents)
  system_files/usr/bin/facet-look                            (accent_rgb)
  system_files/usr/libexec/facet/niri-config                 (Alt+Tab highlight)
  build_files/vertex-qtdeco/vertexdeco.cpp                   (window frame edges, 4.0)
"""
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")

# name, label, a, b[, light, light2, mid, deep, deep2]
ACCENTS = [
    ("vertex", "Vertex", "#5b8cff", "#8b5cf6", "#8fb0ff", "#a48dfb", "#6d95ff", "#2a3a8f", "#2d1b6b"),
    ("ocean", "Ocean", "#22b8cf", "#3b82f6", "#7dd3fc", "#93c5fd", "#38bdf8", "#0e4a5c", "#1e3a8a"),
    ("aurora", "Aurora", "#2dd4a7", "#14b8a6", "#86efcb", "#5eead4", "#34d3b0", "#0f4a3c", "#134e4a"),
    ("ember", "Ember", "#fb8c3c", "#ef4444", "#fdba74", "#fca5a5", "#f97350", "#6b2a10", "#701c1c"),
    ("rose", "Rose", "#f472b6", "#a855f7", "#f9a8d4", "#d8b4fe", "#e879c9", "#6d1a47", "#4c1d7a"),
    ("gold", "Gold", "#f5b942", "#f2853a", "#fde68a", "#fdc58a", "#f6a33e", "#5e3f0f", "#6b3510"),
    ("graphite", "Graphite", "#9aa8bf", "#6b7a93", "#e2e8f0", "#cbd5e1", "#b4c0d3", "#334155", "#1e293b"),
    # 3.9.0: thirty more
    ("sky", "Sky", "#38bdf8", "#6366f1"),
    ("lagoon", "Lagoon", "#14b8a6", "#0ea5e9"),
    ("mint", "Mint", "#4ade80", "#2dd4bf"),
    ("forest", "Forest", "#22c55e", "#15803d"),
    ("lime", "Lime", "#a3e635", "#65a30d"),
    ("citrus", "Citrus", "#facc15", "#84cc16"),
    ("sunset", "Sunset", "#fb923c", "#ec4899"),
    ("coral", "Coral", "#fb7185", "#f97316"),
    ("ruby", "Ruby", "#e11d48", "#9f1239"),
    ("crimson", "Crimson", "#ef4444", "#b91c1c"),
    ("cherry", "Cherry", "#f43f5e", "#c026d3"),
    ("magenta", "Magenta", "#d946ef", "#9333ea"),
    ("orchid", "Orchid", "#c084fc", "#e879f9"),
    ("lavender", "Lavender", "#a78bfa", "#c4b5fd"),
    ("indigo", "Indigo", "#6366f1", "#4338ca"),
    ("cobalt", "Cobalt", "#2563eb", "#1d4ed8"),
    ("arctic", "Arctic", "#67e8f9", "#a5f3fc"),
    ("teal", "Teal", "#0d9488", "#0891b2"),
    ("jade", "Jade", "#10b981", "#047857"),
    ("copper", "Copper", "#d97706", "#b45309"),
    ("amber", "Amber", "#f59e0b", "#fbbf24"),
    ("bronze", "Bronze", "#c2895a", "#8c5a3c"),
    ("sand", "Sand", "#e7c79a", "#d4a373"),
    ("peach", "Peach", "#fdba74", "#fda4af"),
    ("bubblegum", "Bubblegum", "#f9a8d4", "#a5b4fc"),
    ("neon", "Neon", "#39ff88", "#00e5ff"),
    ("cyber", "Cyber", "#ff2bd6", "#00f0ff"),
    ("volcano", "Volcano", "#ff4d1a", "#ffb020"),
    ("midnight", "Midnight", "#4f6bd8", "#1e2a78"),
    ("silver", "Silver", "#cbd5e1", "#94a3b8"),
    # 4.3.0: twenty more
    ("candycane", "Candy Cane", "#ef233c", "#f8fafc"),
    ("evergreen", "Evergreen", "#1f8a5b", "#c8a24a"),
    ("holly", "Holly", "#16a34a", "#dc2626"),
    ("frost", "Frost", "#a5d8ff", "#e0f2fe"),
    ("aqua", "Aqua", "#06d6d6", "#22d3ee"),
    ("seafoam", "Seafoam", "#8de4c1", "#6ec6d8"),
    ("pistachio", "Pistachio", "#b5d99c", "#7fb685"),
    ("olive", "Olive", "#a3a847", "#6b7a2e"),
    ("mustard", "Mustard", "#e3b23c", "#b0802a"),
    ("honey", "Honey", "#ffc145", "#ff8a3d"),
    ("tangerine", "Tangerine", "#ff7a00", "#ffb703"),
    ("rust", "Rust", "#c2512a", "#7c2d12"),
    ("maple", "Maple", "#d1361f", "#f59e0b"),
    ("wine", "Wine", "#9b1c4a", "#5b1035"),
    ("plum", "Plum", "#8e4585", "#5e2a84"),
    ("grape", "Grape", "#7c3aed", "#c026d3"),
    ("flamingo", "Flamingo", "#ff6f91", "#ff9671"),
    ("cotton", "Cotton Candy", "#ff9ecf", "#8ecbff"),
    ("denim", "Denim", "#4f7cac", "#2f4b6e"),
    ("steel", "Steel", "#7d93ad", "#4b5d73"),
]
HOLIDAYS = [
    ("christmas", "Christmas", "#e5484d", "#2f9e6a", "#ffb4b7", "#8fe3b8", "#f2c75c", "#5c1418", "#0f3d26"),
    ("newyear", "New Year", "#f6c453", "#a78bfa", "#fde68a", "#ddd6fe", "#fbbf24", "#5e4410", "#3b2a7a"),
]
NAVY = (0x0b, 0x12, 0x26)


def hx(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def tohex(c):
    return "#%02x%02x%02x" % tuple(max(0, min(255, round(v))) for v in c)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def full(entry):
    if len(entry) == 9:
        return entry
    name, label, a, b = entry
    A, B = hx(a), hx(b)
    W = (255, 255, 255)
    return (name, label, a, b,
            tohex(mix(A, W, 0.45)), tohex(mix(B, W, 0.45)), tohex(mix(mix(A, B, 0.3), W, 0.12)),
            tohex(mix(A, NAVY, 0.68)), tohex(mix(B, NAVY, 0.68)))


def qml_block(with_label):
    def row(e):
        name, label, a, b, l1, l2, mid, d1, d2 = e
        lab = 'label: "%s", ' % label if with_label else ""
        return ('        %s { %sa: "%s", b: "%s", light: "%s", light2: "%s", mid: "%s", deep: "%s", deep2: "%s" }'
                % ((name + ":").ljust(10), lab, a, b, l1, l2, mid, d1, d2))
    main = ",\n".join(row(full(x)) for x in ACCENTS)
    hol = ",\n".join(row(e) for e in HOLIDAYS)
    return ("    readonly property var accents: ({\n" + main +
            ",\n        // 3.2.0 holiday themes (not in the picker; they switch on by date)\n" + hol + "\n    })")


def sub(path, pattern, repl):
    p = os.path.join(ROOT, path)
    s = open(p).read()
    new, n = re.subn(pattern, lambda m: repl, s, count=1, flags=re.S)
    assert n == 1, (path, pattern)
    return p, s, new


def main():
    check = "--check" in sys.argv
    order = "    readonly property var accentOrder: [%s]" % ", ".join('"%s"' % e[0] for e in ACCENTS)
    look_rows = []
    line = []
    for e in ACCENTS:
        line.append("%s) echo %s ;;" % (e[0], ",".join(str(v) for v in hx(e[2]))))
        if len(line) == 4:
            look_rows.append("        " + " ".join(line))
            line = []
    if line:
        look_rows.append("        " + " ".join(line))
    look = "accent_rgb() {\n    case \"$1\" in\n" + "\n".join(look_rows) + "\n        *) return 1 ;;\n    esac\n}"
    hl_rows = []
    line = []
    for e in [full(x) for x in ACCENTS]:
        if e[0] == "vertex":
            continue
        line.append("%s) echo %s ;;" % (e[0], e[4][1:]))
        if len(line) == 4:
            hl_rows.append("        " + " ".join(line))
            line = []
    if line:
        hl_rows.append("        " + " ".join(line))
    hl = "highlight() {\n    case \"$(cat \"$STATE/accent\" 2>/dev/null)\" in\n" + "\n".join(hl_rows) + "\n        *) echo 8fb0ff ;;\n    esac\n}"

    def cpp(c):
        return "QColor(0x%s, 0x%s, 0x%s)" % (c[1:3], c[3:5], c[5:7])
    frame = "static const QHash<QString, Edge> edges = {\n" + "".join(
        '        {QStringLiteral("%s"), {%s, %s}},\n' % (e[0], cpp(e[4]), cpp(e[5]))
        for e in [full(x) for x in ACCENTS] + list(HOLIDAYS) if e[0] != "vertex") + "    };"

    jobs = [
        ("system_files/usr/share/vertex/quickshell/facet/Theme.qml", r"    readonly property var accents: \(\{.*?\n    \}\)", qml_block(True)),
        ("system_files/usr/share/vertex/quickshell/facet/Theme.qml", r"    readonly property var accentOrder: \[[^\]]*\]", order),
        ("system_files/usr/share/vertex/browser/Theme.qml", r"    readonly property var accents: \(\{.*?\n    \}\)", qml_block(False)),
        ("system_files/usr/bin/facet-look", r"accent_rgb\(\) \{\n    case .*?\n    esac\n\}", look),
        ("system_files/usr/libexec/facet/niri-config", r"highlight\(\) \{\n    case .*?\n    esac\n\}", hl),
        ("build_files/vertex-qtdeco/vertexdeco.cpp", r"static const QHash<QString, Edge> edges = \{.*?\n    \};", frame),
    ]
    stale = []
    files = {}
    for path, pat, repl in jobs:
        p = os.path.join(ROOT, path)
        s = files.get(p, open(p).read())
        new, n = re.subn(pat, lambda m: repl, s, count=1, flags=re.S)
        assert n == 1, (path, pat)
        files[p] = new
    for p, new in files.items():
        if open(p).read() != new:
            stale.append(os.path.relpath(p, ROOT))
            if not check:
                open(p, "w").write(new)
    if check and stale:
        print("out of date:", ", ".join(stale))
        sys.exit(1)
    print("%d accents (+%d holiday) %s" % (len(ACCENTS), len(HOLIDAYS), "checked" if check else "written"))


if __name__ == "__main__":
    main()
