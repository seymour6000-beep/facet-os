#!/usr/bin/env bash
# 6.2: makes a copy of OpenLinkHub for tests: pretend devices instead of real ones, and what
# it would press goes to a file instead of a virtual keyboard.   prepare.sh SOURCE GO.MOD
set -e
here="$(cd "$(dirname "$0")" && pwd)"; cd "$1"
python3 - <<'PY'
import re
for f, kind in (("keyboard", "Keyboard"), ("mouse", "Mouse")):
    p = "src/inputmanager/%s.go" % f
    s = open(p).read()
    s = re.sub(r"(func createVirtual%s\(vendorId, productId uint16\) error \{\n)" % kind, r'\1	if len(os.Getenv("FAKE_HID")) > 0 {\n		virtual%sFile = os.Stderr\n		return nil\n	}\n' % kind, s)
    open(p, "w").write(s)
import glob
done = 0
for p in glob.glob("src/inputmanager/*.go"):
    s = open(p).read()
    n = re.sub(r"(func writeVirtualEvent\(f \*os\.File, event \*inputEvent\) error \{\n)", r'\1	if d := os.Getenv("FAKE_HID"); len(d) > 0 {\n		if event.Type == evKey {\n			o, _ := os.OpenFile(d+"/typed", os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o600)\n			_, _ = o.WriteString(strconv.Itoa(int(event.Code)) + " " + strconv.Itoa(int(event.Value)) + "\\n")\n			return o.Close()\n		}\n		return nil\n	}\n', s)
    if n != s:
        done += 1
        if '"strconv"' not in n:
            n = n.replace("import (\n", 'import (\n	"strconv"\n', 1)
        open(p, "w").write(n)
assert done == 1, "OpenLinkHub's key presses moved"
PY
echo "replace github.com/sstallion/go-hid => $here" >> "$2"
