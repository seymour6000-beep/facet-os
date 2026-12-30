"""Alloy 2.10: the phone window's helper, against a stand-in phone on a real bus."""
import importlib.util
import json
import os
import select
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HELPER = os.path.join(ROOT, "system_files/usr/libexec/facet/phone-live.py")
s = importlib.util.spec_from_file_location("phonelive", HELPER)
P = importlib.util.module_from_spec(s)
s.loader.exec_module(P)
PID = "abcd1234"


class Pieces(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)

    def test_a_number_written_any_way(self):
        self.assertEqual({P.number_key(n) for n in ("+1 (902) 555-0142", "9025550142", "1-902-555-0142")}, {"9025550142"})
        self.assertEqual(P.number_key("88811"), "88811")
        self.assertEqual(P.number_key("Sam@Example.com"), "sam@example.com")

    def test_contact_cards(self):
        self.assertEqual(P.read_card("BEGIN:VCARD\r\nVERSION:2.1\r\nN:Keller;Sam;;;\r\nFN:Sam Keller\r\nTEL;CELL:+1 902-555-0142\r\nPHOTO;ENCODING=BASE64;JPEG:AAAA\r\n BBBB\r\nEND:VCARD"),
                         ("Sam Keller", ["+1 902-555-0142"]))
        self.assertEqual(P.read_card("FN;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:Ren=C3=A9e\nitem1.TEL;TYPE=cell:tel:9025550100")[0], "Renée")

    def test_damaged_messages_are_skipped(self):
        self.assertIsNone(P.message(None))
        self.assertIsNone(P.message((1, "x")))
        t = P.Talks()
        self.assertFalse(t.add(None))
        self.assertEqual(t.chats(), [])

    def test_newest_pictures_by_the_date_in_their_name(self):
        for n in ("PXL_20261229_101500.jpg", "IMG_20261230_080000.jpg", "20250101_000000.jpg", "notes.txt", ".trashed-20261231.jpg", "PXL_20261230_090000.mp4"):
            put(os.path.join(self.t, n), n)
        for n, at in (("PXL_20261229_101500.jpg", 200), ("IMG_20261230_080000.jpg", 300), ("20250101_000000.jpg", 100)):
            os.utime(os.path.join(self.t, n), (at, at))
        self.assertEqual([os.path.basename(p) for p in P.newest([self.t, self.t + "/gone"], 2)], ["IMG_20261230_080000.jpg", "PXL_20261229_101500.jpg"])

    def test_copies(self):
        src, to = self.t + "/s", self.t + "/k"
        os.makedirs(src)
        for n in "ab":
            put(src + "/" + n + ".jpg", n)
        os.makedirs(to)
        put(to + "/old.jpg", "x")
        told = []
        got = P.keep_copies([src + "/a.jpg", src + "/gone.jpg", src + "/b.jpg"], to, told.append)
        self.assertEqual((len(got), len(told), sorted(os.listdir(to))), (2, 2, sorted(os.path.basename(p) for p in got)))


PY = next((p for p in ("/usr/bin/python3", "/usr/bin/python3.12", "/usr/bin/python3.13", "/usr/bin/python3.14")
           if os.path.exists(p) and subprocess.run([p, "-c", "import dbus, gi"], capture_output=True).returncode == 0), "")


def has_bus():
    return PY and shutil.which("dbus-run-session")


def put(path, text):
    with open(path, "w") as f:
        f.write(text)


@unittest.skipUnless(has_bus(), "needs a session bus and python3-dbus")
class OnTheBus(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        cam = self.t + "/phone/storage/emulated/0/DCIM/Camera"
        os.makedirs(cam)
        for i in range(10):
            put(cam + "/PXL_202612%02d_101010.jpg" % (i + 10), "p%d" % i)
            os.utime(cam + "/PXL_202612%02d_101010.jpg" % (i + 10), (1000 + i, 1000 + i))
        cards = self.t + "/data/kpeoplevcard/kdeconnect-" + PID
        os.makedirs(cards)
        for n, num in (("Sam Keller", "902-555-0142"), ("Mom", "+19025550177")):
            put(cards + "/%s.vcf" % n, "BEGIN:VCARD\nFN:%s\nTEL:%s\nEND:VCARD" % (n, num))
        self.env = dict(os.environ, XDG_DATA_HOME=self.t + "/data", XDG_CACHE_HOME=self.t + "/cache")
        sh = '"$1" "$2" %s "$3" > "$4" & for i in $(seq 100); do grep -q ready "$4" && break; sleep 0.05; done; "$1" "$5" %s; kill %%1' % (PID, PID)
        self.p = subprocess.Popen(["dbus-run-session", "--", "bash", "-c", sh, "x", PY, os.path.join(ROOT, "tests/fake_kdeconnect.py"), self.t + "/phone", self.t + "/up", HELPER],
                                  stdin=subprocess.PIPE, stdout=subprocess.PIPE, env=self.env, bufsize=0)
        self.addCleanup(self.done)
        self.buf, self.last = b"", {}

    def done(self):
        if self.p.stdin and not self.p.stdin.closed:
            self.p.stdin.close()
        try:
            self.p.wait(8)
        except subprocess.TimeoutExpired:
            self.p.kill()
            self.fail("it didn't end with its window")
        self.p.stdout.close()

    def until(self, kind, test, secs=10):
        end = time.time() + secs
        while time.time() < end:
            if kind in self.last and test(self.last[kind]):
                return self.last[kind]
            if select.select([self.p.stdout], [], [], 0.2)[0]:
                self.buf += os.read(self.p.stdout.fileno(), 65536)
                while b"\n" in self.buf:
                    line, self.buf = self.buf.split(b"\n", 1)
                    d = json.loads(line)
                    self.last[d["t"]] = d
        self.fail("no %s in time: %s" % (kind, json.dumps(self.last.get(kind))[:900]))

    def ask(self, **k):
        self.p.stdin.write((json.dumps(k) + "\n").encode())

    def asked(self, what):
        end = time.time() + 5
        while time.time() < end:
            try:
                if what in open(self.t + "/asked").read().splitlines():
                    return
            except OSError:
                pass
            time.sleep(0.05)
        self.fail("the phone wasn't asked: " + what)

    def test_everything(self):
        c = self.until("chats", lambda d: d["ready"] and len(d["list"]) == 5 and d["list"][0]["name"] == "Sam Keller")["list"]
        self.assertEqual([x["name"] for x in c], ["Sam Keller", "Mom", "902-555-0119", "902-555-0119, Sam, 9025550133", "88811"])
        self.assertEqual((c[0]["unread"], c[2]["unread"], c[3]["group"], c[4]["text"]), (True, False, True, "Picture"))
        self.assertEqual(self.until("signal", lambda d: d["bars"] == 3)["net"], "5G")
        n = self.until("notes", lambda d: len(d["list"]) == 2)["list"]
        self.assertEqual([(x["app"], x["answer"]) for x in n], [("Gmail", False), ("WhatsApp", True)])
        self.assertEqual(self.until("song", lambda d: d["title"] == "Roll On")["artist"], "Alabama")
        ph = self.until("photos", lambda d: d["state"] == "ok")["list"]
        self.assertEqual(len(ph), 8)
        self.assertIn("20261219", ph[0])
        self.assertTrue(all(p.startswith(self.t + "/cache/facet/phone/") and os.path.isfile(p) for p in ph))
        # a whole conversation, and an answer that shows at once and then for real
        self.ask(c="talk", id="11")
        self.assertEqual([m["mine"] for m in self.until("talk", lambda d: len(d["list"]) == 3)["list"]], [False, True, False])
        self.ask(c="say", id="11", text="Got you one by the glass")
        self.assertEqual(self.until("talk", lambda d: len(d["list"]) == 4)["list"][-1]["state"], "sending")
        self.asked("sms 11 Got you one by the glass")
        self.until("talk", lambda d: len(d["list"]) == 4 and d["list"][-1]["state"] == "" and d["list"][-1]["id"] > 0)
        self.until("chats", lambda d: d["list"][0]["text"] == "Got you one by the glass" and d["list"][0]["mine"])
        # notifications and the song
        self.ask(c="answer", id="7", text="Yes")
        self.asked("answer 7 Yes")
        self.ask(c="clear", id="8")
        self.until("notes", lambda d: [x["app"] for x in d["list"]] == ["WhatsApp"])
        self.ask(c="song", do="PlayPause")
        self.until("song", lambda d: d["playing"] is False)
        # nonsense does nothing
        for bad in ({"c": "say", "id": "x; rm", "text": "a"}, {"c": "song", "do": "Stop"}, {"c": "answer", "id": "../7", "text": "a"}, {"c": 7}):
            self.ask(**bad)
        self.p.stdin.write(b"not json\n")
        self.ask(c="song", do="Next")
        self.asked("song Next")
        self.assertNotIn("Stop", open(self.t + "/asked").read())


if __name__ == "__main__":
    unittest.main()
