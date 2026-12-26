#!/usr/bin/env python3
"""Starts the try-out stick in a pretend 4 GB tablet with a touch screen (QEMU) and uses it
with a finger. Pictures go to shots/. boot_test.py ISO [KERNEL INITRD LABEL]
With a kernel it starts that directly, with the system's messages in shots/serial.txt;
without, it starts the way the real tablet does (UEFI, from the stick)."""
import json
import os
import socket
import struct
import subprocess
import sys
import time

iso, rest = sys.argv[1], sys.argv[2:]
# Niri needs a graphics chip: QEMU's virgl, drawn by the test machine itself when it can.
node = next((d for d in ("/dev/dri/renderD128", "/dev/dri/renderD129") if os.path.exists(d)), None)
GPU = ["-device", "virtio-vga-gl,xres=1800,yres=1200", "-display", "egl-headless,rendernode=" + node, "-vnc", "127.0.0.1:7"] if node \
    else ["-device", "virtio-vga,xres=1800,yres=1200", "-display", "none"]
print("graphics:", GPU, flush=True)
name = "direct" if rest else "uefi"
os.makedirs("shots", exist_ok=True)
sock = "/tmp/qmp-%s.sock" % name
cmd = ["qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "2", "-m", "4096", "-machine", "q35,i8042=off",
       *GPU, "-device", "virtio-multitouch-pci",
       "-device", "qemu-xhci", "-drive", "if=none,id=stick,format=raw,readonly=on,file=" + iso, "-device", "usb-storage,drive=stick,removable=on",
       "-nic", "user,model=virtio-net-pci", "-audiodev", "none,id=a", "-device", "intel-hda", "-device", "hda-duplex,audiodev=a",
       "-qmp", "unix:%s,server,nowait" % sock, "-serial", "file:shots/serial-%s.txt" % name]
if rest:
    cmd += ["-kernel", rest[0], "-initrd", rest[1], "-append",
            "root=live:CDLABEL=%s enforcing=0 rd.live.image console=ttyS0 systemd.journald.forward_to_console=1 systemd.journald.max_level_console=info" % rest[2]]
else:
    subprocess.run(["cp", "/usr/share/OVMF/OVMF_VARS_4M.fd", "/tmp/vars.fd"], check=True)
    cmd += ["-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd", "-drive", "if=pflash,format=raw,file=/tmp/vars.fd"]
vm = subprocess.Popen(cmd)
for _ in range(50):
    time.sleep(0.2)
    if os.path.exists(sock):
        break
s = socket.socket(socket.AF_UNIX)
s.connect(sock)
f = s.makefile("rw")
f.readline()


def q(what, **a):
    f.write(json.dumps({"execute": what, "arguments": a}) + "\n")
    f.flush()
    while True:
        r = json.loads(f.readline())
        if "return" in r:
            return r["return"]
        if "error" in r:
            print("QMP", what, r["error"])
            return None


def vnc(path):
    """One picture over VNC (raw pixels): QEMU can't save a picture drawn by the graphics chip itself."""
    c = socket.create_connection(("127.0.0.1", 5907), timeout=20)

    def get(n):
        out = bytearray()
        while len(out) < n:
            d = c.recv(min(1 << 20, n - len(out)))
            if not d:
                raise OSError("VNC closed")
            out += d
        return bytes(out)
    get(12); c.sendall(b"RFB 003.008\n")
    get(get(1)[0]); c.sendall(b"\x01")
    get(4); c.sendall(b"\x01")
    w, h = struct.unpack(">HH", get(4)); get(16); get(struct.unpack(">I", get(4))[0])
    c.sendall(struct.pack(">BxxxBBBBHHHBBBxxx", 0, 32, 24, 0, 1, 255, 255, 255, 0, 8, 16))     # R, G, B, unused
    c.sendall(struct.pack(">BxHi", 2, 1, 0))
    c.sendall(struct.pack(">BBHHHH", 3, 0, 0, 0, w, h))
    img, left = bytearray(w * h * 4), w * h
    while left > 0:
        if get(1) != b"\x00":
            continue
        for _ in range(struct.unpack(">xH", get(3))[0]):
            x, y, rw, rh, _enc = struct.unpack(">HHHHi", get(12))
            px = get(rw * rh * 4)
            for i in range(rh):
                o = ((y + i) * w + x) * 4
                img[o:o + rw * 4] = px[i * rw * 4:(i + 1) * rw * 4]
            left -= rw * rh
    c.close()
    subprocess.run(["convert", "-size", "%dx%d" % (w, h), "-depth", "8", "rgba:-", "-alpha", "off", path], input=bytes(img), check=True)


def shot(n):
    p = os.path.abspath("shots/%s-%s.png" % (name, n))
    try:
        vnc(p) if node else q("screendump", filename=p, format="png")
    except (OSError, subprocess.CalledProcessError) as e:
        print("no picture:", e)
    print("shot", n, os.path.getsize(p) if os.path.exists(p) else "none", flush=True)


def ev(*e):
    q("input-send-event", events=list(e))


TID = [0]


def mtt(kind, x, y):
    # x, y: 0..1 of the screen. Lifting the finger is tracking id -1.
    TID[0] += kind == "begin"
    tid = -1 if kind == "end" else TID[0]
    out = [{"type": "mtt", "data": {"type": kind, "slot": 0, "tracking-id": tid, "axis": "x", "value": 0}}]
    if kind != "end":
        for ax, v in (("x", x), ("y", y)):
            out.append({"type": "mtt", "data": {"type": "data", "slot": 0, "tracking-id": tid, "axis": ax, "value": int(v * 0x7fff)}})
    ev(*out)


def swipe(x0, y0, x1, y1, steps=12, hold=0.0):
    mtt("begin", x0, y0)
    time.sleep(0.03 + hold)
    for i in range(1, steps + 1):
        mtt("update", x0 + (x1 - x0) * i / steps, y0 + (y1 - y0) * i / steps)
        time.sleep(0.02)
    mtt("end", x1, y1)


def tap(x, y, hold=0.0):
    mtt("begin", x, y)
    time.sleep(0.08 + hold)
    mtt("end", x, y)


q("qmp_capabilities")
for t in range(20, 241 if rest else 201, 20):
    time.sleep(20)
    shot("%03d" % t)
    if vm.poll() is not None:
        sys.exit("the pretend tablet stopped")
if rest:
    swipe(0.5, 0.985, 0.5, 0.6); time.sleep(4); shot("a-start-swipe-up")
    tap(0.25, 0.5); time.sleep(3); shot("b-tapped-start")
    for x, y in ((0.35, 0.75), (0.45, 0.75), (0.5, 0.83)):
        tap(x, y); time.sleep(0.4)
    time.sleep(2); shot("c-typed")
    swipe(0.999, 0.4, 0.7, 0.4); time.sleep(4); shot("d-swipe-from-right")
    swipe(0.999, 0.4, 0.7, 0.4); time.sleep(4); shot("e-swipe-from-right-again")
    tap(0.3, 0.1); time.sleep(3)
    swipe(0.001, 0.4, 0.3, 0.4); time.sleep(3); shot("f-swipe-from-left")
    tap(0.5, 0.5); time.sleep(2)
    tap(0.3, 0.3, hold=1.0); time.sleep(3); shot("g-held-finger")
    tap(0.336, 0.679); time.sleep(6); shot("h-locked")
    tap(0.5, 0.35); time.sleep(4); shot("i-lock-tapped")
    for x, y in ((0.333, 0.878), (0.236, 0.729), (0.317, 0.729), (0.397, 0.729), (0.236, 0.729), (0.252, 0.878)):      # vertex
        tap(x, y); time.sleep(0.4)
    time.sleep(1); shot("j-password-typed")
    tap(0.851, 0.955); time.sleep(6); shot("k-unlocked")
q("quit")
vm.wait(30)
