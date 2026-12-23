#!/usr/bin/python3 -I
"""Vertex Write helper (1.6.0): opens and saves .rtf, .txt, .odt and .docx.

  write.py load PATH                 -> JSON {"ok", "html", "format"}
  write.py save HTMLFILE DEST        -> JSON {"ok"}   (format from DEST's extension)
  write.py printers                  -> JSON [{"name", "default"}]
  write.py print HTMLFILE PRINTER N  -> JSON {"ok", "message"}
  write.py recent [add PATH]         -> JSON [paths]
  write.py autosave save PATH        -> keeps the editor's HTML (stdin) for recovery after a crash
  write.py autosave check            -> JSON {"exists", "path", "time", "file"}   work left behind by a closed window
  write.py autosave clear [FILE]     -> forgets this window's copy, or FILE from "check"
HTMLFILE may be "-" to read the editor's HTML from stdin.

The editor (Qt's rich text) speaks HTML. This turns that into a small document
model (paragraphs and list items holding styled runs and pictures) and writes
each format from it, and reads each format back into the same model. Only the
Python standard library is used.
"""
import base64
import html
import html.parser
import io
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import time
import urllib.parse
import zipfile
from xml.etree import ElementTree as ET

HOME = os.path.expanduser("~")
DATA = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share"), "facet", "write")
RECENT = os.path.join(DATA, "recent.json")
IMG_CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.join(HOME, ".cache"), "facet", "write-images")
MAX_FILE = 200 * 1024 * 1024
FORMATS = ("rtf", "txt", "odt", "docx", "html", "htm")


# ─────────────────────────────────────────────── model
# Block: {"list": None|"ul"|"ol", "align": "left|center|right|justify", "spacing": 100,
#         "heading": 0, "runs": [Run]}
# Run:   {"text": str, "b", "i", "u", "s": bool, "size": pt|None, "font": str|None,
#         "color": "#rrggbb"|None, "bg": "#rrggbb"|None}  or  {"img": path, "w": px, "h": px}
def new_block(**kw):
    b = {"list": None, "align": "left", "spacing": 100, "heading": 0, "runs": []}
    b.update(kw)
    return b


def run_style_key(r):
    return (r.get("b", False), r.get("i", False), r.get("u", False), r.get("s", False),
            r.get("size"), r.get("font"), r.get("color"), r.get("bg"))


def norm_color(v):
    if not v:
        return None
    v = v.strip().lower()
    m = re.fullmatch(r"#([0-9a-f]{6})", v)
    if m:
        return "#" + m.group(1)
    m = re.fullmatch(r"#([0-9a-f]{3})", v)
    if m:
        return "#" + "".join(c * 2 for c in m.group(1))
    m = re.fullmatch(r"rgba?\((\d+),\s*(\d+),\s*(\d+)(?:,\s*[\d.]+)?\)", v)
    if m:
        return "#%02x%02x%02x" % tuple(min(255, int(x)) for x in m.groups())
    named = {"black": "#000000", "white": "#ffffff", "red": "#ff0000", "yellow": "#ffff00",
             "blue": "#0000ff", "green": "#008000", "gray": "#808080", "transparent": None}
    return named.get(v)


def image_size(path):
    """Pixel size of a PNG/JPEG/GIF without any imaging library."""
    try:
        with open(path, "rb") as f:
            return _image_size(f.read(64 * 1024))
    except (OSError, struct.error):
        return None


def _image_size(head):
    if head[:8] == b"\x89PNG\r\n\x1a\n":
        return struct.unpack(">II", head[16:24])
    if head[:6] in (b"GIF87a", b"GIF89a"):
        return struct.unpack("<HH", head[6:10])
    if head[:2] == b"\xff\xd8":
        i = 2
        while i < len(head) - 9:
            if head[i] != 0xFF:
                i += 1
                continue
            marker = head[i + 1]
            if marker in (0xC0, 0xC1, 0xC2):
                h, w = struct.unpack(">HH", head[i + 5:i + 9])
                return w, h
            seg = struct.unpack(">H", head[i + 2:i + 4])[0]
            i += 2 + seg
    return None


def image_kind(path):
    try:
        with open(path, "rb") as f:
            h = f.read(8)
    except OSError:
        return None
    if h[:8] == b"\x89PNG\r\n\x1a\n":
        return "png"
    if h[:2] == b"\xff\xd8":
        return "jpeg"
    if h[:6] in (b"GIF87a", b"GIF89a"):
        return "gif"
    return None


def stash_image(data, ext):
    os.makedirs(IMG_CACHE, exist_ok=True)
    name = "img-%d-%d.%s" % (int(time.time() * 1000), len(os.listdir(IMG_CACHE)), ext)
    p = os.path.join(IMG_CACHE, name)
    with open(p, "wb") as f:
        f.write(data)
    return p


# ─────────────────────────────────────────────── HTML (editor) -> model
NAMED_SIZES = ("xx-small", "x-small", "small", "medium", "large", "x-large", "xx-large")


def parse_css(style):
    out = {}
    for part in (style or "").split(";"):
        if ":" in part:
            k, v = part.split(":", 1)
            out[k.strip().lower()] = v.strip().strip("'\"")
    return out


class HtmlIn(html.parser.HTMLParser):
    BLOCKS = {"p", "li", "h1", "h2", "h3", "h4", "h5", "h6", "div"}

    def __init__(self, fold=False):
        super().__init__(convert_charrefs=True)
        self.fold = fold            # a web page: line breaks and runs of spaces in it mean one space
        self.blocks = []
        self.cur = None
        self.styles = [{}]
        self.lists = []
        self.skip = 0
        self.pending_tags = []

    def _style(self):
        return self.styles[-1]

    def _block(self):
        if self.cur is None:
            self.cur = new_block(list=self.lists[-1] if self.lists else None)
            self.blocks.append(self.cur)
        return self.cur

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag in ("head", "style", "script", "title"):
            self.skip += 1
            return
        if self.skip:
            return
        # Qt writes a list item's look and its spacing as two style attributes
        css = parse_css(";".join(v for k, v in attrs if k == "style" and v))
        st = dict(self._style())
        if tag in ("b", "strong"):
            st["b"] = True
        elif tag in ("i", "em"):
            st["i"] = True
        elif tag == "u":
            st["u"] = True
        elif tag in ("s", "strike", "del"):
            st["s"] = True
        fw = css.get("font-weight")
        if fw:
            st["b"] = fw == "bold" or (fw.isdigit() and int(fw) >= 600)
        if css.get("font-style"):
            st["i"] = css["font-style"] == "italic"
        td = css.get("text-decoration", "")
        if "underline" in td:
            st["u"] = True
        if "line-through" in td:
            st["s"] = True
        if td == "none":
            st["u"] = st["s"] = False
        if css.get("font-size", "").endswith("pt"):
            try:
                st["size"] = float(css["font-size"][:-2])
            except ValueError:
                pass
        elif css.get("font-size", "").endswith("px"):
            try:
                st["size"] = round(float(css["font-size"][:-2]) * 0.75, 1)
            except ValueError:
                pass
        elif css.get("font-size") in NAMED_SIZES:
            st["size"] = None           # Qt's way to say "the heading's own size"
        if css.get("font-family"):
            st["font"] = css["font-family"].split(",")[0].strip().strip("'\"")
        if css.get("color"):
            st["color"] = norm_color(css["color"])
        if css.get("background-color") and tag in ("span", "font", "b", "i", "u", "s", "strong", "em"):
            st["bg"] = norm_color(css["background-color"])
        if tag == "body":
            st.pop("bg", None)
        self.styles.append(st)
        if tag in ("ul", "ol"):
            self.lists.append(tag)
            self.cur = None
        elif tag in self.BLOCKS:
            align = (a.get("align") or css.get("text-align") or "left").lower()
            spacing = 100
            lh = css.get("line-height", "")
            if lh.endswith("%"):
                try:
                    spacing = int(float(lh[:-1]))
                except ValueError:
                    pass
            self.cur = new_block(list=self.lists[-1] if (self.lists and tag == "li") else None,
                                 align=align if align in ("left", "center", "right", "justify") else "left",
                                 spacing=spacing, heading=int(tag[1]) if tag[0] == "h" and tag[1:].isdigit() else 0)
            self.blocks.append(self.cur)
        elif tag == "br":
            self.styles.pop()
            self._block()["runs"].append(dict(self._style(), text="\n"))
        elif tag == "img":
            self.styles.pop()
            src = a.get("src", "")
            path = urllib.parse.unquote(src[7:]) if src.startswith("file://") else (src if src.startswith("/") else "")
            if src.startswith("data:image/"):
                m = re.match(r"data:image/(png|jpeg|gif);base64,(.*)", src, re.S)
                if m:
                    path = stash_image(base64.b64decode(m.group(2)), m.group(1).replace("jpeg", "jpg"))
            if path and os.path.isfile(path):
                size = image_size(path) or (300, 200)
                try:
                    w = int(float(a.get("width") or 0)) or size[0]
                    h = int(float(a.get("height") or 0)) or round(size[1] * w / max(1, size[0]))
                except ValueError:
                    w, h = size
                self._block()["runs"].append({"img": path, "w": w, "h": h})

    def handle_endtag(self, tag):
        if tag in ("head", "style", "script", "title"):
            self.skip = max(0, self.skip - 1)
            return
        if self.skip or tag in ("br", "img"):
            return
        if len(self.styles) > 1:
            self.styles.pop()
        if tag in ("ul", "ol") and self.lists:
            self.lists.pop()
            self.cur = None
        elif tag in self.BLOCKS:
            self.cur = None

    def handle_data(self, data):
        if self.skip:
            return
        if self.cur is None and not data.strip():
            return
        data = re.sub(r"[ \t\r\n]+", " ", data) if self.fold else data.replace("\r", "")
        if self.cur is None:
            data = data.lstrip("\n")
        self._block()["runs"].append(dict(self._style(), text=data.replace("\u2028", "\n")))


def html_to_model(src):
    p = HtmlIn("pre-wrap" not in src)
    p.feed(src)
    p.close()
    blocks = p.blocks or [new_block()]
    for b in blocks:   # drop Qt's empty-paragraph newline markers
        runs = [r for r in b["runs"] if r.get("img") or r.get("text")]
        if len(runs) == 1 and runs[0].get("text") == "\n":
            runs = []
        b["runs"] = runs
    return blocks


# ─────────────────────────────────────────────── model -> HTML (for the editor)
def model_to_html(blocks):
    out = []
    cur_list = None
    for b in blocks:
        if b["list"] != cur_list:
            if cur_list:
                out.append("</%s>" % cur_list)
            if b["list"]:
                out.append("<%s>" % b["list"])
            cur_list = b["list"]
        tag = "li" if b["list"] else ("h%d" % b["heading"] if b.get("heading") else "p")
        style = []
        if b["spacing"] and b["spacing"] != 100:
            style.append("line-height:%d%%" % b["spacing"])
        attrs = ' align="%s"' % b["align"] if b["align"] != "left" else ""
        if style:
            attrs += ' style="%s"' % ";".join(style)
        inner = []
        for r in b["runs"]:
            if r.get("img"):
                inner.append('<img src="%s" width="%d" height="%d" />' % (
                    html.escape("file://" + urllib.parse.quote(r["img"])), r["w"], r["h"]))
                continue
            css = []
            if r.get("b"):
                css.append("font-weight:700")
            if r.get("i"):
                css.append("font-style:italic")
            dec = [d for d, on in (("underline", r.get("u")), ("line-through", r.get("s"))) if on]
            if dec:
                css.append("text-decoration:" + " ".join(dec))
            if r.get("size"):
                css.append("font-size:%gpt" % r["size"])
            if r.get("font"):
                css.append("font-family:'%s'" % r["font"].replace("'", ""))
            if r.get("color"):
                css.append("color:%s" % r["color"])
            if r.get("bg"):
                css.append("background-color:%s" % r["bg"])
            t = html.escape(r["text"]).replace("\n", "<br />")
            inner.append('<span style="%s">%s</span>' % (";".join(css), t) if css else t)
        out.append("<%s%s>%s</%s>" % (tag, attrs, "".join(inner) or "<br />", tag))
    if cur_list:
        out.append("</%s>" % cur_list)
    # pre-wrap: keep runs of spaces, indents and tabs (HTML would fold them into one)
    return "<html><head><style>p, li, h1, h2, h3, h4, h5, h6 { white-space: pre-wrap; }</style></head><body>" + "\n".join(out) + "</body></html>"


# ─────────────────────────────────────────────── plain text
def model_to_txt(blocks):
    lines, n = [], 0
    for b in blocks:
        n = n + 1 if b["list"] == "ol" else 0
        prefix = "• " if b["list"] == "ul" else ("%d. " % n if b["list"] == "ol" else "")
        lines.append(prefix + "".join(r.get("text", "") for r in b["runs"]))
    return "\n".join(lines) + ("\n" if lines[-1:] != [""] else "")


def txt_to_model(text):
    return [new_block(runs=[{"text": line}] if line else []) for line in text.replace("\r\n", "\n").split("\n")]


# ─────────────────────────────────────────────── DOCX
W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
R_NS = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
A_NS = "http://schemas.openxmlformats.org/drawingml/2006/main"
WP_NS = "http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"
PIC_NS = "http://schemas.openxmlformats.org/drawingml/2006/picture"
EMU = 9525
HIGHLIGHT = {"yellow": "#ffff00", "green": "#00ff00", "cyan": "#00ffff", "magenta": "#ff00ff", "blue": "#0000ff",
             "red": "#ff0000", "darkBlue": "#000080", "darkCyan": "#008080", "darkGreen": "#008000",
             "darkMagenta": "#800080", "darkRed": "#800000", "darkYellow": "#808000", "darkGray": "#808080",
             "lightGray": "#c0c0c0", "black": "#000000", "white": "#ffffff"}


def x(s):
    """Text for XML. Control characters aren't allowed in it: one would make the whole file unreadable."""
    return html.escape(re.sub("[\x00-\x08\x0b\x0c\x0e-\x1f\ud800-\udfff\ufffe\uffff]", "", s), quote=True)


def model_to_docx(blocks, dest):
    rels, media, body = [], [], []
    for b in blocks:
        ppr = []
        if b.get("heading"):
            ppr.append('<w:pStyle w:val="Heading%d"/>' % b["heading"])
        if b["list"]:
            ppr.append('<w:numPr><w:ilvl w:val="0"/><w:numId w:val="%d"/></w:numPr>' % (1 if b["list"] == "ul" else 2))
        if b["spacing"] != 100:
            ppr.append('<w:spacing w:line="%d" w:lineRule="auto"/>' % round(240 * b["spacing"] / 100))
        jc = {"center": "center", "right": "right", "justify": "both"}.get(b["align"])
        if jc:
            ppr.append('<w:jc w:val="%s"/>' % jc)
        runs = []
        for r in b["runs"]:
            if r.get("img"):
                kind = image_kind(r["img"])
                if not kind:
                    continue
                n = len(media) + 1
                name = "image%d.%s" % (n, "jpeg" if kind == "jpeg" else kind)
                media.append((name, r["img"]))
                rid = "rIdImg%d" % n
                rels.append('<Relationship Id="%s" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/%s"/>' % (rid, name))
                cx, cy = r["w"] * EMU, r["h"] * EMU
                runs.append(
                    '<w:r><w:drawing><wp:inline><wp:extent cx="%d" cy="%d"/><wp:docPr id="%d" name="Picture %d"/>'
                    '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
                    '<pic:pic><pic:nvPicPr><pic:cNvPr id="%d" name="%s"/><pic:cNvPicPr/></pic:nvPicPr>'
                    '<pic:blipFill><a:blip r:embed="%s"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
                    '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="%d" cy="%d"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
                    '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>' % (cx, cy, n, n, n, name, rid, cx, cy))
                continue
            rpr = []
            if r.get("font"):
                f = x(r["font"])
                rpr.append('<w:rFonts w:ascii="%s" w:hAnsi="%s" w:cs="%s"/>' % (f, f, f))
            if r.get("b"):
                rpr.append("<w:b/>")
            if r.get("i"):
                rpr.append("<w:i/>")
            if r.get("s"):
                rpr.append("<w:strike/>")
            if r.get("color"):
                rpr.append('<w:color w:val="%s"/>' % r["color"][1:].upper())
            if r.get("size"):
                rpr.append('<w:sz w:val="%d"/>' % round(r["size"] * 2))
            if r.get("u"):
                rpr.append('<w:u w:val="single"/>')
            if r.get("bg"):
                rpr.append('<w:shd w:val="clear" w:color="auto" w:fill="%s"/>' % r["bg"][1:].upper())
            parts = r["text"].split("\n")
            for i, part in enumerate(parts):
                if i:
                    runs.append("<w:r>%s<w:br/></w:r>" % ("<w:rPr>%s</w:rPr>" % "".join(rpr) if rpr else ""))
                if part:
                    segs = part.split("\t")
                    inner = '<w:tab/>'.join('<w:t xml:space="preserve">%s</w:t>' % x(s) for s in segs)
                    runs.append("<w:r>%s%s</w:r>" % ("<w:rPr>%s</w:rPr>" % "".join(rpr) if rpr else "", inner))
        body.append("<w:p>%s%s</w:p>" % ("<w:pPr>%s</w:pPr>" % "".join(ppr) if ppr else "", "".join(runs)))
    doc = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
           '<w:document xmlns:w="%s" xmlns:r="%s" xmlns:wp="%s" xmlns:a="%s" xmlns:pic="%s"><w:body>%s'
           '<w:sectPr><w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/></w:sectPr>'
           '</w:body></w:document>') % (W, R_NS, WP_NS, A_NS, PIC_NS, "".join(body))
    numbering = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:numbering xmlns:w="%s">'
                 '<w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="bullet"/><w:lvlText w:val="\u2022"/><w:lvlJc w:val="left"/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum>'
                 '<w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%%1."/><w:lvlJc w:val="left"/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum>'
                 '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num><w:num w:numId="2"><w:abstractNumId w:val="1"/></w:num>'
                 '</w:numbering>') % W
    styles = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:styles xmlns:w="%s">'
              '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Calibri"/><w:sz w:val="22"/></w:rPr></w:rPrDefault></w:docDefaults>'
              '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
              + "".join('<w:style w:type="paragraph" w:styleId="Heading%d"><w:name w:val="heading %d"/><w:basedOn w:val="Normal"/><w:rPr><w:b/><w:sz w:val="%d"/></w:rPr></w:style>' % (i, i, s) for i, s in ((1, 36), (2, 30), (3, 26), (4, 24), (5, 22), (6, 22)))
              + '</w:styles>') % W
    ctypes = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
              '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
              '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
              '<Default Extension="xml" ContentType="application/xml"/>'
              '<Default Extension="png" ContentType="image/png"/><Default Extension="jpeg" ContentType="image/jpeg"/><Default Extension="gif" ContentType="image/gif"/>'
              '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
              '<Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>'
              '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
              '</Types>')
    pkg_rels = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
                '</Relationships>')
    doc_rels = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                '<Relationship Id="rIdNum" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>'
                '<Relationship Id="rIdSty" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
                + "".join(rels) + '</Relationships>')
    with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("[Content_Types].xml", ctypes)
        z.writestr("_rels/.rels", pkg_rels)
        z.writestr("word/document.xml", doc)
        z.writestr("word/_rels/document.xml.rels", doc_rels)
        z.writestr("word/numbering.xml", numbering)
        z.writestr("word/styles.xml", styles)
        for name, path in media:
            z.write(path, "word/media/" + name)


def safe_xml(data):
    if b"<!DOCTYPE" in data[:4096] or b"<!ENTITY" in data:
        raise ValueError("document uses XML entities")
    return ET.fromstring(data)


def docx_to_model(path):
    q = lambda t: "{%s}%s" % (W, t)
    with zipfile.ZipFile(path) as z:
        names = set(z.namelist())
        root = safe_xml(z.read("word/document.xml"))
        rels = {}
        if "word/_rels/document.xml.rels" in names:
            for rel in safe_xml(z.read("word/_rels/document.xml.rels")):
                rels[rel.get("Id")] = rel.get("Target")
        num_kind = {}
        if "word/numbering.xml" in names:
            nroot = safe_xml(z.read("word/numbering.xml"))
            abstract = {}
            for an in nroot.iter(q("abstractNum")):
                fmt = an.find(".//" + q("numFmt"))
                abstract[an.get(q("abstractNumId"))] = "ul" if fmt is not None and fmt.get(q("val")) == "bullet" else "ol"
            for num in nroot.iter(q("num")):
                aid = num.find(q("abstractNumId"))
                num_kind[num.get(q("numId"))] = abstract.get(aid.get(q("val")) if aid is not None else "", "ul")
        blocks = []
        fallback = "{http://schemas.openxmlformats.org/markup-compatibility/2006}Fallback"

        def below(el, want):        # like iter(), minus nested paragraphs (text boxes) and Word's second copy for old apps
            for c in el:
                if c.tag == fallback:
                    continue
                if c.tag == want:
                    yield c
                if c.tag != q("p") or want == q("p"):
                    yield from below(c, want)
        for p in below(root, q("p")):
            b = new_block()
            ppr = p.find(q("pPr"))
            if ppr is not None:
                jc = ppr.find(q("jc"))
                if jc is not None:
                    b["align"] = {"center": "center", "right": "right", "end": "right", "both": "justify"}.get(jc.get(q("val")), "left")
                num = ppr.find(q("numPr"))
                if num is not None and num.find(q("numId")) is not None:
                    nid = num.find(q("numId")).get(q("val"))
                    if nid != "0":
                        b["list"] = num_kind.get(nid, "ul")
                sp = ppr.find(q("spacing"))
                if sp is not None and sp.get(q("line")) and sp.get(q("lineRule"), "auto") == "auto":
                    try:
                        b["spacing"] = round(int(sp.get(q("line"))) * 100 / 240)
                    except ValueError:
                        pass
                ps = ppr.find(q("pStyle"))
                if ps is not None:
                    m = re.match(r"(?i)heading(\d)", ps.get(q("val"), ""))
                    if m:
                        b["heading"] = int(m.group(1))
            for r in below(p, q("r")):
                st = {}
                rpr = r.find(q("rPr"))
                if rpr is not None:
                    def on(tag):
                        e = rpr.find(q(tag))
                        return e is not None and e.get(q("val"), "true") not in ("0", "false", "none")
                    st["b"], st["i"], st["s"] = on("b"), on("i"), on("strike")
                    u = rpr.find(q("u"))
                    st["u"] = u is not None and u.get(q("val"), "single") != "none"
                    sz = rpr.find(q("sz"))
                    if sz is not None:
                        try:
                            st["size"] = int(sz.get(q("val"))) / 2
                        except (TypeError, ValueError):
                            pass
                    c = rpr.find(q("color"))
                    if c is not None and re.fullmatch(r"[0-9A-Fa-f]{6}", c.get(q("val"), "")):
                        st["color"] = "#" + c.get(q("val")).lower()
                    hl = rpr.find(q("highlight"))
                    shd = rpr.find(q("shd"))
                    if hl is not None and hl.get(q("val")) in HIGHLIGHT:
                        st["bg"] = HIGHLIGHT[hl.get(q("val"))]
                    elif shd is not None and re.fullmatch(r"[0-9A-Fa-f]{6}", shd.get(q("fill"), "")):
                        st["bg"] = "#" + shd.get(q("fill")).lower()
                    f = rpr.find(q("rFonts"))
                    if f is not None and f.get(q("ascii")):
                        st["font"] = f.get(q("ascii"))
                for child in r:
                    if child.tag == q("t"):
                        b["runs"].append(dict(st, text=child.text or ""))
                    elif child.tag == q("tab"):
                        b["runs"].append(dict(st, text="\t"))
                    elif child.tag in (q("br"), q("cr")):
                        b["runs"].append(dict(st, text="\n"))
                    elif child.tag == q("drawing"):
                        blip = child.find(".//{%s}blip" % A_NS)
                        ext = child.find(".//{%s}extent" % WP_NS)
                        target = rels.get(blip.get("{%s}embed" % R_NS)) if blip is not None else None
                        if target:
                            zp = os.path.normpath("word/" + target).replace("\\", "/")
                            if zp in names:
                                data = z.read(zp)
                                ext_name = zp.rsplit(".", 1)[-1].lower()
                                if ext_name in ("png", "jpeg", "jpg", "gif"):
                                    img = stash_image(data, ext_name)
                                    w = int(ext.get("cx")) // EMU if ext is not None else 300
                                    h = int(ext.get("cy")) // EMU if ext is not None else 200
                                    b["runs"].append({"img": img, "w": w, "h": h})
            blocks.append(b)
    return blocks or [new_block()]


# ─────────────────────────────────────────────── ODT
NS = {
    "office": "urn:oasis:names:tc:opendocument:xmlns:office:1.0",
    "style": "urn:oasis:names:tc:opendocument:xmlns:style:1.0",
    "text": "urn:oasis:names:tc:opendocument:xmlns:text:1.0",
    "fo": "urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0",
    "draw": "urn:oasis:names:tc:opendocument:xmlns:drawing:1.0",
    "xlink": "http://www.w3.org/1999/xlink",
    "svg": "urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0",
    "table": "urn:oasis:names:tc:opendocument:xmlns:table:1.0",
}


def model_to_odt(blocks, dest):
    tstyles, pstyles, auto, media, body = {}, {}, [], [], []

    def tstyle(r):
        k = run_style_key(r)
        if k not in tstyles:
            n = "T%d" % (len(tstyles) + 1)
            tstyles[k] = n
            props = []
            if r.get("b"):
                props.append('fo:font-weight="bold"')
            if r.get("i"):
                props.append('fo:font-style="italic"')
            if r.get("u"):
                props.append('style:text-underline-style="solid" style:text-underline-width="auto" style:text-underline-color="font-color"')
            if r.get("s"):
                props.append('style:text-line-through-style="solid"')
            if r.get("size"):
                props.append('fo:font-size="%gpt"' % r["size"])
            if r.get("font"):
                props.append('style:font-name="%s" fo:font-family="%s"' % (x(r["font"]), x(r["font"])))
            if r.get("color"):
                props.append('fo:color="%s"' % r["color"])
            if r.get("bg"):
                props.append('fo:background-color="%s"' % r["bg"])
            auto.append('<style:style style:name="%s" style:family="text"><style:text-properties %s/></style:style>' % (n, " ".join(props)))
        return tstyles[k]

    def pstyle(b):
        k = (b["align"], b["spacing"], b.get("heading", 0))
        if k not in pstyles:
            n = "P%d" % (len(pstyles) + 1)
            pstyles[k] = n
            align = {"left": "start", "right": "end", "center": "center", "justify": "justify"}[b["align"]]
            tp = ""
            if b.get("heading"):
                tp = '<style:text-properties fo:font-weight="bold" fo:font-size="%dpt"/>' % {1: 18, 2: 15, 3: 13}.get(b["heading"], 12)
            auto.append('<style:style style:name="%s" style:family="paragraph"><style:paragraph-properties fo:text-align="%s" fo:line-height="%d%%"/>%s</style:style>' % (n, align, b["spacing"], tp))
        return pstyles[k]

    def inline(b):
        out = []
        for r in b["runs"]:
            if r.get("img"):
                kind = image_kind(r["img"])
                if not kind:
                    continue
                name = "Pictures/img%d.%s" % (len(media) + 1, "jpg" if kind == "jpeg" else kind)
                media.append((name, r["img"], "image/" + kind))
                out.append('<draw:frame draw:name="Image%d" text:anchor-type="as-char" svg:width="%.3fin" svg:height="%.3fin"><draw:image xlink:href="%s" xlink:type="simple" xlink:show="embed" xlink:actuate="onLoad"/></draw:frame>'
                           % (len(media), r["w"] / 96, r["h"] / 96, name))
                continue
            t = x(r["text"])
            t = t.replace("\t", "<text:tab/>").replace("\n", "<text:line-break/>")
            t = re.sub(r"  +", lambda m: ' <text:s text:c="%d"/>' % (len(m.group(0)) - 1), t)
            sn = tstyle(r) if run_style_key(r) != (False, False, False, False, None, None, None, None) else None
            out.append('<text:span text:style-name="%s">%s</text:span>' % (sn, t) if sn else t)
        return "".join(out)

    cur = None
    for b in blocks:
        if b["list"] != cur:
            if cur:
                body.append("</text:list>")
            if b["list"]:
                body.append('<text:list text:style-name="%s">' % ("LBullet" if b["list"] == "ul" else "LNumber"))
            cur = b["list"]
        ps = pstyle(b)
        if b["list"]:
            body.append('<text:list-item><text:p text:style-name="%s">%s</text:p></text:list-item>' % (ps, inline(b)))
        elif b.get("heading"):
            body.append('<text:h text:style-name="%s" text:outline-level="%d">%s</text:h>' % (ps, b["heading"], inline(b)))
        else:
            body.append('<text:p text:style-name="%s">%s</text:p>' % (ps, inline(b)))
    if cur:
        body.append("</text:list>")
    lists = ('<text:list-style style:name="LBullet"><text:list-level-style-bullet text:level="1" text:bullet-char="\u2022">'
             '<style:list-level-properties text:list-level-position-and-space-mode="label-alignment"><style:list-level-label-alignment text:label-followed-by="listtab" text:list-tab-stop-position="0.5in" fo:text-indent="-0.25in" fo:margin-left="0.5in"/></style:list-level-properties>'
             '</text:list-level-style-bullet></text:list-style>'
             '<text:list-style style:name="LNumber"><text:list-level-style-number text:level="1" style:num-suffix="." style:num-format="1">'
             '<style:list-level-properties text:list-level-position-and-space-mode="label-alignment"><style:list-level-label-alignment text:label-followed-by="listtab" text:list-tab-stop-position="0.5in" fo:text-indent="-0.25in" fo:margin-left="0.5in"/></style:list-level-properties>'
             '</text:list-level-style-number></text:list-style>')
    nsdecl = " ".join('xmlns:%s="%s"' % kv for kv in NS.items())
    content = ('<?xml version="1.0" encoding="UTF-8"?><office:document-content %s office:version="1.3">'
               '<office:automatic-styles>%s%s</office:automatic-styles><office:body><office:text>%s</office:text></office:body></office:document-content>'
               % (nsdecl, "".join(auto), lists, "".join(body)))
    manifest = ('<?xml version="1.0" encoding="UTF-8"?><manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.3">'
                '<manifest:file-entry manifest:full-path="/" manifest:media-type="application/vnd.oasis.opendocument.text" manifest:version="1.3"/>'
                '<manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/>'
                + "".join('<manifest:file-entry manifest:full-path="%s" manifest:media-type="%s"/>' % (n, t) for n, _, t in media)
                + '</manifest:manifest>')
    with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr(zipfile.ZipInfo("mimetype"), "application/vnd.oasis.opendocument.text", compress_type=zipfile.ZIP_STORED)
        z.writestr("content.xml", content)
        z.writestr("META-INF/manifest.xml", manifest)
        for name, path, _ in media:
            z.write(path, name)


def odt_to_model(path):
    def q(ns, t):
        return "{%s}%s" % (NS[ns], t)
    with zipfile.ZipFile(path) as z:
        names = set(z.namelist())
        root = safe_xml(z.read("content.xml"))
        style_roots = [root] + ([safe_xml(z.read("styles.xml"))] if "styles.xml" in names else [])
        tprops, pprops, lkind = {}, {}, {}
        for sr in style_roots:
            for st in sr.iter(q("style", "style")):
                name = st.get(q("style", "name"))
                tp = st.find(q("style", "text-properties"))
                pp = st.find(q("style", "paragraph-properties"))
                if tp is not None:
                    r = {}
                    if tp.get(q("fo", "font-weight")) == "bold":
                        r["b"] = True
                    if tp.get(q("fo", "font-style")) == "italic":
                        r["i"] = True
                    if tp.get(q("style", "text-underline-style"), "none") != "none":
                        r["u"] = True
                    if tp.get(q("style", "text-line-through-style"), "none") != "none":
                        r["s"] = True
                    fs = tp.get(q("fo", "font-size"), "")
                    if fs.endswith("pt"):
                        try:
                            r["size"] = float(fs[:-2])
                        except ValueError:
                            pass
                    fam = tp.get(q("fo", "font-family")) or tp.get(q("style", "font-name"))
                    if fam:
                        r["font"] = fam.strip("'")
                    if norm_color(tp.get(q("fo", "color"))):
                        r["color"] = norm_color(tp.get(q("fo", "color")))
                    if norm_color(tp.get(q("fo", "background-color"))):
                        r["bg"] = norm_color(tp.get(q("fo", "background-color")))
                    tprops[name] = r
                if pp is not None:
                    al = {"center": "center", "end": "right", "right": "right", "justify": "justify"}.get(pp.get(q("fo", "text-align"), ""), "left")
                    lh = pp.get(q("fo", "line-height"), "")
                    sp = 100
                    if lh.endswith("%"):
                        try:
                            sp = int(float(lh[:-1]))
                        except ValueError:
                            pass
                    pprops[name] = {"align": al, "spacing": sp}
            for ls in sr.iter(q("text", "list-style")):
                first = list(ls)[0] if len(ls) else None
                lkind[ls.get(q("style", "name"))] = "ol" if first is not None and first.tag == q("text", "list-level-style-number") else "ul"
        blocks = []

        def walk_inline(el, b, st):
            def fold(t):            # spaces and line breaks in the file itself count as one space
                return re.sub(r"[ \t\r\n]+", " ", t)
            if el.text:
                b["runs"].append(dict(st, text=fold(el.text)))
            for c in el:
                if c.tag == q("text", "span"):
                    walk_inline(c, b, dict(st, **tprops.get(c.get(q("text", "style-name")), {})))
                elif c.tag == q("text", "s"):
                    b["runs"].append(dict(st, text=" " * int(c.get(q("text", "c"), "1"))))
                elif c.tag == q("text", "tab"):
                    b["runs"].append(dict(st, text="\t"))
                elif c.tag == q("text", "line-break"):
                    b["runs"].append(dict(st, text="\n"))
                elif c.tag == q("draw", "frame"):
                    img = c.find(q("draw", "image"))
                    href = img.get(q("xlink", "href")) if img is not None else None
                    if href and href in names and href.rsplit(".", 1)[-1].lower() in ("png", "jpg", "jpeg", "gif"):
                        p = stash_image(z.read(href), href.rsplit(".", 1)[-1].lower())
                        def inch(v):
                            m = re.match(r"([\d.]+)(in|cm|mm|pt|px)?", v or "")
                            if not m:
                                return None
                            n = float(m.group(1))
                            return round(n * {"in": 96, "cm": 37.8, "mm": 3.78, "pt": 1.333, "px": 1}.get(m.group(2) or "px", 1))
                        size = image_size(p) or (300, 200)
                        b["runs"].append({"img": p, "w": inch(c.get(q("svg", "width"))) or size[0], "h": inch(c.get(q("svg", "height"))) or size[1]})
                elif c.tag == q("text", "a"):
                    walk_inline(c, b, st)
                if c.tail:
                    b["runs"].append(dict(st, text=fold(c.tail)))

        def para(el, lst):
            b = new_block(list=lst)
            sn = el.get(q("text", "style-name"))
            b.update(pprops.get(sn, {}))
            if el.tag == q("text", "h"):
                b["heading"] = int(el.get(q("text", "outline-level"), "1"))
            walk_inline(el, b, dict(tprops.get(sn, {})))
            blocks.append(b)

        def walk(el, lst=None):
            for c in el:
                if c.tag in (q("text", "p"), q("text", "h")):
                    para(c, lst)
                elif c.tag == q("text", "list"):
                    walk(c, lkind.get(c.get(q("text", "style-name")), lst or "ul"))
                elif c.tag in (q("text", "list-item"), q("text", "section"), q("table", "table"),
                               q("table", "table-row"), q("table", "table-cell"), q("text", "list-header")):
                    walk(c, lst)
        text = root.find(".//" + q("office", "text"))
        if text is not None:
            walk(text)
    return blocks or [new_block()]


# ─────────────────────────────────────────────── RTF
def rtf_escape(s):
    out = []
    for ch in s:
        o = ord(ch)
        if ch in "\\{}":
            out.append("\\" + ch)
        elif ch == "\t":
            out.append("\\tab ")
        elif ch == "\n":
            out.append("\\line ")
        elif o < 128:
            out.append(ch)
        else:
            for u in ch.encode("utf-16-le"):
                pass
            units = struct.unpack("<%dh" % (len(ch.encode("utf-16-le")) // 2), ch.encode("utf-16-le"))
            out.extend("\\u%d?" % u for u in units)
    return "".join(out)


def model_to_rtf(blocks, dest):
    fonts = ["Calibri"]
    colors = []
    for b in blocks:
        for r in b["runs"]:
            if r.get("font") and r["font"] not in fonts:
                fonts.append(r["font"])
            for c in (r.get("color"), r.get("bg")):
                if c and c not in colors:
                    colors.append(c)
    out = ["{\\rtf1\\ansi\\ansicpg1252\\deff0\\uc1{\\fonttbl"]
    out += ["{\\f%d\\fnil %s;}" % (i, rtf_escape(f)) for i, f in enumerate(fonts)]
    out.append("}{\\colortbl ;")
    out += ["\\red%d\\green%d\\blue%d;" % tuple(int(c[i:i + 2], 16) for i in (1, 3, 5)) for c in colors]
    out.append("}\\viewkind4\\fs22\n")
    n = 0
    for b in blocks:
        n = n + 1 if b["list"] == "ol" else 0
        head = {1: 18, 2: 15, 3: 13}.get(b.get("heading"))
        out.append("\\pard%s%s" % ({"center": "\\qc", "right": "\\qr", "justify": "\\qj"}.get(b["align"], "\\ql"),
                                   "\\sl%d\\slmult1" % round(240 * b["spacing"] / 100) if b["spacing"] != 100 else ""))
        if b["list"]:
            out.append("\\fi-360\\li720 %s\\tab " % ("\\bullet" if b["list"] == "ul" else "%d." % n))
        else:
            out.append(" ")
        for r in b["runs"]:
            if r.get("img"):
                kind = image_kind(r["img"])
                if kind in ("png", "jpeg"):
                    with open(r["img"], "rb") as f:
                        data = f.read()
                    size = image_size(r["img"]) or (r["w"], r["h"])
                    out.append("{\\pict\\%sblip\\picw%d\\pich%d\\picwgoal%d\\pichgoal%d\n%s}" % (
                        "png" if kind == "png" else "jpeg", size[0], size[1], r["w"] * 15, r["h"] * 15, data.hex()))
                continue
            fmt = ""
            if r.get("b"):
                fmt += "\\b"
            if r.get("i"):
                fmt += "\\i"
            if r.get("u"):
                fmt += "\\ul"
            if r.get("s"):
                fmt += "\\strike"
            if r.get("size") or head:
                fmt += "\\fs%d" % round((r.get("size") or head) * 2)
            if r.get("font"):
                fmt += "\\f%d" % fonts.index(r["font"])
            if r.get("color"):
                fmt += "\\cf%d" % (colors.index(r["color"]) + 1)
            if r.get("bg"):
                fmt += "\\highlight%d\\cb%d" % ((colors.index(r["bg"]) + 1,) * 2)
            out.append("{%s %s}" % (fmt, rtf_escape(r["text"])) if fmt else rtf_escape(r["text"]))
        out.append("\\par\n")
    out.append("}")
    with open(dest, "w", encoding="ascii", errors="replace") as f:
        f.write("".join(out))


def rtf_to_model(src):
    """A careful subset: paragraphs, alignment, line spacing, bold/italic/underline/
    strike, size, font, colour, highlight, unicode, PNG/JPEG pictures. Unknown
    destinations (headers, footers, stylesheets, fields' instructions) are skipped."""
    tokens = re.finditer(r"\\([a-zA-Z]+)(-?\d+)? ?|\\'([0-9a-fA-F]{2})|\\(.)|([{}])|([^\\{}\r\n]+)|[\r\n]+", src)
    blocks = [new_block()]
    state = {"b": False, "i": False, "u": False, "s": False, "size": None, "font": None, "color": None, "bg": None,
             "skip": False, "uc": 1}
    stack = []
    fonts, colors = {}, []
    dest = None            # "fonttbl", "colortbl", "pict"
    font_num = None
    color = [0, 0, 0]
    color_set = False
    pict = {"kind": None, "hex": [], "w": 0, "h": 0}
    skip_chars = 0
    para = {"align": "left", "spacing": 100, "list": None}
    listtext = []

    def add_text(t):
        if state["skip"] or dest:
            return
        r = {k: state[k] for k in ("b", "i", "u", "s", "size", "font", "color", "bg")}
        r["text"] = t
        blocks[-1]["runs"].append(r)

    for m in tokens:
        word, num, hexch, sym, brace, text = m.groups()
        if skip_chars and (text or hexch or word):
            if text:
                text = text[skip_chars:] if len(text) >= skip_chars else ""
                skip_chars = 0
                if not text:
                    continue
            else:
                skip_chars -= 1
                continue
        if brace == "{":
            stack.append((dict(state), dest))
            continue
        if brace == "}":
            if dest == "pict" and pict["kind"] and (not stack or stack[-1][1] != "pict"):
                try:
                    data = bytes.fromhex("".join(pict["hex"]))
                    p = stash_image(data, "png" if pict["kind"] == "png" else "jpg")
                    size = image_size(p) or (300, 200)
                    w = pict["w"] // 15 if pict["w"] else size[0]
                    h = pict["h"] // 15 if pict["h"] else size[1]
                    blocks[-1]["runs"].append({"img": p, "w": w, "h": h})
                except ValueError:
                    pass
                pict = {"kind": None, "hex": [], "w": 0, "h": 0}
            if dest == "listtext" and (not stack or stack[-1][1] != "listtext"):
                mark = "".join(listtext).strip()
                if mark:
                    para["list"] = "ol" if re.match(r"^[\dA-Za-z]+[.)]$", mark) else "ul"
            if dest == "fonttbl" and not state["skip"] and font_num is not None and stack and stack[-1][1] == "fonttbl":
                font_num = None
            if stack:
                prev_state, prev_dest = stack.pop()
                state.update(prev_state)
                dest = prev_dest
            continue
        if sym is not None:
            if sym == "*":
                state["skip"] = True
            elif sym in "\\{}":
                add_text(sym)
            elif sym == "~":
                add_text("\u00a0")
            elif sym == "-":
                pass
            continue
        if hexch:
            if dest == "listtext":
                listtext.append(bytes.fromhex(hexch).decode("cp1252", "replace"))
                continue
            if dest == "fonttbl" or state["skip"]:
                continue
            add_text(bytes.fromhex(hexch).decode("cp1252", "replace"))
            continue
        if text is not None:
            if dest in ("fonttbl", "pict") and state["skip"]:      # Word's {\*\panose …} and {\*\picprop …}
                continue
            if dest == "fonttbl":
                if font_num is not None:
                    name = text.strip().rstrip(";").strip()
                    if name:
                        fonts[font_num] = fonts.get(font_num, "") + name
                continue
            if dest == "colortbl":
                for _ in range(text.count(";")):
                    colors.append("#%02x%02x%02x" % tuple(color) if color_set else None)
                    color, color_set = [0, 0, 0], False
                continue
            if dest == "pict":
                pict["hex"].append(re.sub(r"[^0-9a-fA-F]", "", text))
                continue
            if dest == "listtext":
                listtext.append(text)
                continue
            add_text(text)
            continue
        if word is None:
            continue
        n = int(num) if num is not None else None
        if word in ("fonttbl", "colortbl"):
            dest = word
            continue
        if word in ("listtext", "pntext"):      # the bullet or number Word/LibreOffice show
            dest = "listtext"
            listtext = []
            continue
        if word == "pict":
            dest = "pict"
            state["skip"] = False
            continue
        if dest == "pict":
            if word in ("pngblip", "jpegblip"):
                pict["kind"] = "png" if word == "pngblip" else "jpeg"
            elif word == "picwgoal":
                pict["w"] = n or 0
            elif word == "pichgoal":
                pict["h"] = n or 0
            continue
        if dest == "fonttbl":
            if word == "f":
                font_num = n
            continue
        if dest == "listtext":
            if word == "u" and n is not None:
                listtext.append(chr(n % 65536))
                skip_chars = state["uc"]
            elif word == "bullet":
                listtext.append("\u2022")
            continue
        if dest == "colortbl":
            if word in ("red", "green", "blue"):
                color[("red", "green", "blue").index(word)] = n or 0
                color_set = True
            continue
        if word in ("stylesheet", "info", "header", "footer", "headerl", "headerr", "footerl", "footerr",
                    "fldinst", "themedata", "colorschememapping", "latentstyles", "datastore", "listtable",
                    "listoverridetable", "rsidtbl", "generator", "xmlnstbl", "nonshppict"):
            state["skip"] = True
            continue
        if state["skip"]:
            continue
        if word == "par":
            nb = new_block(align=para["align"], spacing=para["spacing"], list=para["list"])
            blocks[-1].update({"align": para["align"], "spacing": para["spacing"], "list": para["list"]})
            blocks.append(nb)
        elif word == "cell":
            add_text("\t")
        elif word == "row":
            blocks.append(new_block())
        elif word == "pard":
            para = {"align": "left", "spacing": 100, "list": None}
        elif word in ("ql", "qc", "qr", "qj"):
            para["align"] = {"ql": "left", "qc": "center", "qr": "right", "qj": "justify"}[word]
        elif word == "sl" and n:
            para["spacing"] = max(50, min(400, round(abs(n) * 100 / 240)))
        elif word == "ls" and not para["list"]:
            para["list"] = "ul"
        elif word in ("pnlvlblt",):
            para["list"] = "ul"
        elif word in ("pnlvlbody", "pndec"):
            para["list"] = "ol"
        elif word == "line":
            add_text("\n")
        elif word == "tab":
            add_text("\t")
        elif word == "bullet":
            add_text("\u2022")
        elif word in ("emdash", "endash"):
            add_text("\u2014" if word == "emdash" else "\u2013")
        elif word in ("lquote", "rquote", "ldblquote", "rdblquote"):
            add_text({"lquote": "\u2018", "rquote": "\u2019", "ldblquote": "\u201c", "rdblquote": "\u201d"}[word])
        elif word == "u" and n is not None:
            add_text(chr(n + 65536 if n < 0 else n) if 0 <= (n + 65536 if n < 0 else n) < 0x110000 else "")
            skip_chars = state["uc"]
        elif word == "uc":
            state["uc"] = n if n is not None else 1
        elif word == "b":
            state["b"] = n != 0
        elif word == "i":
            state["i"] = n != 0
        elif word == "ul":
            state["u"] = n != 0
        elif word == "ulnone":
            state["u"] = False
        elif word == "strike":
            state["s"] = n != 0
        elif word == "fs" and n:
            state["size"] = n / 2
        elif word == "f" and n is not None:
            state["font"] = fonts.get(n)
        elif word == "cf" and n is not None:
            state["color"] = colors[n] if 0 <= n < len(colors) else None
        elif word in ("highlight", "cb", "chcbpat") and n is not None:
            state["bg"] = colors[n] if 0 < n < len(colors) else None
        elif word == "plain":
            state.update({"b": False, "i": False, "u": False, "s": False, "size": None, "font": None, "color": None, "bg": None})
    blocks[-1].update({"align": para["align"], "spacing": para["spacing"], "list": para["list"]})
    # merge the list bullets the writer adds ("\u2022" or "1." then a tab) back into list items
    for b in blocks:
        b["runs"] = [r for r in b["runs"] if r.get("img") or r.get("text")]
        head = "".join(r.get("text", "") for r in b["runs"][:3])
        m = re.match(r"(\u2022|\d+\.)\t", head)
        if m and not b["list"]:
            b["list"] = "ul" if m.group(1) == "\u2022" else "ol"
        if m:
            cut = m.end()
            while cut and b["runs"]:
                t = b["runs"][0].get("text", "")
                if len(t) <= cut:
                    cut -= len(t)
                    b["runs"].pop(0)
                else:
                    b["runs"][0] = dict(b["runs"][0], text=t[cut:])
                    cut = 0
    if len(blocks) > 1 and not blocks[-1]["runs"]:
        blocks.pop()
    for b in blocks:   # join neighbouring runs, then \u surrogate pairs (emoji) into one character
        joined = []
        for r in b["runs"]:
            if joined and not r.get("img") and not joined[-1].get("img") and run_style_key(r) == run_style_key(joined[-1]):
                joined[-1] = dict(joined[-1], text=joined[-1]["text"] + r["text"])
            else:
                joined.append(r)
        for r in joined:
            if not r.get("img"):
                r["text"] = r["text"].encode("utf-16-le", "surrogatepass").decode("utf-16-le", "replace")
        b["runs"] = joined
    return blocks


# ─────────────────────────────────────────────── commands
def ext_of(path):
    return os.path.splitext(path)[1].lower().lstrip(".")


def is_text(raw):
    return raw[:2] in (b"\xff\xfe", b"\xfe\xff") or b"\0" not in raw[:8192]


def forget_old_images(days=30):
    """Pictures taken out of opened documents pile up: drop the ones from long ago."""
    try:
        for n in os.listdir(IMG_CACHE):
            p = os.path.join(IMG_CACHE, n)
            if time.time() - os.path.getmtime(p) > days * 86400:
                os.unlink(p)
    except OSError:
        pass


def load(path):
    if not os.path.isfile(path):
        return {"ok": False, "message": "That file isn't there any more."}
    if os.path.getsize(path) > MAX_FILE:
        return {"ok": False, "message": "That file is too big to open here."}
    e = ext_of(path)
    forget_old_images()
    try:
        if e == "docx":
            blocks = docx_to_model(path)
        elif e == "odt":
            blocks = odt_to_model(path)
        elif e == "rtf":
            with open(path, "rb") as f:
                blocks = rtf_to_model(f.read().decode("latin-1"))
        elif e in ("html", "htm"):
            with open(path, encoding="utf-8", errors="replace") as f:
                blocks = html_to_model(f.read())
        else:
            with open(path, "rb") as f:
                raw = f.read()
            if not is_text(raw):
                return {"ok": False, "message": "Vertex Write can't open this kind of file."}
            try:
                text = raw.decode("utf-16" if raw[:2] in (b"\xff\xfe", b"\xfe\xff") else "utf-8-sig")
            except UnicodeDecodeError:
                text = raw.decode("cp1252", "replace")
            blocks = txt_to_model(text)
            e = "txt"
    except OSError as err:
        return {"ok": False, "message": "Couldn't open that file: %s." % (err.strerror or "the disk said no")}
    except Exception:       # a damaged file can trip any of the readers
        return {"ok": False, "message": "This file looks damaged, so Vertex Write can't open it."}
    add_recent(path)
    return {"ok": True, "html": model_to_html(blocks), "format": e}


def read_html(html_file):
    if html_file == "-":
        return sys.stdin.read()
    with open(html_file, encoding="utf-8") as f:
        return f.read()


def free_name(path):
    """path, or "path (2)" and so on when that name is taken."""
    stem, ext = os.path.splitext(path)
    n = 2
    while os.path.lexists(path):
        path = "%s (%d)%s" % (stem, n, ext)
        n += 1
    return path


def save(html_file, dest):
    blocks = html_to_model(read_html(html_file))
    e = ext_of(dest)
    if e not in FORMATS:
        raw = b"\0"
        if os.path.isfile(dest):
            with open(dest, "rb") as f:
                raw = f.read(8192)
        if is_text(raw):            # notes.md, settings.ini…: opened as plain text, saved as plain text
            e = "txt"
        else:
            # the save window only asked about the name without .docx
            dest = free_name(dest + ".docx")
            e = "docx"
    real = os.path.realpath(dest)       # through a link, to the file it points at
    folder = os.path.dirname(real)
    if not os.path.isdir(folder):
        return {"ok": False, "message": "That folder isn't there any more."}
    if os.path.exists(real) and not os.access(real, os.W_OK):
        return {"ok": False, "message": "That file is read-only. Use Save as to keep a copy."}
    tmp = os.path.join(folder, ".%s.vertex-write.tmp" % os.path.basename(dest))
    try:
        if e == "docx":
            model_to_docx(blocks, tmp)
        elif e == "odt":
            model_to_odt(blocks, tmp)
        elif e == "rtf":
            model_to_rtf(blocks, tmp)
        elif e in ("html", "htm"):
            with open(tmp, "w", encoding="utf-8") as f:
                f.write(model_to_html(blocks))
        else:
            with open(tmp, "w", encoding="utf-8") as f:
                f.write(model_to_txt(blocks))
        if os.path.exists(real):
            shutil.copymode(real, tmp)
        os.replace(tmp, real)
    except Exception as err:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        return {"ok": False, "message": "Couldn't save: %s." % (getattr(err, "strerror", None) or "something in the document got in the way")}
    add_recent(dest)
    return {"ok": True, "path": dest, "format": e}


def printers():
    try:
        out = subprocess.run(["lpstat", "-e"], capture_output=True, text=True, timeout=5).stdout.split()
        dflt = subprocess.run(["lpstat", "-d"], capture_output=True, text=True, timeout=5).stdout
    except (OSError, subprocess.TimeoutExpired):
        return []
    m = re.search(r":\s*(\S+)", dflt)
    return [{"name": p, "default": bool(m and m.group(1) == p)} for p in out]


def print_doc(html_file, printer, copies):
    """Print through CUPS. A PDF (laid out with WeasyPrint) when it's installed,
    otherwise plain text so something always comes out."""
    try:
        copies = max(1, min(99, int(copies)))
    except ValueError:
        copies = 1
    if printer not in [p["name"] for p in printers()]:
        return {"ok": False, "message": "That printer isn't set up. Add one in Settings > Advanced > Printers."}
    blocks = html_to_model(read_html(html_file))
    os.makedirs(DATA, exist_ok=True)
    job = None
    try:
        from weasyprint import HTML  # noqa: optional
        job = os.path.join(DATA, "print.pdf")
        HTML(string=model_to_html(blocks), base_url="/").write_pdf(job)
    except Exception:
        job = os.path.join(DATA, "print.txt")
        with open(job, "w", encoding="utf-8") as f:
            f.write(model_to_txt(blocks))
    p = subprocess.run(["lp", "-d", printer, "-n", str(copies), "-t", "Vertex Write", job],
                       capture_output=True, text=True, timeout=30)
    if p.returncode != 0:
        return {"ok": False, "message": "The printer didn't take it. Check it's on and try again."}
    return {"ok": True, "message": "Sent to %s." % printer}


def recent_list():
    try:
        with open(RECENT, encoding="utf-8") as f:
            items = json.load(f)
    except (OSError, ValueError):
        items = []
    return [p for p in items if isinstance(p, str) and os.path.isfile(p)][:10]


def add_recent(path):
    path = os.path.abspath(path)
    items = [p for p in recent_list() if p != path]
    items.insert(0, path)
    try:
        os.makedirs(DATA, exist_ok=True)
        tmp = RECENT + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(items[:10], f)
        os.replace(tmp, RECENT)
    except OSError:
        pass


def window_open(pid):
    try:
        with open("/proc/%d/cmdline" % pid, "rb") as f:
            return b"facet-write" in f.read()
    except OSError:
        return False


def autosave(action, path=""):
    """Each open window (our parent process) keeps its own copy, so one window can't
    overwrite or clear another's unsaved work."""
    os.makedirs(DATA, exist_ok=True)
    me = os.getppid()
    body, meta = os.path.join(DATA, "autosave-%d.html" % me), os.path.join(DATA, "autosave-%d.json" % me)
    if action == "clear" and path:
        if not re.fullmatch(r"autosave(-\d+)?\.html", os.path.basename(path)):
            return {"ok": False}
        body = os.path.join(DATA, os.path.basename(path))
        meta = body[:-5] + ".json"
    if action == "save":
        data = sys.stdin.read()
        for p, content in ((body, data), (meta, json.dumps({"path": path, "time": int(time.time())}))):
            with open(p + ".tmp", "w", encoding="utf-8") as f:
                f.write(content)
            os.replace(p + ".tmp", p)
        return {"ok": True}
    if action == "clear":
        for p in (body, meta):
            try:
                os.unlink(p)
            except OSError:
                pass
        return {"ok": True}
    left = []
    for n in os.listdir(DATA):
        m = re.fullmatch(r"autosave(?:-(\d+))?\.json", n)
        body = os.path.join(DATA, n[:-5] + ".html")
        if not m or not os.path.isfile(body) or (m.group(1) and int(m.group(1)) != me and window_open(int(m.group(1)))):
            continue
        try:
            with open(os.path.join(DATA, n), encoding="utf-8") as f:
                info = json.load(f)
            left.append({"exists": True, "path": info.get("path", ""), "time": info.get("time", 0), "file": body})
        except (OSError, ValueError, AttributeError):
            continue
    return max(left, key=lambda r: r["time"]) if left else {"exists": False}


def main(argv):
    cmd = argv[1] if len(argv) > 1 else ""
    if cmd == "load" and len(argv) == 3:
        res = load(argv[2])
    elif cmd == "save" and len(argv) == 4:
        res = save(argv[2], argv[3])
    elif cmd == "printers":
        res = printers()
    elif cmd == "print" and len(argv) == 5:
        res = print_doc(argv[2], argv[3], argv[4])
    elif cmd == "autosave" and len(argv) >= 3 and argv[2] in ("save", "check", "clear"):
        res = autosave(argv[2], argv[3] if len(argv) > 3 else "")
    elif cmd == "recent":
        if len(argv) == 4 and argv[2] == "add":
            add_recent(argv[3])
        res = recent_list()
    else:
        print(__doc__, file=sys.stderr)
        return 2
    print(json.dumps(res))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
