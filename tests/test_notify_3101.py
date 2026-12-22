#!/usr/bin/env python3
"""3.10.1: notification pictures (no pink "missing" squares, thumbnails found)
and every pop-up leaves after 15 seconds."""
import json
import os
import re
import subprocess
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
QS = os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet")


def read(f):
    return open(os.path.join(QS, f), encoding="utf-8").read()


def candidates(n, icons=("com.google.Chrome", "dialog-information")):
    src = read("NotifyPics.qml")
    fns = "".join(m.group(0).replace("    function", "function", 1)
                  for m in re.finditer(r"    function \w+\(.*?\n    \}\n", src, re.S))
    js = ("var runtime = '/run/user/1000';\n"
          "var Quickshell = {iconPath: (n, c) => (%s).indexOf(n) >= 0 ? '/icons/' + n + '.png' : ''};\n"
          "var DesktopEntries = {byId: id => id === 'com.google.Chrome' ? {icon: 'com.google.Chrome'} : null};\n"
          % json.dumps(list(icons))) + fns + "\nconsole.log(JSON.stringify(candidates(%s)));" % json.dumps(n)
    return json.loads(subprocess.run(["node", "-e", js], capture_output=True, text=True, check=True).stdout)


class Pictures(unittest.TestCase):
    def test_missing_icon_name_is_never_asked_for(self):
        c = candidates({"image": "image://icon/no-such-icon", "appIcon": "also-missing", "desktopEntry": ""})
        self.assertEqual(c, [])          # -> the bell, never the pink square
        for x in candidates({"image": "", "appIcon": "dialog-information"}):
            self.assertFalse(x["src"].startswith("image://icon/"))

    def test_chrome_thumbnail_found_where_the_pc_can_see_it(self):
        c = candidates({"image": "image://icon//tmp/.org.chromium.Chromium.AbC123", "appIcon": "",
                        "desktopEntry": "com.google.Chrome"})
        srcs = [x["src"] for x in c]
        self.assertEqual(srcs[0], "file:///tmp/.org.chromium.Chromium.AbC123")
        self.assertIn("file:///run/user/1000/app/com.google.Chrome/.org.chromium.Chromium.AbC123", srcs)
        self.assertIn("file:///run/user/1000/.flatpak/com.google.Chrome/tmp/.org.chromium.Chromium.AbC123", srcs)
        self.assertTrue(all(x["picture"] for x in c[:3]))
        self.assertEqual(c[-1], {"src": "/icons/com.google.Chrome.png", "picture": False})   # then Chrome's icon

    def test_odd_app_ids_not_used_in_paths(self):
        c = candidates({"image": "file:///tmp/x.png", "appIcon": "", "desktopEntry": "../../etc"})
        self.assertEqual([x["src"] for x in c], ["file:///tmp/x.png"])

    def test_image_data_kept(self):
        c = candidates({"image": "image://qsimage/42/1", "appIcon": ""})
        self.assertEqual(c, [{"src": "image://qsimage/42/1", "picture": True}])


class Timing(unittest.TestCase):
    def test_fifteen_seconds_for_every_popup(self):
        s = read("Notifications.qml")
        self.assertIn("interval: 15000", s)
        self.assertNotIn("interval: 7000", s)
        t = s.split("interval: 15000")[0].rsplit("Timer {", 1)[1]
        self.assertIn("running: !hover.hovered", t)
        self.assertNotIn("urgent", t.split("running:")[1].split("\n")[0])
        after = s.split("interval: 15000")[1].split("}")[0] + "}"
        self.assertLess(after.index("root.remove(gone)"), after.index("gone.expire()"))

    def test_cards_and_list_use_the_picture_chain(self):
        self.assertIn("sources: NotifyPics.candidates(card.n)", read("Notifications.qml"))
        self.assertIn("NotifyPic {", read("CalendarFlyout.qml"))
        self.assertNotIn("Quickshell.iconPath(card.n.appIcon", read("Notifications.qml"))


if __name__ == "__main__":
    unittest.main(verbosity=1)
