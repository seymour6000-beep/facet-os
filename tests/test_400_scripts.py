#!/usr/bin/env python3
"""Vertex OS 4.0.0: bugs found reading every script slowly (usr/bin, libexec/facet)."""
import importlib.machinery
import importlib.util
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import types
import unittest
from unittest import mock

sys.dont_write_bytecode = True
SF = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "system_files"))
BIN, LIB = os.path.join(SF, "usr/bin"), os.path.join(SF, "usr/libexec/facet")


def read(*p):
    return open(os.path.join(SF, *p), encoding="utf-8").read()


def load(path, name):
    ld = importlib.machinery.SourceFileLoader(name, path)
    m = importlib.util.module_from_spec(importlib.util.spec_from_loader(name, ld))
    ld.exec_module(m)
    return m


class Case(unittest.TestCase):
    """A scratch home, fake commands that log what they're asked, and the
    scripts pointed at this copy of common.sh."""

    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        self.fake = os.path.join(self.t, "fake")
        self.home = os.path.join(self.t, "home")
        self.run_dir = os.path.join(self.t, "run")
        self.log = os.path.join(self.t, "log")
        for d in (self.fake, self.home, self.run_dir):
            os.makedirs(d)
        self.st = os.path.join(self.home, ".local/state/facet")
        os.makedirs(self.st)
        self.env = {"PATH": self.fake + ":" + os.environ["PATH"], "HOME": self.home, "USER": "greg",
                    "XDG_RUNTIME_DIR": self.run_dir, "LANG": "C.UTF-8"}

    def mk(self, name, body=""):
        p = os.path.join(self.fake, name)
        with open(p, "w") as f:
            f.write('#!/usr/bin/env bash\necho "%s $*" >> "%s"\n%s\n' % (name, self.log, body))
        os.chmod(p, 0o755)
        return p

    def script(self, rel):
        """A copy whose /usr/libexec/facet paths point into the repo."""
        p = os.path.join(self.t, os.path.basename(rel))
        with open(p, "w") as f:
            f.write(read(rel).replace("/usr/libexec/facet/", LIB + "/"))
        os.chmod(p, 0o755)
        return p

    def sh(self, *a, timeout=30, **env):
        return subprocess.run(list(a), env=dict(self.env, **env), capture_output=True, text=True, timeout=timeout)

    def logged(self):
        return open(self.log).read() if os.path.exists(self.log) else ""

    def wayland(self):
        s = socket.socket(socket.AF_UNIX)
        cwd = os.getcwd()
        os.chdir(self.run_dir)          # short name: unix sockets have a length limit
        s.bind("wayland-9")
        os.chdir(cwd)
        self.addCleanup(s.close)
        return os.path.join(self.run_dir, "wayland-9")


class NiriSession(Case):
    def test_sign_in_target(self):
        # systemd refuses "systemctl start" on these two; they need a target that wants them
        t = read("usr/lib/systemd/user/vertex-session.target")
        self.assertIn("BindsTo=graphical-session.target\n", t)
        self.assertIn("Wants=xdg-desktop-autostart.target\n", t)
        self.assertNotIn("RefuseManualStart", t)
        s = read("usr/libexec/facet/niri-startup")
        self.assertIn("systemctl --user start vertex-session.target", s)
        self.assertNotIn("start xdg-desktop-autostart.target", s)

    def test_chrome_never_opens_by_itself(self):
        s = read("usr/libexec/facet/niri-startup")
        block = s[s.index("for a in "):s.index("systemctl --user start vertex-session.target")]
        auto = os.path.join(self.t, "conf", "autostart")
        os.makedirs(auto)
        for name, ex in (("google-chrome", "google-chrome"), ("com.google.Chrome", "chrome --no-startup-window"), ("steam", "steam -silent")):
            with open(os.path.join(auto, name + ".desktop"), "w") as f:
                f.write("[Desktop Entry]\nExec=%s\n" % ex)
        self.mk("systemctl")
        self.mk("systemd-escape", 'shift; echo "$1" | sed "s/-/\\\\\\\\x2d/g"')
        self.sh("bash", "-c", block, XDG_CONFIG_HOME=os.path.join(self.t, "conf"))
        log = self.logged()
        self.assertIn("mask --runtime app-google\\x2dchrome@autostart.service", log)
        self.assertNotIn("Chrome@autostart", log)
        self.assertNotIn("steam@autostart", log)
        self.assertIn("mask --runtime app-bazzite\\x2dannouncement@autostart.service", log)

    def test_best_mode_runs_inside_niri(self):
        # niri msg needs NIRI_SOCKET, which only exists once Niri has started
        self.assertIn("start /usr/bin/vertex-niri-display auto", read("usr/libexec/facet/niri-startup"))
        self.assertNotIn("vertex-niri-display auto", read("usr/bin/vertex-niri-session"))

    def test_sign_out_cleans_up_and_keeps_the_exit_code(self):
        self.mk("systemctl")
        self.mk("niri", '[ "$1" = --session ] && exit 7; exit 0')
        r = self.sh("bash", self.script("usr/bin/vertex-niri-session"))
        self.assertEqual(r.returncode, 7, r.stderr)
        log = self.logged()
        self.assertLess(log.index("niri --session"), log.index("stop vertex-session.target"))
        self.assertRegex(log, r"unset-environment .*VERTEX_COMPOSITOR")

    def test_classic_keeps_the_taskbar_on_niri(self):
        for c in ("notify-send", "pkill", "facet-plasma-panel", "busctl", "systemctl"):
            self.mk(c)
        s = self.script("usr/bin/facet-session")
        r = self.sh("bash", s, "--classic", VERTEX_COMPOSITOR="niri")
        self.assertEqual(r.returncode, 0)
        self.assertNotIn("pkill", self.logged())
        self.assertIn("switch to KDE", self.logged())
        # and the next sign-in on Niri still starts the shell
        self.mk("qs", "exit 0")
        self.mk("systemd-cat", "exit 1")
        open(s, "a").close()
        txt = open(s).read().replace(LIB + "/firstlogin", "true")
        open(s, "w").write(txt)
        self.sh("bash", s, VERTEX_COMPOSITOR="niri", FACET_WARM="0")
        self.assertIn("quickshell/facet/shell.qml", self.logged())
        os.remove(self.log)
        self.sh("bash", s, FACET_WARM="0")          # KDE: classic means classic
        self.assertNotIn("shell.qml", self.logged())

    def session_with_crash(self, qs):
        self.mk("systemctl")
        self.mk("notify-send")
        self.mk("facet-look", "echo cut")
        self.mk("qs", qs)
        self.mk("systemd-cat", 'shift 2; exec "$@" 2>> "%s/journal"' % self.t)
        s = self.script("usr/bin/facet-session")
        txt = open(s).read().replace(LIB + "/firstlogin", "true")
        open(s, "w").write(txt)
        self.sh("bash", s, VERTEX_COMPOSITOR="niri", FACET_WARM="0", WAYLAND_DISPLAY="wayland-9")
        return open(self.t + "/journal").read()

    def test_crash_reaches_the_log_on_niri(self):
        self.wayland()
        n = self.t + "/n"
        j = self.session_with_crash('[ -f "%s" ] && exit 0; touch "%s"; exit 1' % (n, n))
        self.assertIn("[facet] shell exited with code 1", j)

    def test_sign_out_is_not_a_crash(self):
        w = self.wayland()
        j = self.session_with_crash('( sleep 0.3; rm -f "%s" ) & exit 1' % w)
        self.assertNotIn("shell exited", j)

    def test_first_sign_in_on_niri_gets_the_vertex_look(self):
        for c in ("facet-files-look", "facet-overlay", "facet-drives", "facet-phone", "plasma-apply-colorscheme",
                  "kwriteconfig6", "kreadconfig6", "busctl", "xdg-settings", "flatpak", "facet-look", "balooctl6"):
            self.mk(c, "exit 1" if c == "flatpak" else "")
        s = self.script("usr/libexec/facet/firstlogin")
        self.sh("bash", s, VERTEX_COMPOSITOR="niri")
        self.assertIn("facet-files-look apply", self.logged())
        os.remove(self.log)
        self.sh("bash", s)                           # later on KDE: that look stays
        self.assertNotIn("plasma-apply-colorscheme BreezeDark", self.logged())
        self.assertNotIn("facet-files-look", self.logged())

    def test_display_settings_open_vertex_settings(self):
        self.mk("qs")
        self.mk("systemsettings")
        self.sh("bash", os.path.join(BIN, "facet-open"), "display-settings", VERTEX_COMPOSITOR="niri")
        self.assertIn("ipc call settings page display", self.logged())
        self.assertNotIn("systemsettings", self.logged())

    def test_night_light_helper_ends_with_the_session(self):
        w = self.wayland()
        self.mk("wlsunset", "exec sleep 60")
        p = subprocess.Popen(["bash", os.path.join(LIB, "nightlight")], env=dict(self.env, WAYLAND_DISPLAY="wayland-9"))
        self.addCleanup(p.kill)
        time.sleep(0.5)
        self.assertIsNone(p.poll())
        os.remove(w)
        self.assertEqual(p.wait(10), 0)

    def test_latin_american_keyboard(self):
        r = self.sh(sys.executable, os.path.join(BIN, "facet-system"), "keyboard", "layout", "latam")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.sh(sys.executable, os.path.join(BIN, "facet-system"), "keyboard", "layout", "evil").returncode, 2)
        self.mk("niri")
        s = os.path.join(self.t, "niri-config")
        open(s, "w").write(read("usr/libexec/facet/niri-config").replace("SYS=/usr/share", "SYS=" + SF + "/usr/share"))
        self.sh("bash", s)
        self.assertIn('xkb { layout "latam"; }', open(self.home + "/.config/vertex/niri.kdl").read())
        open(self.st + "/kb-layout", "w").write("us(intl)\n")
        self.sh("bash", s)
        self.assertIn('xkb { layout "us"; variant "intl"; }', open(self.home + "/.config/vertex/niri.kdl").read())

    def test_unplugged_screen_keeps_its_settings(self):
        fd = load(os.path.join(BIN, "facet-display"), "fdisp400")
        conf = self.home + "/.config/vertex"
        os.makedirs(conf)
        out = conf + "/niri-outputs.kdl"
        mode = {"width": 3440, "height": 1440, "refresh_rate": 165000}
        a = {"modes": [mode], "current_mode": 0, "logical": {"scale": 1.0}}
        b = {"modes": [dict(mode, width=3840, height=2160)], "current_mode": 0, "logical": {"scale": 1.5}}
        with mock.patch.dict(os.environ, {"XDG_CONFIG_HOME": self.home + "/.config"}):
            fd.niri_save({"DP-1": a, "HDMI-A-1": b})
            fd.niri_save({"DP-1": dict(a, logical={"scale": 1.25})})
            txt = open(out).read()
            self.assertEqual(txt.count('output "'), 2)
            self.assertIn("scale 1.25", txt)
            self.assertIn('mode "3840x2160@165.000"\n    scale 1.5', txt)
            fd.niri_save({"DP-1": a, "HDMI-A-1": dict(b, logical={"scale": 2.0})})
            txt = open(out).read()
        self.assertEqual(txt.count('output "'), 2)
        self.assertNotIn("scale 1.5", txt)
        self.assertEqual(txt.count("{"), txt.count("}"))


class Snap(Case):
    def fake_niri(self, x):
        win = {"id": 7, "is_focused": True, "is_floating": True,
               "layout": {"tile_pos_in_workspace_view": [x, 300], "window_size": [1200, 800]}}
        ev = {"WindowLayoutsChanged": {"changes": [[7, win["layout"]]]}}
        return self.mk("niri", """case "$*" in
  *event-stream*) sleep 0.3; echo '%s'; sleep 1.5; rm -f "%s/sock" ;;
  *windows*) echo '%s' ;;
  *focused-output*) echo '{"logical": {"width": 3440, "height": 1440}}' ;;
esac""" % (json.dumps(ev), self.t, json.dumps([win])))

    def watch(self, x):
        niri = self.fake_niri(x)
        open(self.t + "/sock", "w").close()
        r = self.sh(sys.executable, os.path.join(BIN, "vertex-snap"), "watch", VERTEX_NIRI=niri, NIRI_SOCKET=self.t + "/sock")
        self.assertEqual(r.returncode, 0, r.stderr)
        return self.logged()

    def test_dragging_to_the_edge_snaps(self):
        # the watcher stopped with an error the first time Niri had nothing to say
        self.assertIn("set-window-width --id 7 50%", self.watch(-60))
        # Super+Down puts it back inside the screen, not past the edge again
        self.assertEqual(json.load(open(self.run_dir + "/facet/snap.json"))["7"], [0.0, 300.0, 1200.0, 800.0])

    def test_right_edge_and_middle(self):
        self.assertIn("--x -580", self.watch(2300))
        os.remove(self.log)
        self.assertNotIn("set-window-width", self.watch(500))


class Bridge(unittest.TestCase):
    def bridge(self):
        nw = load(os.path.join(LIB, "niri-windows.py"), "nw400")
        b = nw.Bridge.__new__(nw.Bridge)
        b.timers = []
        b.GLib = types.SimpleNamespace(timeout_add=lambda ms, f: b.timers.append(f),
                                       timeout_add_seconds=lambda s, f: b.timers.append(f))
        b.state, b.last_desks, b.last_bounce, b.bounce_later = nw.State(), "x", 0.0, False
        return b

    def test_windows_service_restart_is_noticed(self):
        # a dbus proxy stays tied to the service that was running when it was made
        b, sent = self.bridge(), []
        iface = types.SimpleNamespace(Next=lambda **k: sent.append("next"), Update=lambda *a, **k: sent.append("update"),
                                      Desktops=lambda *a, **k: sent.append("desktops"))
        bus = types.SimpleNamespace(get_object=lambda *a: "new")
        b.dbus = types.SimpleNamespace(SessionBus=lambda: bus, Interface=lambda o, i: iface)
        b.iface = "old"
        b.on_error("ServiceUnknown")
        b.timers.pop()()
        self.assertIs(b.iface, iface)
        self.assertEqual(sent, ["next", "update", "desktops"])

    def test_first_moments_after_sign_in(self):
        # nothing known yet, then only the hidden workspace: the helper stopped here with an error
        st = self.bridge().state
        self.assertEqual((st.taskbar_list(), st.desktop_list()), ([], []))
        ws = [{"id": 1, "idx": 1, "name": "vertex-hidden", "output": "A", "is_active": True, "is_focused": True},
              {"id": 2, "idx": 2, "name": None, "output": "A"}, {"id": 3, "idx": 1, "name": None, "output": "B", "is_active": True}]
        st.apply({"WorkspacesChanged": {"workspaces": ws}})
        st.apply({"WindowOpenedOrChanged": {"window": {"id": 9, "app_id": "x", "workspace_id": 2}}})
        self.assertEqual([w["min"] for w in st.taskbar_list()], [False])
        self.assertEqual(st.desktop_list(), [{"n": 1, "active": True, "count": 1}])

    def test_never_left_on_the_hidden_workspace(self):
        b, ran = self.bridge(), []
        b.run_actions = ran.append
        b.state.apply({"WorkspacesChanged": {"workspaces": [
            {"id": 1, "idx": 1, "name": "vertex-hidden", "output": "A", "is_active": False, "is_focused": False},
            {"id": 2, "idx": 2, "name": None, "output": "A", "is_active": True, "is_focused": True}]}})
        for _ in range(2):          # twice within a second
            b.state.apply({"WorkspaceActivated": {"id": 1, "focused": True}})
            b.bounce()
        self.assertEqual(len(ran), 1)
        self.assertEqual(len(b.timers), 1)
        b.last_bounce = 0.0         # a moment later, with nothing new from Niri
        b.timers.pop()()
        self.assertEqual(len(ran), 2)

    def test_alt_tab_to_a_minimised_window_brings_it_back(self):
        # Niri's two messages can arrive apart: acting on the first alone went back without the window
        b, ran = self.bridge(), []
        b.run_actions = ran.append
        b.state.apply({"WorkspacesChanged": {"workspaces": [
            {"id": 1, "idx": 1, "name": "vertex-hidden", "output": "A", "is_active": False, "is_focused": False},
            {"id": 2, "idx": 2, "name": None, "output": "A", "is_active": True, "is_focused": True}]}})
        b.state.apply({"WindowsChanged": {"windows": [{"id": 5, "workspace_id": 2, "is_focused": True}, {"id": 6, "workspace_id": 1}]}})
        b.state.apply({"WorkspaceActivated": {"id": 1, "focused": True}})
        b.bounce_soon()
        b.bounce_soon()
        self.assertEqual((ran, len(b.timers)), ([], 1))
        b.state.apply({"WindowFocusChanged": {"id": 6}})
        b.timers.pop()()
        self.assertEqual(len(ran), 1)
        self.assertIn("move-window-to-workspace", ran[0][0])
        self.assertIn("6", ran[0][0])


class Updates(Case):
    def test_going_back_a_version_sticks(self):
        self.mk("facet-update", '[ "$1" = restart-wanted ] && echo \'{"want": true, "stage": "available", "version": "4.0.1", "snoozed": false}\'; exit 0')
        self.mk("pgrep", "exit 1")
        s = self.script("usr/libexec/facet/auto-restart")
        hold = self.t + "/hold"
        open(hold, "w").write("sha256:abc\n")
        self.sh("bash", s, FACET_RUN_DIR=self.t, FACET_ROLLBACK_HOLD=hold)
        self.assertNotIn("facet-update download", self.logged())
        os.remove(hold)
        self.sh("bash", s, FACET_RUN_DIR=self.t, FACET_ROLLBACK_HOLD=hold)
        self.assertIn("facet-update download", self.logged())

    def test_update_checks_cannot_hang(self):
        self.assertEqual(read("usr/bin/facet-update").count("timeout 60 skopeo inspect"), 2)
        self.assertIn("timeout 300 bootc upgrade --check", read("usr/libexec/facet/update-watch"))
        self.assertIn("timeout 300 bootc upgrade --check", read("usr/libexec/facet/update"))


class PhoneButtons(Case):
    def test_your_own_commands_stay(self):
        self.mk("kdeconnect-cli", "echo abc123")
        d = self.home + "/.config/kdeconnect/abc123/kdeconnect_runcommand"
        os.makedirs(d)
        # as KDE Connect (QSettings) writes it: quotes, backslashes and "é" escaped
        open(d + "/config", "w").write(
            '[General]\ncommands="@ByteArray({\\"u1\\":{\\"command\\":\\"echo \\\\\\"hi\\\\\\"\\",\\"name\\":\\"Caf\\xc3\\xa9\\"}})"\n'
            .replace("\xc3\xa9", "\\xc3\\xa9"))
        tool = [sys.executable, "-I", os.path.join(BIN, "facet-phone"), "commands"]
        for _ in range(2):          # every sign-in
            self.assertEqual(self.sh(*tool).returncode, 0)
        fp = load(os.path.join(BIN, "facet-phone"), "fphone400")
        cmds = fp.saved_commands(d + "/config")
        self.assertEqual(cmds["u1"], {"command": 'echo "hi"', "name": "Café"})
        self.assertEqual(len(cmds), 7)          # 6.0: three more of ours
        # something that can't be read is left alone
        open(d + "/config", "w").write('[General]\ncommands="@ByteArray({oops)"\n')
        self.sh(*tool)
        self.assertIn("oops", open(d + "/config").read())


class SmallOnes(Case):
    def test_trashing_a_link_never_takes_what_it_points_to(self):
        desk = self.home + "/Desktop"
        os.makedirs(desk + "/Real")
        os.makedirs(self.home + "/Elsewhere")
        os.symlink(desk + "/Real", desk + "/Link")
        os.symlink(self.home + "/Elsewhere", desk + "/Out")
        self.mk("gio")
        self.mk("xdg-user-dir", "echo " + desk)
        tool = os.path.join(LIB, "desktop-items.py")
        for n in ("Link", "Out"):
            self.assertEqual(self.sh(sys.executable, "-I", tool, "trash", desk + "/" + n).returncode, 0)
        self.assertEqual(self.logged().count("gio trash"), 2)
        self.assertIn("gio trash -- %s/Link\n" % os.path.realpath(desk), self.logged())
        self.assertIn("/Desktop/Out\n", self.logged())
        self.assertEqual(self.sh(sys.executable, "-I", tool, "trash", self.home + "/Elsewhere").returncode, 2)

    def test_recent_files_from_kde(self):
        rec = load(os.path.join(BIN, "facet-recent-files"), "frec400")
        data = self.home + "/.local/share"
        os.makedirs(data + "/RecentDocuments")
        for i, url in enumerate(("URL[$e]=file:$HOME/a.txt", "URL[$e]=file://$HOME/b c.txt", "URL[$e]=file://" + self.home + "/d$$.txt")):
            open("%s/RecentDocuments/%d.desktop" % (data, i), "w").write("[Desktop Entry]\nType=Link\n%s\n" % url)
        for n in ("a.txt", "b c.txt", "d$.txt"):
            open(os.path.join(self.home, n), "w").close()
        self.assertEqual(sorted(r["name"] for r in rec.recent(self.home)), ["a.txt", "b c.txt", "d$.txt"])

    def test_wifi_name_with_a_colon_is_removed_from_reports(self):
        self.mk("nmcli", r"echo 'Smith\: upstairs'")
        r = self.sh("bash", os.path.join(BIN, "facet-report"), "url", "Joined Smith: upstairs today", FACET_REPORT_BODY="x",
                    FACET_REDACT=os.path.join(LIB, "redact.py"), FACET_REPORT_REALNAME="", FACET_REPORT_HOST="")
        self.assertNotIn("upstairs", r.stdout)
        self.assertIn("network", r.stdout)

    def test_wake_on_lan_connection_with_a_colon(self):
        self.mk("nmcli", r"""case "$*" in *NAME,TYPE*) echo 'Cable\: desk:802-3-ethernet';; esac""")
        self.sh("bash", self.script("usr/bin/facet-settings"), "set", "wol", "on")
        self.assertIn("nmcli connection modify Cable: desk 802-3-ethernet.wake-on-lan magic", self.logged())

    def test_failed_wifi_never_deletes_a_vpn_of_the_same_name(self):
        net = load(os.path.join(BIN, "facet-net"), "fnet400")
        for kind, deleted in (("vpn", False), ("802-11-wireless", True)):
            calls = []

            def run(args, timeout=40, kind=kind, calls=calls):
                calls.append(args)
                if "show" in args:
                    return 0, ("Office:%s\n" % kind) if (kind == "vpn" or len(calls) > 1) else "", ""
                return (0 if "delete" in args else 4), "", "Error: Secrets were required"
            with mock.patch.object(net, "run", run):
                self.assertFalse(net.connect("Office", "wrong", False)["ok"])
            self.assertEqual(["connection", "delete", "id", "Office"] in calls, deleted, kind)

    def test_scan_says_when_a_file_could_not_be_moved(self):
        d = self.home + "/Downloads"
        os.makedirs(d)
        for n in ("a.exe", "b.exe"):
            open(os.path.join(d, n), "w").close()
        self.mk("clamscan", 'rm -f "%s/a.exe"; echo "%s/a.exe: Win.A FOUND"; echo "%s/b.exe: Win.B FOUND"; echo "Scanned files: 2"; exit 1' % (d, d, d))
        self.mk("notify-send")
        r = json.loads(self.sh("bash", os.path.join(BIN, "facet-scan"), "--json", d).stdout)
        self.assertIn("1 couldn't be moved", r["message"])
        self.assertIn("a.exe (Win.A), b.exe (Win.B)", r["message"])
        os.remove(d + "/b.exe")
        r = json.loads(self.sh("bash", os.path.join(BIN, "facet-scan"), "--json", d).stdout)
        self.assertIn("moved them to quarantine", r["message"])

    def test_clipboard_keeps_everything_copied_at_once(self):
        tool = [sys.executable, "-I", os.path.join(LIB, "clipboard.py")]
        ps = []
        for i in range(12):
            p = subprocess.Popen(tool + ["store", "text"], stdin=subprocess.PIPE, env=self.env)
            ps.append((p, i))
        for p, i in ps:
            p.stdin.write(b"item %d" % i)
            p.stdin.close()
        self.assertEqual([p.wait() for p, _ in ps], [0] * 12)
        self.assertEqual(len(json.loads(self.sh(*tool, "list").stdout)), 12)

    def test_sleep_is_not_held_up_by_a_stuck_lock_screen(self):
        dbus = types.ModuleType("dbus")
        dbus.mainloop = types.ModuleType("dbus.mainloop")
        dbus.mainloop.glib = types.ModuleType("dbus.mainloop.glib")
        gi, rep = types.ModuleType("gi"), types.ModuleType("gi.repository")
        rep.GLib = None
        with mock.patch.dict(sys.modules, {"dbus": dbus, "dbus.mainloop": dbus.mainloop, "dbus.mainloop.glib": dbus.mainloop.glib,
                                           "gi": gi, "gi.repository": rep}):
            lw = load(os.path.join(LIB, "niri-lock-watch.py"), "lw400")
        r, w = os.pipe()
        self.addCleanup(os.close, r)
        lw.STATE["fd"] = types.SimpleNamespace(take=lambda: w)
        with mock.patch.object(lw.subprocess, "run", side_effect=subprocess.TimeoutExpired("qs", 10)):
            lw.before_sleep(True)
        self.assertIsNone(lw.STATE["fd"])


class Files(Case):
    def setUp(self):
        super().setUp()
        self.fs = load(os.path.join(LIB, "files.py"), "ffiles400")
        self.src, self.usb = self.t + "/src", self.t + "/usb"
        os.makedirs(self.src + "/dir/sub")
        os.makedirs(self.usb)
        for n in ("one.sh", "dir/two.txt", "dir/sub/three.txt"):
            open(os.path.join(self.src, n), "w").write(n)

    def on_usb_stick(self):
        """FAT: another drive, and permissions can't be kept."""
        def rename(a, b):
            raise OSError(18, "Invalid cross-device link")
        real = shutil.copystat
        def copystat(a, b, **k):
            if not os.path.isdir(a) or os.path.basename(a) == "private":
                raise PermissionError(1, "Operation not permitted")
            real(a, b, **k)
        for m, n, f in ((os, "rename", rename), (shutil, "copystat", copystat)):
            p = mock.patch.object(m, n, f)
            p.start()
            self.addCleanup(p.stop)

    def test_copy_and_move_to_a_usb_stick(self):
        self.on_usb_stick()
        os.makedirs(self.src + "/private", 0o700)
        self.assertTrue(self.fs.transfer("copy", self.usb, [self.src + "/private"])["ok"])
        os.rmdir(self.src + "/private")
        r = self.fs.transfer("copy", self.usb, [self.src + "/one.sh", self.src + "/dir"])
        self.assertEqual((r["ok"], len(r["done"])), (True, 2), r)
        self.assertEqual(open(self.usb + "/dir/sub/three.txt").read(), "dir/sub/three.txt")
        r = self.fs.transfer("move", self.usb, [self.src + "/one.sh", self.src + "/dir"])
        self.assertTrue(r["ok"], r)
        self.assertEqual(os.listdir(self.src), [])
        self.assertEqual(open(self.usb + "/dir (2)/two.txt").read(), "dir/two.txt")

    def test_a_failed_copy_is_reported_and_keeps_the_original(self):
        def full(a, b, **k):
            open(b, "w").write("half")
            raise OSError(28, "No space left on device")
        self.on_usb_stick()
        with mock.patch.object(shutil, "copyfile", full):
            for kind in ("copy", "move"):
                r = self.fs.transfer(kind, self.usb, [self.src + "/one.sh", self.src + "/dir"])
                self.assertEqual(r["failed"], ["one.sh", "dir"])
        self.assertTrue(os.path.exists(self.src + "/one.sh"))
        self.assertTrue(os.path.exists(self.src + "/dir/sub/three.txt"))      # never deleted unless copied
        self.assertEqual([f for _d, _s, fs in os.walk(self.usb) for f in fs], [])   # and no half files left

    def test_move_a_private_folder_to_a_usb_stick(self):
        self.on_usb_stick()
        os.makedirs(self.src + "/private")
        open(self.src + "/private/a.txt", "w").write("a")
        r = self.fs.transfer("move", self.usb, [self.src + "/private"])
        self.assertTrue(r["ok"], r)
        self.assertFalse(os.path.exists(self.src + "/private"))
        self.assertEqual(open(self.usb + "/private/a.txt").read(), "a")

    def test_names_a_stick_takes_for_one_never_lose_a_file(self):
        self.on_usb_stick()
        for n in ("A.txt", "a.txt"):
            open(self.src + "/dir/" + n, "w").write(n)
        real = os.path.lexists
        def lexists(p):         # FAT: capitals don't count
            d, n = os.path.split(p)
            return real(p) or (d.startswith(self.usb) and os.path.isdir(d) and n.lower() in [x.lower() for x in os.listdir(d)])
        with mock.patch.object(os.path, "lexists", lexists):
            r = self.fs.transfer("move", self.usb, [self.src + "/dir"])
        self.assertEqual((r["ok"], r["failed"]), (False, ["dir"]))
        self.assertEqual([open(self.src + "/dir/" + n).read() for n in ("A.txt", "a.txt")], ["A.txt", "a.txt"])
        self.assertEqual(open(self.src + "/dir/sub/three.txt").read(), "dir/sub/three.txt")

    def test_originals_stay_until_the_stick_has_really_got_them(self):
        self.on_usb_stick()
        with mock.patch.object(self.fs, "flush", lambda d: False):
            r = self.fs.transfer("move", self.usb, [self.src + "/one.sh"])
        self.assertFalse(r["ok"])
        self.assertTrue(os.path.exists(self.src + "/one.sh"))
        r = self.fs.transfer("move", self.usb, [self.src + "/one.sh"])
        self.assertTrue(r["ok"], r)

    def test_links_in_a_folder_are_copied_as_links(self):
        os.symlink("two.txt", self.src + "/dir/link")
        os.symlink("/", self.src + "/dir/root")
        self.assertTrue(self.fs.transfer("copy", self.usb, [self.src + "/dir"])["ok"])
        self.assertEqual(os.readlink(self.usb + "/dir/link"), "two.txt")
        self.assertEqual(os.readlink(self.usb + "/dir/root"), "/")

    def test_hiding_hidden_files_unpicks_them(self):
        q = open(os.path.join(LIB, "../../share/vertex/quickshell/facet-files/Files.qml"), encoding="utf-8").read()
        self.assertIn("onShowHiddenChanged: { selected = {}; anchorIndex = -1; }", q)

    def test_rename_only_changing_capitals(self):
        a, b = self.src + "/photo.jpg", self.src + "/Photo.jpg"
        open(a, "w").write("x")
        open(b, "w").write("y")
        self.assertFalse(self.fs.same_but_case(a, b))       # two files: never one over the other
        self.assertTrue(self.fs.same_but_case(a, a))        # one file under both names (USB sticks)
        os.unlink(b)
        os.link(a, b)
        self.assertFalse(self.fs.same_but_case(a, b))

    def test_never_into_itself_even_through_a_link(self):
        os.symlink(self.src + "/dir", self.t + "/link")
        r = self.fs.transfer("copy", self.t + "/link/sub", [self.src + "/dir"])
        self.assertEqual(r["failed"], ["dir"])

    def test_window_opens_with_the_corner_style_you_have_now(self):
        self.mk("qs", 'echo "corners=$VERTEX_CORNER_STYLE motion=$FACET_REDUCE_MOTION" >> "%s"' % self.log)
        open(self.st + "/corner-style", "w").write("leaf\n")
        s = self.script("usr/bin/facet-files")
        txt = open(s).read().replace("[ -f /usr/share/vertex/quickshell/facet-files/shell.qml ]", "true")
        open(s, "w").write(txt)
        self.sh("bash", s, self.home, VERTEX_CORNER_STYLE="cut")
        self.assertIn("corners=leaf motion=0", self.logged())


if __name__ == "__main__":
    unittest.main(verbosity=1)
