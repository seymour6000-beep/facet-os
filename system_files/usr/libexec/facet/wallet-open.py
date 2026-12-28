#!/usr/bin/env python3
"""wallet-open.py: opens the KDE Wallet (saved passwords) with your sign-in password, read
from stdin, the way the sign-in screen does (PAM, vertex-wallet), when the desktop was already
loaded before you typed it. Run as you, after the password was checked. Never prints it."""
import ctypes as c
import os
import pwd
import subprocess
import sys

PAM_DIR = os.environ.get("ALLOY_PAM_DIR", "/usr/share/vertex/pam")


class Msg(c.Structure):
    _fields_ = [("style", c.c_int), ("text", c.c_char_p)]


class Resp(c.Structure):
    _fields_ = [("resp", c.c_void_p), ("code", c.c_int)]


CONV = c.CFUNCTYPE(c.c_int, c.c_int, c.POINTER(c.POINTER(Msg)), c.POINTER(c.POINTER(Resp)), c.c_void_p)


class Conv(c.Structure):
    _fields_ = [("conv", CONV), ("data", c.c_void_p)]


def main():
    password = sys.stdin.buffer.readline().rstrip(b"\n")
    if not password:
        return 0
    pam, libc = c.CDLL("libpam.so.0"), c.CDLL(None)
    libc.calloc.restype = libc.strdup.restype = c.c_void_p
    libc.calloc.argtypes, libc.strdup.argtypes = [c.c_size_t] * 2, [c.c_char_p]

    def talk(n, msgs, out, _):
        a = libc.calloc(n, c.sizeof(Resp))
        r = c.cast(a, c.POINTER(Resp))
        for i in range(n):
            if msgs[i].contents.style in (1, 2):
                r[i].resp = libc.strdup(password)
        out[0] = r
        return 0

    conv, h = Conv(CONV(talk), None), c.c_void_p()
    pam.pam_getenv.restype = c.c_char_p
    user = pwd.getpwuid(os.getuid()).pw_name.encode()
    if pam.pam_start_confdir(b"vertex-wallet", user, c.byref(conv), PAM_DIR.encode(), c.byref(h)):
        return 1
    if os.environ.get("XDG_RUNTIME_DIR"):
        pam.pam_putenv(h, b"XDG_RUNTIME_DIR=" + os.environ["XDG_RUNTIME_DIR"].encode())
    print("auth", pam.pam_authenticate(h, 0), "session", pam.pam_open_session(h, 0), file=sys.stderr)
    sock = pam.pam_getenv(h, b"PAM_KWALLET5_LOGIN")
    # (no pam_end: that would be signing out)
    if not sock:
        return 1
    # the wallet waits for the desktop's settings, as at an ordinary sign-in (niri-startup)
    return subprocess.run(["/usr/libexec/pam_kwallet_init"], env=dict(os.environ, PAM_KWALLET5_LOGIN=sock.decode()), timeout=10,
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode


if __name__ == "__main__":
    code = main()
    sys.stderr.flush()
    os._exit(code)
