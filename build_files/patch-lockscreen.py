#!/usr/bin/env python3
"""Patch KDE's lock screen (MainBlock.qml) for Facet's 4-digit PIN:
the PIN box signs in as soon as the 4th digit is typed (no Enter needed),
shows a number keypad hint, and is labelled "PIN".

Usage: patch-lockscreen.py PATH_TO_MainBlock.qml
Exit 0 = patched (or already patched), 3 = the file has changed upstream and
the patch was NOT applied (the lock screen then still works with Enter).
"""
import re
import sys

MARK = "// Facet OS: 4-digit PIN"

AUTO = '''
            // Facet OS: 4-digit PIN — sign in the moment the 4th digit is typed
            // (only from the box being typed in, so several monitors try once).
            inputMethodHints: Qt.ImhDigitsOnly
            onTextChanged: {
                if (activeFocus && sessionManager.lockScreenUiVisible && /^[0-9]{4}$/.test(text)) {
                    Qt.callLater(sessionManager.startLogin);
                }
            }
'''


def patch(src):
    if MARK in src:
        return src, "already"
    anchor = "            cursorVisible: visible\n"
    if src.count(anchor) != 1 or "id: passwordBox" not in src or "function startLogin()" not in src:
        return src, "changed"
    src = src.replace(anchor, anchor + AUTO, 1)
    # Label the field "PIN" instead of "Password".
    src, n = re.subn(r'placeholderText: i18ndc\("plasma_shell_org\.kde\.plasma\.desktop", "@info:placeholder in text field", "Password"\)',
                     'placeholderText: "PIN"', src, count=1)
    return src, "patched"


def main(path):
    with open(path, encoding="utf-8") as f:
        src = f.read()
    new, state = patch(src)
    if state == "changed":
        print(f"facet: lock screen file changed upstream; PIN auto-unlock not applied ({path})", file=sys.stderr)
        return 3
    if state == "patched":
        with open(path, "w", encoding="utf-8") as f:
            f.write(new)
    print(f"facet: lock screen {state}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
