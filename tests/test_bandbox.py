"""BandBox (2.0.0): app files, launcher, start-menu entry, .bbox file type,
pinned downloads, and the music engine itself (every style and example song)."""
import configparser, json, os, re, subprocess, unittest
import xml.etree.ElementTree as ET

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SF = os.path.join(ROOT, "system_files")
APP = os.path.join(SF, "usr", "share", "vertex", "bandbox")


def read(*p):
    with open(os.path.join(ROOT, *p)) as f:
        return f.read()


def manifest():
    rows = []
    for line in read("build_files", "bandbox-sounds.txt").splitlines():
        if line.strip() and not line.startswith("#"):
            rows.append(line.split())
    return rows


NODE_DUMP = r"""
const path = require('path'); const d = process.argv[1];
for (const f of ['theory','styles','generator','demos']) require(path.join(d, 'js', f + '.js'));
const BB = globalThis.BB;
const out = { insts: Object.keys(BB.INSTRUMENTS), drums: [], bad: 0, events: 0, styles: Object.keys(BB.STYLES).length, demos: BB.DEMOS.length, demoErrors: 0 };
for (const x of Object.values(BB.DRUMS)) { out.drums.push(x.f); if (x.ac) out.drums.push(x.ac); }
for (const st of Object.keys(BB.STYLES)) for (const demo of BB.DEMOS) {
  const s = { style: st, bars: demo.bars, choruses: 2, tempo: 120, transpose: 3, countIn: true, intro: true, ending: true, seed: 7,
    key: demo.key, solo: { mode: 'head-solo', intensity: 0.6 }, tracks: { solo: { inst: BB.STYLES[st].inst.solo } } };
  const a = BB.gen.arrange(s);
  if (st === demo.style) out.demoErrors += a.chart.errors;
  for (const e of a.events) {
    out.events++;
    const pitched = !['drums', 'count', 'metro'].includes(e.tr);
    if (!(isFinite(e.t) && isFinite(e.d) && e.d > 0 && e.v > 0 && e.v <= 1.2)) out.bad++;
    else if (pitched && (!Number.isInteger(e.n) || e.n < 21 || e.n > 108)) out.bad++;
    else if (!pitched && !BB.DRUMS[e.n]) out.bad++;
  }
}
console.log(JSON.stringify(out));
"""


class BandBox(unittest.TestCase):
    def test_app_files(self):
        for f in ("main.js", "preload.js", "package.json", "app/index.html", "app/style.css", "app/icon.png",
                  "app/js/theory.js", "app/js/styles.js", "app/js/generator.js", "app/js/audio.js",
                  "app/js/demos.js", "app/js/app.js"):
            self.assertTrue(os.path.isfile(os.path.join(APP, f)), f)
        pkg = json.loads(read("system_files/usr/share/vertex/bandbox/package.json"))
        self.assertEqual(pkg["main"], "main.js")
        self.assertEqual(pkg["desktopName"], "facet-bandbox.desktop")
        main = read("system_files/usr/share/vertex/bandbox/main.js")
        self.assertIn("/usr/share/facet/version", main)                    # Vertex look
        self.assertIn("if (!file.startsWith(APP_DIR))", main)               # app:// can't leave the app folder
        self.assertIn("contextIsolation: true", main)
        self.assertIn("nodeIntegration: false", main)
        html = read("system_files/usr/share/vertex/bandbox/app/index.html")
        self.assertIn("Content-Security-Policy", html)
        for src in re.findall(r'src="([^"]+)"', html) + re.findall(r'href="([^"]+\.css)"', html):
            self.assertTrue(os.path.isfile(os.path.join(APP, "app", src)), src)
        # the big sound files are downloaded at build time, never committed
        self.assertFalse(os.path.exists(os.path.join(APP, "app", "sf")))
        self.assertFalse(os.path.exists(os.path.join(APP, "app", "drums")))

    def test_launcher(self):
        sh = read("system_files/usr/bin/facet-bandbox")
        subprocess.run(["bash", "-n", os.path.join(SF, "usr/bin/facet-bandbox")], check=True)
        self.assertIn("exec /usr/lib/vertex/electron/electron", sh)
        self.assertIn("/usr/share/vertex/bandbox", sh)
        self.assertNotIn("--no-sandbox", sh)
        b = read("build_files/build.sh")
        self.assertIn("/usr/lib/vertex/electron", b)
        self.assertIn("chmod 4755 /usr/lib/vertex/electron/chrome-sandbox", b)

    def test_desktop_and_filetype(self):
        cp = configparser.ConfigParser(interpolation=None)
        cp.read(os.path.join(SF, "usr/share/applications/facet-bandbox.desktop"))
        e = cp["Desktop Entry"]
        self.assertEqual(e["Exec"], "facet-bandbox %f")
        self.assertEqual(e["Icon"], "facet-bandbox")
        self.assertEqual(e["MimeType"], "application/x-bandbox-song;")
        self.assertIn("band in a box", e["Keywords"])
        for d in ("icons/Facet/scalable/apps", "icons/hicolor/scalable/apps"):
            self.assertTrue(os.path.isfile(os.path.join(SF, "usr/share", d, "facet-bandbox.svg")), d)
        self.assertTrue(os.path.isfile(os.path.join(SF, "usr/share/icons/Facet/scalable/mimetypes/application-x-bandbox-song.svg")))
        x = ET.parse(os.path.join(SF, "usr/share/mime/packages/vertex-bandbox.xml")).getroot()
        ns = {"m": "http://www.freedesktop.org/standards/shared-mime-info"}
        mt = x.find("m:mime-type", ns)
        self.assertEqual(mt.get("type"), "application/x-bandbox-song")
        self.assertEqual(mt.find("m:glob", ns).get("pattern"), "*.bbox")
        self.assertIn("application/x-bandbox-song=facet-bandbox.desktop", read("system_files/usr/share/facet/mimeapps-facet.list"))
        self.assertIn("update-mime-database /usr/share/mime", read("build_files", "build.sh"))

    def test_pinned_downloads(self):
        b = read("build_files", "build.sh")
        v = re.search(r"^ELECTRON_V=(\d+\.\d+\.\d+)$", b, re.M)
        sha = re.search(r"^ELECTRON_SHA=([0-9a-f]{64})$", b, re.M)
        self.assertTrue(v and sha)
        self.assertIn('echo "${ELECTRON_SHA}  /tmp/electron.zip" | sha256sum -c -', b)
        rows = manifest()
        self.assertGreater(len(rows), 40)
        paths = set()
        for sha, rel, url in rows:
            self.assertRegex(sha, r"^[0-9a-f]{64}$")
            self.assertRegex(rel, r"^(sf/[a-z0-9_]+-mp3\.js|drums/(lm2|acoustic)/[a-z0-9-]+\.(ogg|mp3))$")
            self.assertRegex(url, r"^https://raw\.githubusercontent\.com/[\w.-]+/[\w.-]+/[0-9a-f]{40}/")
            self.assertNotIn(rel, paths)
            paths.add(rel)
        out = json.loads(subprocess.run(["node", "-e", NODE_DUMP, os.path.join(APP, "app")],
                                        capture_output=True, text=True, check=True).stdout)
        for inst in out["insts"]:
            self.assertIn("sf/%s-mp3.js" % inst, paths, inst)        # every instrument has its sounds
        for f in out["drums"]:
            self.assertIn("drums/" + f, paths, f)

    def test_engine_all_styles(self):
        out = json.loads(subprocess.run(["node", "-e", NODE_DUMP, os.path.join(APP, "app")],
                                        capture_output=True, text=True, check=True).stdout)
        self.assertGreaterEqual(out["styles"], 17)
        self.assertGreaterEqual(out["demos"], 18)
        self.assertEqual(out["demoErrors"], 0)       # example songs only use chords the app understands
        self.assertGreater(out["events"], 100000)
        self.assertEqual(out["bad"], 0)


if __name__ == "__main__":
    unittest.main()
