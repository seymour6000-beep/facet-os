#!/usr/bin/env python3
"""Sunholm's names in everything a person reads, where Alloy's code still says Alloy.

Sunholm is built on Alloy, and Alloy's own work is merged in now and then. Run this after a
merge: it changes the words in strings, menus and messages, and leaves comments, file names and
the names programs know each other by alone. Running it again changes nothing.

    python3 tools/rename.py            change them
    python3 tools/rename.py --check    only say what's left (the tests run this)
"""
import io
import os
import re
import sys
import tokenize

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
# the apps lose the first name: Player, Photos, Write, Mail, Browser…
WORDS = [(r"\bAn Alloy Browser page\b", "A page of the browser"), (r"\ban Alloy Browser page\b", "a page of the browser"), (r"\ban Alloy\b(?! (?:Player|Photos|Write|Mail|Browser|Updates|Files|Core))", "a Sunholm"), (r"\bAn Alloy\b(?! (?:Player|Photos|Write|Mail|Browser|Updates|Files|Core))", "A Sunholm"), (r"Alloy%20OS", "Sunholm"),
         (r"\bAlloy (Player|Photos|Write|Mail|Browser|Updates|Files|Launcher|Settings|Store|Core|Welcome)\b", r"\1"),
         (r"\bAlloy OS\b", "Sunholm"), (r"\bAlloy\b", "Sunholm")]
# what has to stay: names other programs look for, files you already have, and the mod in Software Inc.
# (you switched it on under that name). And Alloy's own look, which is still one to pick.
KEEP = [r"Alloy backups", r"Alloy company page", r"niri[:;]Alloy", r"Alloy-OS", r"AlloyCompany", r"Alloy Super key", r'"moving"', r"VertexBrowser",
        r"Alloy OS changelog", r"Alloy (Night|Copper|Steel)", r"Alloy Halo", r"^Alloy$", r"echo Alloy ;;", r"name=Alloy ;;"]
SKIP = ("/base/", "/wallpapers/", "/alloy/softwareinc/", "/plymouth/", "/graphics/", "AlloyCompany", "/niri/config.kdl")


def words(s):
    if "Alloy" not in s or any(re.search(k, s) for k in KEEP):
        return s
    for a, b in WORDS:
        s = re.sub(a, b, s)
    return s


def curly(src, hashes=False):
    """QML, JavaScript, C++ and Rust: only what's in quotes, never a comment"""
    pat = re.compile(r'//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|`(?:\\.|[^`\\])*`', re.S)
    return pat.sub(lambda m: m.group(0) if m.group(0)[0] == "/" else m.group(0)[0] + words(m.group(0)[1:-1]) + m.group(0)[-1], src)


def python(src):
    out, last = [], (1, 0)
    lines = src.splitlines(True)
    def between(a, b):
        if a[0] > len(lines):
            return ""
        if a[0] == b[0]:
            return lines[a[0] - 1][a[1]:b[1]]
        return lines[a[0] - 1][a[1]:] + "".join(lines[a[0]:b[0] - 1]) + (lines[b[0] - 1][:b[1]] if b[0] <= len(lines) else "")
    first = True                      # a string that stands by itself says what the code is for
    fstr = getattr(tokenize, "FSTRING_MIDDLE", -1)
    for t in tokenize.generate_tokens(io.StringIO(src).readline):
        out.append(between(last, t.start))
        text = between(t.start, t.end)
        if t.type == tokenize.STRING and not first or t.type == fstr:
            text = words(text) if not re.match(r'^[rbuf]*"Alloy"$', text, re.I) else text
        out.append(text)
        last = t.end
        if t.type in (tokenize.NEWLINE, tokenize.INDENT, tokenize.DEDENT, tokenize.NL, tokenize.COMMENT):
            first = True
        else:
            first = False
    return "".join(out)


def shell(src):
    return "".join(l if re.match(r"\s*#", l) else (lambda c: words(l[:c]) + l[c:])(m.start() if (m := re.search(r"\s#\s", l)) else len(l)) for l in src.splitlines(True))


def desktop(src):
    return re.sub(r"(?m)^((?:Name|Comment|GenericName|Keywords)(?:\[[^]]*\])?=)(.*)$", lambda m: m.group(1) + words(m.group(2)), src)


def markup(src):
    return re.sub(r"(<!--.*?-->)|(>[^<]*<)", lambda m: m.group(0) if m.group(1) else words(m.group(2)), src, flags=re.S)


def notes(src):
    """who a notification says it's from"""
    return re.sub(r'("-a", ")Alloy(?: OS)?"', r'\1Sunholm"', src)


def kind(path, src):
    if path.endswith((".qml", ".js", ".cpp", ".rs", ".mjs")):
        return curly
    if path.endswith(".desktop"):
        return desktop
    if path.endswith((".policy", ".xml")):
        return markup
    if path.endswith((".html",)):
        return lambda s: curly(markup(s))
    if path.endswith(".py") or src.startswith("#!/usr/bin/env python3") or src.startswith("#!/usr/bin/python3"):
        return python
    if path.endswith(".sh") or src.startswith("#!"):
        return shell
    return None


def main():
    check = "--check" in sys.argv
    left = 0
    for top in ("system_files", "build_files/vertex-browser", "build_files/vertex-drive", "build_files/alloy-core/src"):
        for dp, _, files in os.walk(os.path.join(ROOT, top)):
            for f in sorted(files):
                p = os.path.join(dp, f)
                rel = os.path.relpath(p, ROOT)
                if os.path.islink(p) or any(s in "/" + rel for s in SKIP):
                    continue
                try:
                    with open(p, encoding="utf-8") as h:
                        src = h.read()
                except (UnicodeDecodeError, OSError):
                    continue
                if "Alloy" not in src:
                    continue
                how = kind(p, src)
                new = notes(how(src)) if how else src
                if new != src:
                    left += 1
                    if check:
                        print("still says Alloy:", rel)
                    else:
                        with open(p, "w", encoding="utf-8") as h:
                            h.write(new)
                        print("renamed in", rel)
    sys.exit(1 if check and left else 0)


if __name__ == "__main__":
    main()
