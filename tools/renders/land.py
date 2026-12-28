from base import *
def rockmat(name, hz, snow=(1.0, 1.8), forest=None, rock=("3c3a3a", "7a7570"), low=None, hpow=1., snowk=.9):
    m, n = material(name); p = n.pos(); z = n.sep(p)[2]
    slope = n.sep(n("ShaderNodeNewGeometry", _out=1))[2]
    nz = n.noise(p, 3., 10); fine = n.noise(p, 26., 8)
    col = n.mix(n.step(nz, .3, .7), c3(rock[0]), c3(rock[1]))
    col = n.mix(n.m("MULTIPLY", n.step(fine, .45, .62), .45), col, c3(rock[0], .45))
    if forest:
        f = n.m("MULTIPLY", n.step(slope, .35, .62), n.m("SUBTRACT", 1., n.step(n.m("ADD", z, n.m("MULTIPLY", nz, .8)), forest[0], forest[1])))
        tree = n("ShaderNodeTexVoronoi", Vector=p, Scale=46.)
        col = n.mix(f, col, n.mix(n.step(tree, .1, .6), c3(forest[2], 1.7), c3(forest[2], .25)))
    s = n.m("MULTIPLY", n.step(n.m("ADD", slope, n.m("MULTIPLY", n.m("SUBTRACT", fine, .5), .35)), .56, .74), n.step(n.m("ADD", z, n.m("MULTIPLY", n.m("SUBTRACT", nz, .5), 1.4)), *snow))
    col = n.mix(n.m("MULTIPLY", s, 1.), col, (snowk, snowk, snowk * 1.02, 1))
    b = n("ShaderNodeBump", Strength=.55, Distance=.05, Height=n.m("ADD", fine, n.m("MULTIPLY", n.noise(p, 90., 6), .4)))
    sh = n("ShaderNodeBsdfPrincipled", Base_Color=col, Roughness=.85, Normal=b)
    n.end(haze(n, sh, hz[0], hz[1], low, hpow)); return m
def water(name, tint, rough=.03, bump=.02, scale=(1.5, 9), hz=None):
    m, n = material(name); p = n("ShaderNodeMapping", Vector=n.pos(), Scale=(scale[0], scale[1], 1))
    b = n("ShaderNodeBump", Strength=bump, Distance=.2, Height=n.noise(p, 1.4, 6))
    sh = n("ShaderNodeBsdfPrincipled", Base_Color=tint, Roughness=rough, IOR=1.33, Normal=b)
    if hz: sh = haze(n, sh, *hz)
    n.end(sh); return m
def range_mesh(seed, mat, size=44, z=7., cut=.21, amp=None, flip=False):
    h = terrain(seed)[8:-8, 8:-8]
    if flip: h = h[::-1, :]
    k = h.shape[0]; a = np.linspace(-size / 2, size / 2, k); X, Y = np.meshgrid(a, a)
    h = np.clip(h, .02, .75) - cut
    if amp is not None: h = h * amp(X, Y) 
    return grid("land", X, Y, h * z, mat), X, Y, h * z
def lake_world(hz, seed=7, height=5.2, forest=(.35, 1.2, "26352a"), snow=(.35, 1.5), low=(-.1, .7, .7), hpow=.55, dist=95., flip=False):
    def amp(X, Y):
        back = np.clip((Y + 2) / 15, 0, 1); side = np.clip((np.abs(X - .5) - 6.5 - .12 * (Y + 17)) / 9, 0, 1)
        k = np.maximum(back ** 1.3, side ** 1.5 * .8); return k * 1.75
    h = terrain(seed)[8:-8, 8:-8]
    if flip: h = h[:, ::-1]
    n = h.shape[0]; a = np.linspace(-22, 22, n); X, Y = np.meshgrid(a, a)
    H = np.clip(h, -.05, .75); H = (H - .1) * amp(X, Y) - .035
    grid("land", X, Y, H * height, rockmat("m", (hz, dist), snow=snow, forest=forest, low=low, hpow=hpow))
def flat(mat, r=300, z=0.): return grid("flat", *np.meshgrid(np.linspace(-r, r, 2), np.linspace(-r, r, 2)), np.full((2, 2), z), mat)
def firstlight(w, h, spp, out):
    reset(w, h, spp, exposure=.45); hz = c3("d8a99a", .95)
    lake_world(hz); flat(water("w", c3("0c1a20"), hz=(hz, 300., None, .5), bump=.012))
    sky(4, 75, .17); sun(7, 80, 4.2, (1, .60, .36))
    camera((0, -20, .5), (-2.2, 4, 2.0), 40, portrait_lens=44); render(out)
def aurora(w, h, spp, out, move=0.):
    reset(w, h, spp, exposure=.6); hz = c3("16323a", .5)
    lake_world(hz, 21, 4.4, low=(-.1, .5, .5), hpow=.35, dist=130., snow=(.1, .9), forest=(.2, .8, "18241f"))
    flat(water("w", c3("04090c"), rough=.05, bump=.02))
    wn = N(bpy.context.scene.world.node_tree); d = wn("ShaderNodeTexCoord", _out=0)
    z = wn.sep(d)[2]; st = wn("ShaderNodeTexVoronoi", Vector=d, Scale=260.); br = wn.noise(d, 90., 2)
    star = wn.m("MULTIPLY", wn.m("SUBTRACT", 1., wn.step(st, .02, .075)), wn.m("MULTIPLY", wn.step(br, .5, .8), 3.))
    base = wn.ramp(z, [(0., c3("1c4a50", .55)), (.16, c3("0a2030", .6)), (.6, c3("040a18", .8))])
    col = wn.vm("ADD", base, wn("ShaderNodeCombineXYZ", X=star, Y=star, Z=star))
    wn("ShaderNodeOutputWorld", _out=None, Surface=wn("ShaderNodeBackground", Color=col, Strength=.9))
    rng = np.random.default_rng(4)
    for k, (x0, y0, amp, ph, st) in enumerate([(-58, 52, 17, .9, 1.), (-70, 78, 20, 2.9, .8), (-46, 40, 9, 4.6, .35)]):
        t = np.linspace(0, 1, 900); X = x0 + t * (-2.05 * x0) + 2.2 * np.sin(t * 9 + ph); Yc = y0 + amp * np.sin(t * 6 + ph + .32 * math.sin(move)) + amp * .5 * np.sin(t * 14 + ph * 3 - .5 * math.cos(move)) + amp * .16 * np.sin(t * 37 + ph)
        v = np.linspace(0, 1, 40); XX = np.repeat(X[None], 40, 0); YY = np.repeat(Yc[None], 40, 0) + v[:, None] * 6; ZZ = 8.5 + k * 2.5 + 2.2 * np.sin(t * 5 + ph)[None] + v[:, None] * (24 + 6 * k)
        m, n = material("a%d" % k); zz = n("ShaderNodeAttribute", _out=2, _set=dict(attribute_name="v")); u = n("ShaderNodeAttribute", _out=2, _set=dict(attribute_name="u"))
        rays = n.noise(n("ShaderNodeCombineXYZ", X=n.m("MULTIPLY", u, 60.), Y=n.m("MULTIPLY", zz, .35), Z=k + 1.1 * math.sin(move) + 0.), 1., 7, .62)
        big = n.noise(n("ShaderNodeCombineXYZ", X=n.m("MULTIPLY", u, 6.), Z=k + .8 * math.cos(move)), 1., 2)
        f = n.m("MULTIPLY", n.m("MULTIPLY", n.m('ADD', n.m('MULTIPLY', n.step(rays, .3, .75), .62), .22), n.step(big, .36, .66)), n.m("MULTIPLY", n.step(zz, 0., .07), n.m("POWER", n.m("SUBTRACT", 1., zz), 2.3)))
        ends = n.m("MULTIPLY", n.step(u, 0., .15), n.m("SUBTRACT", 1., n.step(u, .85, 1.)))
        col = n.ramp(zz, [(0., c3("9dffcf")), (.18, c3("2ff0a0")), (.5, c3("28b5b8")), (1., c3("6a4fd0"))])
        em = n("ShaderNodeEmission", Color=col, Strength=n.m("MULTIPLY", n.m("MULTIPLY", f, ends), 1.15 * st))
        n.end(n("ShaderNodeAddShader", i0=em, i1=n("ShaderNodeBsdfTransparent")))
        o = grid("a%d" % k, XX, YY, ZZ, m); me = o.data
        for nm, arr in (("v", np.repeat(v[:, None], 900, 1)), ("u", np.repeat(t[None], 40, 0))):
            at = me.attributes.new(nm, "FLOAT", "POINT"); at.data.foreach_set("value", arr.astype("f4").ravel())
    sun(35, 215, .5, (.6, .8, 1.))
    camera((0, -20, .5), (0, 4, 4.2), 24, portrait_lens=30); render(out)
def dunes(w, h, spp, out):
    reset(w, h, spp, exposure=.35)
    from numpy import sin, cos
    import cv2
    n = 1900; a = np.linspace(-1, 1, n); X, Y = np.meshgrid(a * 92, (a + 1) * 60 - 22)
    H0 = terrain(7); 
    def f(x, y, s):  # smooth noise from a few sines
        r = 0
        rg = np.random.default_rng(s)
        for k in range(9): q = rg.uniform(.02, .085) ; t = rg.uniform(0, 6.28); r = r + sin((x * cos(t) + y * sin(t)) * q * 3 + rg.uniform(0, 6.28))
        return r / 4
    def ridge(p, sharp=.72):   # windward long and gentle, lee short and steep
        p = p % 1; return np.where(p < sharp, (p / sharp) ** 1.55, ((1 - p) / (1 - sharp)) ** 1.15)
    p1 = (Y * .052 + X * .022 + f(X, Y, 1) * .34); p2 = (Y * .11 - X * .035 + f(X, Y, 5) * .22 + .3)
    env = np.clip(.75 + .55 * f(X, Y, 3), .2, 1.6)
    Z = 6.2 * ridge(p1) * env + 1.1 * ridge(p2) * np.clip(1 - ridge(p1), .1, 1) + np.clip(Y - 34, 0, 99) ** 1.25 * .062
    Z = cv2.GaussianBlur(Z.astype("f4"), (0, 0), 2.4)      # (or the crests show the grid)
    m, nn = material("sand"); p = nn.pos(); 
    wv = nn("ShaderNodeTexWave", _out=1, _set=dict(wave_type="BANDS", bands_direction="Y"), Vector=nn("ShaderNodeMapping", Vector=p, Rotation=(0, 0, .5)), Scale=1.7, Distortion=5., Detail=3., Detail_Scale=.35)
    far = nn.m("SUBTRACT", 1., nn.step(nn("ShaderNodeCameraData", _out=2), 12., 60.))
    b = nn("ShaderNodeBump", Strength=nn.m("MULTIPLY", far, .55), Distance=.12, Height=nn.m("ADD", wv, nn.m("MULTIPLY", nn.noise(p, 60., 6), .18)))
    col = nn.mix(nn.noise(p, .35, 5), c3("b8743c"), c3("dca264"))
    n_ = nn("ShaderNodeBsdfPrincipled", Base_Color=col, Roughness=.75, Normal=b); hz = c3("e6b793", .92)
    nn.end(haze(nn, n_, hz, 150., None, .85)); grid("dunes", X, Y, Z, m)
    sky(9, -62, .16); sun(13, -66, 5.5, (1, .72, .45))
    cz = Z[int((3 + 22) / 120 * n), n // 2]
    camera((0, -19, 9.5), (4, 30, 4.6), 36, portrait_lens=42); render(out)
def redrock(w, h, spp, out):
    reset(w, h, spp, exposure=.3)
    h0 = terrain(21)[8:-8, 8:-8]; n = h0.shape[0]; a = np.linspace(-26, 26, n); X, Y = np.meshgrid(a, a)
    import cv2
    b = cv2.GaussianBlur(np.clip(h0, 0, .7), (0, 0), 9); d = h0 - b
    lvl = np.clip((b - .27) * 9 + np.clip((Y + 4) / 26, -1, .35) - .6 * np.exp(-((X + 1) / 5) ** 2) , 0, 3) + d * 2.2
    st = lambda x, e: np.clip(x / e, 0, 1)
    Z = 2.6 * st(lvl - .55, .10) + 1.5 * st(lvl - .95, .08) + .9 * st(lvl - .28, .28) ** 2 + np.clip(lvl, 0, .5) * .6 + d * 1.8
    Z = cv2.GaussianBlur(Z.astype("f4"), (0, 0), 1.0) * np.clip((Y + 12 + .35 * np.abs(X + 1)) / 8, 0, 1)
    m, nn = material("rock"); p = nn.pos(); q = nn.sep(p); slope = nn.sep(nn.nrm())[2]
    zz = nn.m("ADD", q[2], nn.m("MULTIPLY", nn.noise(p, .8, 5), .5)); band = nn.noise(nn("ShaderNodeCombineXYZ", Z=nn.m("MULTIPLY", zz, 4.2)), 1., 7, .7)
    cliff = nn.ramp(band, [(.28, c3("6e2e1c")), (.45, c3("a84f2c")), (.55, c3("c9764a")), (.68, c3("8a3b22")), (.8, c3("d9a07a"))])
    ground = nn.mix(nn.step(nn.noise(p, 3.1, 10, .72), .5, .68), c3("9a5330"), c3("5e5233"))
    col = nn.mix(nn.step(slope, .55, .85), cliff, ground)
    bp = nn("ShaderNodeBump", Strength=.45, Distance=.04, Height=nn.m("ADD", nn.noise(nn("ShaderNodeMapping", Vector=p, Scale=(5, 5, 14)), 1.2, 9), nn.noise(p, 22., 6)))
    sh = nn("ShaderNodeBsdfPrincipled", Base_Color=col, Roughness=.9, Normal=bp); nn.end(haze(nn, sh, c3("e0a08a", .9), 120., None, .62)); grid("mesa", X, Y, Z, m); flat(m, 900, -.02)
    import bmesh; rng = np.random.default_rng(8); me = bpy.data.meshes.new("bush"); bm = bmesh.new()
    for k in range(9):
        r_ = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=.5); o_ = rng.normal(0, .42, 3) * (1, 1, .45)
        for v in r_["verts"]: v.co = v.co * (.5 + .3 * rng.random()) * (1 + .55 * (rng.random() - .5)) + Vector(o_)
    bm.to_mesh(me); bm.free(); bmt, bn = material("bush"); bn.end(haze(bn, bn("ShaderNodeBsdfPrincipled", Base_Color=bn.mix(bn("ShaderNodeObjectInfo", _out=5), c3("4a4a28"), c3("7d7442")), Roughness=1.), c3("e0a08a", .9), 120., None, .62)); me.materials.append(bmt)
    for k in range(5200):
        yy = -24.6 + 24 * rng.random() ** 1.6; xx = rng.uniform(-1, 1) * (3 + (yy + 25) * 1.0) - 1; j_, i_ = int((yy + 26) / 52 * n), int((xx + 26) / 52 * n)
        if not (2 < i_ < n - 3 and 2 < j_ < n - 3) or abs(Z[j_, i_ + 2] - Z[j_, i_ - 2]) + abs(Z[j_ + 2, i_] - Z[j_ - 2, i_]) > .09: continue
        s_ = .035 + .075 * rng.random() ** 2; o = obj("u", me); o.location = (xx, yy, max(Z[j_, i_], -.02) + s_ * .22); o.scale = (s_, s_, s_ * .8); o.rotation_euler = (0, 0, rng.uniform(0, 6.28))
    sky(5, 118, .17); sun(10, 118, 5.4, (1, .60, .34))
    camera((-1, -25.5, 1.1), (0.4, 0, 2.6), 33, portrait_lens=31); render(out)
def ocean(w, h, spp, out):
    s = reset(w, h, spp, exposure=.35)
    me = bpy.data.meshes.new("o"); o = obj("o", me); md = o.modifiers.new("o", "OCEAN"); md.geometry_mode = "GENERATE"; md.repeat_x = 5; md.repeat_y = 5
    md.resolution = md.viewport_resolution = 20 if w > 2000 else 14; md.spatial_size = 60; md.size = 1; md.wave_scale = 2.1; md.choppiness = 1.15; md.wind_velocity = 15; md.wave_alignment = .35; md.wave_direction = .6; md.random_seed = 3; md.time = 4; md.use_normals = False
    m, n = material("sea"); p = n.pos(); b = n("ShaderNodeBump", Strength=.22, Distance=.08, Height=n.noise(p, 2.6, 9, .62))
    zz = n.sep(p)[2]; col = n.mix(n.step(zz, -.6, 1.9), c3("04161c"), c3("0f5a5e"))
    sh = n("ShaderNodeBsdfPrincipled", Base_Color=col, Roughness=.05, IOR=1.33, Normal=b); n.end(haze(n, sh, c3("d79a86", .8), 420., None, .6)); me.materials.append(m)
    o.location = (-30, -30, 0)
    sky(3.5, 27, .085, sun_disc=False); sun(6, 25, 3.0, (1, .55, .3), .6)
    camera((0, -20, 3.0), (4, 40, 2.6), 38, portrait_lens=42); render(out)
def nighthaul(w, h, spp, out):
    reset(w, h, spp, exposure=1.15); import cv2
    h0 = terrain(7)[8:-8, 8:-8]; n = h0.shape[0]; a = np.linspace(-26, 26, n); X, Y = np.meshgrid(a, a)
    road = lambda y: 3.2 * np.sin((y + 20) * .17) * np.clip((y + 21) / 14, 0, 1) + 1.2 * np.sin(y * .33 + 1) * np.clip((y + 12) / 20, 0, 1)
    rz = lambda y: .10 * np.clip(y + 14, 0, 99) ** 1.05 * .55 + .22 * np.sin(y * .28)
    dd = np.abs(X - road(Y)); Z = cv2.GaussianBlur(np.clip(h0, 0, .75), (0, 0), 1.2) - .12
    k = np.clip((dd - .75) / 7.5, 0, 1); k = k * k * (3 - 2 * k); H = rz(Y) - .05 + k * (Z * 11 + .4) + np.clip((Y - 8) / 18, 0, 1) * k * 3
    hz = c3("4a5f86", .8)
    grid("land", X, Y, H, rockmat("m", (hz, 75.), snow=(3.4, 5.5), forest=(2.8, 4.6, "1a2620"), hpow=.32))
    ys = np.linspace(-23.5, 25, 1400); c = road(ys); g = np.gradient(c, ys); nx, ny = 1 / np.sqrt(1 + g * g), -g / np.sqrt(1 + g * g)
    def strip(o0, o1, up, mat, name): 
        off = np.linspace(o0, o1, 9)[:, None]; grid(name, c[None] + off * nx, ys[None] + off * ny, rz(ys)[None] + up + 0 * off, mat)
    m, nn = material("tar"); p = nn.pos(); b = nn("ShaderNodeBump", Strength=.3, Distance=.01, Height=nn.noise(p, 160., 4)); wet = nn.step(nn.noise(p, 2.2, 5), .42, .6)
    nn.end(nn("ShaderNodeBsdfPrincipled", Base_Color=c3("16181b"), Roughness=nn.m("SUBTRACT", .42, nn.m("MULTIPLY", wet, .3)), Normal=b)); strip(-.62, .62, 0, m, "road")
    m, nn = material("paint"); nn.end(nn("ShaderNodeBsdfPrincipled", Base_Color=c3("c9c9c2"), Roughness=.6)); strip(-.56, -.545, .003, m, "l"); strip(.545, .56, .003, m, "r")
    m, nn = material("yel"); nn.end(nn("ShaderNodeBsdfPrincipled", Base_Color=c3("c99a2a"), Roughness=.6)); strip(-.022, -.008, .003, m, "y"); strip(.008, .022, .003, m, "y2")
    rng = np.random.default_rng(5)
    def trail(off, up, col, st, r, y0, y1):
        cu = bpy.data.curves.new("t", "CURVE"); cu.dimensions = "3D"; cu.bevel_depth = r; cu.bevel_resolution = 2; sp = cu.splines.new("POLY")
        i = (ys >= y0) & (ys <= y1); wob = .012 * np.sin(ys[i] * 1.3 + rng.uniform(0, 6)); P = np.stack([c[i] + (off + wob) * nx[i], ys[i] + (off + wob) * ny[i], rz(ys[i]) + up, np.ones(i.sum())], 1)
        sp.points.add(len(P) - 1); sp.points.foreach_set("co", P.astype("f4").ravel()); m, nn = material("t"); nn.end(nn("ShaderNodeEmission", Color=c3(col), Strength=st)); cu.materials.append(m); obj("t", cu)
    for k in range(6):   # toward us, left lane: white; away, right lane: red; a truck's row of amber lights high up
        u = rng.uniform(-.13, .13)
        for q in (-.09, .09): trail(-.29 + u + q, .075 + rng.uniform(0, .05), ("fff1d8", "ffe2b8", "eaf2ff")[k % 3], rng.uniform(2.6, 6.5), rng.uniform(.0016, .0042), -23.5, 25)
        for q in (-.1, .1): trail(.29 + u + q, .09 + rng.uniform(0, .05), ("ff2412", "ff3a1c")[k % 2], rng.uniform(2, 4.6), rng.uniform(.0016, .0042), -23.5, 25)
    for q in (-.1, -.05, 0, .05, .1): trail(.30 + q, .40, "ff8a1e", 2.8, .0018, -23.5, 25)
    sky(-3.0, 8, .55); 
    camera((1.1, -22.6, 1.55), (.6, -4, 1.35), 30, portrait_lens=34); render(out)
def auroramove(w, h, spp, out):
    k = int(out[-5]); aurora(w, h, spp, out, move=k * math.tau / 6)
if __name__ == "__main__":
    a = sys.argv; globals()[a[1]](int(a[2]), int(a[3]), int(a[4]), a[5])
