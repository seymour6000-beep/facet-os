"""Vertex Write (1.6.0): every format saves and opens back with its formatting.

Round trips run with the standard library only. When LibreOffice, python-docx,
odfpy or pandoc happen to be installed (not needed by Vertex OS), the files are
also checked with them, so Word/LibreOffice really open what we write.
"""
import importlib.util
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
import zipfile
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = importlib.util.spec_from_loader("write", loader=None)
write = importlib.util.module_from_spec(spec)
exec(compile(open(os.path.join(ROOT, "system_files/usr/libexec/facet/write.py")).read(), "write.py", "exec"), write.__dict__)


def tiny_png(path, w=4, h=3):
    raw = b"".join(b"\x00" + b"\x5b\x8c\xff" * w for _ in range(h))
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


# What Qt's TextEdit hands over (trimmed): its rich-text HTML.
def qt_html(img):
    return """<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.0//EN" "http://www.w3.org/TR/REC-html40/strict.dtd">
<html><head><meta name="qrichtext" content="1" /><style type="text/css">p, li { white-space: pre-wrap; }</style></head>
<body style=" font-family:'Inter'; font-size:11pt; font-weight:400; font-style:normal;">
<p align="center" style=" margin-top:0px; margin-bottom:0px; line-height:150%;"><span style=" font-size:20pt; font-weight:700;">Grocery list</span></p>
<p style=" margin-top:0px;">Plain, <span style=" font-weight:700;">bold</span>, <span style=" font-style:italic;">italic</span>, <span style=" text-decoration: underline;">under</span>, <span style=" text-decoration: line-through;">struck</span>, <span style=" color:#ff0000;">red</span>, <span style=" background-color:#ffff00;">marked</span>, <span style=" font-family:'Georgia';">Georgia</span> café — \U0001F600</p>
<ul style="margin-top: 0px;"><li style=" margin-top:12px;">Milk</li><li>Eggs</li></ul>
<ol><li>First</li><li>Second</li></ol>
<p align="right">Right</p>
<p><img src="file://IMGPATH" width="40" height="30" /></p>
</body></html>""".replace("IMGPATH", img)


class WriteTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        os.environ["XDG_DATA_HOME"] = self.dir
        os.environ["XDG_CACHE_HOME"] = self.dir
        write.DATA = os.path.join(self.dir, "facet/write")
        write.RECENT = os.path.join(write.DATA, "recent.json")
        write.IMG_CACHE = os.path.join(self.dir, "imgs")
        self.png = os.path.join(self.dir, "pic.png")
        tiny_png(self.png)
        self.html = os.path.join(self.dir, "doc.html")
        with open(self.html, "w", encoding="utf-8") as f:
            f.write(qt_html(self.png))

    def tearDown(self):
        shutil.rmtree(self.dir, ignore_errors=True)

    def roundtrip(self, ext):
        dest = os.path.join(self.dir, "out." + ext)
        res = write.save(self.html, dest)
        self.assertTrue(res["ok"], res)
        back = write.load(dest)
        self.assertTrue(back["ok"], back)
        return dest, write.html_to_model(back["html"])

    def text_of(self, blocks):
        return "\n".join("".join(r.get("text", "") for r in b["runs"]) for b in blocks)

    def find(self, blocks, word):
        for b in blocks:
            for r in b["runs"]:
                if word in r.get("text", ""):
                    return b, r
        self.fail("%r not found in %s" % (word, self.text_of(blocks)))

    def check_rich(self, blocks, colours=True, fonts=True):
        self.assertTrue(self.find(blocks, "bold")[1]["b"])
        self.assertTrue(self.find(blocks, "italic")[1]["i"])
        self.assertTrue(self.find(blocks, "under")[1]["u"])
        self.assertTrue(self.find(blocks, "struck")[1]["s"])
        self.assertEqual(self.find(blocks, "Grocery")[1]["size"], 20)
        title = self.find(blocks, "Grocery")[0]
        self.assertEqual(title["align"], "center")
        self.assertEqual(title["spacing"], 150)
        self.assertEqual(self.find(blocks, "Right")[0]["align"], "right")
        self.assertEqual(self.find(blocks, "Milk")[0]["list"], "ul")
        self.assertEqual(self.find(blocks, "Second")[0]["list"], "ol")
        self.assertIsNone(self.find(blocks, "Plain")[0]["list"])
        self.assertIn("café — \U0001F600", self.text_of(blocks))
        if colours:
            self.assertEqual(self.find(blocks, "red")[1]["color"], "#ff0000")
            self.assertEqual(self.find(blocks, "marked")[1]["bg"], "#ffff00")
        if fonts:
            self.assertEqual(self.find(blocks, "Georgia")[1]["font"], "Georgia")
        imgs = [r for b in blocks for r in b["runs"] if r.get("img")]
        self.assertEqual(len(imgs), 1)
        self.assertEqual((imgs[0]["w"], imgs[0]["h"]), (40, 30))
        self.assertEqual(write.image_size(imgs[0]["img"]), (4, 3))

    def test_docx(self):
        dest, blocks = self.roundtrip("docx")
        self.check_rich(blocks)
        with zipfile.ZipFile(dest) as z:
            self.assertIn("word/media/image1.png", z.namelist())
        try:
            import docx  # python-docx, if present
        except ImportError:
            return
        d = docx.Document(dest)
        self.assertIn("Grocery list", d.paragraphs[0].text)
        bold = [r for p in d.paragraphs for r in p.runs if r.text == "bold"]
        self.assertTrue(bold and bold[0].bold)

    def test_odt(self):
        dest, blocks = self.roundtrip("odt")
        self.check_rich(blocks)
        with zipfile.ZipFile(dest) as z:
            self.assertEqual(z.namelist()[0], "mimetype")
            self.assertEqual(z.getinfo("mimetype").compress_type, zipfile.ZIP_STORED)
        try:
            from odf.opendocument import load as odf_load
            from odf import text as odf_text
        except ImportError:
            return
        doc = odf_load(dest)
        self.assertTrue(doc.getElementsByType(odf_text.List))

    def test_rtf(self):
        dest, blocks = self.roundtrip("rtf")
        self.check_rich(blocks)
        with open(dest, encoding="ascii") as f:      # RTF must be 7-bit
            self.assertTrue(f.read().startswith("{\\rtf1"))

    def test_txt(self):
        dest, blocks = self.roundtrip("txt")
        with open(dest, encoding="utf-8") as f:
            t = f.read()
        self.assertIn("• Milk", t)
        self.assertIn("2. Second", t)
        self.assertIn("café", t)

    def test_unknown_extension_saves_docx(self):
        res = write.save(self.html, os.path.join(self.dir, "letter"))
        self.assertTrue(res["ok"])
        self.assertTrue(res["path"].endswith(".docx"))

    def test_external_tools_open_our_files(self):
        """LibreOffice converts each file we write to text without complaint."""
        if not shutil.which("soffice"):
            return
        for ext in ("docx", "odt", "rtf"):
            dest = os.path.join(self.dir, "lo." + ext)
            self.assertTrue(write.save(self.html, dest)["ok"])
            out = os.path.join(self.dir, "lo-" + ext)
            subprocess.run(["soffice", "--headless", "--convert-to", "txt:Text", "--outdir", out, dest],
                           capture_output=True, timeout=120, env=dict(os.environ, HOME=self.dir))
            with open(os.path.join(out, "lo.txt"), encoding="utf-8-sig") as f:
                t = f.read()
            self.assertIn("Grocery list", t, ext)
            self.assertIn("Milk", t, ext)

    def test_reads_files_made_by_others(self):
        """Files LibreOffice wrote (if installed) open with their formatting."""
        if not shutil.which("soffice"):
            return
        src = os.path.join(self.dir, "ours.odt")
        write.save(self.html, src)
        for ext in ("docx", "rtf", "odt"):
            out = os.path.join(self.dir, "by-lo-" + ext)
            fmt = {"docx": "docx:MS Word 2007 XML", "rtf": "rtf", "odt": "odt"}[ext]
            subprocess.run(["soffice", "--headless", "--convert-to", fmt, "--outdir", out, src],
                           capture_output=True, timeout=120, env=dict(os.environ, HOME=self.dir))
            res = write.load(os.path.join(out, "ours." + ext))
            self.assertTrue(res["ok"], ext)
            blocks = write.html_to_model(res["html"])
            self.assertTrue(self.find(blocks, "bold")[1]["b"], ext)
            self.assertTrue(self.find(blocks, "italic")[1]["i"], ext)
            self.assertEqual(self.find(blocks, "red")[1]["color"], "#ff0000", ext)
            self.assertEqual(self.find(blocks, "Right")[0]["align"], "right", ext)
            self.assertIn(self.find(blocks, "Milk")[0]["list"], ("ul", "ol"), ext)

    def test_damaged_and_hostile_files(self):
        bad = os.path.join(self.dir, "bad.docx")
        with open(bad, "wb") as f:
            f.write(b"not a zip")
        self.assertFalse(write.load(bad)["ok"])
        bomb = os.path.join(self.dir, "ent.docx")
        with zipfile.ZipFile(bomb, "w") as z:
            z.writestr("word/document.xml", '<?xml version="1.0"?><!DOCTYPE x [<!ENTITY a "aaaa">]><x>&a;</x>')
        self.assertFalse(write.load(bomb)["ok"])
        self.assertFalse(write.load(os.path.join(self.dir, "missing.rtf"))["ok"])

    def test_html_is_escaped(self):
        p = os.path.join(self.dir, "x.txt")
        with open(p, "w") as f:
            f.write("<script>alert(1)</script> & <b>no</b>\n")
        h = write.load(p)["html"]
        self.assertNotIn("<script>", h)
        self.assertIn("&lt;script&gt;", h)

    def test_recent(self):
        dest, _ = self.roundtrip("rtf")
        self.assertEqual(write.recent_list()[0], dest)


if __name__ == "__main__":
    unittest.main()
