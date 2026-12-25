#!/usr/bin/env python3
"""greetd-pam.py FILE: the sign-in rules (PAM) for greetd, with KDE Wallet opened by your
sign-in password. Prints the new file. (6.0.1; build.sh writes it to /etc/pam.d/greetd.)

The wallet's lines are "-…optional": if they fail or aren't there, signing in goes on.
They must come after the password check, which is why it can't be a plain "include" or end
early: a "substack" returns here afterwards, whether the password was right or not.
"""
import re
import sys

AUTH = "-auth       optional     pam_kwallet5.so"
# force_run: greetd doesn't say what kind of session it is until later, and the wallet
# skips anything it doesn't know to be a desktop
SESSION = "-session    optional     pam_kwallet5.so auto_start force_run"
CHECK = re.compile(r"^(-?auth\s+)(include|substack)(\s+(?:system-auth|password-auth|login|system-login|system-local-login)\b.*)$")


def patch(text):
    lines = [l for l in text.splitlines() if not re.match(r"^\s*-?(auth|session)\b.*\bpam_kwallet5?\.so\b", l)]
    at = [i for i, l in enumerate(lines) if CHECK.match(l)]
    if len(at) != 1:
        raise SystemExit("greetd-pam: this file doesn't check the password the way Vertex expects:\n" + text)
    m = CHECK.match(lines[at[0]])
    lines[at[0]] = m.group(1) + "substack" + m.group(3)
    lines.insert(at[0] + 1, AUTH)
    return "\n".join(lines + [SESSION]) + "\n"


if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8") as f:
        sys.stdout.write(patch(f.read()))
