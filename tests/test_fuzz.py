"""Randomised / edge-case tests: thousands of generated inputs per helper."""
import importlib.machinery, importlib.util, json, os, random, subprocess, sys, tempfile, unittest
sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
BIN = os.path.join(HERE, "..", "system_files", "usr", "bin")


def load(name):
    loader = importlib.machinery.SourceFileLoader(name.replace("-", "_"), os.path.join(BIN, name))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    m = importlib.util.module_from_spec(spec)
    loader.exec_module(m)
    return m


net = load("facet-net")
disp = load("facet-display")
R = random.Random(1234)
ALPHA = "ab:\\ -_é🎮'\"$`;|&*?!#%x9"


def esc(v):
    return v.replace("\\", "\\\\").replace(":", "\\:")


class SplitTerse(unittest.TestCase):
    def test_roundtrip_random(self):
        for _ in range(5000):
            fields = ["".join(R.choice(ALPHA) for _ in range(R.randint(0, 12))) for _ in range(R.randint(1, 6))]
            line = ":".join(esc(f) for f in fields)
            self.assertEqual(net.split_terse(line), fields, line)


class ScaleInvariants(unittest.TestCase):
    def test_grid(self):
        widths = [1024, 1280, 1366, 1440, 1600, 1920, 2048, 2560, 2880, 3000, 3200, 3440, 3840, 5120, 6016, 7680]
        aspects = [16 / 9, 16 / 10, 21 / 9, 32 / 9, 4 / 3, 3 / 2, 9 / 16, 10 / 16]
        diags = [0, 11.6, 13.3, 14, 15.6, 17, 21.5, 24, 27, 32, 34, 38, 43, 49, 55, 57, 65, 85]
        n = 0
        for w in widths:
            for a in aspects:
                h = round(w / a)
                prev = 0
                for d in diags:
                    if d:
                        # physical size in mm for this diagonal and aspect
                        k = d * 25.4 / (a * a + 1) ** 0.5
                        mm = (k * a, k)
                    else:
                        mm = (0, 0)
                    s, ppi = disp.recommend_scale(w, h, *mm)
                    n += 1
                    self.assertIn(s, disp.SCALES)
                    if s > 1.0:  # logical desktop stays usable
                        self.assertGreaterEqual(max(w, h) / s, 1280 - 1e-6, (w, h, d, s))
                        self.assertGreaterEqual(min(w, h) / s, 720 - 1e-6, (w, h, d, s))
                    if d and 10 <= d <= 100:
                        # bigger screen with same pixels never gets a larger scale
                        if prev:
                            self.assertLessEqual(s, prev, (w, h, d))
                        prev = s
                    # effective density after scaling is never "zoomed in" (< 85 ppi)
                    if ppi and s > 1.0:
                        self.assertGreaterEqual(ppi / s, 85, (w, h, d, s, ppi))
        self.assertGreater(n, 2000)


class NetArgs(unittest.TestCase):
    """SSIDs that look like flags, have quotes/unicode/spaces, and odd passwords."""

    def run_net(self, *args, stdin=""):
        d = tempfile.mkdtemp()
        env = dict(os.environ, FACET_NMCLI=os.path.join(HERE, "fake", "nmcli"),
                   FAKE_LOG=os.path.join(d, "log"), FAKE_SCENARIO="normal")
        p = subprocess.run([sys.executable, os.path.join(BIN, "facet-net")] + list(args),
                           input=stdin, capture_output=True, text=True, env=env)
        log = open(os.path.join(d, "log")).read().splitlines() if os.path.exists(os.path.join(d, "log")) else []
        return json.loads(p.stdout), log

    def test_weird_ssids(self):
        for ssid in ["--hidden", "-x", "My \"Home\" WiFi", "Café 🎮", "a:b\\c", "   ", "$(reboot)"]:
            out, log = self.run_net("connect", "--stdin-password", "--", ssid, stdin="pw\n")
            self.assertTrue(out["ok"], ssid)
            self.assertTrue(any(f"device wifi connect {ssid} password pw" in l for l in log), (ssid, log))

    def test_password_kept_exactly(self):
        for pw in [" spaced ", "ünïcödé", "a:b\\c", "--hidden", "x" * 63]:
            out, log = self.run_net("connect", "Neighbour 5G", "--stdin-password", stdin=pw + "\n")
            self.assertTrue(any(l.endswith("password " + pw) for l in log), (pw, log))


class LogicFuzz(unittest.TestCase):
    def test_rank_never_throws(self):
        script = r"""
const fs=require('fs'),vm=require('vm');
const src=fs.readFileSync(process.argv[1],'utf8').replace(/^\.pragma library\s*$/m,'');
const L={};vm.runInNewContext(src+';L.rank=rank;L.webSearchUrl=webSearchUrl;L.percent=percent;L.batteryIcon=batteryIcon;',{L});
let seed=7;const rnd=()=>{seed=(seed*1103515245+12345)%2147483648;return seed/2147483648};
const ch='aAz :-_.é🎮()[]*+?\\^$|{}';const str=n=>Array.from({length:Math.floor(rnd()*n)},()=>ch[Math.floor(rnd()*ch.length)]).join('');
for(let i=0;i<3000;i++){
  const items=Array.from({length:Math.floor(rnd()*20)},()=>({name:rnd()<0.1?null:str(12),generic:str(8),keywords:[str(5)],comment:str(20)}));
  const q=str(6);const r=L.rank(items,q);
  if(!Array.isArray(r)||r.some(x=>!x||!x.name))throw new Error('bad rank '+q);
  const u=L.webSearchUrl(q);if(!/^https?:\/\//.test(u))throw new Error('bad url '+q);
  const p=L.percent(rnd()*150);if(p<0||p>150)throw new Error('pct');
  const b=L.batteryIcon(Math.floor(rnd()*101),rnd()<.5);if(!/^battery-(0[0-9]0|100)(-charging)?-symbolic$/.test(b))throw new Error('icon '+b);
}
console.log('ok');"""
        p = subprocess.run(["node", "-e", script, os.path.join(HERE, "..", "system_files/usr/share/vertex/quickshell/facet/lib/logic.js")],
                           capture_output=True, text=True)
        self.assertEqual(p.stdout.strip(), "ok", p.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=1)
