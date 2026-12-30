from metal import *
import bmesh
# "Fold" (2.5): a petrol blade folded over a steel one, and a short copper one inside
LEFT, RIGHT, SHORT = ([(x, y * .95) for x, y in p] for p in ([(0, 20), (10.2, 0), (16, 0), (5.8, 20)], [(10.2, 0), (16, 0), (26.2, 20), (20.4, 20)], [(8.3, 20), (12.75, 11.2), (15.25, 16.1), (13.25, 20)]))
def blade(pts, z0, th, mat, tilt=0., bev=.035):
    me = bpy.data.meshes.new("b"); bm = bmesh.new()
    v = [bm.verts.new(((x - 13.1) / 9, (9.5 - y) / 9, z0 + tilt * (x - 13) / 9)) for x, y in pts]; f = bm.faces.new(v)
    r = bmesh.ops.extrude_face_region(bm, geom=[f]); bmesh.ops.translate(bm, vec=(0, 0, th), verts=[q for q in r["geom"] if isinstance(q, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free(); me.materials.append(mat); o = obj("b", me)
    m = o.modifiers.new("b", "BEVEL"); m.width = bev; m.segments = 5; me.shade_smooth(); a = o.modifiers.new("w", "WEIGHTED_NORMAL"); return o
def brushed(name, col, rough, ang, dark=.8, aniso=.55):
    m, n = material(name); p = n("ShaderNodeTexCoord", _out=3)
    v = n("ShaderNodeMapping", Vector=p, Rotation=(0, 0, ang), Scale=(1.1, 85, 1)); g = n.noise(v, 1., 6, .68)
    n.end(n("ShaderNodeBsdfPrincipled", Base_Color=n.mix(n.step(g, .3, .7), c3(col, dark), c3(col)), Metallic=1., Roughness=n.m("ADD", rough - .05, n.m("MULTIPLY", g, .14)), Anisotropic=aniso, Tangent=n("ShaderNodeCombineXYZ", X=math.cos(-ang), Y=math.sin(-ang), Z=0.), Normal=n("ShaderNodeBump", Strength=.08, Distance=.004, Height=g)))
    return m
def emblem(sweep=None, plate=True, k=1., inn=1.):
    A = math.atan2(18, 10)
    e = lambda a, b: 1 - (1 - min(1, max(0, (inn - a) / (b - a)))) ** 3
    l_, r_, p_ = 1 - e(0, .6), 1 - e(.2, .8), 1 - e(.45, 1.)
    def at(o, x, y): o.location = (x, y, 0)
    if inn < 1: lt = math.hypot(10, 18)
    BL = blade(LEFT, .0, .17, brushed("l", "eef1f3", .25, A), bev=.03); BR = blade(RIGHT, .17, .17, brushed("r", "127f92", .25, -A), bev=.03); BP = blade(SHORT, .0, .17, brushed("p", "dd8a58", .25, 0.), bev=.03)
    at(BL, -.30 * l_, -.54 * l_); at(BR, .17 * r_, -.30 * r_); at(BP, 0, -.30 * p_)
    if plate: grid("f", *np.meshgrid(np.linspace(-40, 40, 2), np.linspace(-40, 40, 2)), np.full((2, 2), -.004), brushed("f", "262d32", .36, .0, .72, .7))
    studio([(0., c3("1a2228")), (.40, c3("4a5962")), (.55, c3("cfd8dd")), (.72, c3("7f8f99")), (1., c3("20292f"))], (.9 if plate else 1.5) * k, axis=1)
    softbox((-3.5, 3.2, 4.2), (0, 0, 0), 3.2, 150 * k, (1, .98, .95), 4); softbox((4.5, 1.5, 3), (0, 0, 0), 1.0, 26 * k, (.7, .88, 1), 3)
    if sweep is not None: x = -6 + 12 * sweep; softbox((x, .5, 3.0), (x * .15, 0, 0), .35, 95 * k * math.sin(math.pi * sweep) ** 1.5, size_y=6)
def mark(w, h, spp, out):      # on nothing, for the desktop
    s = reset(w, h, spp, look="AgX - Medium High Contrast", exposure=.55); s.render.film_transparent = True; s.render.image_settings.color_mode = "RGBA"
    emblem(plate=False); camera((0, 0, 10), (0, 0, 0), 116); render(out)
def frames(w, h, spp, out):
    """the mark for the start-up screen: 16 frames coming together, 20 of a light crossing it. out: a folder"""
    only = os.environ.get("ONLY")
    for k in range(36):
        if only and str(k) not in only.split(","): continue
        s = reset(w, h, spp, look="AgX - Medium High Contrast", exposure=.45); s.render.film_transparent = True; s.render.image_settings.color_mode = "RGBA"
        emblem(sweep=None if k < 16 else (k - 15.5) / 20, plate=False, inn=min(1, (k + 1) / 16)); camera((0, 0, 10), (0, 0, 0), 116 * 936 / 1200); render("%s/f%02d.png" % (out, k))
if __name__ == "__main__":
    a = sys.argv; globals()[a[1]](int(a[2]), int(a[3]), int(a[4]), a[5])
