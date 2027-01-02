#!/usr/bin/env python3
"""Alloy 1.4.1: the line-by-line review. One check for each thing that was wrong."""
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import types
import unittest

sys.dont_write_bytecode = True          # (nothing left behind in system_files)
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SF = os.path.join(ROOT, "system_files", "usr")
QS = os.path.join(SF, "share/vertex/quickshell")
WEB = os.path.join(SF, "share/vertex/browser")


def read(*p):
    with open(os.path.join(*p), encoding="utf-8") as f:
        return f.read()


def load(path, name):
    spec = importlib.util.spec_from_loader(name, importlib.machinery.SourceFileLoader(name, path))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def js(code):
    p = subprocess.run(["node", "-e", code], capture_output=True, text=True)
    assert p.returncode == 0, p.stderr
    return p.stdout.strip()


def fn(text, name):
    """One function out of a QML file, as it stands there."""
    at = text.index("function " + name + "(")
    depth, i = 0, text.index("{", at)
    for j in range(i, len(text)):
        depth += {"{": 1, "}": -1}.get(text[j], 0)
        if depth == 0:
            return text[at:j + 1]
    raise AssertionError(name)


class Base(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.bin = self.t + "/bin"
        os.makedirs(self.bin)
        self.addCleanup(shutil.rmtree, self.t, True)
        self.env = dict(os.environ, HOME=self.t, XDG_STATE_HOME=self.t + "/state", XDG_CONFIG_HOME=self.t + "/config",
                        XDG_RUNTIME_DIR=self.t + "/run", PATH=self.bin + ":" + os.environ["PATH"])
        os.makedirs(self.t + "/run")

    def fake(self, name, body):
        with open(self.bin + "/" + name, "w") as f:
            f.write("#!/bin/bash\n" + body + "\n")
        os.chmod(self.bin + "/" + name, 0o755)

    def script(self, name):
        """A copy that finds Alloy's own files here, not in /usr."""
        p = self.t + "/" + name
        with open(p, "w") as f:
            f.write(read(SF, "bin", name).replace("/usr/libexec/facet/", SF + "/libexec/facet/"))
        return p

    def run_(self, *a, **k):
        return subprocess.run(a, capture_output=True, text=True, env=self.env, **k)


class Pins(Base):
    def test_a_name_with_spaces_and_commas_is_kept(self):
        apps = read(QS, "facet/Apps.qml")
        ids = ["app:Forza Horizon 5", "app:Papers, Please!", "browser", "app:org.kde.kate", "app:Pokémon (test)*'~"]
        out = json.loads(js("%s\n%s\nvar l=%s; var s=l.map(pinWrite).join(','); console.log(JSON.stringify([s, s.split(',').map(pinRead)]))"
                            % (fn(apps, "pinWrite"), fn(apps, "pinRead"), json.dumps(ids))))
        self.assertEqual(out[1], ids)
        r = self.run_("bash", self.script("facet-settings"), "set", "pins", out[0])
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(read(self.t, "state/facet/pins").strip(), out[0])

    def test_more_than_24_fit_and_rubbish_does_not(self):
        many = ",".join("app:a%d" % i for i in range(60))
        self.assertEqual(self.run_("bash", self.script("facet-settings"), "set", "pins", many).returncode, 0)
        for bad in ("a b", "a,,b", "a;b", "$(x)", "a," * 7000 + "b"):
            self.assertEqual(self.run_("bash", self.script("facet-settings"), "set", "pins", bad).returncode, 2, bad[:20])

    def test_dropping_by_where_things_are(self):
        code = fn(read(QS, "facet/Taskbar.qml"), "dropAt")
        # a wide one (its name showing) between narrow ones
        self.assertEqual(js("var b=[{x:0,width:50},{x:50,width:50},{x:100,width:260},{x:360,width:50}], pinned={count:4,itemAt:i=>b[i]};%s;"
                            "console.log([dropAt(0,0),dropAt(0,60),dropAt(0,150),dropAt(0,230),dropAt(0,400),dropAt(3,-300),dropAt(3,-100)].join())" % code), "0,1,1,2,3,2,3")

    def test_an_apps_windows_by_its_own_other_name(self):
        code = fn(read(QS, "facet/Windows.qml"), "appNames")
        self.assertEqual(js("var strip=x=>String(x).replace(/\\.desktop$/,'').toLowerCase(), Apps={list:[{id:'com.discordapp.Discord',wm:'discord'},{id:'kate',wm:''}]};%s;"
                            "console.log(appNames('com.discordapp.discord').join()+' '+appNames('kate').join())" % code), "com.discordapp.discord,discord kate")


class Helpers(Base):
    def test_whats_new_is_alloys(self):
        src = read(SF, "bin/facet-update")
        self.assertIn("facet-os/sunholm/CHANGELOG.md", src)
        self.assertNotIn("facet-os/main/CHANGELOG.md", src)

    def test_sound_modes_with_spaces(self):
        self.fake("pactl", 'echo "$*" >> "%s/log"' % self.t)
        r = self.run_("python3", SF + "/bin/facet-system", "sound", "mode", "alsa_card.pci-0000", "HiFi (Headphones, Mic)")
        self.assertIn("HiFi (Headphones, Mic)", read(self.t, "log"), r.stderr)

    def test_copied_again_as_plain_text(self):
        clip = SF + "/libexec/facet/clipboard.py"
        self.fake("wl-paste", 'echo text/plain')
        self.fake("wl-copy", 'echo "$*" > "%s/log"; cat > /dev/null' % self.t)
        self.run_("python3", clip, "store", "text", input='{"a": 1}')
        item = json.loads(self.run_("python3", clip, "list").stdout)[0]
        self.assertEqual(self.run_("python3", clip, "copy", item["id"]).returncode, 0)
        self.assertEqual(read(self.t, "log").strip(), "--type text/plain")

    def test_passwords_are_never_in_the_list(self):
        clip = SF + "/libexec/facet/clipboard.py"
        self.fake("wl-paste", 'printf "text/plain\\nx-kde-passwordManagerHint\\n"')
        self.run_("python3", clip, "store", "text", input="hunter2")
        self.assertEqual(json.loads(self.run_("python3", clip, "list").stdout), [])
        self.assertIn("Host.copySecret(r.password)", read(WEB, "PasswordsPage.qml"))
        self.assertIn('"x-kde-passwordManagerHint"', read(ROOT, "build_files/vertex-browser/main.cpp"))

    def test_desktop_icons_are_in_a_backup(self):
        os.environ.update(XDG_STATE_HOME=self.t + "/state", XDG_CONFIG_HOME=self.t + "/config")
        try:
            b = load(SF + "/libexec/facet/backup.py", "backup141")
            os.makedirs(self.t + "/state/facet", exist_ok=True)
            self.assertIn('"strip"', read(SF, "libexec/facet/backup.py"))
            self.assertIn("desktop-strip.json", read(QS, "facet/Wallpaper.qml"))
            self.assertTrue(b.LABELS["strip"])
        finally:
            os.environ.pop("XDG_STATE_HOME", None); os.environ.pop("XDG_CONFIG_HOME", None)

    def test_mail_addresses(self):
        m = re.compile(re.search(r'EMAIL_RE = re.compile\(r"(.*)"\)', read(SF, "libexec/facet/mail.py")).group(1))
        for ok in ("o'brien@example.com", "a.b+c@mail.example.co", "x_y-z@e.ca"):
            self.assertTrue(m.match(ok), ok)
        for bad in ("a b@e.com", "a@e", "a\n@e.com", '"a"@e.com', "a,b@e.com", "<a@e.com>"):
            self.assertFalse(m.match(bad), bad)

    def test_light_themes_get_light_apps(self):
        for theme, want in (("alloy", "BreezeLight"), ("cream", "BreezeLight"), ("night", "FacetGlass")):
            self.fake("facet-look", 'case "$1 $2" in "theme status") echo %s ;; "accent status") echo petrol ;; *) echo "look $*" >> "%s/log" ;; esac' % (theme, self.t))
            self.fake("plasma-apply-colorscheme", 'echo "scheme $*" >> "%s/log"' % self.t)
            for n in ("kwriteconfig6", "gsettings", "kbuildsycoca6", "plasma-apply-cursortheme"):
                self.fake(n, "exit 0")
            open(self.t + "/log", "w").close()
            self.run_("bash", SF + "/bin/facet-files-look", "apply")
            self.assertIn("scheme " + want, read(self.t, "log"), theme)
            self.assertIn("look accent petrol", read(self.t, "log"))


class SuperKey(unittest.TestCase):
    def test_open_devices_stay_open(self):
        opened, closed = [], []

        class Dev:
            def __init__(self, path):
                self.path, self.fd, self.name = path, 9, "keyboard"
                opened.append(path)

            def capabilities(self, *a, **k):
                return {1: [125, 30, 28, 57], 2: [0, 1]}

            def close(self):
                closed.append(self.path)
        paths = ["/dev/input/event1", "/dev/input/event2"]
        ev = types.SimpleNamespace(list_devices=lambda: list(paths), InputDevice=Dev, UInput=None,
                                   ecodes=types.SimpleNamespace(EV_KEY=1, EV_REL=2, KEY_LEFTMETA=125, KEY_RIGHTMETA=126, KEY_A=30, BTN_LEFT=272, BTN_MOUSE=272, REL_X=0))
        old = sys.modules.get("evdev")
        sys.modules["evdev"] = ev
        try:
            m = load(SF + "/libexec/facet/superkey.py", "superkey141")
            devs, known = m.devices([], set())
            self.assertEqual(sorted(opened), paths)
            for _ in range(5):
                devs, known = m.devices(devs, known)
            self.assertEqual(sorted(opened), paths)
            self.assertEqual(closed, [])
            paths[:] = ["/dev/input/event2", "/dev/input/event7"]
            devs, known = m.devices(devs, known)
            self.assertEqual((opened[2:], closed), (["/dev/input/event7"], ["/dev/input/event1"]))
        finally:
            sys.modules.pop("evdev") if old is None else sys.modules.__setitem__("evdev", old)


class Apps(unittest.TestCase):
    def test_files_leaves_the_trash_alone(self):
        s = read(QS, "facet-files/Files.qml")
        self.assertIn("if (inTrash) {", s[s.index("function paste("):][:200])
        self.assertIn("isn't plugged in any more", s)

    def test_mail_finishes_sending(self):
        s = read(QS, "facet-mail/Mail.qml")
        self.assertEqual(s.count("&& !sending) Qt.quit()") + s.count("&& !win.sending) Qt.quit()"), 2)

    def test_links_open(self):
        opens = read(SF, "bin/facet-open")
        for f in ("facet-write/Write.qml", "facet-mail/Mail.qml"):
            for verb in re.findall(r'"facet-open", "([\w-]+)"', read(QS, f)):
                self.assertRegex(opens, r"(?m)^\s*([\w|-]+\|)?%s(\|[\w|-]+)?\)" % re.escape(verb), f)

    def test_settings_keeps_the_second_switch(self):
        s = read(QS, "facet/SysQuery.qml")
        out = js("""var ran=[], line=[], actProc={running:false, command:[]};
            var start=()=>{ ran.push(actProc.command.slice(1).join(' ')); };
            Object.defineProperty(actProc,'running',{get(){return this.r===true}, set(v){ this.r=v; if(v) start(); }});
            %s
            act(['a','on']); act(['a','on']); act(['b','off']); act(['b','off']); act(['c','on']);
            var q={get line(){return line}, set line(v){line=v}, load(){ran.push('load')}, act};
            for (var i=0;i<3;i++) { actProc.r=false; var l=q.line; if (l.length===0) q.load(); else { q.line=l.slice(1); q.act(l[0]); } }
            console.log(ran.join())""" % fn(s, "act"))
        self.assertEqual(out, "a on,b off,c on,load")


class Browser(unittest.TestCase):
    def test_tabs(self):
        w = read(WEB, "BrowserWindow.qml")
        out = js("""var current=0, tab=null, T=(n,p)=>({n:n,pinned:!!p}), tabs=[T('p',1),T('q',1),T('a'),T('b')];
            function sessionChanged(){}
            %s
            %s
            moveTab(3,0); var r=[tabs.map(t=>t.n).join('')]; moveTab(0,3); r.push(tabs.map(t=>t.n).join('')); moveTab(2,3); r.push(tabs.map(t=>t.n).join(''));
            console.log(r.join())""" % (fn(w, "pins"), fn(w, "moveTab")))
        self.assertEqual(out, "pqba,qpba,qpab")
        self.assertIn("tabs[at].openerOf === from", fn(w, "adoptNewWindow"))
        self.assertIn("mapToItem(chip.win.contentItem", read(WEB, "TabChip.qml"))

    def test_clear_list_clears_it(self):
        self.assertIn('dp.win.browser.downloads.filter(d => d.state === "progress")', read(WEB, "DownloadsPage.qml"))


if __name__ == "__main__":
    unittest.main()
