#!/usr/bin/python3 -I
"""Vertex 4.5: your own name, password and (Alloy 3.5) picture (Settings > Account).

  account.py info            {name, full, keyring: is there a KDE wallet that opens with your password}
  account.py name "Greg"     the name the sign-in screen, the lock screen and Start show
  account.py face FILE       your picture: a small square JPEG, already cut by Settings
  account.py face --off      back to your initial
  account.py password        reads {"old": ..., "new": ...} from standard input
  account.py keyring         opens the keyring's own "new password" box

It runs as you, with no extra rights. The name goes through the system's accounts
service and the password through the ordinary `passwd` command, so the system itself
checks your current password and decides whether the new one is good enough.
Passwords are never on a command line, in a file or in anything this prints.
"""
import json
import os
import pty
import pwd
import re
import select
import signal
import stat
import subprocess
import sys
import tempfile
import time

PASSWD = os.environ.get("FACET_PASSWD", "/usr/bin/passwd")
ME = pwd.getpwuid(os.getuid())
FACE_MAX = 1000 * 1000                      # the system's accounts service takes up to 1 MB


def out(obj):
    print(json.dumps(obj))
    return 0 if obj.get("ok", True) else 1


def fail(msg):
    return out({"ok": False, "error": msg})


def keyring():
    data = os.environ.get("XDG_DATA_HOME") or os.path.join(os.path.expanduser("~"), ".local/share")
    return os.path.isfile(os.path.join(data, "kwalletd", "kdewallet.kwl"))


def info():
    return out({"name": ME.pw_name, "full": ME.pw_gecos.split(",")[0].strip() or ME.pw_name, "keyring": keyring()})


def set_name(name):
    name = " ".join(name.split())
    # these end a field in the system's list of accounts
    if not name or len(name) > 40 or not name.isprintable() or re.search(r"[:,=\\\"]", name):
        return fail("Use up to 40 letters, numbers and spaces.")
    try:
        r = subprocess.run(["busctl", "call", "org.freedesktop.Accounts", "/org/freedesktop/Accounts/User%d" % ME.pw_uid,
                            "org.freedesktop.Accounts.User", "SetRealName", "s", "--", name], capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired):
        return fail("Couldn't change your name.")
    return out({"ok": True, "full": name}) if r.returncode == 0 else fail("Couldn't change your name.")


def put(path, data):
    """Write it beside the old one, then swap them: nobody sees half a picture."""
    fd, tmp = tempfile.mkstemp(prefix="." + ME.pw_name + "-face-", dir=os.path.dirname(path))
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        os.chmod(tmp, 0o644)
        os.replace(tmp, path)
    except OSError:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def set_face(src):
    """Your own copy, one where the sign-in screen can see it, and one for KDE's apps."""
    data = None
    if src is not None:
        try:
            fd = os.open(src, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
            with os.fdopen(fd, "rb") as f:
                if not stat.S_ISREG(os.fstat(fd).st_mode):
                    return fail("That isn't a picture.")
                data = f.read(FACE_MAX + 1)
        except OSError:
            return fail("Couldn't read that picture.")
        if len(data) > FACE_MAX or not data.startswith(b"\xff\xd8\xff"):
            return fail("Couldn't use that picture.")
    mine = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.join(os.path.expanduser("~"), ".local/share"), "alloy", "face.jpg")
    share = os.path.join(os.environ.get("VERTEX_ACCENT_SHARE") or "/var/lib/vertex/accent", ME.pw_name + ".face.jpg")
    shown = True                            # on the sign-in screen too?
    for path in (mine, share):
        try:
            if data is None:
                os.unlink(path)
            else:
                if path == mine:
                    os.makedirs(os.path.dirname(path), exist_ok=True)
                put(path, data)
        except FileNotFoundError:
            shown = shown and data is None
        except OSError:
            if path == mine:
                return fail("Couldn't save your picture.")
            shown = False
    try:
        subprocess.run(["busctl", "call", "org.freedesktop.Accounts", "/org/freedesktop/Accounts/User%d" % ME.pw_uid,
                        "org.freedesktop.Accounts.User", "SetIconFile", "s", mine if data is not None else ""], capture_output=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired):
        pass                                # only KDE's own pages would miss it
    return out({"ok": True, "signin": shown})


def reason(text, asked):
    """Why passwd said no, in plain words. Only its own messages are used, never what was typed."""
    t = text.lower()
    m = re.search(r"bad password: ([^\r\n]+)", t)
    if m:
        why = m.group(1).strip()
        for part, words in (("shorter than", "It's too short. Use at least 8 characters."), ("too short", "It's too short. Use at least 8 characters."),
                            ("dictionary", "It's too easy to guess. Try a few words together, or mix in numbers."),
                            ("too similar", "It's too much like the old one."), ("same as the old", "That's the password you have now."),
                            ("user name", "It can't have your user name in it."), ("palindrome", "It reads the same backwards. Try another one."),
                            ("too simplistic", "It's too simple. Mix letters and numbers."), ("different characters", "Use more different letters and numbers.")):
            if part in why:
                return words
        return "The system won't take that password. Try a longer one."
    if asked < 2:                           # it never got as far as the new one
        return "Your current password isn't right."
    if "longer password" in t:
        return "It's too short. Use at least 8 characters."
    if "already used" in t or "already been used" in t:
        return "You've had that password before. Pick a new one."
    if "wait longer" in t:
        return "It was changed very recently. Try again later."
    return "The password wasn't changed."


def change(old, new):
    if not old:
        return fail("Type your current password first.")
    if not new or not new.isprintable() or len(new) > 200 or not old.isprintable() or len(old) > 200:
        return fail("Use ordinary letters, numbers and symbols.")
    if new == old:
        return fail("That's the password you have now.")
    pid, fd = pty.fork()
    if pid == 0:
        try:
            os.execve(PASSWD, ["passwd"], {"LC_ALL": "C", "PATH": "/usr/bin:/bin", "TERM": "dumb"})
        finally:
            os._exit(127)
    seen, chunk, asked, status = "", "", 0, None
    end = time.monotonic() + 40
    try:
        while time.monotonic() < end:
            if not select.select([fd], [], [], 0.5)[0]:
                continue
            try:
                data = os.read(fd, 4096)
            except OSError:
                break                       # it's done
            if not data:
                break
            chunk += data.decode("utf-8", "replace")
            last = chunk.replace("\r", "\n").split("\n")[-1].lower()
            if not re.search(r"password.*:\s*$", last):
                continue
            seen += chunk
            chunk = ""
            # current, new, new again. Any other question, or one out of turn (it asks for a
            # new one again after turning one down), and we stop.
            kind = "again" if re.search(r"re-?type|re-?enter|again|confirm", last) else "new" if "new" in last else "old"
            if kind != ("old", "new", "again")[asked] if asked < 3 else True:
                break
            asked += 1
            time.sleep(0.05)
            os.write(fd, ((old if kind == "old" else new) + "\n").encode("utf-8"))
        seen += chunk
    finally:
        try:
            done, status = os.waitpid(pid, os.WNOHANG)
            if not done:
                # finished talking: give it a moment to end by itself after the last answer
                for _ in range(50 if asked == 3 else 1):
                    time.sleep(0.1)
                    done, status = os.waitpid(pid, os.WNOHANG)
                    if done:
                        break
                else:
                    os.kill(pid, signal.SIGKILL)
                    status = os.waitpid(pid, 0)[1]
        except ChildProcessError:
            pass
        os.close(fd)
    if asked == 3 and status is not None and os.waitstatus_to_exitcode(status) == 0:
        return out({"ok": True, "keyring": keyring()})
    return fail(reason(seen, asked))


def open_keyring():
    try:
        r = subprocess.run(["busctl", "--user", "--timeout=300", "call", "org.kde.kwalletd6", "/modules/kwalletd6", "org.kde.KWallet",
                            "changePassword", "sxs", "kdewallet", "0", "Alloy Settings"], capture_output=True, timeout=310)
        ok = r.returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        ok = False
    return out({"ok": True}) if ok else fail("The keyring didn't answer. If it asks for a password later, use your old one.")


def main(argv):
    if argv == ["info"]:
        return info()
    if len(argv) == 2 and argv[0] == "name":
        return set_name(argv[1])
    if len(argv) == 2 and argv[0] == "face":
        return set_face(None if argv[1] == "--off" else argv[1])
    if argv == ["password"]:
        try:
            d = json.loads(sys.stdin.readline(5000))
            old, new = d["old"], d["new"]
            if not isinstance(old, str) or not isinstance(new, str):
                raise ValueError
        except (ValueError, KeyError, TypeError):
            return fail("The password wasn't changed.")
        return change(old, new)
    if argv == ["keyring"]:
        return open_keyring()
    print(__doc__.strip(), file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
