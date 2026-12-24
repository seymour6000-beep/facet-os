#!/usr/bin/env python3
"""Vertex OS 4.0.0: taskbar clicks, open apps, previews, hover cards, Show
desktop, virtual desktops, accent colours everywhere, and the other 4.0 fixes."""
import glob
import os
import re
import sys
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
QS = os.path.join(ROOT, "system_files", "usr", "share", "vertex", "quickshell", "facet")


def read(*p):
    return open(os.path.join(ROOT, *p), encoding="utf-8").read()


def qml(name):
    return open(os.path.join(QS, name), encoding="utf-8").read()


class Taskbar(unittest.TestCase):
    def test_click_on_open_app_restores_or_minimises(self):
        t = qml("TaskButton.qml")
        # one window: activate (restore / focus / minimise); several: the previews; none: open the app
        self.assertIn("if (windowCount > 1 && taskbar) { taskbar.peekAt(tb, true); return; }", t)
        self.assertIn("if (windowCount === 1 && Windows.activate(pinId)) return;", t)
        self.assertIn("if (pinned) Apps.open(pinId);", t)
        w = qml("Windows.qml")
        self.assertIn('run("activate", [pick.id], 0, 0);', w)

    def test_open_apps_that_are_not_pinned_show(self):
        b = qml("Taskbar.qml")
        self.assertIn("model: Windows.extras", b)
        self.assertEqual(b.count("delegate: TaskButton {"), 2)
        w = qml("Windows.qml")
        self.assertIn('out.push({ id: "win:" + key', w)
        self.assertIn('if (key.indexOf("steam_app_") === 0) continue;', w)   # games stay off the taskbar
        m = qml("Menus.qml")
        self.assertIn('{ label: "Pin to taskbar", action: () => Apps.togglePin(e), facet: "plus" }', m)

    def test_hover_cards_are_their_own_layer(self):
        b = qml("Taskbar.qml")
        # 3.x drew these above the taskbar's top edge, inside its window: cut off, never seen
        self.assertNotIn("anchors.bottom: parent.top", b)
        self.assertIn("BarPopup {\n        id: tipPop", b)
        p = qml("BarPopup.qml")
        self.assertIn("WlrLayershell.layer: WlrLayer.Overlay", p)
        self.assertIn("WlrLayershell.keyboardFocus: WlrKeyboardFocus.None", p)
        self.assertIn("exclusionMode: ExclusionMode.Ignore", p)

    def test_previews(self):
        p = qml("WindowPeek.qml")
        self.assertIn("ScreencopyView {", p)
        self.assertIn("captureSource: card.live && peek.want ? peek.screen : null", p)   # only while shown
        self.assertIn("onClicked: Windows.closeWindow(card.w.id)", p)
        self.assertIn("Windows.activateWindow(card.w.id)", p)

    def test_desktop_switcher(self):
        b = qml("Taskbar.qml")
        self.assertIn("onClicked: Windows.goDesktop(deskChip.modelData.n)", b)
        self.assertIn("visible: Windows.niri", b)
        self.assertIn("onClicked: Windows.goDesktop(Math.max(1, Windows.desktopCount) + 1)", b)

    def test_show_desktop_is_real(self):
        self.assertIn('{ label: "Show desktop", action: () => Windows.showDesktop(), facet: "display" }', qml("Menus.qml"))
        o = read("system_files/usr/bin/facet-open")
        self.assertIn('[ "${VERTEX_COMPOSITOR:-}" = niri ] && exec facet-windows showdesktop -', o)


class Sound(unittest.TestCase):
    def test_sound_page(self):
        sw = qml("SettingsWindow.qml")
        self.assertIn('SoundSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "sound" }', sw)
        s = qml("SoundSection.qml")
        self.assertIn("readonly property var outputs: nodes.filter(n => n && audioOf(n) && n.isSink && !n.isStream)", s)
        self.assertIn("readonly property var inputs: nodes.filter(n => n && audioOf(n) && !n.isSink && !n.isStream)", s)
        self.assertIn('c === "Stream/Output/Audio"', s)      # apps that play, by PipeWire's own word for it
        self.assertIn("onPicked: Pipewire.preferredDefaultAudioSink = modelData", s)
        self.assertIn("onPicked: Pipewire.preferredDefaultAudioSource = modelData", s)
        # only tracked (live) while the page is open
        self.assertIn("objects: sec.shown ? sec.outputs.concat(sec.inputs).concat(sec.allStreams) : []", s)
        v = qml("VolumeRow.qml")
        self.assertIn("a.volume = Math.max(0, Math.min(1, v));", v)
        # inline components can't see the page's ids: the rows are their own files
        self.assertNotIn("component ", s)


class Screenshot(unittest.TestCase):
    def test_keys_open_the_snip_bar(self):
        c = read("system_files/usr/share/vertex/niri/config.kdl")
        self.assertIn('Print            hotkey-overlay-title="Screenshot" { spawn "facet-snip" "open"; }', c)
        self.assertIn('Mod+Shift+S      hotkey-overlay-title="Screenshot" { spawn "facet-snip" "open"; }', c)
        self.assertIn("Alt+Print        { screenshot-window; }", c)          # still saves at once
        self.assertIn("Snip {}", qml("shell.qml"))
        self.assertIn("dnf5 -y install --setopt=install_weak_deps=False grim", read("build_files/build.sh"))

    def test_editor(self):
        e = qml("SnipEditor.qml")
        for t in ('"crop"', '"pen"', '"mark"', '"arrow"', '"box"'):
            self.assertIn("ed.tool === " + t, e)
        self.assertIn('var path = ed.shotsDir + "/Screenshot " + ed.stamp() + ".png";', e)
        self.assertIn("Qt.size(ed.crop.width, ed.crop.height)", e)       # saved at full size
        s = qml("Snip.qml")
        self.assertIn('target: "snip"', s)
        self.assertIn("WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None", s)

    def test_helper_only_copies_its_own_files(self):
        import subprocess, tempfile
        with tempfile.TemporaryDirectory() as t:
            env = dict(os.environ, XDG_RUNTIME_DIR=t, HOME=t, PATH=os.environ["PATH"])
            os.makedirs(os.path.join(t, "facet", "snip"))
            outside = os.path.join(t, "secret.png")
            open(outside, "wb").write(b"x")
            sh = os.path.join(ROOT, "system_files/usr/bin/facet-snip")
            for bad in (outside, os.path.join(t, "facet", "snip", "..", "..", "secret.png"), "/etc/passwd", ""):
                r = subprocess.run(["bash", sh, "copy", bad], env=env, capture_output=True)
                self.assertEqual(r.returncode, 2, bad)
            r = subprocess.run(["bash", sh, "saved", "/etc/passwd"], env=env, capture_output=True)
            self.assertEqual(r.returncode, 2)
            r = subprocess.run(["bash", sh, "nonsense"], env=env, capture_output=True)
            self.assertEqual(r.returncode, 2)


class Files(unittest.TestCase):
    """Vertex Files: the helper and how folders open."""
    def run_helper(self, *args, home=None):
        import json, subprocess
        env = dict(os.environ)
        if home:
            env["HOME"] = home
        r = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "system_files/usr/libexec/facet/files.py")] + list(args),
                           capture_output=True, text=True, env=env)
        return json.loads(r.stdout) if r.stdout.strip() else None, r.returncode

    def test_copy_move_rename_mkdir_search(self):
        import tempfile
        with tempfile.TemporaryDirectory() as t:
            a, b = os.path.join(t, "a"), os.path.join(t, "b")
            os.makedirs(os.path.join(a, "inner"))
            os.makedirs(b)
            open(os.path.join(a, "photo.jpg"), "w").write("x")
            open(os.path.join(b, "photo.jpg"), "w").write("y")
            r, _ = self.run_helper("copy", b, os.path.join(a, "photo.jpg"))
            self.assertEqual(r["done"], [os.path.join(b, "photo (2).jpg")])      # never overwrites
            r, _ = self.run_helper("copy", os.path.join(a, "inner"), a)          # into itself: refused
            self.assertEqual(r["failed"], ["a"])
            r, _ = self.run_helper("move", b, os.path.join(a, "inner"))
            self.assertTrue(os.path.isdir(os.path.join(b, "inner")))
            r, code = self.run_helper("rename", os.path.join(b, "photo.jpg"), "../evil")
            self.assertEqual(code, 2)
            r, _ = self.run_helper("rename", os.path.join(b, "photo.jpg"), "photo (2).jpg")
            self.assertFalse(r["ok"])                                             # taken
            r, _ = self.run_helper("rename", os.path.join(b, "photo.jpg"), "beach.jpg")
            self.assertTrue(os.path.exists(os.path.join(b, "beach.jpg")))
            self.run_helper("mkdir", b, "New folder")
            r, _ = self.run_helper("mkdir", b, "New folder")
            self.assertEqual(r["path"], os.path.join(b, "New folder (2)"))
            os.makedirs(os.path.join(t, ".hidden"))
            open(os.path.join(t, ".hidden", "beach-secret.jpg"), "w").write("z")
            r, _ = self.run_helper("search", t, "BEACH")
            self.assertEqual([x["name"] for x in r], ["beach.jpg"])              # hidden folders skipped
            r, code = self.run_helper("copy", "relative/dir", os.path.join(b, "beach.jpg"))
            self.assertEqual(code, 2)

    def test_folders_open_in_vertex_files(self):
        m = read("system_files/usr/share/facet/mimeapps-facet.list")
        self.assertIn("inode/directory=vertex-files.desktop", m)
        o = read("system_files/usr/bin/facet-open")
        self.assertLess(o.index("have facet-files && exec facet-files"), o.index('have dolphin && exec dolphin --new-window "$dir"'))
        f = read("system_files/usr/bin/facet-files")
        self.assertIn('command -v dolphin >/dev/null 2>&1 && exec dolphin --new-window "$arg"', f)   # fallback
        b = read("build_files/build.sh")
        self.assertIn("for f in Theme Prism HaloLine VCard Icon IconButton FButton; do\n    cp /usr/share/vertex/quickshell/facet/$f.qml /usr/share/vertex/quickshell/facet-files/$f.qml", b)

    def test_trash_never_deletes(self):
        h = read("system_files/usr/libexec/facet/files.py")
        self.assertIn('["gio", "trash", "--", s]', h)
        # nothing here deletes, except: a half-written copy, and the original once
        # a move to another drive has been copied whole (test_400_scripts tries both)
        def part(name):
            i = h.index("def %s(" % name)
            return h[i:h.index("\n\n\n", i)]
        rest = h.replace(part("copy_file"), "").replace(part("move_any"), "")
        # 4.5, Undo: once a file is back from the Trash, the Trash's own note about it goes too. Only that.
        note = 'os.unlink(os.path.join(folder, "info", note))'
        self.assertEqual(rest.count(note), 1)
        self.assertLess(rest.index("move_any(b, a)\n                    " + note), rest.index(note))
        rest = rest.replace(note, "")
        # ...and taking back "New folder" uses rmdir, which refuses a folder with anything in it
        self.assertEqual(rest.count("os.rmdir(b)"), 1)
        rest = rest.replace("os.rmdir(b)", "")
        for bad in ("os.remove", "os.unlink", "shutil.rmtree", "rmdir"):
            self.assertNotIn(bad, rest)
        m = part("move_any")
        self.assertLess(m.index("copy_any(s, target)"), m.index("shutil.rmtree(s)"))
        self.assertLess(m.index("copy_any(s, target)"), m.index("os.unlink(s)"))


class StartMenu(unittest.TestCase):
    def test_power_buttons_labelled_and_date_live(self):
        l = qml("Launcher.qml")
        for lab in ('label: "Lock"', 'label: "Sleep"', 'label: "Restart"', 'label: "Shut down"; danger: true;'):
            self.assertIn(lab, l)
        self.assertIn('Qt.formatDateTime(todayClock.date, "dddd, MMMM d")', l)
        self.assertNotIn("Qt.formatDateTime(new Date()", l)
        self.assertIn('onClicked: Ui.powerAction("shutdown")', l)     # still through the countdown


class Accent(unittest.TestCase):
    def test_no_fixed_vertex_blue_in_the_shell_and_apps(self):
        bad = []
        for d in ("facet", "facet-mail", "facet-media", "facet-write", "facet-bandbox"):
            for f in glob.glob(os.path.join(ROOT, "system_files/usr/share/vertex/quickshell", d, "*.qml")):
                s = open(f, encoding="utf-8").read()
                if re.search(r"Qt\.rgba\(0\.36, 0\.(55|48), 1,|Qt\.rgba\(0\.55, 0\.36, 0\.96,", s):
                    bad.append(os.path.relpath(f, ROOT))
        self.assertEqual(bad, [])
        self.assertIn("function acc(a) { return Qt.rgba(accent.r, accent.g, accent.b, a); }", qml("Theme.qml"))


class Fixes(unittest.TestCase):
    def test_icon_fallback_keeps_binding(self):
        i = qml("Icon.qml")
        self.assertNotIn('root.facet = ""', i)
        self.assertIn("root.failedFacet = root.facet", i)

    def test_vcard_follows_corner_styles(self):
        v = qml("VCard.qml")
        for c in ("tl", "tr", "br", "bl"):
            self.assertIn('Theme.radiusFor(Theme.cornerStyle, card.radius, "%s")' % c, v)
        self.assertIn("visible: !Theme.roundCorners", v)


if __name__ == "__main__":
    unittest.main(verbosity=1)
