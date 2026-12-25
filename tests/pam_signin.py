#!/usr/bin/env python3
"""pam_signin.py SERVICE USER PASSWORD: sign in as greetd does (root, in the test container
only). Prints the session's environment and READY, then keeps it open for a minute."""
import ctypes as c
import ctypes.util
import sys
import time

P, L = c.CDLL("libpam.so.0"), c.CDLL(None)
L.calloc.restype = L.strdup.restype = c.c_void_p
L.calloc.argtypes, L.strdup.argtypes = [c.c_size_t] * 2, [c.c_char_p]


class Msg(c.Structure):
    _fields_ = [("style", c.c_int), ("text", c.c_char_p)]


class Resp(c.Structure):
    _fields_ = [("resp", c.c_void_p), ("code", c.c_int)]


CONV = c.CFUNCTYPE(c.c_int, c.c_int, c.POINTER(c.POINTER(Msg)), c.POINTER(c.POINTER(Resp)), c.c_void_p)


class Conv(c.Structure):
    _fields_ = [("conv", CONV), ("data", c.c_void_p)]


service, user, password = (a.encode() for a in sys.argv[1:4])
asked = []


def talk(n, msgs, out, _):
    a = L.calloc(n, c.sizeof(Resp))
    r = c.cast(a, c.POINTER(Resp))
    for i in range(n):
        asked.append((msgs[i].contents.style, msgs[i].contents.text))
        if msgs[i].contents.style in (1, 2):
            r[i].resp = L.strdup(password)
    out[0] = r
    return 0


conv, h = Conv(CONV(talk), None), c.c_void_p()
P.pam_strerror.restype = c.c_char_p
P.pam_getenvlist.restype = c.POINTER(c.c_char_p)


def step(name, code, must=True):
    print(name, code, P.pam_strerror(h, code).decode(), file=sys.stderr)
    if code and must:
        sys.exit(1)


step("start", P.pam_start(service, user, c.byref(conv), c.byref(h)))
step("authenticate", P.pam_authenticate(h, 0))
print("questions:", asked, file=sys.stderr)
if len([a for a in asked if a[0] in (1, 2)]) != 1:
    sys.exit("the password must be asked for exactly once")
step("account", P.pam_acct_mgmt(h, 0))
step("setcred", P.pam_setcred(h, 2), must=False)
for e in (b"XDG_SEAT=seat0", b"XDG_SESSION_CLASS=user", b"USER=" + user, b"LOGNAME=" + user, b"HOME=/home/" + user):
    P.pam_putenv(h, e)
step("open", P.pam_open_session(h, 0), must=False)       # (some modules can't work in a container)
i, env = 0, P.pam_getenvlist(h)
while env[i]:
    print(env[i].decode())
    i += 1
print("READY", flush=True)
time.sleep(60)
