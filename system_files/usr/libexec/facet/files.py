#!/usr/bin/python3 -I
"""Vertex Files helper (4.0). Runs as you, does one thing per call and prints
JSON. Paths are passed as separate arguments (never through a shell).

  files.py drives                 your drives: {name, path, icon, free, size, readonly,
                                  eject (a USB stick), dev (plugged in, not open yet)}
  files.py mount DEV              open a USB drive that's plugged in: {ok, path}
  files.py eject PATH             everything written, closed and safe to unplug
  files.py undo KIND FROM TO...   take back what a command here did. The commands say what in
                                  "undo": {kind, pairs: [[from, to], ...]}
  files.py drop DEST SRC...       can these be dropped here? {ok, items} (nothing is changed)
  files.py search ROOT QUERY      files and folders under ROOT whose name has QUERY
                                  (hidden folders skipped, at most 400, 8 levels)
  files.py copy DEST SRC...       copy into folder DEST ("name (2)" if taken)
  files.py move DEST SRC...       move into folder DEST
  files.py trash SRC...           to the Trash (never deletes for good)
  files.py rename SRC NEWNAME     rename in place (a plain name, no slashes)
  files.py mkdir PARENT NAME      a new folder ("New folder", "New folder (2)"…)
  files.py info PATH              size (folders: total), items, dates, kind
  files.py what PATH              is it there? {ok, path, exists, dir, parent, writable} (quick; for
                                  the Open and Save windows. parent: its folder is there;
                                  writable: something can be saved there)
"""
import errno
import json
import os
import re
import shutil
import subprocess
import sys
from urllib.parse import unquote_to_bytes

MAX_RESULTS = 400
MAX_DEPTH = 8


def out(obj):
    print(json.dumps(obj))


def fail(msg, code=1):
    out({"ok": False, "error": msg})
    sys.exit(code)


def real(p):
    if not isinstance(p, str) or not p.startswith("/") or "\0" in p:
        fail("not a full path", 2)
    return os.path.normpath(p)


def plain_name(n):
    n = (n or "").strip()
    if not n or n in (".", "..") or "/" in n or "\0" in n or len(n.encode()) > 255:
        fail("That name can't be used.", 2)
    return n


def free_name(folder, name):
    """name, or "name (2)", "name (3)"… if it's taken (the extension kept)."""
    if not os.path.lexists(os.path.join(folder, name)):
        return name
    stem, ext = os.path.splitext(name)
    if stem == "" or name.startswith(".") and ext == name:
        stem, ext = name, ""
    i = 2
    while os.path.lexists(os.path.join(folder, "%s (%d)%s" % (stem, i, ext))):
        i += 1
    return "%s (%d)%s" % (stem, i, ext)


def same_but_case(s, t):
    """photo.jpg -> Photo.jpg on a USB stick, where both names are the same file."""
    a, b = os.lstat(s), os.lstat(t)
    return s.lower() == t.lower() and (a.st_dev, a.st_ino) == (b.st_dev, b.st_ino) and (a.st_nlink == 1 or os.path.isdir(s))


def block_devices():
    try:
        r = subprocess.run(["lsblk", "-J", "-l", "-b", "-o", "NAME,PATH,PKNAME,TYPE,TRAN,FSTYPE,LABEL,RM,SIZE,MOUNTPOINTS"],
                           capture_output=True, text=True, timeout=10)
        return json.loads(r.stdout).get("blockdevices", []) if r.returncode == 0 else []
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return []


def disk_of(d, by_name):
    for _ in range(10):
        parent = by_name.get(d.get("pkname") or "")
        if not parent:
            break
        d = parent
    return d


FILESYSTEMS = {"vfat", "exfat", "ntfs", "ntfs3", "ext2", "ext3", "ext4", "btrfs", "xfs", "f2fs", "iso9660", "udf"}
SYSTEM = {"/", "/sysroot", "/boot", "/boot/efi", "/usr", "/etc", "/var", "/var/home", "/home"}


def usb_parts(devs):
    """The parts of drives you can unplug: {device: (part, its disk)}. Goes by how the
    drive is connected (USB) or whether its card comes out, never by where it's mounted:
    your other built-in drives sit under /run/media too. A drive the system runs from
    never counts, even on USB."""
    by_name = {d.get("name"): d for d in devs}
    busy = {disk_of(d, by_name).get("name") for d in devs if set(d.get("mountpoints") or []) & SYSTEM}
    res = {}
    for d in devs:
        if d.get("type") not in ("part", "disk") or (d.get("fstype") or "").lower() not in FILESYSTEMS:
            continue
        disk = disk_of(d, by_name)
        if disk.get("name") in busy or not (disk.get("tran") == "usb" or disk.get("rm") in (True, 1, "1")) \
                or disk.get("tran") in ("sata", "ata", "nvme"):         # built in, whatever its flags say
            continue
        res[d.get("path")] = (d, disk)
    # an installer stick can look like one big disc and like its parts: the parts count
    split = {its.get("name") for d, its in res.values() if d.get("type") == "part"}
    return {k: v for k, v in res.items() if v[0].get("type") == "part" or v[1].get("name") not in split}


def unescape(p):
    """/proc/self/mounts writes a space, tab, new line or backslash as \\040 and so on."""
    return re.sub(r"\\([0-7]{3})", lambda m: chr(int(m.group(1), 8)), p)


def drives():
    home = os.path.expanduser("~")
    res = []
    usb = usb_parts(block_devices())

    def add(name, path, icon, readonly=False, eject=False):
        try:
            st = os.statvfs(path)
        except OSError:
            return
        res.append({"name": name, "path": path, "icon": icon, "readonly": readonly, "eject": eject,
                    "size": st.f_blocks * st.f_frsize, "free": st.f_bavail * st.f_frsize})

    add("This PC", home, "drive-harddisk")
    seen = set()
    try:
        with open("/proc/self/mounts") as f:
            mounts = [l.split() for l in f]
    except OSError:
        mounts = []
    user = os.environ.get("USER") or ""
    roots = ["/run/media/%s/" % user, "/var/mnt/", "/mnt/", "/media/"]
    for m in mounts:
        if len(m) < 4:
            continue
        path = unescape(m[1])
        if path in seen or not any(path.startswith(r) for r in roots):
            continue
        seen.add(path)
        ro = "ro" in m[3].split(",")
        stick = any(path in (d.get("mountpoints") or []) for d, _ in usb.values())
        add(os.path.basename(path) or path, path, "drive-removable-media" if stick else "drive-harddisk", ro, stick)
    # plugged in, but nothing has opened it yet
    for dev, (d, _) in usb.items():
        if not any(d.get("mountpoints") or []):
            res.append({"name": d.get("label") or "USB drive", "path": "", "dev": dev, "icon": "drive-removable-media",
                        "readonly": False, "eject": False, "size": int(d.get("size") or 0), "free": 0})
    return res


def udisks(*args):
    try:
        return subprocess.run(["udisksctl", *args, "--no-user-interaction"], capture_output=True, text=True, timeout=90)
    except (OSError, subprocess.TimeoutExpired) as e:
        return subprocess.CompletedProcess(args, 1, "", str(e))


def mount(dev):
    part = usb_parts(block_devices()).get(dev)
    if not part:
        fail("That drive isn't plugged in any more.")
    if not any(part[0].get("mountpoints") or []):
        r = udisks("mount", "-b", dev)
        if r.returncode != 0:
            fail("Couldn't open that drive.")
    for d in block_devices():
        if d.get("path") == dev and any(d.get("mountpoints") or []):
            return {"ok": True, "path": next(m for m in d["mountpoints"] if m)}
    fail("Couldn't open that drive.")


def eject(path):
    """Close the drive this folder is on, all of it (a stick can have several parts). udisks
    writes everything out first and refuses while a file is still open; then nothing is forced."""
    path = real(path)
    usb = usb_parts(block_devices())
    here = next((p for p in usb.values() if path in (p[0].get("mountpoints") or [])), None)
    if not here:
        fail("That isn't a drive you can eject.")
    disk = here[1]
    for dev, (d, its) in usb.items():
        if its.get("name") != disk.get("name") or not any(d.get("mountpoints") or []):
            continue
        r = udisks("unmount", "-b", dev)
        if r.returncode != 0:
            busy = "busy" in (r.stderr or "").lower()
            fail("Something on it is still open. Close it and try again." if busy else "Couldn't eject it. Try again in a moment.")
    # look again: a locked part opened by hand, or one open in two places, is still in use
    now = block_devices()
    by_name = {d.get("name"): d for d in now}
    if any(any(d.get("mountpoints") or []) and disk_of(d, by_name).get("name") == disk.get("name") for d in now):
        fail("Part of it is still open. Close it and try again.")
    # a USB hard drive also stops spinning. Sticks and cards only close: turning off a
    # built-in card reader would lose it until the next restart.
    if disk.get("tran") == "usb" and disk.get("rm") in (False, 0, "0"):
        udisks("power-off", "-b", disk.get("path"))
    return {"ok": True}


def droppable(dest, srcs):
    """What of this would really go into DEST: not things that are there already, or a
    folder into itself. The window asks "Move or copy?" only if something is left."""
    dest = real(dest)
    if not os.path.isdir(dest):
        fail("You can't drop things there.")
    rd = os.path.realpath(dest)
    items = []
    for s in srcs:
        s = real(s)
        rs = os.path.realpath(s)
        if not os.path.lexists(s) or os.path.realpath(os.path.dirname(s)) == rd:
            continue
        if os.path.isdir(s) and not os.path.islink(s) and (rd == rs or rd.startswith(rs.rstrip("/") + "/")):
            continue
        if s not in items:
            items.append(s)
    return {"ok": True, "items": items, "writable": os.access(dest, os.W_OK)}


def search(root, query):
    q = query.lower().strip()
    found = []
    if not q:
        return found
    base_depth = root.rstrip("/").count("/")
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if not d.startswith("."))
        if dirpath.count("/") - base_depth >= MAX_DEPTH:
            dirnames[:] = []
        for name in dirnames + sorted(f for f in filenames if not f.startswith(".")):
            if q in name.lower():
                p = os.path.join(dirpath, name)
                try:
                    st = os.stat(p)
                except OSError:
                    continue
                found.append({"name": name, "path": p, "dir": os.path.isdir(p),
                              "size": st.st_size, "mtime": int(st.st_mtime), "in": dirpath})
                if len(found) >= MAX_RESULTS:
                    return found
    return found


def copy_file(s, t, follow_symlinks=True):
    """Like shutil.copy2, but a USB stick (FAT, exFAT) that can't keep a file's
    permissions is no reason to call the copy failed. A file that stops half way
    (a full drive) is taken away again: it would look whole."""
    if os.path.lexists(t):
        raise FileExistsError(errno.EEXIST, "already there", t)
    try:
        shutil.copyfile(s, t, follow_symlinks=follow_symlinks)
    except OSError:
        if os.path.isfile(t):
            os.unlink(t)
        raise
    try:
        shutil.copystat(s, t, follow_symlinks=follow_symlinks)
    except OSError:
        pass
    return t


def copy_folder(s, t):
    """All of it, or an error (the caller then keeps the original). The new folder and
    everything in it must be new: a USB stick takes "A.txt" and "a.txt" for one name,
    and the second would quietly write over the first."""
    os.mkdir(t)
    problem = None
    with os.scandir(s) as entries:
        for e in list(entries):
            try:
                if e.is_dir(follow_symlinks=False):
                    copy_folder(e.path, os.path.join(t, e.name))
                else:
                    copy_file(e.path, os.path.join(t, e.name), follow_symlinks=False)
            except OSError as err:
                problem = problem or err
    try:
        shutil.copystat(s, t)
    except OSError:
        pass                 # folder permissions a drive can't keep don't count
    if problem:
        raise problem


def flush(folder):
    """Really on the drive, not just in memory: a stick may be pulled out right after "Moved"."""
    try:
        return subprocess.run(["sync", "-f", folder], capture_output=True).returncode == 0
    except OSError:
        return False


def copy_any(s, target):
    """Copy a file, link or folder."""
    if os.path.isdir(s) and not os.path.islink(s):
        copy_folder(s, target)
    else:
        copy_file(s, target, follow_symlinks=False)


def move_any(s, target):
    """Rename; to another drive, copy it all first and only then take the original away."""
    try:
        os.rename(s, target)
        return
    except OSError as e:
        if e.errno != errno.EXDEV:
            raise
    copy_any(s, target)
    if not flush(os.path.dirname(target)):
        raise OSError(errno.EIO, "not written to the drive")       # keep the original
    if os.path.isdir(s) and not os.path.islink(s):
        shutil.rmtree(s)
    else:
        os.unlink(s)


def transfer(kind, dest, srcs):
    dest = real(dest)
    if not os.path.isdir(dest):
        fail("That folder isn't there any more.")
    done, errors, pairs = [], [], []
    for s in srcs:
        s = real(s)
        if not os.path.lexists(s):
            errors.append(os.path.basename(s))
            continue
        # never into itself
        rs, rd = os.path.realpath(s), os.path.realpath(dest)
        if os.path.isdir(s) and not os.path.islink(s) and (rd == rs or rd.startswith(rs.rstrip("/") + "/")):
            errors.append(os.path.basename(s))
            continue
        if kind == "move" and os.path.dirname(s) == dest:
            continue                       # already there
        target = os.path.join(dest, free_name(dest, os.path.basename(s)))
        try:
            (copy_any if kind == "copy" else move_any)(s, target)
            done.append(target)
            pairs.append([s, target])
        except OSError:
            errors.append(os.path.basename(s))
    if kind == "copy" and done:
        flush(dest)
    return {"ok": not errors, "done": done, "failed": errors, "undo": {"kind": kind, "pairs": pairs}}


def trash_folders(p):
    """The trash folders something at P can land in: yours, and the ones on its own drive."""
    data = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    res = [(os.path.join(data, "Trash"), None)]
    top = os.path.dirname(p)
    while not os.path.ismount(top) and top != "/":
        top = os.path.dirname(top)
    uid = str(os.getuid())
    return res + [(os.path.join(top, ".Trash", uid), top), (os.path.join(top, ".Trash-" + uid), top)]


def trash_notes(folder):
    try:
        return {n for n in os.listdir(os.path.join(folder, "info")) if n.endswith(".trashinfo")}
    except OSError:
        return set()


def noted_path(folder, top, note):
    """Where a thing in the trash came from, by its note."""
    try:
        with open(os.path.join(folder, "info", note), encoding="utf-8", errors="surrogateescape") as f:
            for line in f:
                if line.startswith("Path="):
                    p = os.fsdecode(unquote_to_bytes(line[5:].rstrip("\n")))
                    return os.path.normpath(p if p.startswith("/") else os.path.join(top or "/", p))
    except OSError:
        pass
    return None


def trash(srcs):
    done, errors, pairs = [], [], []
    for s in srcs:
        s = real(s)
        before = {f: trash_notes(f) for f, _ in trash_folders(s)}
        r = subprocess.run(["gio", "trash", "--", s], capture_output=True)
        (done if r.returncode == 0 else errors).append(os.path.basename(s))
        if r.returncode != 0:
            continue
        # which one is it in there? the new note that names it (so it can be put back)
        for f, top in trash_folders(s):
            for n in trash_notes(f) - before[f]:
                got = noted_path(f, top, n)
                if got and os.path.realpath(os.path.dirname(got)) == os.path.realpath(os.path.dirname(s)) and os.path.basename(got) == os.path.basename(s):
                    pairs.append([s, os.path.join(f, "files", n[:-10])])
    return {"ok": not errors, "done": done, "failed": errors, "undo": {"kind": "trash", "pairs": pairs}}


def undo(kind, pairs):
    """Take back what was just done. Nothing is ever replaced or deleted: things only move
    back to an empty place, copies go to the Trash, and a new folder goes only if it's empty."""
    done, errors = [], []
    for a, b in reversed(pairs):
        a, b = real(a) if a else "", real(b)
        name = os.path.basename(a or b)
        try:
            if kind == "copy":
                if not os.path.lexists(b):
                    continue                    # gone already
                if not trash([b])["ok"]:
                    raise OSError
            elif kind == "mkdir":
                os.rmdir(b)
            else:                               # move, rename, trash: B goes back to A
                if not os.path.lexists(b) or not os.path.isdir(os.path.dirname(a)) or (os.path.lexists(a) and not same_but_case(a, b)):
                    raise OSError
                if kind == "trash":
                    folder, note = os.path.dirname(os.path.dirname(b)), os.path.basename(b) + ".trashinfo"
                    top = next((t for f, t in trash_folders(a) if os.path.normpath(f) == folder), "")
                    if top == "" or noted_path(folder, top, note) is None:
                        raise OSError
                    move_any(b, a)
                    os.unlink(os.path.join(folder, "info", note))
                else:
                    move_any(b, a)
            done.append(name)
        except OSError:
            errors.append(name)
    return {"ok": not errors, "done": done, "failed": errors}


def info(p):
    p = real(p)
    st = os.lstat(p)
    total, items = st.st_size, 0
    if os.path.isdir(p):
        total = 0
        for dirpath, dirnames, filenames in os.walk(p):
            for f in filenames:
                items += 1
                try:
                    total += os.lstat(os.path.join(dirpath, f)).st_size
                except OSError:
                    pass
            items += len(dirnames)
            if items > 200000:
                break
    return {"ok": True, "size": total, "items": items, "mtime": int(st.st_mtime), "dir": os.path.isdir(p)}


def what(path):
    folder = os.path.dirname(path)
    exists = os.path.lexists(path)
    parent = os.path.isdir(folder)
    try:
        if parent and len(os.path.basename(path).encode()) > os.pathconf(folder, "PC_NAME_MAX"):
            fail("That name is too long.", 2)
    except (OSError, ValueError):
        pass
    return {"ok": True, "path": path, "exists": exists, "dir": os.path.isdir(path), "parent": parent,
            "writable": os.access(path, os.W_OK) if os.path.exists(path) else parent and os.access(folder, os.W_OK | os.X_OK)}


def main(argv):
    if len(argv) < 2:
        fail("usage", 2)
    cmd, args = argv[1], argv[2:]
    if cmd == "drives":
        out(drives())
    elif cmd == "mount" and len(args) == 1:
        out(mount(args[0]))
    elif cmd == "eject" and len(args) == 1:
        out(eject(args[0]))
    elif cmd == "drop" and len(args) >= 2:
        out(droppable(args[0], args[1:]))
    elif cmd == "search" and len(args) == 2:
        out(search(real(args[0]), args[1]))
    elif cmd in ("copy", "move") and len(args) >= 2:
        out(transfer(cmd, args[0], args[1:]))
    elif cmd == "undo" and len(args) >= 3 and len(args) % 2 and args[0] in ("move", "copy", "rename", "mkdir", "trash"):
        out(undo(args[0], list(zip(args[1::2], args[2::2]))))
    elif cmd == "trash" and args:
        out(trash(args))
    elif cmd == "rename" and len(args) == 2:
        s = real(args[0])
        n = plain_name(args[1])
        t = os.path.join(os.path.dirname(s), n)
        if os.path.lexists(t) and t != s and not same_but_case(s, t):
            fail("There's already something called “%s” here." % n)
        try:
            os.rename(s, t)
        except OSError:
            fail("Couldn't rename it.")
        out({"ok": True, "path": t, "undo": {"kind": "rename", "pairs": [[s, t]] if s != t else []}})
    elif cmd == "mkdir" and len(args) == 2:
        parent = real(args[0])
        n = free_name(parent, plain_name(args[1]))
        try:
            os.mkdir(os.path.join(parent, n))
        except OSError:
            fail("Couldn't make a folder here.")
        out({"ok": True, "path": os.path.join(parent, n), "undo": {"kind": "mkdir", "pairs": [["", os.path.join(parent, n)]]}})
    elif cmd == "what" and len(args) == 1:
        out(what(real(args[0])))
    elif cmd == "info" and len(args) == 1:
        try:
            out(info(args[0]))
        except OSError:
            fail("Couldn't read it.")
    else:
        fail("usage", 2)


if __name__ == "__main__":
    main(sys.argv)
