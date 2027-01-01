#!/usr/bin/env python3
"""Alloy's own icons: solid shapes in two tones, cut on the taskbar's slant.

Each is drawn on a 24 grid as (main, second). The shell colours them itself
(Icon.qml asks Shapes.js for the shapes), so they fit any theme and accent. The
icon theme for other apps gets the same shapes on a dark metal plate.

Run:  python3 tools/make_alloy_icons.py
"""
import json
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "system_files", "usr", "share")
QML = os.path.join(ROOT, "vertex", "quickshell", "facet", "Shapes.js")
THEME = os.path.join(ROOT, "icons", "Facet", "scalable")
HALO = os.path.join(ROOT, "icons", "Halo")

BAR = "M%g %gh%gv%gh-%gz"


def r(x, y, w, h):
    return f"M{x} {y}h{w}v{h}h-{w}z"


def s(x, y, w, h):          # a slanted plate, w wide at the top and bottom
    k = round(h * .5, 2)
    return f"M{x + k} {y}h{w}l-{k} {h}h-{w}z"


G = {
    # places and files
    "folder": ("M2 4h8l3 4h9v5H2z", "M2 15h20v2l-2 4H2z"),
    "folder-open": ("M2 4h8l3 4h7v3H7L2 20z", "M9 13h14l-4 8H4z"),
    "files": ("M2 4h8l3 4h9v5H2z", "M2 15h20v2l-2 4H2z"),
    "home": ("M12 2l10 9H2z", "M4 13h6v8H4zM14 13h6v5l-1.500 3H14z"),
    "doc": ("M4 2h16v10H4z", "M4 14h16v3l-2.500 5H4z"),
    "photo": ("M2 3h20v7l-8 7-5-5-7 6z", "M2 21l7-7 7 7z"),
    "video": ("M2 5h13v14H2z", "M17 10l5-4v12l-5-4z"),
    "music": ("M8 3h13v5h-9v13H8z", "M2 14h4v7H3.500L2 18.500z"),
    "trash": ("M3 5h5l1-3h6l1 3h5v3H3z", "M5 10h14l-1.500 12h-11z"),
    "drive": ("M4 3h16l2 9H2z", "M2 14h20v3l-2 4H2z"),
    "disc": ("M8 2h8l6 6v8l-6 6H8l-6-6V8zM10 9l-2 2v2l2 2h4l2-2v-2l-2-2z", "M16 16h7v6h-7z"),
    "archive": ("M3 2h7v20H3zM14 2h7v7h-7z", "M14 11h7v7l-2 4h-5z"),
    "pdf": ("M4 2h16v7H4z", "M4 11h7v11H4zM13 11h7v6l-2.500 5H13z"),
    "code": ("M9 4L3 12l6 8H5l-4-8 4-8z", "M15 4l6 8-6 8h4l4-8-4-8z"),
    "font": ("M9 3h6l6 18h-5L12 9 8 21H3z", "M9 14h6l1 3H8z"),
    "sheet": ("M3 3h18v5H3z", "M3 10h8v4H3zM13 10h8v4h-8zM3 16h8v5H3zM13 16h8v2l-1.500 3H13z"),
    "slides": ("M2 3h20v12H2z", "M9 17h6l3 5H6z"),
    # apps
    "web": ("M2 3h20v5H2zM13 10h9v8l-1.500 3H13z", "M2 10h9v11H2z"),
    "chat": ("M2 3h20v12H11l-6 6v-6H2z", "M6 7h12v4H6z"),
    "mail": ("M2 4h20l-10 9z", "M2 8l10 9 10-9v9l-2 3H2z"),
    "controller": ("M5 6h14l4 13h-6l-2-4H9l-2 4H1z", "M9 8h6l-1 4h-4z"),
    "store": ("M3 8h18l-2 13H5z", "M7 2h10v4H7z"),
    "terminal": ("M2 3h6l6 9-6 9H2l6-9z", "M13 17h9v4h-9z"),
    "settings": ("M8 2h8l2.500 5h-13zM5.500 17h13L16 22H8z", "M4.500 9h15L22 12l-2.500 3h-15L2 12z"),
    "activity": ("M1 13h5l4-11 5 18h-4l-1.800-7L8 17H1z", "M16 13h7v4h-6z"),
    "pen": ("M16 2l6 6L10 20l-6-6z", "M3 15.500L8.500 21H2z"),
    "write": ("M3 3h18v4H3zM3 9h18v4H3z", "M3 15h10v6H3zM15 21l1-6h5z"),
    "keyboard": ("M2 5h20v7H2z", "M2 14h4v5H2zM8 14h8v5H8zM18 14h4v2.500L20.500 19H18z"),
    "display": ("M2 3h20v12H2z", "M9 17h6l3 5H6z"),
    "calendar": ("M2 4h4V2h3v2h6V2h3v2h4v5H2z", "M2 11h20v7l-1.500 3H2z"),
    "wheel": ("M8 2h8l6 6v8l-6 6H8l-6-6V8zM9.200 5L5 9.200v5.600L9.200 19h5.600l4.200-4.200V9.200L14.800 5z", "M6 10h12v3h-4v5h-4v-5H6z"),
    "truck": ("M1 6h12.500v10H1zM15 9h4l3.500 4v3H15z", "M3 17.500h4.500V21H3zM16 17.500h4.500V21H16z"),
    "shifter": ("M4 7h3v4h3.500V7h3v4H17V7h3v7h-6.500v7h-3v-7H4z", "M3 1h5l1.500 2.500L8 6H3L1.500 3.500z"),
    "clock": ("M8 2h8l6 6v8l-6 6H8l-6-6V8z", "M11 6h3v6l4 2.500-1.500 2.500L11 13.500z"),
    "calc": ("M4 2h16v7H4z", "M4 11h4.500v4.500H4zM9.800 11h4.500v4.500H9.800zM15.500 11H20v4.500h-4.500zM4 17.500h4.500V22H4zM9.800 17.500h4.500V22H9.800zM15.500 17.500H20l-2 4.500h-2.500z"),
    "map": ("M12 2l7 5v5l-7 10-7-10V7z", "M12 6l3 2.500v2L12 14l-3-3.500v-2z"),
    "phone": ("M6 2h12v13H6z", "M6 17h12v2l-1.500 3H6z"),
    "palette": ("M3 2h7v13l-3.500 7L3 15z", "M12 9l5-5 5 5-10 11z"),
    "background": ("M2 3h20v7l-8 7-5-5-7 6z", "M2 21l7-7 7 7z"),
    "chip": ("M6 6h12v12H6z", "M8 1h3v3H8zM13 1h3v3h-3zM8 20h3v3H8zM13 20h3v3h-3zM1 8h3v3H1zM1 13h3v3H1zM20 8h3v3h-3zM20 13h3v3h-3z"),
    "gpu": ("M2 5h20v9H2z", "M4 16h11v4H4zM17 16h5l-2 4h-3z"),
    "memory": ("M2 5h20v8H2z", "M2 15h5v4H2zM9 15h6v4H9zM17 15h5l-2 4h-3z"),
    "print": ("M6 2h12v5H6zM2 9h20v7h-3v-3H5v3H2z", "M7 15h10v4l-1.500 3H7z"),
    "help": ("M3 3h18v13h-8l-5 6v-6H3z", "M10.500 5.500h5v5h-3v2h-3V8h3z"),
    "puzzle": ("M2 7h6V3h6v4h6v5H2z", "M2 14h20v3h-3v4H2z"),
    "windows": ("M2 4h9v7H2zM13 4h9v7h-9z", "M2 13h9v7H2zM13 13h9v4l-1.500 3H13z"),
    "book": ("M2 3h9v14H2zM13 3h9v14h-9z", "M2 19h20l-1.500 3H2z"),
    "apps": ("M3 3h7.500v7.500H3zM13.500 13.500H21V18l-1.500 3h-6z", "M13.500 3H21v7.500h-7.500zM3 13.500h7.500V21H3z"),
    "bandbox": ("M2 4h5v12H2zM9.500 4h5v12h-5zM17 4h5v12h-5z", "M2 18h20l-2 4H2z"),
    "road": ("M9 2h6l7 20h-6l-1.500-6h-5L8 22H2z", "M11 4h2l.8 4h-3.600zM10 10h4l.6 4H9.400z"),
    # system
    "search": ("M7 2h8l5 5v6l-3 3-3.500 0V17H7l-5-5V7zM8.500 6L6 8.500v2L8.500 13h5l2.500-2.500v-2L13.500 6z", "M16 16l2-2 5 6-3 3z"),
    "power": ("M10 1h4v11h-4z", "M7 4v4L5 10v5l4 4h6l4-4v-5l-2-2V4l5 5v8l-6 6H8l-6-6V9z"),
    "restart": ("M12 3h6l-1-3 7 5-7 5V7h-5l-5 5H2z", "M12 21H6l1 3-7-5 7-5v3h5l5-5h5z"),
    "logout": ("M2 3h10v4H6v10h6v4H2z", "M9 10h6V5l8 7-8 7v-5H9z"),
    "sleep": ("M11 2L4 8v8l7 6h6l4-4h-6l-5-5V8z", "M14 3h8l-4 6h4v3h-8l4-6h-4z"),
    "night": ("M11 2L4 8v8l7 6h6l4-4h-6l-5-5V8z", "M15 4h4l-2 5h-4z"),
    "lock": ("M7 2h10l2 2v6h-4V6H9v4H5V4z", "M3 12h18v6l-2 4H3z"),
    "key": ("M2 5h9l3 5-3 6H2zM5 8v5h3v-5z", "M14 11h9l-2 7h-3v-3h-4z"),
    "user": ("M8 2h8v8l-3 2h-2l-3-2z", "M2 22l3-8h14l3 8z"),
    "bell": ("M8 3h8l3 12H5z", "M3 17h18l-1.500 3h-15zM10 21h4v2h-4z"),
    "bell-off": ("M8 3h8l3 12H5z", "M1 21L20 1l2 2L3 23z"),
    "bluetooth": ("M10 1l8 6-5 5 5 5-8 6z", "M4 6l2-2 5 5-1.500 3 1.500 3-5 5-2-2 5-6z"),
    "net-wired": ("M8 2h8v7H8z", "M10 11h4v3h8v8h-7v-5H9v5H2v-8h8z"),
    "internet": ("M2 3h20v5H2zM13 10h9v8l-1.500 3H13z", "M2 10h9v11H2z"),
    "shield-ok": ("M12 1l9 4v5H3V5z", "M3 12h18l-3 6-6 5-6-5z"),
    "shield-warn": ("M12 1l9 4v5H3V5z", "M3 12h7v6h4v-6h7l-3 6-6 5-6-5z"),
    "warning": ("M12 2l11 19H1zM10.800 8h2.500v6.500h-2.500zM10.800 16h2.500v2.500h-2.500z", ""),
    "bug": ("M7 2h10v5H7z", "M6 9h12v9l-4 4h-4l-4-4zM1 10h4v3H1zM19 10h4v3h-4zM1 17h4v3H1zM19 17h4v3h-4z"),
    "update": ("M12 1l9 9h-5v5H8v-5H3z", "M4 18h16l-2 4H4z"),
    "download": ("M8 2h8v7h5l-9 8-9-8h5z", "M3 19h18l-2 3H3z"),
    "mouse": ("M6 9V6l3-4h2v7zM13 2h2l3 4v3h-5z", "M6 11h12v6l-3 5H9l-3-5z"),
    "mic": ("M8 1h8v13H8z", "M4 10h2v6h12v-6h2v7l-3 2h-3v4h-4v-4H7l-3-2z"),
    "camera": ("M2 6h5l2-3h6l2 3h5v5H2z", "M2 13h7v4h6v-4h7v5l-1.500 3H2z"),
    "screenshot": ("M2 6h5l2-3h6l2 3h5v5H2z", "M2 13h7v4h6v-4h7v5l-1.500 3H2z"),
    "startup": ("M13 1h8l-7 10h-7z", "M9 13h8L5 23l3-7H4z"),
    "clipboard": ("M8 1h8v4H8zM4 4h2v3h12V4h2v7H4z", "M4 13h16v6l-1.500 3H4z"),
    "background2": ("", ""),
    "sound": ("M2 9h4l7-6v18l-7-6H2z", "M16 7h3l3 5-3 5h-3l2-5z"),
    "vol-2": ("M1 9h4l7-6v18l-7-6H1z", "M14 8h2.500l1.500 4-1.500 4H14l1-4zM18 4h2.500L23 12l-2.500 8H18l2-8z"),
    "vol-1": ("M1 9h4l7-6v18l-7-6H1z", "M15 7h3l2 5-2 5h-3l1.500-5z"),
    "vol-0": ("M4 9h4l7-6v18l-7-6H4z", ""),
    "vol-muted": ("M1 9h4l7-6v18l-7-6H1z", "M14 7.500l2-2 7 11-2 2z"),
    "wifi-3": ("M8 15h8l-4 7z", "M5 9h14l-1.500 3.500h-11zM1 3h22l-1.500 3.500h-19z"),
    "wifi-2": ("M8 15h8l-4 7z", "M5 9h14l-1.500 3.500h-11z"),
    "wifi-1": ("M8 15h8l-4 7z", "M9 11h6l-1 2h-4z"),
    "wifi-0": ("M8 15h8l-4 7z", ""),
    "wifi-off": ("M8 15h8l-4 7z", "M2 4l2-2 17 17-2 2z"),
    "overview": ("M2 4h12v9H2z", "M16 4h6v9h-6zM2 15h7v6H2zM11 15h11v3l-1.500 3H11z"),
    "desktops": ("M2 4h12v9H2z", "M16 8h6v9l-1.500 3H8v-5h8z"),
    "taskbar": ("M2 4h20v9H2z", "M2 15h8l-2.500 5H2zM12 15h10v5H9.500z"),
    "grid": ("M3 3h7.500v7.500H3zM13.500 13.500H21V18l-1.500 3h-6z", "M13.500 3H21v7.500h-7.500zM3 13.500h7.500V21H3z"),
    "list": ("M2 4h20v4H2z", "M2 10h20v4H2zM2 16h20l-2 4H2z"),
    "star": ("M12 1l3.500 7H23l-6 5.500L19 22l-7-5z", "M12 1v16l-7 5 2-8.500L1 8h7.500z"),
    "fullscreen": ("M2 2h9v4H6v5H2z", "M22 22h-9v-4h5v-5h4z"),
    "eject": ("M12 3l10 11H2z", "M2 16h20l-2 4H2z"),
    # weather
    "weather-clear": ("M8 7h8l3 5-3 5H8l-3-5z", "M11 1h2.500L12 5h-2zM11 23h2.500L14 19h-2zM1 11h3v2.500H0zM20 11h4l-1 2.500h-3zM4 3l3 3-1.500 1.500L3 5zM20 3l-3 3 1.500 1.500L21 5zM4 21l3-3-1.500-1.500L3 19zM20 21l-3-3 1.500-1.500L21 19z"),
    "weather-clear-night": ("M11 2L4 8v8l7 6h6l4-4h-6l-5-5V8z", "M15 4h4l-2 5h-4z"),
    "weather-cloudy": ("M8 5h9l3 6h3l-1 3H1l3-6z", "M3 16h18l-2 4H1z"),
    "weather-partly": ("M8 9h9l2 5h4l-2 6H2l3-7z", "M12 2h7l3 5-1 4h-2.500L17 7H9.500z"),
    "weather-partly-night": ("M8 9h9l2 5h4l-2 6H2l3-7z", "M15 1l-3 4 1 2h5l2 5h3l-5-5z"),
    "weather-fog": ("M4 4h18l-2 4H2z", "M5 10h18l-2 4H3zM2 16h16l-2 4H0z"),
    "weather-rain": ("M7 3h10l2 5h4l-1.500 5H2l2-5z", "M7 15h3.500l-3.500 7H3.500zM13 15h3.500L13 22H9.500zM19 15h3.500L19 22h-3.500z"),
    "weather-drizzle": ("M7 3h10l2 5h4l-1.500 5H2l2-5z", "M8 15h3l-2 4H6zM16 15h3l-2 4h-3z"),
    "weather-snow": ("M7 3h10l2 5h4l-1.500 5H2l2-5z", "M5 15h4l-2 3.500H3zM12 15h4l-2 3.500h-4zM18.500 15h4l-2 3.500h-4zM8 20h4l-1.500 3h-4zM15 20h4l-1.500 3h-4z"),
    "weather-sleet": ("M7 3h10l2 5h4l-1.500 5H2l2-5z", "M7 15h3.500l-3.500 7H3.500zM13 15h4l-2 3.500h-4zM19 15h3.500L19 22h-3.500z"),
    "weather-storm": ("M7 3h10l2 5h4l-1.500 5H2l2-5z", "M11 14h6l-3 3.500h3L8 24l2-5H7z"),
    "wind": ("M3 5h17l-2 4H1z", "M6 11h17l-2 4H4zM2 17h12l-2 4H0z"),
    # small ones
    "play": ("M5 2l16 10L5 22z", ""),
    "pause": ("M4 3h6v18H4zM14 3h6v18h-6z", ""),
    "next": ("M7 2h6l6 10-6 10H7l6-10z", ""),
    "prev": ("M17 2h-6L5 12l6 10h6l-6-10z", ""),
    "back": ("M17 2h-6L5 12l6 10h6l-6-10z", ""),
    "chevron-right": ("M7 2h6l6 10-6 10H7l6-10z", ""),
    "chevron-down": ("M2 7v6l10 6 10-6V7l-10 6z", ""),
    "forward": ("M3 9h10V4l9 8-9 8v-5H3z", ""),
    "up": ("M12 2l9 10h-5v10H8V12H3z", ""),
    "plus": ("M10 3h4v7h7v4h-7v7h-4v-7H3v-4h7z", ""),
    "check": ("M2 12l4-3 4 5L18 4l4 3-12 14z", ""),
    "close": ("M4.500 2L12 9l7.500-7L22 4.500 15 12l7 7.500-2.500 2.500L12 15l-7.500 7L2 19.500 9 12 2 4.500z", ""),
    "more": ("M2 9h5v6H2zM9.500 9h5v6h-5zM17 9h5v6h-5z", ""),
    "win-min": ("M4 17h17l-2 4H4z", ""),
    "win-max": ("M7 3h14v12l-4 6H3V7z", ""),
    "win-restore": ("M3 10h12v7l-3 4H3z", "M9 3h12v10l-4 0V8H9z"),
    "undo": ("M9 3v5h8l5 5v8h-4v-6l-3-3H9v5l-8-7z", ""),
    "redo": ("M15 3v5H7l-5 5v8h4v-6l3-3h6v5l8-7z", ""),
    "history": ("M8 2h8l6 6v8l-6 6H8l-6-6V8z", "M11 6h3v6l4 2.500-1.500 2.500L11 13.500z"),
    "newfolder": ("M2 4h8l3 4h9v5H2z", "M2 15h10v6H2zM17 14h3v3h3v3h-3v3h-3v-3h-3v-3h3z"),
    "place": ("M12 2l7 5v5l-7 10-7-10V7z", "M12 6l3 2.500v2L12 14l-3-3.500v-2z"),
    "copy": ("M7 2h15v13H7z", "M2 7h3v10h12v2l-1.500 3H2z"),
    "paste": ("M8 1h8v4H8zM4 4h2v3h12V4h2v7H4z", "M4 13h16v6l-1.500 3H4z"),
    "save": ("M3 2h14l4 4v6H3z", "M3 14h18v8H3z"),
    "send": ("M2 3l21 9H2z", "M2 14h16L2 21z"),
    "external": ("M12 2h10v10h-4V9l-7 7-3-3 7-7h-3z", "M2 6h6v4H6v8h8v-2h4v6H2z"),
    "eye": ("M6 5h12l5 7-5 7H6l-5-7z", "M9 9h6v6H9z"),
    "eye-off": ("M6 5h12l5 7-5 7H6l-5-7z", "M3 21L19 1l2 2L5 23z"),
    "pin": ("M7 2h10l-1 8 4 4H4l4-4z", "M10.500 16h3l-1.500 7z"),
    "bookmark": ("M5 2h14v10H5z", "M5 14h14v8l-7-4-7 4z"),
    "emoji": ("M7 2h10l5 5v10l-5 5H7l-5-5V7z", "M7 8h3v3H7zM14 8h3v3h-3zM7 14h10l-3 4h-4z"),
    "private": ("M4 3h16l2 7H2z", "M2 12h9v7H5zM13 12h9l-3 7h-6z"),
    "droplet": ("M12 1l7 10H5z", "M5 13h14l-3 7-4 3-4-3z"),
    "feels": ("M9 1h6v12H9z", "M7 14h10v5l-3 4h-4l-3-4z"),
    "tab-new": ("M2 5h12l3 5H2z", "M2 12h20v8H2z"),
    "slideshow": ("M2 3h20v12H2z", "M9 17h6l3 5H6z"),
    "crop": ("M5 1h4v14h14v4H5z", "M1 5h3v4H1zM11 5h8v8h-4V9h-4zM15 20h4v3h-4z"),
    "cut": ("M4 2h4l5 9-2 3zM20 2h-4L8 17h4z", "M2 16h7v6H2zM15 16h7v6h-7z"),
}

ALIAS = {
    "doc-new": "doc", "rename": "pen", "compose": "pen", "highlight": "pen", "home2": "home", "window-new": "tab-new", "region": "crop", "window-shot": "screenshot",
    "star-filled": "star", "page-find": "search", "find-replace": "search", "zoom-in": "plus", "fullscreen-exit": "win-restore", "import": "download", "reply": "undo",
    "forward-10": "forward",
}
del G["background2"]

# app and file icons (names other apps and the .desktop files use) -> a shape above
APPS = {
    "folder": "folder folder-cloud folder-desktop folder-documents folder-download folder-games folder-home folder-images folder-music folder-network folder-pictures folder-publicshare folder-root folder-sound folder-templates folder-videos inode-directory network-workgroup user-home system-file-manager file-manager dolphin org.kde.dolphin",
    "folder-open": "folder-open",
    "display": "computer computer-laptop laptop monitor video-display user-desktop kscreen org.kde.kscreen preferences-desktop-display preferences-desktop-display-randr",
    "trash": "trash-empty trash-full user-trash user-trash-full",
    "drive": "drive-harddisk drive-harddisk-solidstate drive-harddisk-system drive-removable-media drive-removable-media-usb media-removable gparted partitionmanager org.kde.partitionmanager org.gnome.DiskUtility baobab org.gnome.baobab filelight org.kde.filelight",
    "calc": "accessories-calculator calc kcalc org.kde.kcalc org.gnome.Calculator",
    "screenshot": "accessories-screenshot applets-screenshooter screenshot spectacle org.kde.spectacle",
    "write": "accessories-text-editor text-editor kate org.kde.kate kwrite org.kde.kwrite org.gnome.TextEditor",
    "clock": "alarm-clock clock kclock org.kde.kclock org.gnome.clocks preferences-system-time",
    "logout": "application-exit system-log-out",
    "controller": "input-gaming input-gamepad joystick applications-games-device applications-games-app applications-games game gamemode lutris net.lutris.Lutris org.kde.kpat",
    "archive": "ark org.kde.ark file-roller org.gnome.FileRoller utilities-file-archiver application-gzip application-vnd.rar application-x-7z-compressed application-x-archive application-x-bzip-compressed-tar application-x-compressed-tar application-x-rar application-x-tar application-x-xz-compressed-tar application-zip package-x-generic application-x-flatpakref",
    "music": "audio-player elisa org.kde.elisa rhythmbox multimedia-audio-player audio-aac audio-flac audio-mp4 audio-mpeg audio-ogg audio-x-generic audio-x-opus+ogg audio-x-vorbis+ogg audio-x-wav",
    "user": "avatar-default user-info system-users preferences-desktop-user",
    "store": "bazaar io.github.kolunmi.Bazaar org.gnome.Software org.kde.discover plasmadiscover software-store system-software-install",
    "web": "browser web-browser internet-web-browser vertex-browser applications-internet text-html",
    "calendar": "calendar office-calendar org.gnome.Calendar korganizer org.kde.korganizer org.kde.merkuro.calendar",
    "video": "com.obsproject.Studio-record media-record simplescreenrecorder org.kde.kdenlive-record video-player multimedia-video-player totem org.gnome.Totem org.gnome.Showtime haruna org.kde.haruna dragonplayer org.kde.dragonplayer applications-multimedia video-mp4 video-mpeg video-quicktime video-webm video-x-flv video-x-generic video-x-matroska video-x-msvideo",
    "mic": "microphone audio-input-microphone",
    "sound": "audio-card speaker audio-speakers headphones audio-headphones audio-headset",
    "keyboard": "input-keyboard",
    "mouse": "input-mouse",
    "camera": "camera-video camera-web webcam",
    "disc": "drive-cdrom drive-optical media-optical media-optical-bd media-optical-cd media-optical-dvd",
    "settings": "configure systemsettings org.kde.systemsettings preferences-system preferences-desktop preferences-other applications-system",
    "pdf": "document-viewer evince org.gnome.Evince org.gnome.Papers okular org.kde.okular application-pdf application-x-pdf x-office-document-pdf",
    "search": "edit-find-app kfind org.kde.kfind search system-search",
    "photo": "eog org.gnome.eog org.gnome.Loupe gwenview org.kde.gwenview image-viewer applications-graphics preferences-desktop-wallpaper image-avif image-bmp image-gif image-heif image-jpeg image-png image-svg+xml image-tiff image-webp image-x-generic image-x-xcf",
    "mail": "evolution org.gnome.Evolution internet-mail kmail org.kde.kmail2 mail-client thunderbird-mail",
    "bandbox": "facet-bandbox application-x-bandbox",
    "shield-ok": "facet-doctor firewall-config preferences-security security-high",
    "activity": "gnome-system-monitor org.gnome.SystemMonitor io.missioncenter.MissionCenter ksysguard org.kde.ksysguard org.kde.plasma-systemmonitor utilities-system-monitor",
    "help": "help-about help-browser help-contents khelpcenter org.kde.khelpcenter system-help yelp org.gnome.Yelp",
    "chip": "hwinfo kinfocenter org.kde.kinfocenter application-octet-stream application-x-sharedlib application-x-raw-disk-image application-vnd.efi.iso application-x-iso9660-image application-x-cd-image",
    "palette": "kcolorchooser org.kde.kcolorchooser preferences-desktop-color preferences-desktop-theme",
    "phone": "phone smartphone pda phone-apple-iphone kdeconnect kdeconnect-app kdeconnectindicator org.kde.kdeconnect org.kde.kdeconnect.app",
    "terminal": "konsole org.kde.konsole org.gnome.Ptyxis org.gnome.Terminal ptyxis terminal utilities-terminal application-x-shellscript text-x-script",
    "key": "kwalletmanager org.kde.kwalletmanager org.kde.kwalletmanager5 seahorse org.gnome.seahorse.Application",
    "weather-partly": "kweather org.kde.kweather org.gnome.Weather weather-app",
    "print": "printer printer-network org.kde.print-manager printer-app printer-manager system-config-printer",
    "bug": "org.kde.kuserfeedback-console",
    "update": "software-update-available system-software-update update-manager",
    "power": "system-shutdown",
    "road": "vertex-drive",
    "truck": "facet-logbook",
    "wheel": "facet-car",
    "restart": "facet-timemachine",
    "puzzle": "applications-accessories applications-utilities applications-other",
    "code": "applications-development application-javascript application-json application-x-yaml application-xml text-css text-javascript text-x-c++src text-x-chdr text-x-csrc text-x-python text-x-qml text-xml",
    "book": "applications-education applications-science",
    "doc": "applications-office application-msword application-rtf application-vnd.oasis.opendocument.text application-vnd.openxmlformats-officedocument.wordprocessingml.document application-x-zerosize empty text-markdown text-plain text-rtf text-x-generic text-x-log text-x-readme unknown x-office-document x-office-document-template",
    "sheet": "facet-company application-vnd.ms-excel application-vnd.oasis.opendocument.spreadsheet application-vnd.openxmlformats-officedocument.spreadsheetml.sheet text-csv text-x-csv x-office-spreadsheet",
    "slides": "application-vnd.ms-powerpoint application-vnd.oasis.opendocument.presentation application-vnd.openxmlformats-officedocument.presentationml.presentation x-office-presentation",
    "apps": "application-x-appimage application-x-desktop application-x-executable exec",
    "windows": "application-x-ms-dos-executable application-x-msdownload application-x-msi",
    "font": "application-x-font-otf application-x-font-ttf font-otf font-ttf font-woff font-x-generic",
}


def tidy(p):
    return p.replace(".500", ".5").replace(".800", ".8")


def main():
    shapes = {k: [tidy(a), tidy(b)] for k, (a, b) in G.items()}
    apps = {n: k for k, names in APPS.items() for n in names.split()}
    assert all(k in shapes for k in list(ALIAS.values()) + list(apps.values()))
    with open(QML, "w") as f:
        f.write(".pragma library\n// Written by tools/make_alloy_icons.py: { name: [main shape, second shape] } on a 24 grid.\n")
        f.write("var shapes = " + json.dumps(shapes, separators=(",", ":")) + ";\n")
        f.write("var alias = " + json.dumps(ALIAS, separators=(",", ":")) + ";\n")
        f.write("var apps = " + json.dumps(apps, separators=(",", ":"), sort_keys=True) + ";\n")
        f.write('''function has(n) { return shapes[n] !== undefined || alias[n] !== undefined; }
function ofApp(n) { return apps[n] || ""; }
// the icon as a picture, in these two colours ("#rrggbb"); `fade` thins the second
function svg(n, main, second, fade) {
    var g = shapes[n] || shapes[alias[n]];
    if (!g) return "";
    var s = '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 24 24"><path fill="' + main + '" fill-rule="evenodd" d="' + g[0] + '"/>'
          + (g[1] ? '<path fill="' + second + '" fill-opacity="' + (fade || 1) + '" fill-rule="evenodd" d="' + g[1] + '"/>' : '') + '</svg>';
    return "data:image/svg+xml," + encodeURIComponent(s);
}
''')
    # the icon theme for other apps: the same shapes on a dark plate (folders and files on their own)
    n = 0
    for folder, _, files in os.walk(THEME):
        for name in files:
            stem, ext = os.path.splitext(name)
            path = os.path.join(folder, name)
            if ext != ".svg" or os.path.islink(path) or stem not in apps:
                continue
            a, b = shapes[apps[stem]]
            flat = os.path.basename(folder) in ("places", "mimetypes", "devices")
            if flat:
                body = f'<g transform="translate(4 4) scale(2.333)"><path fill="#5a6b74" fill-rule="evenodd" d="{a}"/><path fill="#2b8796" fill-rule="evenodd" d="{b}"/></g>'
            else:
                body = ('<defs><linearGradient id="p" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#3b474e"/><stop offset="1" stop-color="#1c2328"/></linearGradient></defs>'
                        '<path d="M16 4h44v44L48 60H4V16z" fill="url(#p)"/>'
                        f'<g transform="translate(15.200 15.200) scale(1.400)"><path fill="#fff" fill-rule="evenodd" d="{a}"/><path fill="#5fb4c2" fill-rule="evenodd" d="{b}"/></g>')
            with open(path, "w") as f:
                f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">{body}</svg>\n')
            n += 1
    print(len(shapes), "shapes,", len(apps), "app and file names,", n, "theme icons")


if __name__ == "__main__":
    main()
