"""Vertex OS folder icons (1.6.0): flat faceted planes in the logo colours.

The back plane's tab is cut at the chevron's angle; the front flap is split into
three facets along a V (the Vertex mark), with a small white line symbol for
special folders. Usage: python3 tools/make_folders.py system_files
"""
import os, sys

root = sys.argv[1] if len(sys.argv) > 1 else "system_files"
out = f"{root}/usr/share/icons/Facet/scalable/places"

# White line symbol per folder (kept from 1.3.4, so each folder stays recognisable).
GLYPHS = {
 "folder": "",
 "inode-directory": "",
 "folder-open": "",
 "folder-cloud": "<path d=\"M25 43h15a5 5 0 0 0 0-10 7 7 0 0 0-13-1 5.5 5.5 0 0 0-2 11z\"/>",
 "folder-desktop": "<path d=\"M21 28h22v14H21z\"/><path d=\"M28 46h8\"/>",
 "folder-documents": "<path d=\"M25 27h10l5 5v14H25z\"/><path d=\"M29 36h7M29 40h7\"/>",
 "folder-download": "<path d=\"M32 27v15M26 37l6 6 6-6M24 46h16\"/>",
 "folder-games": "<path d=\"M23 33h18l2 9-5 2-3-4h-6l-3 4-5-2z\"/><path d=\"M28 35v4M26 37h4\"/>",
 "folder-home": "<path d=\"M22 37l10-9 10 9M25 35v10h14V35\"/>",
 "folder-images": "<path d=\"M22 42l7-7 5 5 4-4 8 8\" /><circle cx=\"40\" cy=\"31\" r=\"1.6\" fill=\"#fff\" stroke=\"none\"/>",
 "folder-music": "<path d=\"M28 44V30l12-3v14\"/><path d=\"M24 41h4v4h-4zM36 38h4v4h-4z\"/>",
 "folder-network": "<circle cx=\"32\" cy=\"36\" r=\"8\"/><path d=\"M24 36h16M32 28c-3 3-3 13 0 16M32 28c3 3 3 13 0 16\"/>",
 "folder-pictures": "<path d=\"M22 42l7-7 5 5 4-4 8 8\" /><circle cx=\"40\" cy=\"31\" r=\"1.6\" fill=\"#fff\" stroke=\"none\"/>",
 "folder-publicshare": "<circle cx=\"32\" cy=\"36\" r=\"8\"/><path d=\"M24 36h16M32 28c-3 3-3 13 0 16M32 28c3 3 3 13 0 16\"/>",
 "folder-sound": "<path d=\"M28 44V30l12-3v14\"/><path d=\"M24 41h4v4h-4zM36 38h4v4h-4z\"/>",
 "folder-templates": "<path d=\"M24 28h16v16H24z\"/><path d=\"M24 34h16M30 34v10\"/>",
 "folder-videos": "<path d=\"M22 30h14v14H22z\"/><path d=\"M36 35l6-3v10l-6-3\"/>",
 "user-desktop": "<path d=\"M21 28h22v14H21z\"/><path d=\"M28 46h8\"/>",
 "user-home": "<path d=\"M22 37l10-9 10 9M25 35v10h14V35\"/>"
}

HEAD = '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">'
# back plane: tab rising to the left, cut down at the chevron angle
BACK = '<path d="M5 11h17l7 8h30v9H5z" fill="#a48dfb"/><path d="M5 11h17l7 8H5z" fill="#8fb0ff" fill-opacity="0.55"/>'
# front flap, three facets meeting in a V
FRONT = ('<path d="M5 24h54L32 45z" fill="#6d95ff"/>'
         '<path d="M5 24l27 21v10H5z" fill="#5b8cff"/>'
         '<path d="M59 24L32 45v10h27z" fill="#8b5cf6"/>'
         '<path d="M5 24h54v1.6H5z" fill="#ffffff" fill-opacity="0.35"/>')
# open folder: the flap tilts forward
FRONT_OPEN = ('<path d="M9 27h54L34 47z" fill="#6d95ff"/>'
              '<path d="M9 27l25 20-3 8H1z" fill="#5b8cff"/>'
              '<path d="M63 27L34 47l-3 8h26z" fill="#8b5cf6"/>'
              '<path d="M9 27h54l-.4 1.6H8.4z" fill="#ffffff" fill-opacity="0.35"/>')
GSTYLE = '<g fill="none" stroke="#ffffff" stroke-width="2.4" stroke-linejoin="miter" stroke-linecap="square" transform="translate(0 2)">'


def icon(name):
    front = FRONT_OPEN if name == "folder-open" else FRONT
    g = GLYPHS.get(name, "")
    body = HEAD + BACK + front + (GSTYLE + g + "</g>" if g else "") + "</svg>\n"
    return body


if __name__ == "__main__":
    os.makedirs(out, exist_ok=True)
    for n in GLYPHS:
        with open(f"{out}/{n}.svg", "w") as f:
            f.write(icon(n))
    print("folders ok:", len(GLYPHS))
