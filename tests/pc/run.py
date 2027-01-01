#!/usr/bin/env python3
"""Start a virtual PC from a disk, follow the tester inside it (agent.sh), type the
password at the sign-in screen, take pictures. usage: run.py DISK NAME SHOTDIR"""
import json, os, re, socket, subprocess, sys, time
disk, name, shots = sys.argv[1:4]
os.makedirs(shots, exist_ok=True)
w = "/tmp/vm-" + name; os.makedirs(w, exist_ok=True)
log = w + "/agent.log"; open(log, "w").close()
subprocess.run(["cp", "/usr/share/OVMF/OVMF_VARS_4M.fd", w + "/vars.fd"], check=True)
X = {"up": ":71", "new": ":72"}.get(os.path.basename(disk)[:-4], ":73")
xv = subprocess.Popen(["Xvfb", X, "-screen", "0", "1920x1080x24", "+extension", "GLX"], stderr=subprocess.DEVNULL); time.sleep(3)
os.environ.update(DISPLAY=X, LIBGL_ALWAYS_SOFTWARE="1", GDK_BACKEND="x11")
q = subprocess.Popen(["qemu-system-x86_64", "-enable-kvm", "-machine", "q35", "-cpu", "host", "-smp", "4", "-m", "7G",
    "-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd", "-drive", "if=pflash,format=raw,file=%s/vars.fd" % w,
    "-drive", "file=%s,format=raw,if=virtio,cache=unsafe,discard=unmap" % disk, "-device", "virtio-vga-gl,xres=1920,yres=1080",
    "-device", "intel-hda", "-audiodev", "none,id=a", "-device", "hda-duplex,audiodev=a", "-netdev", "user,id=n", "-device", "virtio-net-pci,netdev=n",
    "-device", "qemu-xhci", "-device", "usb-kbd", "-device", "usb-tablet", "-device", "virtio-rng-pci",
    "-device", "virtio-serial", "-chardev", "file,id=t,path=" + log, "-device", "virtserialport,chardev=t,name=alloy.test",
    "-serial", "file:%s/serial.log" % w, "-qmp", "unix:%s/qmp,server,nowait" % w, "-display", "gtk,gl=on,show-menubar=off,full-screen=on"])
for _ in range(50):
    if os.path.exists(w + "/qmp"): break
    time.sleep(.2)
s = socket.socket(socket.AF_UNIX); s.connect(w + "/qmp"); f = s.makefile("rw")
def cmd(c, **a):
    f.write(json.dumps({"execute": c, "arguments": a}) + "\n"); f.flush()
    while True:
        r = json.loads(f.readline())
        if "return" in r or "error" in r: return r
f.readline(); cmd("qmp_capabilities")
n = 0
def shot(what):
    global n; n += 1
    if n == 1:
        subprocess.run('for w in $(xdotool search --onlyvisible --name QEMU); do xdotool windowmove $w 0 0 windowsize $w 1920 1080; done', shell=True); time.sleep(6)
    p = "%s/%s-%02d-%s" % (shots, name, n, what)
    subprocess.run(["import", "-window", "root", "-resize", "1200x", "-quality", "62", p + ".jpg"])
def key(*k): cmd("send-key", keys=[{"type": "qcode", "data": x} for x in k]); time.sleep(.15)
def login():
    time.sleep(8); shot("signin"); key("shift"); time.sleep(1)
    for c in "alloytest1": key(c)
    time.sleep(1); shot("typed"); key("ret")
def starting():
    """the boot screen: a picture a second until the sign-in screen's turn, the ones that differ kept"""
    global n
    subprocess.run('for w in $(xdotool search --onlyvisible --name QEMU); do xdotool windowmove $w 0 0 windowsize $w 1920 1080; done', shell=True)
    was, n, t0 = "", 1, time.time()
    while time.time() - t0 < 90 and "READY-LOGIN" not in open(log, errors="replace").read() and n < 16:
        t = time.time(); p = w + "/boot.jpg"
        subprocess.run(["import", "-window", "root", "-resize", "960x", "-quality", "60", p])
        now = subprocess.run(["convert", p, "-resize", "24x14!", "-colors", "24", "-depth", "4", "gray:-"], capture_output=True).stdout
        if now != was: n += 1; subprocess.run(["cp", p, "%s/%s-%02d-starting-%ds.jpg" % (shots, name, n, t - t0)])
        was = now; time.sleep(max(0, 1 - (time.time() - t)))
if name == "fresh": time.sleep(2); starting()
end, seen, last, fails, done = time.time() + 100 * 60, 0, time.time(), 0, False
while time.time() < end and q.poll() is None:
    lines = open(log, errors="replace").read().split("\n")[:-1]
    for l in lines[seen:]:
        print(l, flush=True); last = time.time(); fails += "CHECK FAIL" in l
        if l.startswith("READY-LOGIN"): login()
        if l.startswith("UNLOCK"):
            key("shift"); time.sleep(1)
            for c in "alloytest1": key(c)
            time.sleep(1); key("ret")
        if l.startswith("SHOT "): shot(l.split()[1])
        if l.startswith("KEY "): key(*l.split()[1:])
        done |= l.startswith("DONE")
    seen = len(lines)
    if time.time() - last > 900: print("CHECK FAIL nothing heard for 15 minutes"); fails += 1; shot("stuck"); break
    time.sleep(1)
if q.poll() is None and done: time.sleep(20)
if q.poll() is None: q.kill()
if not done:
    print("CHECK FAIL never finished"); fails += 1
    print("\n".join(re.sub(r"\x1b[^A-Za-z]*[A-Za-z]", "", open(w + "/serial.log", errors="replace").read()).split("\n")[-120:]))
print("VM-RESULT %s: %d problems" % (name, fails)); sys.exit(1 if fails else 0)
