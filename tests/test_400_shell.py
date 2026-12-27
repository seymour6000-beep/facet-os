"""Vertex 4.0: fixes from the slow review of the desktop shell itself."""
import os
import re
import subprocess
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
USR = os.path.join(ROOT, "system_files", "usr")
QS = os.path.join(USR, "share", "vertex", "quickshell", "facet")
BIN = os.path.join(USR, "bin")


def read(*p):
    with open(os.path.join(*p), encoding="utf-8") as f:
        return f.read()


class OwnPicture(unittest.TestCase):
    """Photos > Set as background works on Niri (it did nothing since 3.0)."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.tmp.name
        self.state = os.path.join(t, "state", "facet")
        self.bin = os.path.join(t, "bin")
        os.makedirs(self.bin)
        # the script under test, with this tree's common.sh
        src = read(BIN, "facet-wallpaper").replace("/usr/libexec/facet/common.sh", os.path.join(USR, "libexec", "facet", "common.sh"))
        self.sh = os.path.join(self.bin, "facet-wallpaper")
        with open(self.sh, "w") as f:
            f.write(src)
        os.chmod(self.sh, 0o755)
        self.env = dict(os.environ, HOME=t, XDG_STATE_HOME=os.path.join(t, "state"), VERTEX_COMPOSITOR="niri",
                        PATH=self.bin + ":" + os.environ["PATH"])
        self.png = os.path.join(t, "My #1 truck?.png")
        with open(self.png, "wb") as f:
            f.write(bytes.fromhex("89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c489"
                                  "0000000d49444154789c6360606060000000050001a5f645400000000049454e44ae426082"))

    def tearDown(self):
        self.tmp.cleanup()

    def run_(self, *a):
        r = subprocess.run([self.sh, *a], env=self.env, capture_output=True, text=True)
        return r.returncode, r.stdout.strip()

    def test_keeps_a_copy_and_uses_it(self):
        self.assertEqual(self.run_("picture", self.png)[0], 0)
        self.assertEqual(self.run_("current"), (0, "own"))
        self.assertEqual(self.run_("status"), (0, "off"))
        kept = read(self.state, "own-picture").strip()
        os.remove(self.png)
        self.assertTrue(os.path.isfile(kept))

    def test_only_the_latest_is_kept_and_can_come_back(self):
        self.run_("picture", self.png)
        self.run_("picture", self.png)
        self.assertEqual(len(os.listdir(os.path.join(self.state, "backgrounds"))), 1)
        self.run_("dunes")
        self.assertEqual(self.run_("current"), (0, "dunes"))
        self.assertEqual(self.run_("own")[0], 0)
        self.assertEqual(self.run_("current"), (0, "own"))

    def test_not_a_picture(self):
        bad = os.path.join(self.tmp.name, "x.png")
        with open(bad, "w") as f:
            f.write("hello")
        self.assertNotEqual(self.run_("picture", bad)[0], 0)
        self.assertNotEqual(self.run_("picture", "/nope.jpg")[0], 0)
        self.assertNotEqual(self.run_("own")[0], 0)
        self.assertEqual(self.run_("current"), (0, "alloy"))

    def test_lost_copy_falls_back(self):
        self.run_("picture", self.png)
        os.remove(read(self.state, "own-picture").strip())
        self.assertEqual(self.run_("current"), (0, "alloy"))

    def test_photos_uses_it(self):
        self.assertIn('"facet-wallpaper", "picture"', read(BIN, "facet-media"))
        self.assertIn('"own"', read(QS, "Wallpaper.qml"))


class VertexFiles(unittest.TestCase):
    q = read(QS, "..", "facet-files", "Files.qml")

    def test_ends_when_closed(self):
        # every closed window used to keep running
        self.assertIn("if (!win.visible && !win.busy) Qt.quit()", self.q)

    def test_menu_works_after_it_closes(self):
        # the menu forgets what was clicked as it closes: actions get it handed over
        self.assertRegex(self.q, r"m = win\.menuFor; win\.menuFor = null;.*r\.act\(m\)")
        rows = self.q[self.q.index("readonly property var choices: forItem"):self.q.index("dropped: move or copy?")]
        for act in re.findall(r"act: (.*?)(?:, hide:|, danger:|\}\s*,?\n)", rows):
            self.assertNotIn("menuFor", act)

    def test_odd_names_open(self):
        self.assertIn("folder: win.fileUrl(win.path)", self.q)
        self.assertNotIn('"file://" + win.path', self.q)
        self.assertNotIn('"file://" + tile.path', read(QS, "..", "facet-files", "FileTile.qml"))

    def test_keyboard(self):
        for k in ("Qt.Key_Down", "Qt.Key_Home", "Qt.BackButton", "win.jump("):
            self.assertIn(k, self.q)


class ThisPc(unittest.TestCase):
    def test_names_and_answer(self):
        import json
        ns = {"__name__": "x", "__file__": "x"}
        exec(compile(read(BIN, "facet-system"), "facet-system", "exec"), ns)
        for raw, want in (("AMD Ryzen 5 5600X 6-Core Processor", "AMD Ryzen 5 5600X"),
                          ("12th Gen Intel(R) Core(TM) i7-12700K", "Intel Core i7-12700K"),
                          ("Intel(R) Core(TM) i5-8400 CPU @ 2.80GHz", "Intel Core i5-8400")):
            self.assertEqual(ns["tidy_name"](raw), want)
        r = subprocess.run(["python3", os.path.join(BIN, "facet-system"), "pc"], capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertGreater(json.loads(r.stdout)["memory"], 0)


class Shell(unittest.TestCase):
    def test_every_vertex_app_has_its_own_taskbar_button(self):
        # they were all "org.quickshell", so they shared one button
        apps = os.path.join(USR, "share", "applications")
        for script in ("facet-mail", "facet-write", "facet-bandbox", "facet-photos", "facet-player", "facet-files"):
            m = re.search(r"QS_APP_ID=(\S+) .*exec qs -p", read(BIN, script))
            self.assertIsNotNone(m, script)
            self.assertTrue(os.path.isfile(os.path.join(apps, m.group(1) + ".desktop")), m.group(1))
        self.assertIn('"vertex-files"', read(QS, "Windows.qml"))

    def test_window_frame_minimise_hides_the_window(self):
        # index 99 is the last desktop now that desktops exist: it must go to the hidden one
        d = read(ROOT, "build_files", "vertex-qtdeco", "vertexdeco.cpp")
        self.assertIn('QStringLiteral("vertex-hidden")', d)
        self.assertNotIn('QStringLiteral("99")', d)
        self.assertIn('workspace "vertex-hidden"', read(USR, "share", "vertex", "niri", "config.kdl"))
        for style in ("cut", "notch", "mirror", "gem"):
            self.assertIn('QLatin1String("%s")' % style, d)

    def test_pop_ups_do_not_pile_up_during_a_game(self):
        t = read(QS, "Notifications.qml")
        self.assertLess(t.index("Ui.addHistory("), t.index("if (quiet) return;"))
        self.assertLess(t.index("if (quiet) return;"), t.index("n.tracked = true"))
        self.assertIn("if (list.length === 0) held = false;", t)

    def test_text_from_other_apps_is_plain(self):
        # a title with HTML in it could load a picture from the internet
        for f, what in (("Notifications.qml", "win.front.summary"), ("CalendarFlyout.qml", "row.modelData.summary"),
                        ("ControlDeck.qml", "deck.mediaTitle\n"), ("Wallpaper.qml", "tile.modelData.name")):
            t = read(QS, f)
            i = t.index("text: " + ("win.front ? (" if what.startswith("win") else "") + what)
            self.assertIn("Text.PlainText", t[i:i + 160], f)

    def test_start_menu_down_key_matches_the_grid(self):
        t = read(QS, "Launcher.qml")
        self.assertIn("columns: Math.max(3, Math.floor(grid.width / tileW))", t)
        self.assertIn("cellWidth: Math.floor(width / win.columns)", t)

    def test_restart_card_counts_down_every_time(self):
        self.assertNotIn("running = false", read(QS, "RestartPrompt.qml"))

    def test_settings_search_knows_every_page(self):
        t = read(QS, "SettingsWindow.qml")
        pages = re.findall(r'\{ id: "(\w+)", +label: "[^"]+", +facet:', t)
        block = t[t.index("property var words"):t.index('property string find')]
        words = re.findall(r"^\s+(\w+): \"", block, re.M)
        self.assertGreater(len(pages), 15)
        self.assertEqual(sorted(pages), sorted(words))

    def test_outside_names_are_shown_as_they_are(self):
        """A web page's title or a file's name can't dress itself up as formatted text."""
        for f, t in (("WindowPeek.qml", "text: card.w.title"), ("VolumeRow.qml", "text: vr.title"), ("Taskbar.qml", "text: modelData.name"),
                     ("../facet-files/Files.qml", "text: win.toast"), ("../facet-files/SideRow.qml", "text: row.label"),
                     ("../facet-media/Player.qml", "text: row.fileName")):
            q = read(QS, f)
            self.assertIn("textFormat: Text.PlainText", q[q.index(t) - 90:q.index(t)], f)

    def test_buttons_and_previews_survive_a_changing_title(self):
        w = read(QS, "Windows.qml")
        self.assertIn("if (k !== extrasKey)", w)
        i = w.index("readonly property var extrasNow")
        self.assertNotIn("w.title", w[i:w.index("return out;", i)])      # titles change all the time
        p = read(QS, "WindowPeek.qml")
        self.assertIn("model: peek.ids", p)
        self.assertNotIn("card.modelData", p)

    def test_lock_screen_comes_back_if_the_shell_stops(self):
        q = read(QS, "LockScreen.qml")
        self.assertIn('command: ["test", "-e", root.note]', q)
        self.assertIn("if (code === 0) root.lock();", q)
        self.assertEqual(q.count("lockObj.locked = false"), 1)      # only unlock(), which also drops the note
        self.assertEqual(q.count("root.unlock()"), 2)               # the right password, and the smoke test
        i = q.index("root.unlock()")
        self.assertIn("result === PamResult.Success", q[i - 80:i])
        self.assertIn('/facet/locked"', read(BIN, "vertex-niri-session"))

    def test_sound_lists_apps_that_play(self):
        s = read(QS, "SoundSection.qml")
        self.assertIn('c === "Stream/Output/Audio" : n.isSink === true', s)
        self.assertNotIn("n.isStream && !n.isSink", s)
        self.assertIn(".concat(sec.allStreams)", s)       # the words are only known once it's tracked

    def test_second_read_of_files_and_snip(self):
        q = read(QS, "..", "facet-files", "Files.qml")
        self.assertIn("if (run !== win.searchRun) return;", q)      # an old search can't cover the folder you went to
        self.assertIn("if (job.cut) setClip([], false);", q)        # a cut made while copying is kept (4.2: the job's own is cleared before it starts)
        self.assertIn("ed.crop.width * ed.k, mouse.x", read(QS, "SnipEditor.qml"))      # crop stays in the picture
        self.assertIn("function isOpen(): bool", read(QS, "Snip.qml"))
        self.assertIn("isOpen", read(BIN, "facet-snip"))

    def test_click_again_closes_the_window_previews(self):
        b, t = read(QS, "Taskbar.qml"), read(QS, "TaskButton.qml")
        # closing them first made a second click open them again
        click = t[t.index("onClicked: {"):t.index("onMiddleClicked")]
        self.assertLess(click.index("peekAt(tb, true)"), click.index("peekDone()"))
        # previews from hovering stay when you click; ones from a click close
        self.assertIn("var again = peekOwner === item && peek.want && peekPinned;", b)
        # auto-hide: the taskbar stays while you're on the previews above it
        self.assertIn("Ui.calendarOpen || peek.want", b)

    def test_preview_window_never_goes_away_inside_its_own_fade(self):
        # 4.0.1, #65: clicking the previews on and off fast crashed the shell. The real
        # check is in smoke-niri.sh ("PEEKS"); this keeps the cause from coming back.
        b = read(QS, "BarPopup.qml")
        code = "\n".join(l.split("//")[0] for l in b.splitlines())
        self.assertRegex(code, r"\n    visible: up\n")
        self.assertNotIn("running", code)
        self.assertIn("onTriggered: if (!pop.want) pop.up = false", code)
        self.assertIn("mask: Region { item: pop.want ? holder : nothing }", code)
        # nor any other window: none is shown or hidden by an animation
        for f in sorted(os.listdir(QS)):
            if not f.endswith(".qml"):
                continue
            t = read(QS, f)
            if re.search(r"^PanelWindow \{", t, re.M):
                m = re.search(r"^    visible: (.*)$", t, re.M)
                self.assertFalse(m and re.search(r"opacity|running|scale", m.group(1)), f)

    def test_only_one_tray(self):
        s = read(USR, "libexec", "facet", "niri-startup")
        m = s.index("mask --runtime 'app-xapp\\x2dsn\\x2dwatcher@autostart.service'")
        self.assertLess(m, s.index("start vertex-session.target"))

    def test_settings_links_stay_in_vertex(self):
        deck = read(QS, "ControlDeck.qml")
        self.assertIn('Ui.openSettings("bluetooth")', deck)
        self.assertIn('Ui.openSettings("sound")', deck)
        self.assertNotIn('"sound-settings"', read(QS, "SoundSection.qml"))     # would open the page it's on
        o = read(BIN, "facet-open")
        for page in ("bluetooth", "sound", "time"):
            self.assertIn("page " + page, o)


if __name__ == "__main__":
    unittest.main()
