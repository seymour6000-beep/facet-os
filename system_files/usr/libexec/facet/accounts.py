#!/usr/bin/python3 -I
"""Facet accounts helper (1.3.3).

  accounts list                     JSON list of the people accounts on this PC (no password needed)
  pkexec accounts remove NAME       remove an EMPTY extra account (asks for your password)

An account is only removed when ALL of these are true:
  - it isn't you, and it isn't root or a system account
  - nobody is signed in to it right now
  - you are an administrator, so the PC keeps one
  - its home folder holds nothing of its own: no files in Desktop, Documents,
    Downloads, Music, Pictures, Videos or elsewhere (only the hidden settings
    every new account gets), and under 200 MB in all
Its home folder is backed up first to /var/lib/facet/removed-accounts.
"""
import grp
import json
import os
import pwd
import re
import subprocess
import sys
import tarfile
import time

ROOT = os.environ.get("FACET_ROOT", "") if os.environ.get("FACET_TEST") == "1" else ""
BACKUP = ROOT + "/var/lib/facet/removed-accounts"
NAME_RE = re.compile(r"^[a-z_][a-z0-9_.-]{0,31}$")
LIMIT = 200 * 1024 * 1024


def people():
    out = []
    for p in pwd.getpwall():
        if 1000 <= p.pw_uid < 60000 and not p.pw_shell.endswith(("nologin", "false")):
            out.append(p)
    return out


def signed_in_users():
    try:
        r = subprocess.run(["loginctl", "list-users", "--no-legend"], capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.SubprocessError):
        return None
    if r.returncode != 0:
        return None
    return {line.split()[1] for line in r.stdout.splitlines() if len(line.split()) >= 2}


def is_admin(name):
    try:
        return name in grp.getgrnam("wheel").gr_mem or pwd.getpwnam(name).pw_gid == grp.getgrnam("wheel").gr_gid
    except KeyError:
        return False


def own_files(home):
    """(count of the account's own files, total bytes). Hidden files at the top of
    the home folder (settings every new account gets) don't count as its own."""
    count, total = 0, 0
    for dirpath, dirnames, filenames in os.walk(ROOT + home):
        rel = os.path.relpath(dirpath, ROOT + home)
        top_hidden = rel != "." and rel.split(os.sep)[0].startswith(".")
        for f in filenames:
            try:
                total += os.lstat(os.path.join(dirpath, f)).st_size
            except OSError:
                pass
            if not top_hidden and not (rel == "." and f.startswith(".")):
                count += 1
        if total > LIMIT:
            break
    return count, total


def cmd_list(me):
    on = signed_in_users() or set()
    rows = []
    for p in people():
        rows.append({"name": p.pw_name, "full": (p.pw_gecos or "").split(",")[0] or p.pw_name,
                     "you": p.pw_name == me, "signed_in": p.pw_name in on, "admin": is_admin(p.pw_name)})
    print(json.dumps(rows))
    return 0


def fail(msg):
    print(json.dumps({"ok": False, "message": msg}))
    return 1


def cmd_remove(name):
    uid = os.environ.get("PKEXEC_UID")
    if uid is None or not uid.isdigit():
        return fail("This must be run through Vertex Settings.")
    try:
        me = pwd.getpwuid(int(uid)).pw_name
    except KeyError:
        return fail("Unknown account.")
    if not NAME_RE.match(name):
        return fail("That isn't an account name.")
    try:
        p = pwd.getpwnam(name)
    except KeyError:
        return fail("There's no account called " + name + ".")
    if name == me:
        return fail("You can't remove the account you're using.")
    if not (1000 <= p.pw_uid < 60000) or p.pw_shell.endswith(("nologin", "false")):
        return fail("That's a system account, so Vertex leaves it alone.")
    if not is_admin(me):
        return fail("Only an administrator can remove accounts.")
    on = signed_in_users()
    if on is None or name in on:
        return fail(name + " is signed in right now. Restart the PC and try again.")
    count, total = own_files(p.pw_dir)
    if count > 0 or total > LIMIT:
        return fail(name + " has its own files (" + str(count) + "), so Vertex won't remove it.")
    os.makedirs(BACKUP, mode=0o700, exist_ok=True)
    backup = os.path.join(BACKUP, name + "-" + time.strftime("%Y%m%d-%H%M%S") + ".tar.gz")
    if os.path.isdir(ROOT + p.pw_dir):
        with tarfile.open(backup, "w:gz") as t:
            t.add(ROOT + p.pw_dir, arcname=name)
        os.chmod(backup, 0o600)
    r = subprocess.run(["userdel", "-r", name], capture_output=True, text=True)
    if r.returncode not in (0, 12):   # 12 = home folder already gone
        return fail("Couldn't remove " + name + ": " + r.stderr.strip()[:200])
    print(json.dumps({"ok": True, "message": name + " was removed. A backup of its (empty) folder is in " + BACKUP + "."}))
    return 0


def main(argv):
    if argv[1:] == ["list"]:
        return cmd_list(pwd.getpwuid(os.getuid()).pw_name)
    if len(argv) == 3 and argv[1] == "remove":
        return cmd_remove(argv[2])
    print(__doc__.strip(), file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
