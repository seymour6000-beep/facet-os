"""Asks ghcr.io for every piece of an image, the way a PC downloads it: the first byte of each
one must really arrive. usage: pieces.py OWNER/NAME TAG   (exit 1 if a piece is missing for good)"""
import json, sys, time, urllib.request as U
name, tag = sys.argv[1:3]
R = "https://ghcr.io/v2/" + name


class NoAuth(U.HTTPRedirectHandler):
    def redirect_request(self, *a):
        r = super().redirect_request(*a)
        if r: r.headers.pop("Authorization", None)
        return r


op = U.build_opener(NoAuth)


def token(): return json.load(op.open("https://ghcr.io/token?scope=repository:%s:pull" % name, timeout=30))["token"]


def get(path, **h): return op.open(U.Request(R + path, headers={"Authorization": "Bearer " + T, **h}), timeout=60)


bad = []
for round_ in range(6):
    T = token()
    r = get("/manifests/" + tag, Accept="application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json")
    m = json.load(r); ds = [m["config"]] + m["layers"]; bad = []
    for d in ds:
        try:
            x = get("/blobs/" + d["digest"], Range="bytes=0-0"); x.read(1); x.close()
        except Exception as e: bad.append("%s %s MB: %s" % (d["digest"], d["size"] >> 20, e))
    print("PIECES round %d: %s %s, %d pieces, %d missing" % (round_ + 1, tag, r.headers.get("docker-content-digest"), len(ds), len(bad)), flush=True)
    for b in bad: print("  MISSING", b, flush=True)
    if not bad and round_ >= 2: break
    time.sleep(30)
sys.exit(bool(bad))
