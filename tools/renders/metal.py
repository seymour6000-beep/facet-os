from base import *
def softbox(loc, to, size, power, col=(1, 1, 1), size_y=None):
    l = bpy.data.lights.new("a", "AREA"); l.shape = "RECTANGLE"; l.size = size; l.size_y = size_y or size; l.energy = power; l.color = col
    o = obj("a", l); o.location = loc; o.rotation_euler = (Vector(to) - Vector(loc)).to_track_quat("-Z", "Y").to_euler(); return o
def studio(stops, strength=1., axis=2):
    n = N(bpy.context.scene.world.node_tree); d = n("ShaderNodeTexCoord", _out=0); v = n.sep(d)[axis]
    n("ShaderNodeOutputWorld", _out=None, Surface=n("ShaderNodeBackground", Color=n.ramp(n.m("ADD", n.m("MULTIPLY", v, .5), .5), stops), Strength=strength))
METALS = {   # base colour, roughness, key light, fill, exposure
    "aluminium": ("dfe3e6", .30, 1.0, ("c4cdd3", "ffffff"), 1.0)}
def sheets(w, h, spp, out, which):
    """thick folded sheets of brushed metal, one leaning over the next"""
    col, rough, key, (lo, hi), ex = METALS[which]; s = reset(w, h, spp, look="AgX - Base Contrast", exposure=ex); s.cycles.caustics_reflective = False
    def mat(k, ang):
        m, n = material("m%d" % k); tc = n("ShaderNodeTexCoord", _out=3)
        v = n("ShaderNodeMapping", Vector=tc, Rotation=(0, 0, ang), Scale=(.35, 90, 1)); v2 = n("ShaderNodeMapping", Vector=tc, Rotation=(0, 0, ang), Scale=(1.2, 420, 1))
        g = n.m("ADD", n.m("MULTIPLY", n.noise(v, 1., 7, .7), .6), n.m("MULTIPLY", n.noise(v2, 1., 4, .6), .4))
        t = n("ShaderNodeTangent", _set=dict(direction_type="RADIAL", axis="Z")) if 0 else None
        b = n("ShaderNodeBump", Strength=.10, Distance=.004, Height=g)
        c = n.mix(n.step(g, .3, .7), c3(col, .86), c3(col, 1.05))
        n.end(n("ShaderNodeBsdfPrincipled", Base_Color=c, Metallic=1., Roughness=n.m("ADD", rough - .05, n.m("MULTIPLY", g, .14)), Anisotropic=.6, Tangent=n("ShaderNodeCombineXYZ", X=math.cos(-ang), Y=math.sin(-ang), Z=0.), Normal=b))
        return m
    def slab(k, x, lean, z, tilt, bend, ang, wid=14):
        """a big plate: its left edge leans, bevelled, gently bowed"""
        import bmesh
        me = bpy.data.meshes.new("s"); bm = bmesh.new(); nx, ny = 40, 2
        vs = [bm.verts.new((x + lean * (v * 12 - 6) + u * wid, v * 12 - 6, 0)) for v in np.linspace(0, 1, 30) for u in np.linspace(0, 1, 60)]
        for j in range(29):
            for i in range(59): bm.faces.new((vs[j * 60 + i], vs[j * 60 + i + 1], vs[(j + 1) * 60 + i + 1], vs[(j + 1) * 60 + i]))
        for q in bm.verts:
            u = q.co.x - x - lean * q.co.y; q.co.z = z + tilt * u + bend * math.exp(-u * .9)
        bm.to_mesh(me); bm.free(); me.shade_smooth(); o = obj("s", me); me.materials.append(mat(k, ang))
        a = o.modifiers.new("t", "SOLIDIFY"); a.thickness = .16; a.offset = -1
        b = o.modifiers.new("b", "BEVEL"); b.width = .022; b.segments = 4; b.limit_method = "ANGLE"
    L = .5
    slab(0, -14, L, -1.0, .010, 0, -.35, 26); slab(1, -2.6, L, -.55, -.030, .30, .50); slab(2, .8, L * .62, -.05, -.045, .42, 1.15); slab(3, 4.0, L * .4, .55, -.06, .5, .15)
    studio([(0., c3(lo)), (.42, c3(lo)), (.62, c3(hi, .8)), (.8, c3(hi, 1.)), (1., c3(lo, 1.3))], .55 * key, axis=0)
    softbox((-6, 3, 7), (0, 0, 0), 5, 420 * key, (1, .98, .95), 9); softbox((8, -5, 6), (2, 0, 0), 3, 160 * key, (.9, .95, 1), 8); softbox((0, 9, 3), (0, 0, 0), 9, 120 * key, size_y=1.2)
    camera((-.4, -1.2, 9.5), (.25, .1, 0), 50, portrait_lens=52); render(out)
def aluminium(*a): sheets(*a, "aluminium")
def brush(name, col, rough, ang, dark=.84, bump=.10, scale=1., rnd=0.):
    """brushed metal, the lines running at `ang`; `rnd` tints each piece a little differently"""
    m, n = material(name); tc = n("ShaderNodeTexCoord", _out=3)
    v = n("ShaderNodeMapping", Vector=tc, Rotation=(0, 0, ang), Scale=(.35 * scale, 90 * scale, 1)); v2 = n("ShaderNodeMapping", Vector=tc, Rotation=(0, 0, ang), Scale=(1.2 * scale, 420 * scale, 1))
    g = n.m("ADD", n.m("MULTIPLY", n.noise(v, 1., 7, .7), .6), n.m("MULTIPLY", n.noise(v2, 1., 4, .6), .4))
    c = n.mix(n.step(g, .3, .7), c3(col, dark), c3(col, 1.05))
    if rnd: c = n.vm("MULTIPLY", c, n("ShaderNodeCombineXYZ", **{k: n.m("ADD", 1. - rnd, n.m("MULTIPLY", n("ShaderNodeObjectInfo", _out=5), 2 * rnd)) for k in "XYZ"}))
    n.end(n("ShaderNodeBsdfPrincipled", Base_Color=c, Metallic=1., Roughness=n.m("ADD", rough - .05, n.m("MULTIPLY", g, .14)), Anisotropic=.6,
            Tangent=n("ShaderNodeCombineXYZ", X=math.cos(-ang), Y=math.sin(-ang), Z=0.), Normal=n("ShaderNodeBump", Strength=bump, Distance=.004, Height=g)))
    return m
def edges(o, th, width=.02):
    a = o.modifiers.new("t", "SOLIDIFY"); a.thickness = th; a.offset = -1
    b = o.modifiers.new("b", "BEVEL"); b.width = width; b.segments = 4; b.limit_method = "ANGLE"
def night(w, h, spp, out):
    """black blades, one over the next, each catching the light along its edge"""
    reset(w, h, spp, look="AgX - Medium High Contrast", exposure=.7)
    m = brush("n", "66737c", .27, math.radians(60), rnd=.12)
    lean = math.tan(math.radians(30)); u, v = np.meshgrid(np.linspace(0, 1, 60), np.linspace(-9, 9, 40))
    for k in range(-9, 12):
        wid = 2.35; X = k * 1.28 + u * wid + v * lean; Z = -.62 * u - .30 * u * u + .05 * np.sin(k * 1.7)
        edges(grid("b%d" % k, X[:, ::-1], v[:, ::-1], Z[:, ::-1], m), .07, .016)
    studio([(0., c3("11181c")), (.30, c3("1a242a")), (.47, c3("3c4a53")), (.56, c3("8c9ca6")), (.68, c3("55646e")), (1., c3("10171b"))], .8, axis=0)
    softbox((-5, 3, 8), (-1, 0, 0), 3.0, 700, (.92, .97, 1), 6); softbox((7, 5, 5), (0, 0, 0), 1.2, 150, (1, .72, .5), 8)
    camera((-.6, -1.6, 9.5), (.2, .1, 0), 50, portrait_lens=52); render(out)
def copper(w, h, spp, out):
    """broad rolls of copper sheet"""
    reset(w, h, spp, look="AgX - Medium High Contrast", exposure=.75)
    m = brush("c", "e6ab8a", .25, math.radians(-24), dark=.8, scale=.8)
    u, v = np.meshgrid(np.linspace(0, 1, 160), np.linspace(-11, 11, 200))
    rot = math.radians(-24); cr, sr = math.cos(rot), math.sin(rot)
    for k in range(-4, 5):
        # each sheet comes up from under the last one, rolls over and goes flat
        a = v; b = k * 2.3 + u * 4.4 + .55 * np.sin(v * .22 + k * .9); Z = 1.15 * np.sin(np.clip(u * 1.9, 0, 1) * math.pi * .5) ** .8 - .95 * u ** 1.4 - .16 * k + .12 * np.sin(v * .35 + k)
        o = grid("c%d" % k, (a * cr - b * sr), (a * sr + b * cr), Z, m); edges(o, .06, .014)
    studio([(0., c3("6b4a3c")), (.36, c3("b08a78")), (.56, c3("fff4ec")), (.74, c3("e6c4b0")), (1., c3("7a5444"))], .8, axis=1)
    softbox((-6, 5, 7), (0, 0, 0), 4, 420, (1, .95, .9), 9); softbox((7, -5, 6), (0, 0, 0), 2.5, 170, (1, .85, .72), 8)
    camera((0, -2.2, 10.5), (0, .1, 0), 50, portrait_lens=50); render(out)
def steel(w, h, spp, out):
    """slanted machined blocks, standing at different heights"""
    reset(w, h, spp, look="AgX - Medium High Contrast", exposure=.15)
    ms = [brush("s%d" % i, "8c99a2", .25, math.radians(a), rnd=.07, scale=.9) for i, a in enumerate((0, 90 - 28.8, 0))]
    rng = np.random.default_rng(11); lean = .55; H, W, gap = 1.75, 2.9, .035
    for j in range(-5, 6):
        x = -13 + rng.uniform(0, 2); 
        while x < 13:
            wd = W * rng.choice([.62, 1., 1.45]); y0, y1 = j * H + gap, (j + 1) * H - gap; z = rng.choice([0, .16, .34, .62], p=[.36, .3, .22, .12]) + rng.uniform(-.02, .02); tx, ty = rng.normal(0, .014, 2)
            P = np.array([[x + gap + lean * y0, y0], [x + wd - gap + lean * y0, y0], [x + wd - gap + lean * y1, y1], [x + gap + lean * y1, y1]])
            import bmesh
            me = bpy.data.meshes.new("k"); bm = bmesh.new(); cx, cy = P.mean(0)
            t = [bm.verts.new((px - cx, py - cy, z + (px - cx) * tx + (py - cy) * ty)) for px, py in P]; b = [bm.verts.new((px - cx, py - cy, -1.2)) for px, py in P]
            bm.faces.new(t)
            for q in range(4): bm.faces.new((t[q], b[q], b[(q + 1) % 4], t[(q + 1) % 4]))
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free(); me.materials.append(ms[rng.integers(0, 3)]); o = obj("k", me); o.location = (cx, cy, 0)
            bv = o.modifiers.new("b", "BEVEL"); bv.width = .035; bv.segments = 4; bv.limit_method = "ANGLE"
            x += wd
    studio([(0., c3("131b20")), (.42, c3("27333b")), (.6, c3("9badb8")), (.78, c3("dbe5ea")), (1., c3("1b252b"))], .7, axis=0)
    softbox((-7, 4, 5.5), (0, 0, 0), 3, 520, (1, .98, .95), 8); softbox((8, -3, 4), (0, 0, 0), 1.6, 160, (.75, .88, 1), 8)
    camera((-.4, -2.6, 10.2), (.1, -.05, 0), 48, portrait_lens=48); render(out)
def bearings(w, h, spp, out):
    s = reset(w, h, spp, exposure=.1); s.cycles.glossy_bounces = 7; s.cycles.max_bounces = 8
    rng = np.random.default_rng(2); m, n = material("ball"); p = n("ShaderNodeTexCoord", _out=3)
    oi = n("ShaderNodeObjectInfo", _out=5)
    b = n("ShaderNodeBump", Strength=.012, Distance=.05, Height=n.noise(p, 40., 6))
    n.end(n("ShaderNodeBsdfPrincipled", Base_Color=n.ramp(oi, [(0., c3("c9ced2")), (.86, c3("dfe2e4")), (.88, c3("d98a5a")), (1., c3("d98a5a"))]), Metallic=1., Roughness=n.m("ADD", .05, n.m("MULTIPLY", n.step(n.noise(p, 3., 6), .45, .7), .10)), Normal=b))
    me = bpy.data.meshes.new("b"); import bmesh; bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=96, v_segments=48, radius=.5); bm.to_mesh(me); bm.free(); me.shade_smooth(); me.materials.append(m)
    for l in range(3):
        for j in range(-6, 24):
            for i in range(-22, 23):
                if l == 2 and rng.random() < .62: continue
                x = i + (j % 2) * .5 + (l % 2) * .5; y = j * .866 + (l % 2) * .2887; z = l * .8165
                if l == 1 and rng.random() < .12: continue
                o = obj("b", me); o.location = (x + rng.normal(0, .006), y, z); o.rotation_euler = rng.uniform(0, 6.28, 3)
    fl, fn = material("f"); fn.end(fn("ShaderNodeBsdfPrincipled", Base_Color=c3("0c0f12"), Roughness=.5)); grid("f", *np.meshgrid(np.linspace(-90, 90, 2), np.linspace(-90, 90, 2)), np.full((2, 2), -.5), fl)
    studio([(0., c3("05080a")), (.5, c3("0f171d")), (.56, c3("2c3c47")), (1., c3("070b0e"))], .8)
    softbox((-7, 8, 8), (0, 5, 0), 4, 1500, (1, .97, .92), 10); softbox((9, 3, 5), (0, 4, 0), 2, 500, (.62, .85, 1), 7); softbox((0, 22, 5), (0, 5, 0), 14, 700, (1, .8, .62), 1.5)
    camera((-1.5, -5.2, 4.2), (.6, 4.0, .6), 45, focus=9.2, f=.22, portrait_lens=50); render(out)
def liquid(w, h, spp, out):
    reset(w, h, spp, exposure=.2)
    n = 1400; a = np.linspace(-9, 9, n); X, Y = np.meshgrid(a, a); sn = np.sin
    U = X * .55 + .9 * sn(Y * .5 + .6) + .5 * sn(X * .4 - Y * .7); V = Y * .5 + .8 * sn(X * .45 + 1.2) + .35 * sn(Y * .9 + X * .3)
    Z = .62 * sn(U * 1.7 + 1.1 * sn(V * 1.3)) + .30 * sn(V * 2.6 + 1.4 * sn(U * 1.1)) + .10 * sn(U * 4.3 + V * 3.1 + sn(V * 2.))
    m, nn = material("q"); nn.end(nn("ShaderNodeBsdfPrincipled", Base_Color=c3("d5dadd"), Metallic=1., Roughness=.09)); grid("q", X, Y, Z * .72, m)
    studio([(0., c3("0a1418")), (.44, c3("0e2229")), (.52, c3("2b8796")), (.58, c3("e8eef0")), (.66, c3("8b98a0")), (.8, c3("1a2126")), (1., c3("0a0d10"))], .9, axis=0)
    softbox((-5, 5, 6), (0, 0, 0), 1.2, 420, (1, .72, .5), 10); softbox((6, 2, 6), (0, 0, 0), 2, 260, size_y=9)
    camera((0, -5.5, 6.5), (0, .4, 0), 48, portrait_lens=48); render(out)
def heat(w, h, spp, out):
    """ribbons of titanium, coloured by heat (a film nanometres thick)"""
    reset(w, h, spp, exposure=.35)
    m, n = material("ti"); u = n("ShaderNodeAttribute", _out=2, _set=dict(attribute_name="u")); k = n("ShaderNodeObjectInfo", _out=5); p = n("ShaderNodeTexCoord", _out=3)
    t = n.m("ADD", n.m("MULTIPLY", u, 260.), n.m("ADD", 95., n.m("MULTIPLY", n.noise(p, .35, 3), 90.)))
    v = n("ShaderNodeMapping", Vector=p, Scale=(.5, 60, 60)); g = n.noise(v, 1., 6, .65)
    n.end(n("ShaderNodeBsdfPrincipled", Base_Color=c3("b9b4ae"), Metallic=1., Roughness=n.m("ADD", .16, n.m("MULTIPLY", g, .12)), Thin_Film_Thickness=t, Thin_Film_IOR=2.3, Normal=n("ShaderNodeBump", Strength=.05, Distance=.01, Height=g)))
    for i in range(15):
        a = np.linspace(-13, 13, 700); b = np.linspace(0, 1, 40); A, B = np.meshgrid(a, b); q = i * .33
        Y = -4.6 + i * .72 + B * 1.35 + .55 * np.sin(A * .33 + q) + .2 * np.sin(A * .8 + q * 2); Z = i * -.10 + .55 * np.sin(A * .42 + q * 1.4) + .62 * np.sin(B * math.pi * .9) * (.8 + .3 * np.sin(A * .5 + q)) + B * -.35
        o = grid("r%d" % i, A, Y, Z, m); at = o.data.attributes.new("u", "FLOAT", "POINT"); at.data.foreach_set("value", (np.clip(.5 + .5 * np.sin(A * .16 + i * .21), 0, 1) * .8 + B * .2).astype("f4").ravel())
        md = o.modifiers.new("s", "SOLIDIFY"); md.thickness = .035
    studio([(0., c3("06080a")), (.45, c3("10161b")), (.6, c3("4c5a63")), (.72, c3("e9eef0")), (.85, c3("39444c")), (1., c3("080a0c"))], .9)
    softbox((-6, 5, 7), (0, 0, 0), 3, 620, size_y=10); softbox((7, -4, 6), (0, 0, 0), 2, 300, (1, .9, .8), 9)
    camera((0, -4.0, 9.), (0, .1, 0), 46, portrait_lens=48); render(out)
def turned(w, h, spp, out):
    """a disc of metal straight off the lathe"""
    reset(w, h, spp, look="AgX - High Contrast", exposure=.2)
    r = np.concatenate([np.linspace(.012, .9, 60), np.linspace(.902, .93, 8), np.linspace(.935, 3.4, 120), np.linspace(3.402, 3.44, 8), np.linspace(3.445, 9, 160)]); th = np.linspace(0, 2 * np.pi, 721)
    R, T = np.meshgrid(r, th); Z = np.where(R < .915, .10 * np.sqrt(np.clip(1 - (R / .93) ** 2 * .5, 0, 1)) + .02, 0) + np.where((R > .9) & (R < .935), -.05, 0) + np.where(R > 3.42, .09, 0)
    m, n = material("t"); p = n("ShaderNodeTexCoord", _out=3); L = n.vm("LENGTH", n("ShaderNodeVectorMath", _set=dict(operation="MULTIPLY"), i0=p, i1=(1, 1, 0)), out=1)
    g = n("ShaderNodeTexNoise", _set=dict(noise_dimensions="1D"), W=n.m("MULTIPLY", L, 95.), Detail=8., Roughness=.75)
    tan = n("ShaderNodeTangent", _set=dict(direction_type="RADIAL", axis="Z"))
    n.end(n("ShaderNodeBsdfPrincipled", Base_Color=n.mix(n.step(L, 3.41, 3.43), n.mix(n.step(L, .91, .93), c3("d98a5a"), c3("c6cdd2")), c3("8d989f")), Metallic=1., Roughness=n.m("ADD", .20, n.m("MULTIPLY", g, .22)), Anisotropic=.93, Tangent=tan, Normal=n("ShaderNodeBump", Strength=.18, Distance=.01, Height=g)))
    o = grid("d", R * np.cos(T), R * np.sin(T), Z, m)
    studio([(0., c3("07090b")), (.5, c3("0e1418")), (.75, c3("2a343b")), (1., c3("0b0e11"))], .8)
    softbox((-5, 4, 5), (0, 0, 0), 1.0, 520, (1, .95, .9), 5); softbox((6, 5, 4), (0, 0, 0), .8, 260, (.65, .88, 1), 5); softbox((0, -7, 6), (0, 0, 0), 1.2, 200, size_y=3)
    camera((-2.9, -4.4, 3.5), (-1.25, .15, 0), 44, focus=6.0, f=.6, portrait_lens=44); render(out)
if __name__ == "__main__":
    a = sys.argv; globals()[a[1]](int(a[2]), int(a[3]), int(a[4]), a[5])
