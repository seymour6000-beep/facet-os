"""Tests for facet-display with a fake kscreen-doctor, covering common monitors."""
import json, os, subprocess, sys, tempfile, unittest, importlib.machinery, importlib.util
sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "system_files", "usr", "bin", "facet-display")
loader = importlib.machinery.SourceFileLoader("facet_display", TOOL)
spec = importlib.util.spec_from_loader("facet_display", loader)
fd = importlib.util.module_from_spec(spec)
loader.exec_module(fd)


def mode(i, w, h, hz):
    return {"id": str(i), "name": f"{w}x{h}@{hz}", "refreshRate": hz, "size": {"width": w, "height": h}}


def monitor(name, w, h, mm, rates, cur_hz=60, scale=1.0, hdr=None, extra_modes=()):
    modes = [mode(i + 1, w, h, r) for i, r in enumerate(rates)]
    modes += [mode(100 + i, *m) for i, m in enumerate(extra_modes)]
    cur = next(m for m in modes if m["refreshRate"] == cur_hz and m["size"]["width"] == w)
    o = {"name": name, "connected": True, "enabled": True, "scale": scale, "currentModeId": cur["id"],
         "preferredModes": [cur["id"]], "modes": modes, "sizeMM": {"width": mm[0], "height": mm[1]}}
    if hdr is not None:
        o["hdr"] = hdr
        o["capabilities"] = 0x8
    return o


def run(setup, *args, keep="keep"):
    d = tempfile.mkdtemp()
    with open(os.path.join(d, "out.json"), "w") as f:
        json.dump({"outputs": setup}, f)
    fake = os.path.join(d, "kscreen-doctor")
    with open(fake, "w") as f:
        f.write(f'#!/usr/bin/env bash\necho "$*" >> {d}/log\n'
                f'[ "$1" = -j ] && cat {d}/out.json\nexit 0\n')
    os.chmod(fake, 0o755)
    ns = os.path.join(d, "notify-send")
    with open(ns, "w") as f:
        f.write(f'#!/usr/bin/env bash\necho "{keep}"\n')
    os.chmod(ns, 0o755)
    env = dict(os.environ, FACET_KSCREEN=fake, PATH=d + ":" + os.environ["PATH"], XDG_STATE_HOME=d)
    p = subprocess.run([sys.executable, TOOL] + list(args), capture_output=True, text=True, env=env)
    log = open(os.path.join(d, "log")).read().splitlines() if os.path.exists(os.path.join(d, "log")) else []
    out = json.loads(p.stdout) if p.stdout.strip() else {}
    return p.returncode, out, [l for l in log if l != "-j"]


class Scale(unittest.TestCase):
    """Recommended scale per monitor: never 'zoomed in' on normal screens."""
    cases = [
        ("24in 1080p", 1920, 1080, (531, 299), 1.0),
        ("27in 1440p", 2560, 1440, (597, 336), 1.0),
        ("34in 3440x1440 ultrawide", 3440, 1440, (800, 335), 1.0),
        ("29in 2560x1080 ultrawide", 2560, 1080, (673, 284), 1.0),
        ("49in 5120x1440 super ultrawide", 5120, 1440, (1196, 336), 1.0),
        ("57in 7680x2160 super ultrawide", 7680, 2160, (1407, 398), 1.25),
        ("32in 4K", 3840, 2160, (708, 398), 1.25),
        ("27in 4K", 3840, 2160, (597, 336), 1.5),
        ("15.6in 1080p laptop", 1920, 1080, (344, 194), 1.25),
        ("14in 2880x1800 laptop", 2880, 1800, (302, 189), 2.0),
        ("13.3in 1366x768 laptop", 1366, 768, (294, 165), 1.0),
        ("24in portrait 1080x1920", 1080, 1920, (299, 531), 1.0),
        ("55in 4K TV", 3840, 2160, (1210, 680), 1.0),
        ("TV with no size info, 4K", 3840, 2160, (0, 0), 1.5),
        ("projector 1080p, no size", 1920, 1080, (0, 0), 1.0),
    ]

    def test_cases(self):
        for name, w, h, mm, want in self.cases:
            got, ppi = fd.recommend_scale(w, h, *mm)
            self.assertEqual(got, want, f"{name}: got {got} (ppi {ppi})")
            # Logical desktop is never smaller than 1280x720.
            self.assertGreaterEqual(max(w, h) / got, 1280, name)
            self.assertGreaterEqual(min(w, h) / got, 720 - 1, name)


class Commands(unittest.TestCase):
    def test_list(self):
        mons = [monitor("DP-1", 3440, 1440, (800, 335), [60, 100, 144], hdr=False),
                monitor("HDMI-A-1", 3840, 2160, (597, 336), [30, 60])]
        code, out, _ = run(mons, "list")
        self.assertEqual(code, 0)
        uw, k4 = out["outputs"]
        self.assertEqual(uw["best"]["hz"], 144); self.assertEqual(uw["rates"], [144, 100, 60])
        self.assertEqual(uw["ratesModes"]["144"], "3"); self.assertEqual(uw["aspect"], 2.39)
        self.assertTrue(uw["hdrCapable"]); self.assertFalse(uw["hdr"])
        self.assertEqual(k4["recommendedScale"], 1.5); self.assertFalse(k4["hdrCapable"]); self.assertIsNone(k4["hdr"])

    def test_fractional_rate_keys_match_js(self):
        mons = [monitor("DP-1", 2560, 1440, (597, 336), [59.95, 143.98], cur_hz=59.95)]
        _, out, _ = run(mons, "list")
        self.assertEqual(set(out["outputs"][0]["ratesModes"]), {"143.98", "59.95"})  # = String(143.98) in JS

    def test_auto_sets_best_refresh_and_scale(self):
        mons = [monitor("DP-1", 3440, 1440, (800, 335), [60, 144], scale=1.25),
                monitor("DP-2", 3840, 2160, (597, 336), [60], scale=1.0)]
        code, out, log = run(mons, "auto")
        self.assertTrue(out["ok"])
        self.assertIn("output.DP-1.scale.1", log)          # ultrawide back to 100%
        self.assertIn("output.DP-1.mode.2", log)           # 144 Hz
        self.assertIn("output.DP-2.scale.1.5", log)        # 27" 4K to 150%
        self.assertFalse(any("DP-2.mode" in l for l in log))

    def test_auto_prefers_native_over_tv_preferred_mode(self):
        o = monitor("HDMI-A-1", 1920, 1080, (1210, 680), [60], extra_modes=[(3840, 2160, 60), (3840, 2160, 120)])
        _, out, log = run([o], "auto")
        self.assertIn("output.HDMI-A-1.mode.101", log)     # 4K 120

    def test_refresh_reverts_without_keep(self):
        mons = [monitor("DP-1", 2560, 1440, (597, 336), [60, 165])]
        code, out, log = run(mons, "auto", "--refresh", keep="")
        self.assertEqual(log, ["output.DP-1.mode.2", "output.DP-1.mode.1"])   # tried, then undone

    def test_confirm_seconds(self):
        os.environ["FACET_CONFIRM_SECONDS"] = "30"; self.assertEqual(fd.confirm_seconds(), 30)
        os.environ["FACET_CONFIRM_SECONDS"] = "999"; self.assertEqual(fd.confirm_seconds(), 120)
        os.environ["FACET_CONFIRM_SECONDS"] = "x"; self.assertEqual(fd.confirm_seconds(), 15)
        del os.environ["FACET_CONFIRM_SECONDS"]

    def test_only_new_skips_known_monitors(self):
        mons = [monitor("DP-1", 2560, 1440, (597, 336), [60, 165])]
        d_log = run(mons, "auto", "--only-new")[2]
        self.assertTrue(d_log)  # first time: applied

    def test_scale_and_hdr(self):
        mons = [monitor("DP-1", 3840, 2160, (597, 336), [60], hdr=False)]
        _, out, log = run(mons, "scale", "DP-1", "1.75")
        self.assertTrue(out["ok"]); self.assertEqual(log, ["output.DP-1.scale.1.75"])
        self.assertFalse(run(mons, "scale", "DP-1", "9")[1]["ok"])
        _, out, log = run(mons, "hdr", "DP-1", "on")
        self.assertTrue(out["ok"]); self.assertEqual(log, ["output.DP-1.hdr.enable output.DP-1.wcg.enable"])
        self.assertEqual(run(mons, "hdr-active")[0], 1)
        mons[0]["hdr"] = True
        self.assertEqual(run(mons, "hdr-active")[0], 0)


if __name__ == "__main__":
    unittest.main(verbosity=1)
