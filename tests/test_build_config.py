"""Checks for the build files: workflows parse, ISO config renders and is safe,
Containerfile sources exist, desktop files are well-formed, every file the
scripts reference is shipped."""
import json, configparser, os, re, tomllib, unittest, yaml

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SF = os.path.join(ROOT, "system_files")


def read(*p):
    with open(os.path.join(ROOT, *p)) as f:
        return f.read()


class Build(unittest.TestCase):
    def test_workflows_parse(self):
        for wf in ("build.yml", "build-iso.yml"):
            y = yaml.safe_load(read(".github", "workflows", wf))
            self.assertIn("jobs", y)
            self.assertTrue(y[True] if True in y else y["on"])  # 'on' key

    def test_installer_iso(self):
        iso = yaml.safe_load(read("installer", "iso.yaml"))
        label = iso["label"]
        self.assertEqual(label, "Alloy-OS-Live")
        for e in iso["grub2"]["entries"]:
            self.assertIn("CDLABEL=" + label + " ", e["linux"] + " ")   # boot entries must find the USB
            self.assertIn("Alloy OS", e["name"])   
        for f in ("titanoboa_hook_preinitramfs.sh", "titanoboa_hook_postrootfs.sh"):
            self.assertIn("'alloy-os*'", read("installer", f))
            self.assertNotIn("'bazzite*'", read("installer", f))
        post = read("installer", "titanoboa_hook_postrootfs.sh")
        func_body, after_func = post.split("is_nvidia_image() {")[1].split("\n}\n", 1)
        self.assertNotIn("$imageref == *-nvidia*", after_func)   # every Nvidia check goes through the function
        self.assertIn("/etc/facet-live-nvidia", read("installer", "build.sh"))
        # "rpm -qa | grep -q" silently fails under pipefail (grep exits early) — the
        # bug that skipped the live-USB Nvidia step in the first ISO.
        for f in ("build.sh", "titanoboa_hook_postrootfs.sh"):
            code = "\n".join(l for l in read("installer", f).splitlines() if not l.lstrip().startswith("#"))
            self.assertNotRegex(code, r"rpm -qa \| grep -q")
        self.assertIn("VARIANT_ID", post.split("is_nvidia_image() {")[1].split("\n}\n", 1)[0])
        self.assertIn("FACET_NVIDIA", post.split("is_nvidia_image() {")[1].split("\n}\n", 1)[0])
        self.assertIn("facet-firstboot.service", post)          # not run inside the live USB
        self.assertIn("/etc/facet-live", post)
        self.assertIn("app/com.google.Chrome/x86_64/stable", read("installer", "kde_flatpaks", "flatpaks"))
        # Live try-it session runs on standard Bazzite (open graphics driver works from
        # USB on every card); the Nvidia system is what gets installed.
        bw = yaml.safe_load(read(".github", "workflows", "build.yml"))
        names = {m["name"]: m["base"] for m in bw["jobs"]["build"]["strategy"]["matrix"]["include"]}
        self.assertEqual(names["alloy-os-live"], "ghcr.io/ublue-os/bazzite:stable")
        # 2.9: the installed system stands on Alloy's own base, with the open Nvidia driver
        self.assertEqual(names["alloy-os"], "own")
        base = read("base", "Containerfile")
        self.assertIn("akmods-nvidia-open", base)
        self.assertEqual([l for l in base.splitlines() if l.startswith("FROM") and "bazzite" in l], [])
        self.assertIn("VARIANT_ID=alloy-nvidia-open", read("base", "build-base.sh"))
        iso_run = read(".github", "workflows", "build-iso.yml")
        self.assertIn('BASE_IMAGE="${{ steps.meta.outputs.live }}"', iso_run)
        self.assertIn('INSTALL_IMAGE_PAYLOAD="${{ steps.meta.outputs.image }}"', iso_run)
        self.assertIn("FACET_NVIDIA", read("installer", "Containerfile"))
        wf = yaml.safe_load(read(".github", "workflows", "build-iso.yml"))
        steps = wf["jobs"]["iso"]["steps"]
        self.assertTrue(any(str(st.get("uses", "")).startswith("ublue-os/titanoboa@") for st in steps))
        # Network installer (1.0.2): Facet OS is downloaded at install time instead of
        # being read from the USB stick; apps come from Flathub on first boot.
        self.assertIn('FACET_NET_INSTALL="${{ inputs.net_install }}"', iso_run)
        self.assertIs(wf[True]["workflow_dispatch"]["inputs"]["net_install"]["default"], True)
        self.assertIn("FACET_NET_INSTALL", read("installer", "Containerfile"))
        ib = read("installer", "build.sh")
        self.assertIn("export FACET_NET_INSTALL", ib)
        self.assertIn('bootc_source="docker://$imageref:$imagetag"', post)
        self.assertIn("bootc --source-imgref=$bootc_source --target-imgref=$imageref:$imagetag", post)
        self.assertIn("No internet connection", post)
        fb = read("system_files", "usr", "libexec", "facet", "firstboot")
        for line in read("installer", "kde_flatpaks", "flatpaks").split():
            kind, app = line.split("/")[:2]
            if kind == "app" and app not in ("io.github.DenysMb.Kontainer",):
                self.assertIn(app, fb, app + " must come from Flathub on first boot")

    def test_containerfile_sources(self):
        cf = read("Containerfile")
        for src in re.findall(r"^COPY (?!--from=)(\S+) ", cf, re.M):
            self.assertTrue(os.path.exists(os.path.join(ROOT, src)), src)
        self.assertIn("bootc container lint", cf)

    def test_desktop_files(self):
        for d in ("etc/xdg/autostart", "usr/share/applications"):
            for f in os.listdir(os.path.join(SF, d)):
                cp = configparser.ConfigParser(interpolation=None, strict=True)
                cp.optionxform = str
                cp.read(os.path.join(SF, d, f))
                e = cp["Desktop Entry"]
                for k in ("Type", "Name", "Exec"):
                    self.assertIn(k, e, f)

    def test_referenced_files_shipped(self):
        shipped = {"/" + os.path.relpath(os.path.join(dp, f), SF) for dp, _, fs in os.walk(SF) for f in fs}
        texts = [read("build_files", "build.sh")]
        for dp, _, fs in os.walk(SF):
            for f in fs:
                if f.endswith((".png", ".svg")):
                    continue
                with open(os.path.join(dp, f), errors="ignore") as fh:
                    texts.append(fh.read())
        for t in texts:
            for ref in re.findall(r"(/usr/(?:bin|libexec/facet|share/facet|share/plymouth)/[\w./-]+[\w])", t):
                if "*" in ref or ref.endswith("image-ref") or ref.endswith("facet/version") or ref.endswith("facet/anticheat.json") or ref.endswith("facet/restart-after") or ref.endswith("facet/live-files") or ref.endswith("facet/live-env") or ref.endswith("facet/CHANGELOG.md") or ref.endswith("__pycache__") or ref.endswith("/icons") or ref.endswith("/facet") or ref.endswith("/themes"):
                    continue
                if ref.startswith("/usr/bin/") and not os.path.basename(ref).startswith("facet"):
                    continue
                self.assertIn(ref, shipped, ref)

    def test_helpers_called_from_qml_exist(self):
        qdir = os.path.join(SF, "usr/share/vertex/quickshell/facet")
        bins = set(os.listdir(os.path.join(SF, "usr/bin")))
        for f in os.listdir(qdir):
            if not f.endswith(".qml"):
                continue
            with open(os.path.join(qdir, f)) as fh:
                for name in re.findall(r'(?<!namespace: )(?<!id === )(?<!id !== )"(facet-[\w-]+)"', fh.read()):     # (an app's id isn't a command)
                    self.assertIn(name, bins, f"{f} calls {name}")

    def test_open_targets_match(self):
        opener = read("system_files", "usr", "bin", "facet-open")
        qml = read("system_files", "usr", "share", "vertex", "quickshell", "facet", "Apps.qml")
        for pid in re.findall(r'id: "(\w+)"', qml):
            self.assertRegex(opener, rf"\n\s+{pid}[|)]", pid)
        deck = read("system_files", "usr", "share", "vertex", "quickshell", "facet", "ControlDeck.qml")
        for qid in re.findall(r'\{ id: "([\w-]+)",\s+label: "[^"]+",\s+icons', deck):
            if qid in ("lock", "sleep", "logout", "restart", "windows", "shutdown"):
                continue
            self.assertRegex(opener, rf"\n\s+(\w+\|)?{re.escape(qid)}[|)]", "quick action " + qid)
        power = read("system_files", "usr", "bin", "facet-power")
        for act in re.findall(r'\{ id: "(\w+)",\s+label: "[^"]+",\s+icons: \[[^\]]*\], confirm', deck):
            self.assertRegex(power, rf"\n\s+{act}\)", act)


class ShellPitfalls(unittest.TestCase):
    def test_local_uses_own_variable(self):
        """`local a=1 b=$a` reads $a before it is set (fails under set -u)."""
        files = [os.path.join(ROOT, "build_files", "build.sh")]
        for d in ("usr/bin", "usr/libexec/facet"):
            for f in os.listdir(os.path.join(SF, d)):
                files.append(os.path.join(SF, d, f))
        for path in files:
            with open(path, errors="ignore") as fh:
                for n, line in enumerate(fh, 1):
                    m = re.match(r"\s*(?:local|declare)\s+(.*)", line)
                    if not m:
                        continue
                    names = re.findall(r"(\w+)=", m.group(1))
                    for i, name in enumerate(names):
                        later = m.group(1).split(name + "=", 1)[1]
                        self.assertNotRegex(later, r"\$\{?" + name + r"\b", f"{path}:{n}")


class TrialBuilds(unittest.TestCase):
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_pull_requests_build_but_never_publish(self):
        wf = yaml.safe_load(read(".github", "workflows", "build.yml"))
        on = wf.get(True) or wf.get("on")
        self.assertIn("pull_request", on)
        for st in wf["jobs"]["build"]["steps"]:
            name = st.get("name", "")
            if name in ("Push to GitHub Container Registry", "Install cosign", "Sign image"):
                self.assertIn("pull_request", st.get("if", ""), name)   # publishing steps skip trials
        self.assertIn("github.event_name", wf["concurrency"]["group"])


class Version(unittest.TestCase):
    def test_version_and_changelog(self):
        v = read("VERSION").strip()
        self.assertRegex(v, r"^\d+\.\d+\.\d+$")
        # every version has notes (4.0.0: "## X.Y.Z" with no date until it's released)
        self.assertTrue(("## " + v + " ") in read("CHANGELOG.md") or ("## " + v + "\n") in read("CHANGELOG.md"))
        self.assertIn("COPY VERSION /VERSION", read("Containerfile"))
        self.assertIn("/usr/share/facet/version", read("build_files", "build.sh"))
        self.assertIn('/usr/share/facet/version', read("system_files", "usr", "share", "vertex", "quickshell", "facet", "Ui.qml"))
        self.assertIn("steps.meta.outputs.version", read(".github", "workflows", "build.yml"))


class Pin(unittest.TestCase):
    def test_wired_network_supported(self):
        net = read("system_files", "usr", "bin", "facet-net")
        self.assertIn('d["type"] == "ethernet" and d["state"] == "connected"', net)
        privacy = read("system_files", "usr", "lib", "NetworkManager", "conf.d", "60-facet-privacy.conf")
        self.assertNotIn("ethernet.cloned-mac-address", privacy)   # wired keeps its real address


class UpdatesApp(unittest.TestCase):
    def test_update_policies(self):
        import xml.etree.ElementTree as ET
        root = ET.parse(os.path.join(SF, "usr/share/polkit-1/actions/org.facet.os.update.policy")).getroot()
        acts = {a.get("id"): a for a in root.findall("action")}
        expect = {"org.facet.os.update": ("yes", "/usr/libexec/facet/update"),
                  "org.facet.os.update-admin": ("auth_admin_keep", "/usr/libexec/facet/update-admin")}
        self.assertEqual(set(acts), set(expect))
        for aid, (active, path) in expect.items():
            a = acts[aid]
            self.assertEqual(a.find("defaults/allow_active").text, active)
            self.assertEqual(a.find("defaults/allow_any").text, "no")
            self.assertEqual(a.find("defaults/allow_inactive").text, "no")
            p = [x.text for x in a.findall("annotate") if x.get("key") == "org.freedesktop.policykit.exec.path"][0]
            self.assertEqual(p, path)
            self.assertTrue(os.path.exists(os.path.join(SF, p.lstrip("/"))))
        # rollback / auto on-off must only be reachable through the password action
        helper = read("system_files", "usr", "libexec", "facet", "update")
        self.assertNotIn("rollback", helper)
        self.assertNotIn("systemctl enable", helper)

    def test_image_ships_version_label_and_notes(self):
        cf = read("Containerfile")
        self.assertIn('org.opencontainers.image.version="${FACET_VERSION}"', cf)
        self.assertIn("COPY CHANGELOG.md /CHANGELOG.md", cf)
        self.assertIn("/usr/share/facet/CHANGELOG.md", read("build_files", "build.sh"))
        self.assertIn('--build-arg FACET_VERSION="${{ steps.meta.outputs.version }}"', read(".github", "workflows", "build.yml"))

    def test_shell_smoke_test_gates_publishing(self):
        y = yaml.safe_load(read(".github", "workflows", "build.yml"))
        names = [st.get("name") for st in y["jobs"]["build"]["steps"]]
        self.assertLess(names.index("Smoke-test the Facet shell"), names.index("Push to GitHub Container Registry"))


class AnimatedWallpaper(unittest.TestCase):
    def test_plugin_package(self):
        base = os.path.join(SF, "usr/share/plasma/wallpapers/org.facet.aurora")
        meta = json.load(open(os.path.join(base, "metadata.json")))
        self.assertEqual(meta["KPackageStructure"], "Plasma/Wallpaper")
        self.assertEqual(meta["KPlugin"]["Id"], "org.facet.aurora")
        qml = read("system_files", "usr", "share", "plasma", "wallpapers", "org.facet.aurora", "contents", "ui", "main.qml")
        self.assertRegex(qml, r"(?m)^WallpaperItem \{")
        self.assertIn("import org.kde.plasma.plasmoid", qml)
        # pauses during games (maximised / full-screen windows)
        self.assertIn("IsFullScreen", qml)
        self.assertIn("IsMaximized", qml)
        self.assertIn("paused: !root.moving", qml)
        n = int(re.search(r"count: (\d+)", qml).group(1))
        self.assertEqual(sorted(os.listdir(os.path.join(base, "contents/images"))), ["sky-%d.jpg" % i for i in range(n)])
        self.assertIn("readonly property int count: %d" % n, read("system_files", "usr", "share", "vertex", "quickshell", "facet", "Wallpaper.qml"))
        # balanced braces
        depth = 0
        for ch in re.sub(r'"[^"\n]*"', '""', qml):
            depth += ch == "{"; depth -= ch == "}"
            self.assertGreaterEqual(depth, 0)
        self.assertEqual(depth, 0)

    def test_broken_wallpaper_falls_back(self):
        self.assertIn("facet-wallpaper off", read("system_files", "usr", "bin", "facet-report"))


class FastBoot(unittest.TestCase):
    """1.2.2: power-on goes straight to the PIN lock."""

    def test_enabled_and_ordered(self):
        build = read("build_files", "build.sh")
        self.assertIn("facet-boot.service", build)
        unit = read("system_files", "usr", "lib", "systemd", "system", "facet-boot.service")
        self.assertIn("Before=plasmalogin.service", unit)
        self.assertIn("facet-boot.service", read("installer", "titanoboa_hook_postrootfs.sh"))

    def test_no_automatic_sign_in_by_default(self):
        bs = read("system_files", "usr", "libexec", "facet", "boot-setup")
        # 1.3.2: Facet never turns automatic sign-in on by itself (two sign-ins froze start-up)
        self.assertNotIn("[Autologin]", bs)
        self.assertNotIn("LockOnStart true", bs)
        kargs = read("system_files", "usr", "lib", "bootc", "kargs.d", "20-facet-quiet.toml")
        self.assertIn("\nkargs = [", kargs)


class FilesLook(unittest.TestCase):
    """1.3.4: Facet look for Files."""

    def test_icon_theme(self):
        import configparser, xml.etree.ElementTree as ET
        base = os.path.join(SF, "usr/share/icons/Facet")
        cfg = configparser.ConfigParser(); cfg.optionxform = str
        cfg.read(os.path.join(base, "index.theme"))
        self.assertIn("breeze-dark", cfg["Icon Theme"]["Inherits"])
        for d in cfg["Icon Theme"]["Directories"].split(","):
            self.assertTrue(cfg.has_section(d), d)
            self.assertTrue(os.path.isdir(os.path.join(base, d)), d)
        names = os.listdir(os.path.join(base, "scalable/places"))
        for need in ("folder", "folder-pictures", "folder-download", "folder-videos", "folder-music",
                     "folder-documents", "user-home", "user-desktop", "user-trash", "drive-harddisk"):
            self.assertIn(need + ".svg", names)
        for f in names:
            ET.parse(os.path.join(base, "scalable/places", f))

    @unittest.skip("Vertex's crystal icons; Alloy has its own (tools/make_alloy_icons.py)")
    def test_crystal_icons_everywhere(self):
        """1.6.5: apps, file types, devices and categories in the 1.3.4 crystal look."""
        import configparser, xml.etree.ElementTree as ET, subprocess, sys
        base = os.path.join(SF, "usr/share/icons/Facet")
        cfg = configparser.ConfigParser(); cfg.optionxform = str
        cfg.read(os.path.join(base, "index.theme"))
        dirs = cfg["Icon Theme"]["Directories"].split(",")
        want = {"apps": ("system-file-manager", "org.kde.dolphin", "utilities-terminal", "systemsettings",
                         "internet-mail", "system-software-update", "multimedia-video-player", "media-record",
                         "system-shutdown", "security-high"),
                "mimetypes": ("text-x-generic", "application-pdf", "image-x-generic", "video-x-generic",
                              "audio-x-generic", "application-zip", "application-x-executable", "unknown"),
                "devices": ("computer", "input-gaming", "input-keyboard", "input-mouse", "phone"),
                "categories": ("applications-games", "applications-internet", "applications-system")}
        for ctx, need in want.items():
            d = "scalable/" + ctx
            self.assertIn(d, dirs)
            self.assertEqual(cfg[d]["Type"], "Scalable")
            self.assertLessEqual(int(cfg[d]["MinSize"]), 16)
            names = os.listdir(os.path.join(base, d))
            for n in need:
                self.assertIn(n + ".svg", names, d)
            for f in names:
                root = ET.parse(os.path.join(base, d, f)).getroot()
                self.assertEqual(root.get("viewBox"), "0 0 64 64", f)
                text = open(os.path.join(base, d, f)).read()
                # the 1.3.4 recipe: navy body + blue-to-violet edge
                self.assertIn("#22305a", text, f); self.assertIn("#8b5cf6", text, f)
        # Tinted (one-colour) shell icons must keep Breeze's symbols, never a crystal tile.
        for n in ("network-wireless", "network-wired", "battery", "audio-volume-high"):
            for ctx in want:
                self.assertFalse(os.path.exists(os.path.join(base, "scalable", ctx, n + ".svg")), n)
        # 1.6.5 leaves folders/places alone (1.6.0 owns their look).
        import tempfile, filecmp
        with tempfile.TemporaryDirectory() as tmp:
            out = subprocess.run([sys.executable, os.path.join(SF, "..", "tools", "make_icons.py"), tmp],
                                 capture_output=True, text=True)
            self.assertEqual(out.returncode, 0, out.stderr)
            for ctx in want:
                cmp = filecmp.dircmp(os.path.join(tmp, ctx), os.path.join(base, "scalable", ctx))
                self.assertEqual(cmp.left_only + cmp.right_only + cmp.diff_files, [],
                                 ctx + ": icons differ from tools/make_icons.py output")

    def test_color_scheme_and_script(self):
        import configparser
        cfg = configparser.ConfigParser(interpolation=None); cfg.optionxform = str
        cfg.read(os.path.join(SF, "usr/share/color-schemes/FacetGlass.colors"))
        for sec in ("Colors:View", "Colors:Window", "Colors:Button", "Colors:Selection", "General"):
            self.assertTrue(cfg.has_section(sec), sec)
        for sec in ("Colors:View", "Colors:Window"):
            for k in ("BackgroundNormal", "ForegroundNormal"):
                parts = [int(x) for x in cfg[sec][k].split(",")]
                self.assertEqual(len(parts), 3)
                self.assertTrue(all(0 <= x <= 255 for x in parts))
        look = read("system_files", "usr", "bin", "facet-files-look")
        self.assertIn("plasma-apply-colorscheme FacetGlass", look)
        self.assertIn("--key Theme Facet", look)
        self.assertIn("facet-files-look apply", read("system_files", "usr", "libexec", "facet", "firstlogin"))


class Release170(unittest.TestCase):
    """1.7.0: sign-in screen, notifications top right."""

    def test_greeter_and_notifications(self):
        import configparser
        g = read("system_files", "etc", "plasmalogin.conf.d", "50-facet-greeter.conf")
        self.assertIn("WallpaperPlugin=org.kde.image", g)
        self.assertNotIn("WallpaperPluginId", g)
        img = re.search(r"^Image=file://(\S+)$", g, re.M).group(1)
        self.assertTrue(os.path.isfile(os.path.join(SF, img.lstrip("/").replace("usr/", "usr/", 1))), img)
        n = configparser.ConfigParser(); n.optionxform = str
        n.read(os.path.join(SF, "etc/xdg/plasmanotifyrc"))
        self.assertEqual(n["Notifications"]["PopupPosition"], "TopRight")
        self.assertIn("anchors {\n        top: true\n        right: true", read("system_files", "usr", "share", "vertex", "quickshell", "facet", "UpdatePopup.qml"))


class AutoRestart(unittest.TestCase):
    """1.7.1: an update can ask to be installed with a restart, only from the image itself."""

    def test_flag_is_baked_in(self):
        cf = read("Containerfile")
        self.assertIn('LABEL org.facet.restart-after="${FACET_RESTART}"', cf)
        self.assertIn("> /usr/share/facet/restart-after", cf)
        wf = read(".github", "workflows", "build.yml")
        self.assertIn("--build-arg FACET_RESTART=", wf)
        self.assertIn("RESTART_AFTER", wf)
        self.assertTrue(os.path.isfile(os.path.join(ROOT, "RESTART_AFTER")))
        self.assertIn("facet-auto-restart.timer", read("build_files", "build.sh"))
        prompt = read("system_files", "usr", "share", "vertex", "quickshell", "facet", "RestartPrompt.qml")
        self.assertIn("Not now (1 hour)", prompt)
        self.assertIn("property int secondsLeft: 60", prompt)


class TaskbarWindows(unittest.TestCase):
    """1.7.1: previews, Close and Close all through KWin; tested for real in CI."""

    def test_pieces_shipped(self):
        meta = json.loads(read("system_files", "usr", "share", "kwin", "scripts", "facetwindows", "metadata.json"))
        self.assertEqual(meta["KPlugin"]["Id"], "facetwindows")
        self.assertEqual(meta["X-Plasma-API"], "declarativescript")
        qml = read("system_files", "usr", "share", "kwin", "scripts", "facetwindows", "contents", "ui", "main.qml")
        self.assertIn("WindowThumbnail", qml)
        self.assertNotIn("caption", qml.split("function snapshot")[1].split("}")[0])  # no titles leave KWin
        self.assertIn("SystemdService=facet-windows.service", read("system_files", "usr", "share", "dbus-1", "services", "org.facet.Windows.service"))
        self.assertIn("/t/smoke-windows.sh", read(".github", "workflows", "build.yml"))
        menus = read("system_files", "usr", "share", "vertex", "quickshell", "facet", "Menus.qml")
        self.assertIn("Close window", menus)
        self.assertIn("Close all windows", menus)


class FacetIcons(unittest.TestCase):
    def test_every_facet_icon_used_exists(self):
        icons = os.path.join(SF, "usr/share/facet/icons")
        used = set()
        for app in ("facet", "facet-media"):
            qdir = os.path.join(SF, "usr/share/vertex/quickshell", app)
            for f in os.listdir(qdir):
                if f.endswith(".qml"):
                    used |= set(re.findall(r'"([a-z]+(?:-[a-z0-9]+)*)"', " ".join(re.findall(r"facet:(?:(?!group:|on[A-Z]\w*:)[^\n])*", open(os.path.join(qdir, f)).read()))))
        used |= {"wifi-0", "wifi-1", "wifi-2", "wifi-3", "wifi-off", "vol-0", "vol-1", "vol-2", "vol-muted"}
        shapes = open(os.path.join(SF, "usr/share/vertex/quickshell/facet/Shapes.js")).read()
        for name in used:
            if name != "transparent":        # (Alloy: its own shape, or the older line one)
                self.assertTrue('"%s":' % name in shapes or os.path.exists(os.path.join(icons, name + ".svg")), name)
        import xml.etree.ElementTree as ET
        for f in os.listdir(icons):
            root = ET.parse(os.path.join(icons, f)).getroot()          # valid SVG
            self.assertEqual(root.get("viewBox"), "0 0 24 24")


class MediaApps(unittest.TestCase):
    """1.3.0: Facet Photos + Facet Player."""

    def test_desktop_entries_and_defaults(self):
        mime = {}
        for app in ("facet-photos", "facet-player"):
            txt = read("system_files", "usr", "share", "applications", app + ".desktop")
            self.assertIn("Exec=" + app + " %f", txt)
            mime[app] = set(filter(None, re.search(r"^MimeType=(.*)$", txt, re.M).group(1).split(";")))
            path = os.path.join(SF, "usr/bin", app)
            self.assertTrue(os.access(path, os.X_OK), app)
            self.assertIn("qs -p /usr/share/vertex/quickshell/facet-media/shell.qml", open(path).read())
        self.assertIn("image/jpeg", mime["facet-photos"])
        self.assertIn("video/x-matroska", mime["facet-player"])
        self.assertIn("audio/mpeg", mime["facet-player"])
        defaults = read("system_files", "usr", "share", "facet", "mimeapps-facet.list")
        for app, types in mime.items():
            for t in types:
                self.assertIn(f"{t}={app}.desktop", defaults)
        # merged into the image's lists at build time, never replacing them
        build = read("build_files", "build.sh")
        self.assertIn("/etc/xdg/kde-mimeapps.list", build)
        self.assertFalse(os.path.exists(os.path.join(SF, "etc/xdg/mimeapps.list")))

    def test_shared_components_copied(self):
        build = read("build_files", "build.sh")
        qdir = os.path.join(SF, "usr/share/vertex/quickshell/facet-media")
        used = set()
        for f in os.listdir(qdir):
            used |= set(re.findall(r"\b(Theme|Glass|Icon|IconButton|FSlider)\b", open(os.path.join(qdir, f)).read()))
        for comp in used:
            self.assertIn(comp, re.search(r"for f in ([^;]+); do\n    cp /usr/share/vertex/quickshell/facet/", build).group(1))


class FileSearch(unittest.TestCase):
    def test_filename_only_index_skips_games(self):
        cp = configparser.ConfigParser(interpolation=None, strict=True); cp.optionxform = str
        cp.read(os.path.join(SF, "etc/xdg/baloofilerc"))
        self.assertEqual(cp["Basic Settings"]["Indexing-Enabled"], "true")
        self.assertEqual(cp["General"]["only basic indexing"], "true")     # names only
        ex = cp["General"]["exclude folders[$e]"]
        for d in ("Steam", ".cache", ".var/app"):
            self.assertIn(d, ex)
        fl = read("system_files", "usr", "libexec", "facet", "firstlogin")
        self.assertIn("search-v1", fl)


class Security(unittest.TestCase):
    def test_firewall_zones(self):
        import xml.etree.ElementTree as ET
        zdir = os.path.join(SF, "usr/lib/firewalld/zones")
        zones = {}
        for f in os.listdir(zdir):
            root = ET.parse(os.path.join(zdir, f)).getroot()
            self.assertEqual(root.tag, "zone")
            # Only ports (no named services that might not exist on the system).
            self.assertFalse(root.findall("service"), f)
            ports = set()
            for p in root.findall("port"):
                self.assertIn(p.get("protocol"), ("tcp", "udp"))
                lo, _, hi = p.get("port").partition("-")
                lo, hi = int(lo), int(hi or lo)
                self.assertTrue(1 <= lo <= hi <= 65535, p.get("port"))
                ports.add((p.get("protocol"), p.get("port")))
            zones[f] = ports
        base = zones["facet.xml"]
        for need in [("udp", "27031-27036"), ("tcp", "27036-27037"), ("tcp", "27040"), ("udp", "546"), ("udp", "5353")]:
            self.assertIn(need, base)          # Steam Remote Play, game transfer, DHCPv6, discovery
        self.assertNotIn(("tcp", "1025-65535"), base)   # normal mode stays closed
        self.assertIn(("tcp", "1025-65535"), zones["facet-hosting.xml"])
        # 1.4.0: phone link only on networks marked as home (and while hosting)
        self.assertNotIn(("tcp", "1714-1764"), base)
        self.assertNotIn(("udp", "1714-1764"), base)
        self.assertIn(("tcp", "1714-1764"), zones["facet-home.xml"])
        self.assertTrue(zones["facet.xml"] <= zones["facet-home.xml"])
        build = read("build_files", "build.sh")
        self.assertIn("DefaultZone=facet", build)
        self.assertIn("firewall-offline-cmd --check-config", build)

    def test_sysctl(self):
        with open(os.path.join(SF, "usr/lib/sysctl.d/60-facet-hardening.conf")) as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                self.assertRegex(line, r"^[a-z0-9_.]+ = -?\d+$")
                key = line.split(" = ")[0]
                # Never disable things games need: no unprivileged-namespace or mmap limits.
                self.assertNotIn("unprivileged_userns", key)
                self.assertNotIn("max_map_count", key)

    def test_ini_files(self):
        for rel in ["usr/lib/systemd/resolved.conf.d/60-facet.conf", "usr/lib/NetworkManager/conf.d/60-facet-privacy.conf",
                    "etc/xdg/kscreenlockerrc", "usr/lib/systemd/user/facet-scan.service", "usr/lib/systemd/user/facet-scan.timer",
                    "usr/share/kio/servicemenus/facet-scan.desktop", "usr/lib/systemd/system/facet-firstboot.service"]:
            cp = configparser.ConfigParser(interpolation=None, strict=True)
            cp.optionxform = str
            cp.read(os.path.join(SF, rel))
            self.assertTrue(cp.sections(), rel)
        cp = configparser.ConfigParser(interpolation=None); cp.optionxform = str
        cp.read(os.path.join(SF, "usr/lib/systemd/resolved.conf.d/60-facet.conf"))
        self.assertEqual(cp["Resolve"]["DNSOverTLS"], "opportunistic")   # never "yes": would break captive Wi-Fi
        cp = configparser.ConfigParser(interpolation=None); cp.optionxform = str
        cp.read(os.path.join(SF, "etc/xdg/kscreenlockerrc"))
        self.assertEqual(cp["Daemon"]["LockOnResume"], "true")
        self.assertEqual(cp["Daemon"]["Autolock"], "false")      # 1.0.1: no idle lock
        # 1.0.1: screen never dims/turns off, never auto-sleeps, in every power state.
        cp = configparser.ConfigParser(interpolation=None, strict=True); cp.optionxform = str
        cp.read(os.path.join(SF, "etc/xdg/powerdevilrc"))
        for prof in ("AC", "Battery", "LowBattery"):
            self.assertEqual(cp[prof + "][Display"]["TurnOffDisplayWhenIdle"], "false")
            self.assertEqual(cp[prof + "][Display"]["DimDisplayWhenIdle"], "false")
            self.assertEqual(cp[prof + "][SuspendAndShutdown"]["AutoSuspendAction"], "0")
        fl = read("system_files", "usr", "libexec", "facet", "firstlogin")
        self.assertIn("power-v1", fl)
        self.assertIn("autostart/bazzite-portal.desktop", fl)              # 1.0.3
        self.assertIn("rm -f /etc/skel/.config/autostart/bazzite-portal.desktop", read("build_files", "build.sh"))
        self.assertIn("TurnOffDisplayWhenIdle --type bool false", fl)
        self.assertIn("facet-scan.timer", read("build_files", "build.sh"))


class Release201(unittest.TestCase):
    """2.0.1: Alloy 2 Phone link window, Ridgeline sign-in and lock screens."""

    def test_signin_and_lock_picture(self):
        g = read("system_files", "etc", "plasmalogin.conf.d", "50-facet-greeter.conf")
        self.assertIn("/usr/share/wallpapers/AlloyNight/contents/images/3440x1440.jpg", g)   # 3.7.0
        for line in g.splitlines():
            if line.startswith(("Image=", "PreviewImage=")):
                self.assertTrue(os.path.isfile(os.path.join(SF, line.split("file:///", 1)[1])), line)
        lock = read("system_files", "etc", "xdg", "kscreenlockerrc")
        self.assertIn("Image=file:///usr/share/wallpapers/AlloyNight/", lock)
        self.assertIn("PreviewImage=file:///usr/share/wallpapers/AlloyNight/contents/screenshot.jpg", lock)
        self.assertIn("Autolock=false", lock)   # 1.0.1 setting kept

    def test_phone_link_window(self):
        q = read("system_files", "usr", "share", "vertex", "quickshell", "facet", "PhoneWindow.qml")
        self.assertIn("WinFrame {", q)
        self.assertIn("Latest from your phone", q)
        for label in ("Texts", "Phone files", "Send a file", "Ring it", "Clipboard", "Recent photos"):
            self.assertIn('"' + label + '"', q)
        self.assertIn("Keys.onEscapePressed", q)
        self.assertIn("Switch to", q)
        # the actions are only the ones facet-phone accepts
        helper = read("system_files", "usr", "bin", "facet-phone")
        for cmd in set(re.findall(r'cmd: "([a-z-]+)"', q)):
            self.assertIn('"' + cmd + '"', helper, cmd)
        # 3.7.0: the sign-in picture (Northern Shore), in its 21:9 size
        self.assertIn("source: Theme.wallpaperFile(Theme.signInWallpaper, 2560, 1080)", q)
        self.assertTrue(os.path.isfile(os.path.join(SF, "usr/share/wallpapers/AlloyNight/contents/images/2560x1080.jpg")))


class Release202(unittest.TestCase):
    """2.0.2: Alloy Prism window frames (KDecoration3 plugin)."""

    def test_plugin_sources(self):
        import json
        base = os.path.join(SF, "..", "build_files", "vertex-prism")
        meta = json.load(open(os.path.join(base, "vertexprism.json")))
        self.assertEqual(meta["KPlugin"]["Id"], "org.vertex.prism")
        self.assertIn("org.kde.kdecoration3", meta)
        cpp = open(os.path.join(base, "vertexprism.cpp")).read()
        self.assertIn('K_PLUGIN_FACTORY_WITH_JSON(VertexPrismFactory, "vertexprism.json"', cpp)
        for t in ("Minimize", "Maximize", "Close"):
            self.assertIn("DecorationButtonType::" + t, cpp)
        cm = open(os.path.join(base, "CMakeLists.txt")).read()
        self.assertIn("add_library(org.vertex.prism MODULE", cm)

    def test_built_in_its_own_stage(self):
        c = read("Containerfile")
        self.assertIn("FROM ${BASE_IMAGE} AS prism", c)
        self.assertIn("COPY --from=prism /out/org.vertex.prism.so /usr/lib64/qt6/plugins/org.kde.kdecoration3/org.vertex.prism.so", c)
        # compilers stay in the throwaway stage
        final = c[c.index("FROM ${BASE_IMAGE}\n"):]
        self.assertNotIn("gcc-c++", final)
        self.assertLess(c.index("COPY --from=prism"), c.index("bootc container lint"))

    def test_applied_once_and_follows_corner_style(self):
        fl = read("system_files", "usr", "libexec", "facet", "firstlogin")
        self.assertIn("frames-v1", fl)
        look = read("system_files", "usr", "bin", "facet-look")
        self.assertIn("org.vertex.prism", look)
        self.assertIn("org.kde.breeze", look)


class Release203(unittest.TestCase):
    """2.0.3: one-piece taskbar, update icon, Alloy 2 right-click menus."""
    Q = ("system_files", "usr", "share", "vertex", "quickshell", "facet")

    def test_one_piece_taskbar(self):
        tb = read(*self.Q, "Taskbar.qml")
        self.assertIn("BarBridge {", tb)
        panel = tb.split("id: panel", 1)[1].split("HoverHandler", 1)[0]
        self.assertNotIn("leftMargin", panel)       # edge to edge
        self.assertIn("height: bar.barH", panel)   # no gap under it
        self.assertIn("y: bar.shown ? bar.headroom", panel)      # 5.0: the room for Halo's peak is above it
        self.assertIn("exclusiveZone: Ui.taskbarAutoHide ? 0 : barH", tb)

    def test_update_icon(self):
        tb = read(*self.Q, "Taskbar.qml")
        u = tb.split("id: updateBtn", 1)[1].split("id: statusBtn", 1)[0]
        for w in ("Updates.ready", "Updates.canDownload", "Updates.busy", "Ui.openUpdates()", "Menus.update()", 'visible: state2 !== ""'):
            self.assertIn(w, u)
        menus = read(*self.Q, "Menus.qml")
        self.assertIn("function update()", menus)
        self.assertIn('if (s === "update") return update();', menus)

    def test_menus(self):
        m = read(*self.Q, "TaskbarMenu.qml")
        for w in ("QsMenuOpener", "Ui.menuTitle", "Keys.onDownPressed", "entry.triggered()", '"Back"'):
            self.assertIn(w, m)
        ui = read(*self.Q, "Ui.qml")
        self.assertIn("function openTrayMenu(", ui)
        tb = read(*self.Q, "Taskbar.qml")
        self.assertNotIn("modelData.display(", tb)    # no more KDE-style tray menus
        self.assertIn("Ui.openTrayMenu(modelData.menu", tb)
        menus = read(*self.Q, "Menus.qml")
        for t in ('{ title: "Taskbar" }', '{ title: "Power" }', '{ title: "Alloy OS" }'):
            self.assertIn(t, menus)
        smoke = read("tests", "smoke-shell.sh")
        self.assertIn("ipc call taskbarmenu tray", smoke)
        self.assertIn(" update ", smoke.split("for k in", 1)[1].split("\n", 1)[0])


class Release211(unittest.TestCase):
    """2.1.1: Alloy desktop right-click menu."""
    Q = ("system_files", "usr", "share", "vertex", "quickshell", "facet")

    def test_desktop_layer_switched_off(self):
        """2.2.1: the desktop layer blocked every click on the desktop; it must not run."""
        shell = read(*self.Q, "shell.qml")
        code = "\n".join(l for l in shell.splitlines() if not l.strip().startswith("//"))
        self.assertNotIn("DesktopLayer", code)

    def test_menu_at_pointer(self):
        menus = read(*self.Q, "Menus.qml")
        self.assertIn("function desktop()", menus)
        self.assertIn('"Open Desktop folder"', menus)
        m = read(*self.Q, "TaskbarMenu.qml")
        self.assertIn("Ui.menuY >= 0", m)
        ui = read(*self.Q, "Ui.qml")
        self.assertIn("function openMenu(items, x, scr, y)", ui)
        smoke = read("tests", "smoke-shell.sh")
        self.assertIn("ipc call taskbarmenu desktop", smoke)


if __name__ == "__main__":
    unittest.main(verbosity=1)
