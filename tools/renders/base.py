import bpy, sys, math, numpy as np, os
from mathutils import Vector
D = os.environ.get("W", "/tmp/r3").rstrip("/") + "/"
def reset(w, h, spp, look="AgX - Medium High Contrast", exposure=0):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"; c = s.cycles
    c.device = "CPU"; c.samples = spp; c.use_adaptive_sampling = True; c.adaptive_threshold = 0.03
    c.use_denoising = True; c.denoiser = "OPENIMAGEDENOISE"; c.max_bounces = 6; c.glossy_bounces = 5; c.diffuse_bounces = 2; c.transparent_max_bounces = 24
    c.sample_clamp_indirect = 6; c.caustics_reflective = False; c.caustics_refractive = False
    s.render.resolution_x, s.render.resolution_y, s.render.resolution_percentage = w, h, 100
    s.render.image_settings.file_format = "PNG"; s.render.image_settings.color_mode = "RGB"; s.render.image_settings.color_depth = "16"
    s.view_settings.view_transform = "AgX"; s.view_settings.look = look; s.view_settings.exposure = exposure
    s.world = bpy.data.worlds.new("w"); s.world.use_nodes = True
    return s
def obj(name, data):
    o = bpy.data.objects.new(name, data); bpy.context.scene.collection.objects.link(o); return o
def camera(loc, to, lens=35, focus=None, f=2.8, portrait_lens=None):
    c = bpy.data.cameras.new("c"); o = obj("c", c); o.location = loc
    o.rotation_euler = (Vector(to) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    c.lens = lens; c.clip_end = 5000; c.clip_start = .001
    r = bpy.context.scene.render
    if r.resolution_y > r.resolution_x:
        c.sensor_fit = "VERTICAL"; c.sensor_height = 36; c.lens = portrait_lens or lens * 1.15
    else: c.sensor_fit = "HORIZONTAL"
    if focus: c.dof.use_dof = True; c.dof.focus_distance = focus; c.dof.aperture_fstop = f
    bpy.context.scene.camera = o; return o
def grid(name, X, Y, Z, mat=None, smooth=True):
    n, m = Z.shape
    v = np.stack([X, Y, Z], -1).reshape(-1, 3).astype("f4")
    i = np.arange(n * m, dtype="i4").reshape(n, m)
    q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    me = bpy.data.meshes.new(name); me.vertices.add(len(v)); me.vertices.foreach_set("co", v.ravel())
    me.loops.add(q.size); me.loops.foreach_set("vertex_index", q.ravel())
    me.polygons.add(len(q)); me.polygons.foreach_set("loop_start", np.arange(0, q.size, 4, dtype="i4"))
    me.update(calc_edges=True)
    if smooth: me.shade_smooth()
    if mat: me.materials.append(mat)
    return obj(name, me)
class N:
    """small helper to write node trees"""
    def __init__(s, tree): s.t = tree; s.n = tree.nodes; s.n.clear()
    def __call__(s, kind, _out=0, _set=None, **inp):
        n = s.n.new(kind)
        for k, v in (_set or {}).items(): setattr(n, k, v)
        for k, v in inp.items():
            key = int(k[1:]) if k[0] == "i" and k[1:].isdigit() else k.replace("_", " ")
            sock = n.inputs[key]
            if isinstance(v, bpy.types.NodeSocket): s.t.links.new(v, sock)
            else: sock.default_value = v
        return n if _out is None else n.outputs[_out]
    def m(s, op, a, b=0., c=None, clamp=False):
        kw = dict(i0=a, i1=b)
        if c is not None: kw["i2"] = c
        return s("ShaderNodeMath", _set=dict(operation=op, use_clamp=clamp), **kw)
    def vm(s, op, a, b=(0, 0, 0), out=0): return s("ShaderNodeVectorMath", _out=out, _set=dict(operation=op), i0=a, i1=b)
    def step(s, x, lo, hi): return s("ShaderNodeMapRange", _set=dict(interpolation_type="SMOOTHSTEP"), i0=x, i1=lo, i2=hi)
    def mix(s, f, a, b): return s("ShaderNodeMix", _out=2, _set=dict(data_type="RGBA"), i0=f, i6=a, i7=b)
    def mixs(s, f, a, b): return s("ShaderNodeMixShader", i0=f, i1=a, i2=b)
    def noise(s, v, scale, detail=8., rough=.55, dist=0.): return s("ShaderNodeTexNoise", Vector=v, Scale=scale, Detail=detail, Roughness=rough, Distortion=dist)
    def ramp(s, f, stops):
        n = s("ShaderNodeValToRGB", _out=None, Fac=f); e = n.color_ramp.elements
        while len(e) < len(stops): e.new(.5)
        for el, (p, c) in zip(e, stops): el.position = p; el.color = (*c, 1) if len(c) == 3 else c
        return n.outputs[0]
    def pos(s): return s("ShaderNodeNewGeometry", _out=0)
    def nrm(s): return s("ShaderNodeNewGeometry", _out=1)
    def sep(s, v): n = s("ShaderNodeSeparateXYZ", _out=None, i0=v); return n.outputs
    def end(s, sh): s("ShaderNodeOutputMaterial", _out=None, Surface=sh)
def mix_sock(n): return n
def material(name):
    m = bpy.data.materials.new(name); m.use_nodes = True; return m, N(m.node_tree)
def c3(h, k=1.):
    r = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple((x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4) * k for x in r) + (1,)
def haze(n, sh, col, dist, low=None, power=1.):
    """aerial perspective: farther (and lower) things go into the colour of the air"""
    d = n("ShaderNodeCameraData", _out=2)
    f = n.m("SUBTRACT", 1., n.m("EXPONENT", n.m("MULTIPLY", d, -1. / dist)))
    if low:
        z = n.sep(n.pos())[2]; z0, z1, k = low
        fog = n.m("MULTIPLY", n.m("SUBTRACT", 1., n.step(z, z0, z1)), k)
        f = n.m("MAXIMUM", f, n.m("MULTIPLY", fog, n.m("SUBTRACT", 1., n.m("EXPONENT", n.m("MULTIPLY", d, -3. / dist)))))
    return n.mixs(f, sh, n("ShaderNodeEmission", Color=col, Strength=power))
def sky(elev, rot, strength=.1, extra=None, **kw):
    w = bpy.context.scene.world; n = N(w.node_tree)
    s = n("ShaderNodeTexSky", _out=None); s.sky_type = [t.identifier for t in s.bl_rna.properties["sky_type"].enum_items if "MULTI" in t.identifier or "NISHITA" in t.identifier][0]
    s.sun_elevation = math.radians(elev); s.sun_rotation = math.radians(rot)
    for k, v in kw.items(): setattr(s, k, v)
    col = s.outputs[0]
    if extra: col = extra(n, col)
    n("ShaderNodeOutputWorld", _out=None, Surface=n("ShaderNodeBackground", Color=col, Strength=strength))
    return s
def sun(elev, rot, power, col, angle=.6):
    l = bpy.data.lights.new("sun", "SUN"); l.energy = power; l.color = col[:3]; l.angle = math.radians(angle); o = obj("sun", l)
    e, r = math.radians(elev), math.radians(rot); d = Vector((math.sin(r) * math.cos(e), math.cos(r) * math.cos(e), math.sin(e)))
    o.rotation_euler = d.to_track_quat("Z", "Y").to_euler(); return o
def terrain(seed): return np.fromfile(D + f"h{seed}.f32", "f4").reshape(1536, 1536)
def render(out):
    bpy.context.scene.render.filepath = out; bpy.ops.render.render(write_still=True)
