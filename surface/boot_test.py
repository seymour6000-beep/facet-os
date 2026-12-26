#!/usr/bin/env python3
"""Starts the try-out stick in a pretend 4 GB tablet with a touch screen (QEMU) and uses it
with a finger. Pictures go to shots/. boot_test.py ISO [KERNEL INITRD LABEL]
With a kernel it starts that directly, with the system's messages in shots/serial.txt;
without, it starts the way the real tablet does (UEFI, from the stick)."""
import json
import os
import socket
import subprocess
import sys
import time

iso, rest = sys.argv[1], sys.argv[2:]
# Niri needs a graphics chip: QEMU's virgl, drawn by the test machine itself when it can.
node = next((d for d in ("/dev/dri/renderD128", "/dev/dri/renderD129") if os.path.exists(d)), None)
GPU = ["-device", "virtio-vga-gl,xres=1800,yres=1200", "-display", "egl-headless,rendernode=" + node] if node \
    else ["-device", "virtio-vga,xres=1800,yres=1200", "-display", "none"]
print("graphics:", GPU, flush=True)
name = "direct" if rest else "uefi"
os.makedirs("shots", exist_ok=True)
sock = "/tmp/qmp-%s.sock" % name
cmd = ["qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "2", "-m", "4096", "-machine", "q35",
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


def shot(n):
    p = os.path.abspath("shots/%s-%s.png" % (name, n))
    q("screendump", filename=p, format="png")
    print("shot", n, os.path.getsize(p) if os.path.exists(p) else "none", flush=True)
    return os.path.getsize(p) if os.path.exists(p) else 0


def ev(*e):
    q("input-send-event", events=list(e))


def mtt(kind, x, y, tid=1):
    # x, y: 0..1 of the screen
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
    W, H = 1200.0, 800.0          # what the shell sees at the size it picks for this screen
    swipe(0.5, 0.985, 0.5, 0.6); time.sleep(4); shot("a-start-swipe-up")
    tap(0.5, 0.2); time.sleep(3); shot("b-tapped-search")
    tap(0.97, 0.05); time.sleep(3)
    swipe(0.999, 0.5, 0.7, 0.5); time.sleep(4); shot("c-deck-swipe-right-edge")
    tap(0.2, 0.2); time.sleep(2)
    swipe(0.001, 0.5, 0.3, 0.5); time.sleep(3); shot("d-overview-swipe-left-edge")
    tap(0.5, 0.5); time.sleep(2); shot("e-after")
    time.sleep(30); shot("f-rest")
q("quit")
vm.wait(30)
