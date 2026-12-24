#!/usr/bin/env python3
"""1.6.5: app, file-type, device and category icons in the 1.3.4 crystal look.

Same recipe as the 1.3.4 folder icons: deep-navy body, blue-to-violet edge,
a lit bevel along the top, a violet facet in the lower-right corner and a
white line glyph. Folders/places are NOT touched here (1.6.0 owns them).

Run:  python3 tools/make_icons.py [OUT]   (rewrites the four directories below)
"""
import os
import shutil

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                    "system_files", "usr", "share", "icons", "Facet", "scalable")

# 4.0: the same crystal, cut properly: the edge is now eight bevelled facets that
# catch the light from the top left (like the 1.6.0 folders' planes), the body has
# more depth, and the white glyph sits on a soft shadow. Each family of apps leans
# its edge a little within Vertex's blue-to-violet range, so they're easier to tell
# apart at taskbar size.
FAMILIES = {
    "vertex": ("#5b8cff", "#8b5cf6"),     # system, settings, text
    "files":  ("#6fa0ff", "#5b6cf6"),     # files, drives, archives
    "net":    ("#38c6e6", "#5b7cff"),     # web, mail, phone, weather, security
    "media":  ("#8b6cff", "#d071f2"),     # music, video, pictures, colour
    "games":  ("#7a6bff", "#a855f7"),
}
FAMILY_OF = {
    "system-file-manager": "files", "utilities-file-archiver": "files", "partitionmanager": "files", "document-viewer": "files",
    "system-search": "files", "printer-app": "files", "system-software-install": "net", "system-software-update": "net",
    "internet-mail": "net", "internet-web-browser": "net", "vertex-browser": "net", "kdeconnect": "net", "weather-app": "net",
    "security-high": "net", "image-viewer": "media", "multimedia-video-player": "media", "multimedia-audio-player": "media",
    "facet-bandbox": "media", "media-record": "media", "preferences-desktop-theme": "media", "accessories-screenshot": "media",
    "applications-games-app": "games",
    "applications-games": "games", "applications-internet": "net", "applications-multimedia": "media", "applications-graphics": "media",
}


def defs(fam="vertex"):
    a, b = FAMILIES[fam]
    return ('<defs>'
            '<linearGradient id="b" x1="0" y1="0" x2="0.35" y2="1"><stop offset="0" stop-color="#2f4179"/>'
            '<stop offset="0.45" stop-color="#22305a"/><stop offset="1" stop-color="#10172e"/></linearGradient>'
            f'<linearGradient id="e" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{a}"/>'
            f'<stop offset="1" stop-color="{b}"/></linearGradient></defs>')


GLYPH = ('<g fill="none" stroke="#050a1c" stroke-opacity="0.45" stroke-width="2.6" stroke-linejoin="miter" stroke-linecap="square" transform="translate(0 1.5)">{0}</g>'
         '<g fill="none" stroke="#ffffff" stroke-width="2.6" stroke-linejoin="miter" stroke-linecap="square">{1}</g>')
W = '#ffffff'


def glyph(g):
    """The white glyph over its own soft shadow."""
    if not g:
        return ""
    shadow = g.replace('fill="#ffffff"', 'fill="#050a1c" fill-opacity="0.45"').replace('fill="#fff"', 'fill="#050a1c" fill-opacity="0.45"')
    return GLYPH.format(shadow, g)


# the tile's outline and its flat top ("table"), clockwise from the top left
OUT = [(15, 6), (49, 6), (58, 15), (58, 49), (49, 58), (15, 58), (6, 49), (6, 15)]
TABLE = [(17, 11), (47, 11), (53, 17), (53, 47), (47, 53), (17, 53), (11, 47), (11, 17)]
# light on each edge facet, from the top going round: + is white, - is black
LIGHT = [0.42, 0.20, -0.10, -0.30, -0.42, -0.22, 0.06, 0.58]


def poly(pts):
    return "M" + "L".join("%g %g" % p for p in pts) + "z"


# --- frames ---------------------------------------------------------------
def tile(g):
    """Apps and categories: a cut-corner crystal tile."""
    s = f'<path d="{poly(OUT)}" fill="url(#e)"/>'
    for i, light in enumerate(LIGHT):
        j = (i + 1) % 8
        s += (f'<path d="{poly([OUT[i], OUT[j], TABLE[j], TABLE[i]])}" fill="{"#ffffff" if light > 0 else "#060a1a"}" '
              f'fill-opacity="{abs(light):g}"/>')
    s += (f'<path d="{poly(TABLE)}" fill="url(#b)"/>'
          # light across the table, and the violet facet in the lower-right corner
          '<path d="M17 11h30l-36 36V17z" fill="#ffffff" fill-opacity="0.06"/>'
          '<path d="M17 11h30l6 6l-5 3H16l-5-3z" fill="#ffffff" fill-opacity="0.10"/>'
          '<path d="M36 53l17-17v11l-6 6z" fill="#8b5cf6" fill-opacity="0.38"/>'
          '<path d="M44 53l9-9v3l-6 6z" fill="#ffffff" fill-opacity="0.10"/>')
    return s + glyph(g)


def page(g, band=None):
    """File types: a sheet with the corner cut off as a facet."""
    s = ('<path d="M14 5h26l12 12v42H14z" fill="url(#b)" stroke="url(#e)" stroke-width="2.4"/>'
         '<path d="M15.2 6.2h24L15.2 38z" fill="#ffffff" fill-opacity="0.07"/>'
         '<path d="M40 5v12h12z" fill="url(#e)"/>'
         '<path d="M40 5v12l6-6z" fill="#ffffff" fill-opacity="0.35"/>'
         '<path d="M15 6h25l-4 4H15z" fill="#ffffff" fill-opacity="0.14"/>'
         '<path d="M34 58l17-17v17z" fill="#8b5cf6" fill-opacity="0.38"/>')
    if band:
        s += (f'<path d="M14 49h38v10H14z" fill="{band}"/><path d="M14 49h38v2H14z" fill="#ffffff" fill-opacity="0.35"/>'
              '<path d="M38 59l14-10v10z" fill="#060a1a" fill-opacity="0.22"/>')
    return s + glyph(g)

# --- 5.0 Halo: the same symbols as bare lines ------------------------------
# No tile: the glyph itself, bigger, in thin white lines with a cool light from the
# top left. The shell uses these (Icon.qml); KDE and other apps keep the crystal ones.
HALO_DEFS = ('<defs><linearGradient id="l" gradientUnits="userSpaceOnUse" x1="8" y1="6" x2="56" y2="58">'
             '<stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="{0}"/></linearGradient></defs>')
HALO_END = {"vertex": "#c3cfff", "files": "#b9ccff", "net": "#bfe6fb", "media": "#dccbff", "games": "#d3c6ff"}


def halo(g, fam="vertex", scale=1.62, about=(32, 33)):
    """A glyph on its own, grown around its middle so it fills the icon."""
    width = 3.0 / scale
    g = g.replace('fill="#ffffff"', 'fill="url(#l)"').replace('fill="#fff"', 'fill="url(#l)"')
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">\n' + HALO_DEFS.format(HALO_END[fam])
            + f'<g fill="none" stroke="url(#l)" stroke-width="{width:.3g}" stroke-linejoin="miter" stroke-linecap="square" '
            f'transform="translate(32 32) scale({scale}) translate({-about[0]} {-about[1]})">{g}</g>\n</svg>\n')


HALO_FOLDER = '<path d="M7 14h17l6 7h27v31H7z"/>'
HALO_FOLDER_OPEN = '<path d="M7 52V14h17l6 7h23v8"/><path d="M7 52l8-23h46l-8 23z"/>'
HALO_PAGE = '<path d="M14 7h24l12 12v38H14z"/><path d="M38 7v12h12"/>'


def halo_on(shape, g, scale=0.8, about=(32, 33), to=(32, 38), fam="files"):
    """A line shape (folder, page) with a small symbol on it."""
    inner = ""
    if g:
        g = g.replace('fill="#ffffff"', 'fill="url(#l)"').replace('fill="#fff"', 'fill="url(#l)"')
        inner = f'<g stroke-width="{2.6 / scale:.3g}" transform="translate({to[0]} {to[1]}) scale({scale}) translate({-about[0]} {-about[1]})">{g}</g>'
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">\n' + HALO_DEFS.format(HALO_END[fam])
            + f'<g fill="none" stroke="url(#l)" stroke-width="3" stroke-linejoin="miter" stroke-linecap="square">{shape}{inner}</g>\n</svg>\n')


def body(shape, g=""):
    """Devices: the object itself in the crystal material."""
    return (shape.replace("BODY", 'fill="url(#b)" stroke="url(#e)" stroke-width="2.4"')
            .replace("BEVEL", 'fill="#ffffff" fill-opacity="0.20"')
            .replace("FACET", 'fill="#8b5cf6" fill-opacity="0.40"')
            + glyph(g))

# --- glyphs (64x64, centred in 16..48) ---------------------------------------
GEAR = ('<circle cx="32" cy="33" r="5"/><path d="M32 20v4M32 42v4M19 33h4M41 33h4'
        'M22.8 23.8l2.8 2.8M38.4 39.4l2.8 2.8M22.8 42.2l2.8-2.8M38.4 26.6l2.8-2.8"/>'
        '<circle cx="32" cy="33" r="9"/>')
GLOBE = '<circle cx="32" cy="33" r="12"/><path d="M20 33h24M32 21c-6 7-6 17 0 24M32 21c6 7 6 17 0 24"/>'
PLAY = f'<path d="M27 22l14 11-14 11z" fill="{W}" stroke="none"/>'
NOTE = f'<path d="M28 41V23l14-3v17"/><circle cx="25" cy="41" r="3.5" fill="{W}" stroke="none"/><circle cx="39" cy="37" r="3.5" fill="{W}" stroke="none"/>'
MOUNT = f'<path d="M19 43l9-10 6 6 4-4 7 8z" fill="{W}" stroke="none"/><circle cx="38" cy="25" r="2.6" fill="{W}" stroke="none"/>'
LINES = '<path d="M21 24h22M21 30h22M21 36h22M21 42h14"/>'
CODE = '<path d="M26 26l-7 7 7 7M38 26l7 7-7 7M34 23l-4 20"/>'
PAD = (f'<path d="M18 28h28l3 14-6 3-5-6H26l-5 6-6-3z"/><path d="M24 31v6M21 34h6"/>'
       f'<circle cx="38" cy="33" r="1.6" fill="{W}" stroke="none"/><circle cx="42" cy="36" r="1.6" fill="{W}" stroke="none"/>')
SHIELD = '<path d="M32 19l12 4v9c0 7-5 12-12 14-7-2-12-7-12-14v-9z"/><path d="M26 33l4 4 8-8"/>'
DISC = f'<circle cx="32" cy="33" r="12"/><circle cx="32" cy="33" r="3"/>'

# 2.1.0 BandBox: two beamed notes over a little keyboard
KEYS = ('<g stroke="none">'
        + "".join(f'<rect x="{15 + i * 8.75:.2f}" y="34" width="7.75" height="16" rx="0.8" fill="{W}"/>' for i in range(4))
        + "".join(f'<rect x="{15 + i * 8.75 - 2.6:.2f}" y="34" width="4.2" height="9.5" rx="0.6" fill="#0b1124"/>' for i in (1, 2, 3))
        + '</g>')
BANDBOX = (f'<g stroke="none" fill="{W}"><path d="M24 13l16-3v3.2l-16 3z"/><rect x="22.6" y="14.6" width="2.2" height="12"/>'
           '<rect x="38.6" y="11.6" width="2.2" height="12"/><ellipse cx="20.6" cy="27" rx="3.6" ry="2.7" transform="rotate(-18 20.6 27)"/>'
           '<ellipse cx="36.6" cy="24" rx="3.6" ry="2.7" transform="rotate(-18 36.6 24)"/></g>' + KEYS)
BBOX = (f'<g stroke="none" fill="{W}"><rect x="20" y="22" width="11" height="8" rx="1"/><rect x="33" y="22" width="11" height="8" rx="1" fill-opacity="0.55"/>'
        '<rect x="20" y="32" width="11" height="8" rx="1" fill-opacity="0.55"/><rect x="33" y="32" width="11" height="8" rx="1"/>'
        + "".join(f'<rect x="{20 + i * 6.25:.2f}" y="44" width="5.5" height="10" rx="0.6"/>' for i in range(4))
        + '</g><g stroke="none" fill="#0b1124">'
        + "".join(f'<rect x="{20 + i * 6.25 - 1.75:.2f}" y="44" width="3" height="6" rx="0.4"/>' for i in (1, 2, 3))
        + '</g>')

APPS = {
    "facet-bandbox": ('<g transform="translate(5.1 4.6) scale(0.84)">' + BANDBOX + '</g>', []),
    # name: (glyph, [aliases])
    "system-file-manager": ('<path d="M19 24h9l3 3h14v16H19z"/><path d="M19 31h26"/>',
                            ["org.kde.dolphin", "dolphin", "file-manager"]),
    "utilities-terminal": ('<path d="M20 26l7 7-7 7M31 41h13"/>',
                           ["org.kde.konsole", "konsole", "terminal", "org.gnome.Terminal", "org.gnome.Ptyxis", "ptyxis"]),
    "preferences-system": (GEAR, ["systemsettings", "org.kde.systemsettings", "preferences-desktop", "configure"]),
    "utilities-system-monitor": ('<path d="M17 34h7l3-9 5 15 4-11 3 5h8"/>',
                                 ["org.kde.plasma-systemmonitor", "org.kde.ksysguard", "ksysguard",
                                  "gnome-system-monitor", "org.gnome.SystemMonitor", "io.missioncenter.MissionCenter"]),
    "system-software-install": ('<path d="M21 27h22l-2 17H23z"/><path d="M27 27v-3a5 5 0 0 1 10 0v3"/>',
                                ["org.kde.discover", "plasmadiscover", "io.github.kolunmi.Bazaar", "bazaar",
                                 "software-store", "org.gnome.Software"]),
    "system-software-update": ('<path d="M32 19v17M25 30l7 7 7-7M20 40v5h24v-5"/>', ["update-manager", "software-update-available"]),
    "accessories-screenshot": (f'<path d="M20 27v-6h6M38 21h6v6M44 39v6h-6M26 45h-6v-6"/><circle cx="32" cy="33" r="3" fill="{W}" stroke="none"/>',
                               ["org.kde.spectacle", "spectacle", "applets-screenshooter", "screenshot"]),
    "accessories-calculator": ('<path d="M22 18h20v29H22z"/><path d="M26 24h12"/>'
                               f'<g fill="{W}" stroke="none"><rect x="25" y="30" width="4" height="4"/><rect x="30" y="30" width="4" height="4"/>'
                               '<rect x="35" y="30" width="4" height="4"/><rect x="25" y="36" width="4" height="4"/><rect x="30" y="36" width="4" height="4"/>'
                               '<rect x="35" y="36" width="4" height="9"/><rect x="25" y="41" width="9" height="4"/></g>',
                               ["org.kde.kcalc", "kcalc", "org.gnome.Calculator", "calc"]),
    "accessories-text-editor": ('<path d="M20 23h20M20 29h20M20 35h12"/><path d="M33 45l2-6 10-10 4 4-10 10z"/>',
                                ["org.kde.kate", "org.kde.kwrite", "kate", "kwrite", "text-editor", "org.gnome.TextEditor"]),
    "utilities-file-archiver": ('<path d="M18 20h28v6H18zM20 26h24v19H20z"/><path d="M28 32h8"/>',
                                ["org.kde.ark", "ark", "file-roller", "org.gnome.FileRoller"]),
    "document-viewer": ('<path d="M21 18h15l7 7v21H21z"/><path d="M26 29h12M26 34h12M26 39h8"/>',
                        ["org.kde.okular", "okular", "evince", "org.gnome.Evince", "org.gnome.Papers"]),
    "image-viewer": (MOUNT, ["org.kde.gwenview", "gwenview", "eog", "org.gnome.Loupe", "org.gnome.eog"]),
    "multimedia-video-player": (PLAY, ["org.kde.haruna", "haruna", "org.kde.dragonplayer", "dragonplayer",
                                       "video-player", "totem", "org.gnome.Totem", "org.gnome.Showtime"]),
    "multimedia-audio-player": (NOTE, ["org.kde.elisa", "elisa", "audio-player", "rhythmbox"]),
    "internet-mail": ('<path d="M17 23h30v21H17z"/><path d="M17 23l15 12 15-12"/>',
                      ["mail-client", "org.kde.kmail2", "kmail", "evolution", "org.gnome.Evolution", "thunderbird-mail"]),
    "internet-web-browser": (GLOBE, ["web-browser", "browser"]),
    # Vertex Browser: the globe's orbit with the Vertex chevron inside
    "vertex-browser": ('<circle cx="32" cy="33" r="13"/><path d="M24 27l8 13 8-13"/><path d="M28.5 27h7"/>', []),
    "help-about": (f'<circle cx="32" cy="22" r="2.2" fill="{W}" stroke="none"/><path d="M28 29h5v15M28 44h9"/>',
                   ["org.kde.kinfocenter", "kinfocenter", "hwinfo", "system-help"]),
    "help-browser": ('<path d="M25 25c0-4 3-6 7-6s7 2 7 6c0 5-7 5-7 11"/>'
                     f'<circle cx="32" cy="43" r="2.2" fill="{W}" stroke="none"/>',
                     ["org.kde.khelpcenter", "khelpcenter", "help-contents", "yelp", "org.gnome.Yelp"]),
    "partitionmanager": ('<circle cx="32" cy="33" r="12"/><path d="M32 33V21M32 33l10 7"/>',
                         ["org.kde.partitionmanager", "org.kde.filelight", "filelight", "gparted", "org.gnome.DiskUtility",
                          "baobab", "org.gnome.baobab", "drive-harddisk-system"]),
    "kdeconnect": ('<path d="M25 17h14v31H25z"/><path d="M30 43h4"/>',
                   ["org.kde.kdeconnect.app", "org.kde.kdeconnect", "kdeconnectindicator", "kdeconnect-app"]),
    "system-shutdown": ('<path d="M26 24a11 11 0 1 0 12 0"/><path d="M32 18v13"/>', ["system-log-out", "application-exit"]),
    "media-record": ('<circle cx="32" cy="33" r="12"/><circle cx="32" cy="33" r="6" fill="#f87171" stroke="none"/>',
                     ["org.kde.kdenlive-record", "simplescreenrecorder", "com.obsproject.Studio-record"]),
    "preferences-system-time": ('<circle cx="32" cy="33" r="12"/><path d="M32 25v8l6 4"/>',
                                ["org.kde.kclock", "kclock", "clock", "org.gnome.clocks", "alarm-clock"]),
    "office-calendar": ('<path d="M19 22h26v23H19z"/><path d="M19 29h26M25 18v6M39 18v6"/>'
                        f'<g fill="{W}" stroke="none"><rect x="23" y="33" width="4" height="4"/><rect x="30" y="33" width="4" height="4"/><rect x="37" y="33" width="4" height="4"/><rect x="23" y="39" width="4" height="3"/></g>',
                        ["org.kde.merkuro.calendar", "org.kde.korganizer", "korganizer", "calendar", "org.gnome.Calendar"]),
    "system-search": ('<circle cx="29" cy="30" r="9"/><path d="M36 37l8 8"/>',
                      ["org.kde.kfind", "kfind", "edit-find-app", "search"]),
    "system-users": ('<circle cx="32" cy="26" r="6"/><path d="M20 46c1-7 6-10 12-10s11 3 12 10"/>',
                     ["preferences-desktop-user", "user-info", "org.kde.kuserfeedback-console", "avatar-default"]),
    "security-high": (SHIELD, ["preferences-security", "org.kde.kwalletmanager5", "kwalletmanager", "org.kde.kwalletmanager",
                               "org.gnome.seahorse.Application", "seahorse", "firewall-config"]),
    "weather-app": ('<circle cx="27" cy="27" r="5"/><path d="M27 17v3M17 27h3M20 20l2 2M34 20l-2 2"/>'
                    '<path d="M25 45h17a6 6 0 0 0 0-12a8 8 0 0 0-15 2a5 5 0 0 0-2 10z" fill="#1a2546"/>',
                    ["org.kde.kweather", "kweather", "org.gnome.Weather"]),
    "preferences-desktop-display": ('<path d="M17 21h30v19H17z"/><path d="M27 46h10M32 40v6"/>',
                                    ["preferences-desktop-display-randr", "org.kde.kscreen", "kscreen"]),
    "preferences-desktop-theme": ('<path d="M32 19c-8 0-14 6-14 13s6 13 12 13c2 0 3-1 3-3s-2-3 0-5 5 0 8-1c4-1 5-4 5-6 0-6-6-11-14-11z"/>'
                                  f'<g fill="{W}" stroke="none"><circle cx="25" cy="31" r="2"/><circle cx="30" cy="25" r="2"/><circle cx="37" cy="25" r="2"/></g>',
                                  ["preferences-desktop-color", "preferences-desktop-wallpaper", "kcolorchooser", "org.kde.kcolorchooser"]),
    "applications-games-app": (PAD, ["lutris", "net.lutris.Lutris", "org.kde.kpat", "gamemode", "game"]),
    "printer-app": ('<path d="M24 19h16v8H24zM18 27h28v13H18z"/><path d="M24 36h16v10H24z"/>',
                    ["system-config-printer", "printer-manager", "org.kde.print-manager"]),
}

CATEGORIES = {
    "applications-games": PAD,
    "applications-internet": GLOBE,
    "applications-multimedia": PLAY,
    "applications-graphics": ('<path d="M20 44l2-7 16-16 5 5-16 16z"/><path d="M34 25l5 5"/>'),
    "applications-office": LINES,
    "applications-system": GEAR,
    "applications-utilities": ('<path d="M41 19a7 7 0 0 0-8 9L20 41l3 3 13-13a7 7 0 0 0 9-8l-4 4-4-1-1-4z"/>'),
    "applications-accessories": ('<path d="M41 19a7 7 0 0 0-8 9L20 41l3 3 13-13a7 7 0 0 0 9-8l-4 4-4-1-1-4z"/>'),
    "applications-development": CODE,
    "applications-education": ('<path d="M16 28l16-8 16 8-16 8z"/><path d="M22 31v8c3 3 7 4 10 4s7-1 10-4v-8"/>'),
    "applications-science": ('<path d="M28 19h8M29 19v10l-9 15h24l-9-15V19"/>'),
    "applications-other": f'<g fill="{W}" stroke="none"><circle cx="23" cy="33" r="3"/><circle cx="32" cy="33" r="3"/><circle cx="41" cy="33" r="3"/></g>',
    "preferences-other": GEAR,
}

# file types: (glyph, band colour or None, [names])
MIMES = {
    "application-x-bandbox": (BBOX, None, []),
    "text-x-generic": (LINES, None, ["text-plain", "text-x-log", "text-markdown", "text-x-readme"]),
    "x-office-document": ('<path d="M21 24h18M21 30h22M21 35h22M21 40h16"/>', "#5b8cff",
                          ["application-vnd.openxmlformats-officedocument.wordprocessingml.document", "application-msword",
                           "application-vnd.oasis.opendocument.text", "application-rtf", "text-rtf", "x-office-document-template"]),
    "application-pdf": ('<path d="M21 24h22M21 30h22M21 36h14"/>', "#f87171",
                        ["application-x-pdf", "x-office-document-pdf"]),
    "x-office-spreadsheet": ('<path d="M20 22h24v22H20z"/><path d="M20 29h24M20 36h24M28 22v22M36 22v22"/>', "#34d399",
                             ["application-vnd.openxmlformats-officedocument.spreadsheetml.sheet", "application-vnd.ms-excel",
                              "application-vnd.oasis.opendocument.spreadsheet", "text-csv", "text-x-csv"]),
    "x-office-presentation": ('<path d="M19 23h26v16H19z"/><path d="M24 34v-4M30 34v-7M36 34v-5"/>', "#fbbf24",
                              ["application-vnd.openxmlformats-officedocument.presentationml.presentation",
                               "application-vnd.ms-powerpoint", "application-vnd.oasis.opendocument.presentation"]),
    "image-x-generic": (MOUNT, None, ["image-png", "image-jpeg", "image-gif", "image-webp", "image-bmp", "image-tiff",
                                      "image-svg+xml", "image-x-xcf", "image-heif", "image-avif"]),
    "video-x-generic": (PLAY, None, ["video-mp4", "video-x-matroska", "video-webm", "video-quicktime", "video-x-msvideo",
                                     "video-mpeg", "video-x-flv"]),
    "audio-x-generic": (NOTE, None, ["audio-mpeg", "audio-flac", "audio-x-wav", "audio-ogg", "audio-x-vorbis+ogg",
                                     "audio-mp4", "audio-aac", "audio-x-opus+ogg"]),
    "package-x-generic": ('<path d="M30 20h4M30 25h4M30 30h4M30 35h4"/><path d="M28 39h8v7h-8z"/>', None,
                          ["application-zip", "application-x-tar", "application-x-compressed-tar", "application-x-7z-compressed",
                           "application-x-rar", "application-vnd.rar", "application-x-xz-compressed-tar",
                           "application-x-bzip-compressed-tar", "application-gzip", "application-x-archive"]),
    "text-x-script": (CODE, None, ["application-x-shellscript", "text-x-python", "text-x-csrc", "text-x-c++src",
                                   "text-x-chdr", "text-html", "application-json", "application-x-yaml", "text-x-qml",
                                   "application-javascript", "text-javascript", "text-css", "application-xml", "text-xml"]),
    "application-x-executable": ('<path d="M32 21l11 12-11 12-11-12z"/><path d="M32 27l5 6-5 6-5-6z"/>', None,
                                 ["application-x-ms-dos-executable", "application-x-msdownload", "application-x-appimage",
                                  "application-x-msi", "application-x-sharedlib", "exec"]),
    "application-x-cd-image": (DISC, None, ["application-x-iso9660-image", "application-x-raw-disk-image",
                                            "application-vnd.efi.iso"]),
    "font-x-generic": ('<path d="M23 45l9-24 9 24M26 38h12"/>', None,
                       ["application-x-font-ttf", "font-ttf", "font-otf", "application-x-font-otf", "font-woff"]),
    "application-x-desktop": ('<path d="M24 25h16v16H24z"/><path d="M24 30h16"/>', None, ["application-x-flatpakref"]),
    "unknown": ('<path d="M26 27c0-4 3-6 6-6s6 2 6 6c0 4-6 5-6 9"/>'
                f'<circle cx="32" cy="42" r="2" fill="{W}" stroke="none"/>', None,
                ["application-octet-stream", "application-x-zerosize", "empty"]),
}

DEVICES = {
    "computer": ('<path d="M10 14h44v30H10zBODY"/><path d="M10 14h44l-6 5H10zBEVEL"/><path d="M38 44l16-14v14zFACET"/>'
                 '<path d="M24 54h16l-3-10H27z" fill="url(#b)" stroke="url(#e)" stroke-width="2"/>',
                 '', ["video-display", "monitor", "computer-laptop", "laptop"]),
    "input-gaming": ('<path d="M8 24h48l4 22-10 5-8-9H22l-8 9-10-5zBODY"/><path d="M8 24h48l-2 4H10zBEVEL"/>',
                     '<path d="M18 30v8M14 34h8"/><circle cx="44" cy="31" r="1.8" fill="#fff" stroke="none"/><circle cx="49" cy="35" r="1.8" fill="#fff" stroke="none"/>',
                     ["applications-games-device", "joystick", "input-gamepad"]),
    "input-keyboard": ('<path d="M6 20h52v26H6zBODY"/><path d="M6 20h52l-5 4H6zBEVEL"/><path d="M44 46l14-12v12zFACET"/>',
                       '<path d="M13 29h2M20 29h2M27 29h2M34 29h2M41 29h2M48 29h2M15 35h2M22 35h2M29 35h2M36 35h2M43 35h2M20 41h24"/>',
                       ["keyboard"]),
    "input-mouse": ('<path d="M20 12h24v26c0 8-5 14-12 14s-12-6-12-14zBODY"/><path d="M20 12h24l-4 4H20zBEVEL"/>',
                    '<path d="M32 13v12M20 26h24"/>', ["mouse"]),
    "audio-headphones": ('<path d="M12 40a20 20 0 0 1 40 0" fill="none" stroke="url(#e)" stroke-width="4"/>'
                         '<path d="M8 38h10v16H8zBODY"/><path d="M46 38h10v16H46zBODY"/>', '', ["audio-headset", "headphones"]),
    "audio-speakers": ('<path d="M16 8h32v48H16zBODY"/><path d="M16 8h32l-5 5H16zBEVEL"/><path d="M34 56l14-14v14zFACET"/>',
                       '<circle cx="32" cy="38" r="8"/><circle cx="32" cy="19" r="3"/>', ["audio-card", "speaker"]),
    "audio-input-microphone": ('<path d="M24 8h16v26a8 8 0 0 1-16 0zBODY"/>',
                               '<path d="M18 32a14 14 0 0 0 28 0M32 46v8M24 55h16"/>', ["microphone"]),
    "phone": ('<path d="M20 6h24v52H20zBODY"/><path d="M20 6h24l-4 4H20zBEVEL"/><path d="M32 58l12-12v12zFACET"/>',
              '<path d="M29 52h6"/>', ["smartphone", "phone-apple-iphone", "pda"]),
    "printer": ('<path d="M18 10h28v14H18zBODY"/><path d="M8 24h48v22H8zBODY"/><path d="M8 24h48l-5 4H8zBEVEL"/>'
                '<path d="M18 38h28v18H18zBODY"/>', '<path d="M24 45h16M24 50h10"/>', ["printer-network"]),
    "camera-web": ('<circle cx="32" cy="28" r="18" BODY/><path d="M22 54h20l-4-8H26z" fill="url(#b)" stroke="url(#e)" stroke-width="2"/>',
                   '<circle cx="32" cy="28" r="7"/><circle cx="32" cy="28" r="2" fill="#fff" stroke="none"/>', ["camera-video", "webcam"]),
    "drive-optical": ('<path d="M6 20h52v24H6zBODY"/><path d="M6 20h52l-6 5H6zBEVEL"/><path d="M42 44l16-14v14zFACET"/>',
                      '<path d="M14 36h20"/><rect x="46" y="34" width="4" height="4" fill="#34d399" stroke="none"/>', ["drive-cdrom"]),
    "media-optical": ('<circle cx="32" cy="32" r="24" BODY/><path d="M32 8a24 24 0 0 1 24 24H32zFACET"/>',
                      '<circle cx="32" cy="32" r="5"/>', ["media-optical-cd", "media-optical-dvd", "media-optical-bd"]),
}


def svg(inner, fam="vertex"):
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">\n'
            + defs(fam) + "\n" + inner + "\n</svg>\n")


def fix(shape):
    # "...zBODY" -> '...z" BODY' so the attributes land outside d=""
    for k in ("BODY", "BEVEL", "FACET"):
        shape = shape.replace("z" + k + '"', 'z" ' + k)
    return shape


def write(ctx, name, content):
    d = os.path.join(ROOT, ctx)
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, name + ".svg"), "w") as f:
        f.write(content)


def main():
    import sys
    global ROOT
    if len(sys.argv) > 1:
        ROOT = sys.argv[1]
    for ctx in ("apps", "mimetypes", "devices", "categories"):
        shutil.rmtree(os.path.join(ROOT, ctx), ignore_errors=True)
    n = 0
    for name, (g, aliases) in APPS.items():
        for nm in [name] + aliases:
            write("apps", nm, svg(tile(g), FAMILY_OF.get(name, "vertex"))); n += 1
    for name, g in CATEGORIES.items():
        write("categories", name, svg(tile(g), FAMILY_OF.get(name, "vertex"))); n += 1
    for name, (g, band, aliases) in MIMES.items():
        for nm in [name] + aliases:
            write("mimetypes", nm, svg(page(g, band))); n += 1
    for name, (shape, g, aliases) in DEVICES.items():
        for nm in [name] + aliases:
            write("devices", nm, svg(body(fix(shape), g))); n += 1
    if len(sys.argv) <= 1:       # apps outside the Facet icon theme see these copies
        hi = os.path.join(ROOT, "..", "..", "hicolor", "scalable")
        for ctx, nm in (("apps", "facet-bandbox"), ("mimetypes", "application-x-bandbox")):
            shutil.copy(os.path.join(ROOT, ctx, nm + ".svg"), os.path.join(hi, ctx, nm + ".svg"))
    print(f"wrote {n} icons")
    if len(sys.argv) <= 1:
        make_halo()


def make_halo():
    """5.0: the line versions, in their own folder, and the list of names Theme.qml reads."""
    import sys
    global ROOT
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from make_folders import GLYPHS
    keep, ROOT = ROOT, os.path.join(ROOT, "..", "..", "Halo", "scalable")
    shutil.rmtree(os.path.join(ROOT, ".."), ignore_errors=True)
    names = []

    def put(ctx, nm, svg_):
        write(ctx, nm, svg_)
        names.append(ctx + "/" + nm)

    for name, (g, aliases) in APPS.items():
        for nm in [name] + aliases:
            put("apps", nm, halo(g, FAMILY_OF.get(name, "vertex")))
    for name, g in CATEGORIES.items():
        put("categories", name, halo(g, FAMILY_OF.get(name, "vertex")))
    for name, (g, band, aliases) in MIMES.items():
        for nm in [name] + aliases:
            put("mimetypes", nm, halo_on(HALO_PAGE, g, 0.72, (32, 33), (32, 38), "vertex"))
    for nm, g in GLYPHS.items():
        put("places", nm, halo_on(HALO_FOLDER_OPEN if nm == "folder-open" else HALO_FOLDER, g, 0.82, (32, 37), (32, 37)))
    drive = '<path d="M8 20h48v24H8z"/><path d="M8 34h48"/><path d="M46 39h2"/>'
    usb = '<path d="M20 28h24v28H20z"/><path d="M25 28V10h14v18"/><path d="M29 17h1M34 17h1"/>'
    bin_ = '<path d="M10 17h44M25 17V9h14v8M15 17l3 39h28l3-39"/>'
    lines = {"drive-harddisk": drive, "drive-harddisk-solidstate": drive, "drive-removable-media": usb, "drive-removable-media-usb": usb, "media-removable": usb,
             "folder-root": drive, "network-workgroup": '<path d="M22 8h20v14H22zM8 42h18v14H8zM38 42h18v14H38z"/><path d="M32 22v10M17 42V32h30v10"/>',
             "user-trash": bin_, "trash-empty": bin_}
    full = bin_ + '<path d="M26 26l1.500 21M38 26l-1.500 21"/>'
    lines.update({"user-trash-full": full, "trash-full": full})
    for nm, shape in lines.items():
        put("places", nm, halo_on(shape, ""))
    with open(os.path.join(ROOT, "..", "names"), "w") as f:
        f.write("\n".join(sorted(names)) + "\n")
    ROOT = keep
    print(f"wrote {len(names)} line icons")


if __name__ == "__main__":
    main()
