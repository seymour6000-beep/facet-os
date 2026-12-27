#!/usr/bin/env python3
"""6.2.2: does the lock screen's password check really work? pam_lock.py USER PASSWORD [FOLDER]
Asks PAM exactly as Quickshell does (pam_start_confdir with Vertex's folder): the right
password must be let in and a wrong one must not. Exit code 0 when both are so."""
import ctypes
import ctypes.util
import sys

user, right = sys.argv[1], sys.argv[2]
folder = sys.argv[3] if len(sys.argv) > 3 else "/usr/share/vertex/pam"
pam = ctypes.CDLL(ctypes.util.find_library("pam") or "libpam.so.0")
libc = ctypes.CDLL(None)
libc.calloc.restype = libc.strdup.restype = ctypes.c_void_p


class Msg(ctypes.Structure):
    _fields_ = [("style", ctypes.c_int), ("msg", ctypes.c_char_p)]


class Resp(ctypes.Structure):
    _fields_ = [("resp", ctypes.c_void_p), ("code", ctypes.c_int)]


CONV = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_int, ctypes.POINTER(ctypes.POINTER(Msg)), ctypes.POINTER(ctypes.POINTER(Resp)), ctypes.c_void_p)


class Conv(ctypes.Structure):
    _fields_ = [("conv", CONV), ("data", ctypes.c_void_p)]


def check(password):
    def talk(n, _msgs, out, _data):
        p = ctypes.cast(libc.calloc(n, ctypes.sizeof(Resp)), ctypes.POINTER(Resp))
        for i in range(n):
            p[i].resp = libc.strdup(password.encode())
        out[0] = p
        return 0
    conv, h = Conv(CONV(talk), None), ctypes.c_void_p()
    r = pam.pam_start_confdir(b"vertex-lock", user.encode(), ctypes.byref(conv), folder.encode(), ctypes.byref(h))
    if r == 0:
        r = pam.pam_authenticate(h, 0)
        pam.pam_end(h, r)
    return r


good, bad = check(right), check(right + "x")
print("right password: %s, wrong password: %s" % ("let in" if good == 0 else "refused (%d)" % good, "LET IN" if bad == 0 else "refused"))
sys.exit(0 if good == 0 and bad != 0 else 1)
