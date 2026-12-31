"""3.2.0: the Time machine: copies of every game Greg plays, their mods, going back and forth,
the ones kept for ever, and copies while playing. With Core itself, in a made-up home."""
import json
import os
import shutil
import sys
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)
import test_600  # noqa: E402

LIB = "home/.local/share/Steam/steamapps/"
HF2 = LIB + "compatdata/1190970/pfx/drive_c/users/steamuser/"


def read(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f:
        return f.read()


class Copies(test_600.Engine):
    def game(self, appid, name, folder=None):
        self.steam(appid, name)
        self.write(LIB + "appmanifest_%s.acf" % appid, '"AppState"\n{\n\t"appid"\t"%s"\n\t"name"\t"%s"\n\t"installdir"\t"%s"\n}\n' % (appid, name, folder or name))

    def put(self, p, text, age=60):
        self.write(p, text)
        t = time.time() - age
        os.utime(os.path.join(self.t, p), (t, t))

    def text(self, p):
        try:
            with open(os.path.join(self.t, p)) as f:
                return f.read()
        except FileNotFoundError:
            return None

    def copy(self, g):
        r = self.ask("saves-copy", game=g)
        self.assertTrue(r.get("new"), r)
        return self.ask("saves", game=g)["copies"][0]["copy"]

    def back(self, g, c, **k):
        r = self.ask("saves-back", game=g, copy=c, **k)
        self.assertTrue(r["ok"], r)
        self.assertEqual(r["left"], 0)

    def test_software_inc(self):
        """Its saves and its mods are in the game's own folder."""
        self.game("362620", "Software Inc.", "Software Inc")
        g = LIB + "common/Software Inc/"
        self.put(g + "Software Inc.x86_64", "the game")
        self.put(g + "Saves/Company.sav", "rich")
        self.put(g + "Mods/Phones/meta.tyd", "one")
        self.put(g + "Localization/English/a.tyd", "the game's own")
        self.start()
        c = self.copy("362620")
        info = self.ask("saves", game="362620")["copies"][0]
        self.assertEqual((info["files"], info["mods"]), (1, 1))
        self.put(g + "Saves/Company.sav", "broke", 5)
        self.put(g + "Mods/Phones/meta.tyd", "one, broken by an update", 5)
        self.put(g + "Mods/Bad/x.tyd", "crashes it", 5)
        self.back("362620", c)
        self.assertEqual([self.text(g + f) for f in ("Saves/Company.sav", "Mods/Phones/meta.tyd", "Mods/Bad/x.tyd", "Software Inc.x86_64")], ["rich", "one", None, "the game"])
        self.assertFalse(os.path.exists(os.path.join(self.t, g, "Mods/Bad")))
        # and forward again
        now = self.ask("saves", game="362620")["copies"][0]
        self.assertEqual(now["why"], "Before going back")
        self.back("362620", now["copy"])
        self.assertEqual([self.text(g + f) for f in ("Saves/Company.sav", "Mods/Phones/meta.tyd", "Mods/Bad/x.tyd")], ["broke", "one, broken by an update", "crashes it"])

    def test_just_the_save(self):
        self.game("1190970", "House Flipper 2")
        s = HF2 + "AppData/LocalLow/Frozen District/House Flipper 2/"
        self.put(s + "Profiles/0/house.save", "walls")
        self.put(s + "Mods/Lamp/lamp.asset", "old lamp")
        self.start()
        c = self.copy("1190970")
        self.put(s + "Profiles/0/house.save", "no walls", 5)
        self.put(s + "Mods/Lamp/lamp.asset", "a newer lamp", 5)
        self.back("1190970", c, only="save")
        self.assertEqual((self.text(s + "Profiles/0/house.save"), self.text(s + "Mods/Lamp/lamp.asset")), ("walls", "a newer lamp"))
        self.back("1190970", c)
        self.assertEqual(self.text(s + "Mods/Lamp/lamp.asset"), "old lamp")

    def test_huge_mods_never_cost_you_the_save(self):
        self.game("1190970", "House Flipper 2")
        s = HF2 + "AppData/LocalLow/Frozen District/House Flipper 2/"
        self.put(s + "Profiles/0/house.save", "walls")
        for name, size in (("Mods/Big/a.bundle", 700_000_000), ("Mods/Big/b.bundle", 3_900_000_000)):
            self.put(s + name, "")
            os.truncate(os.path.join(self.t, s + name), size)       # (empty space: takes no room)
        self.start()
        c = self.copy("1190970")
        info = self.ask("saves", game="1190970")["copies"][0]
        self.assertEqual((info["files"], info["mods"]), (1, None), "the save is kept, the mods are too much")
        self.put(s + "Profiles/0/house.save", "gone", 5)
        self.back("1190970", c)
        self.assertEqual(self.text(s + "Profiles/0/house.save"), "walls")
        self.assertEqual(os.path.getsize(os.path.join(self.t, s + "Mods/Big/a.bundle")), 700_000_000)

    def test_a_mod_is_kept_once(self):
        self.game("270880", "American Truck Simulator")
        d = "home/.local/share/American Truck Simulator/"
        self.put(d + "mod/big truck.scs", "x" * 5000)
        self.start()
        shelf = os.path.join(self.t, "home/.local/share/alloy/saves/270880/mods")
        for i in range(3):
            self.put(d + "profiles/1/save", "v" * i + "z")
            self.copy("270880")
        self.assertEqual(len(os.listdir(shelf)), 1)
        os.unlink(os.path.join(self.t, d, "mod/big truck.scs"))
        for i in range(8):
            self.put(d + "profiles/1/save", "w" * i)
            self.copy("270880")
        self.assertEqual(os.listdir(shelf), [], "no copy has it any more")

    def test_for_ever(self):
        self.game("270880", "American Truck Simulator")
        d = "home/.local/share/American Truck Simulator/profiles/1/save"
        self.put(d, "the good one")
        self.start()
        first = self.copy("270880")
        self.assertTrue(self.ask("saves-keep", game="270880", copy=first, value=True)["ok"])
        for i in range(9):
            self.put(d, "v" * i)
            self.copy("270880")
        c = self.ask("saves", game="270880")["copies"]
        self.assertEqual((len(c), c[-1]["copy"], c[-1]["forever"]), (7, first, True))
        self.ask("saves-keep", game="270880", copy=first, value=False)
        self.put(d, "and one more after that")
        self.copy("270880")
        self.assertNotIn(first, [x["copy"] for x in self.ask("saves", game="270880")["copies"]])
        for bad in ({"copy": "../../x", "value": True}, {"copy": first}, {}):
            self.assertFalse(self.ask("saves-keep", game="270880", **bad)["ok"])

    def test_a_copy_that_was_tampered_with_stays_in_its_place(self):
        self.game("270880", "American Truck Simulator")
        d = "home/.local/share/American Truck Simulator/"
        self.put(d + "mod/a.scs", "a")
        self.put(d + "profiles/1/save", "s")
        self.start()
        c = self.copy("270880")
        about = os.path.join(self.t, "home/.local/share/alloy/saves/270880", c, "about.json")
        a = json.load(open(about))
        a["mods"] = [[0, "../../../evil", 1, 1, a["mods"][0][4]], [9, "x", 1, 1, a["mods"][0][4]], [0, "ok.scs", 1, 1, "../../x"]]
        json.dump(a, open(about, "w"))
        r = self.ask("saves-back", game="270880", copy=c)
        self.assertEqual((r["ok"], r["left"]), (True, 3))
        self.assertIsNone(self.text("home/evil"))
        self.assertIsNone(self.text(d + "../../../evil"))

    def test_a_mod_folder_thats_a_link_is_left_alone(self):
        self.game("270880", "American Truck Simulator")
        d = "home/.local/share/American Truck Simulator/"
        self.put("home/elsewhere/mine.scs", "mine")
        self.put(d + "profiles/1/save", "s")
        os.symlink(self.t + "/home/elsewhere", os.path.join(self.t, d, "mod"))
        self.start()
        c = self.copy("270880")
        self.put("home/elsewhere/mine.scs", "changed")
        self.back("270880", c)
        self.assertEqual(self.text("home/elsewhere/mine.scs"), "changed")

    def test_while_playing(self):
        self.game("270880", "American Truck Simulator")
        d = "home/.local/share/American Truck Simulator/profiles/1/save"
        self.put(d, "before")
        self.start()
        self.play("270880")
        c = self.until(lambda: self.ask("saves", game="270880")["copies"])
        self.assertEqual(c[0]["why"], "While playing")
        self.assertEqual(c[0]["played"], 0)

    def test_all_the_lanes(self):
        self.game("270880", "American Truck Simulator")
        self.put("home/.local/share/American Truck Simulator/profiles/1/save", "s")
        self.steam("5", "Nothing Kept")
        self.start()
        self.copy("270880")
        r = self.ask("points", games=["5", "270880", "../x", 7])
        self.assertEqual([(g["id"], g["name"], g["found"], len(g["copies"]), g["here"]) for g in r["games"]], [("270880", "American Truck Simulator", True, 1, True), ("5", "Nothing Kept", False, 0, True)])
        self.assertIsNone(r["playing"])


class Window(unittest.TestCase):
    Q = "system_files/usr/share/vertex/quickshell/facet/"

    def test_what_you_have_is_named_and_going_back_waits_its_turn(self):
        w, r = read(self.Q + "RewindWindow.qml"), read(self.Q + "Rewind.qml")
        self.assertIn('if (busy !== "") return;', r)
        self.assertIn("if (c && Rewind.playing !== g.id) Rewind.back(g, c, false);", w)
        self.assertIn("visible: !row.playing", w)
        self.assertIn('Qt.resolvedUrl("RewindWindow.qml")', read(self.Q + "shell.qml"))

    def test_two_games_in_a_scene_ask_which(self):
        self.assertIn('if (!many || a.indexOf("steam:") !== 0) scenes.start(a);', read(self.Q + "Scenes.qml"))
        self.assertIn('win.choosing ? "Which one?"', read(self.Q + "Shifter.qml"))


for n in [n for n in dir(test_600.Engine) if n.startswith("test_")]:
    if n not in Copies.__dict__:
        setattr(Copies, n, None)

if __name__ == "__main__":
    unittest.main()
