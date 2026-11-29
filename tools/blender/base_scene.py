import bpy, math, os, sys, json
import numpy as np
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

W = int(sys.argv[sys.argv.index('--w') + 1]) if '--w' in sys.argv else 800
H = W * 9 // 16
SAMPLES = int(sys.argv[sys.argv.index('--s') + 1]) if '--s' in sys.argv else 16
OUT = sys.argv[sys.argv.index('--out') + 1] if '--out' in sys.argv else 'beauty.png'
OUT = os.path.abspath(OUT)
PASS = sys.argv[sys.argv.index('--pass') + 1] if '--pass' in sys.argv else 'beauty'

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
rng = np.random.default_rng(7)

def lin(hexs):
    h = hexs.lstrip('#'); c = [int(h[i:i+2], 16) / 255 for i in (0, 2, 4)]
    return tuple([(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c] + [1.0])

MATS = {}
def mat(name, col, rough=0.5, metal=0.0, emit=None, estr=0.0, trans=0.0, noise=None):
    if name in MATS: return MATS[name]
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = lin(col)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    if emit:
        b.inputs['Emission Color'].default_value = lin(emit)
        b.inputs['Emission Strength'].default_value = estr
    if trans:
        b.inputs['Transmission Weight'].default_value = trans
    if noise:  # subtle grime/variation
        n = nt.nodes.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value = noise
        r = nt.nodes.new('ShaderNodeValToRGB')
        r.color_ramp.elements[0].color = tuple(c * 0.78 for c in lin(col)[:3]) + (1,)
        r.color_ramp.elements[1].color = lin(col)
        nt.links.new(n.outputs['Fac'], r.inputs['Fac']); nt.links.new(r.outputs['Color'], b.inputs['Base Color'])
    MATS[name] = m
    return m

def put(o, m, smooth=True, bevel=0.0):
    o.data.materials.clear(); o.data.materials.append(m)
    if bevel:
        bv = o.modifiers.new('bev', 'BEVEL'); bv.width = bevel; bv.segments = 3; bv.limit_method = 'ANGLE'
    if smooth:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        try: bpy.ops.object.shade_auto_smooth(angle=math.radians(40))
        except Exception: bpy.ops.object.shade_smooth()
        o.select_set(False)
    return o

def box(loc, size, m, rot=(0, 0, 0), bevel=0.06):
    bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot)
    o = bpy.context.active_object; o.scale = (size[0] / 2, size[1] / 2, size[2] / 2)
    bpy.ops.object.transform_apply(scale=True)
    return put(o, m, bevel=bevel)

def cyl(loc, r, d, m, rot=(0, 0, 0), v=40, bevel=0.04):
    bpy.ops.mesh.primitive_cylinder_add(location=loc, radius=r, depth=d, rotation=rot, vertices=v)
    return put(bpy.context.active_object, m, bevel=bevel)

def sph(loc, r, m, scale=(1, 1, 1), seg=48, ring=24):
    bpy.ops.mesh.primitive_uv_sphere_add(location=loc, radius=r, segments=seg, ring_count=ring)
    o = bpy.context.active_object; o.scale = scale
    return put(o, m)

def dome(loc, r, m, sy=1.0):
    o = sph(loc, r, m, scale=(1, 1, sy))
    # cut bottom half
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='DESELECT')
    bpy.ops.object.mode_set(mode='OBJECT')
    for v in o.data.vertices: v.select = v.co.z < -1e-4
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.delete(type='VERT'); bpy.ops.object.mode_set(mode='OBJECT')
    return o

def cone(loc, r1, r2, d, m, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cone_add(location=loc, radius1=r1, radius2=r2, depth=d, rotation=rot, vertices=40)
    return put(bpy.context.active_object, m)

def rod(a, b, r, m):
    a, b = Vector(a), Vector(b); d = b - a
    bpy.ops.mesh.primitive_cylinder_add(location=(a + b) / 2, radius=r, depth=d.length, vertices=10)
    o = bpy.context.active_object
    o.rotation_mode = 'QUATERNION'; o.rotation_quaternion = d.to_track_quat('Z', 'Y')
    return put(o, m, smooth=False)

# ---------------- materials
dark = mat('dark', '#2B2A30', 0.6)
glassw = mat('win', '#1C1A22', 0.2, emit='#FFC46B', estr=6)
red_l = mat('redl', '#FF3B30', 0.3, emit='#FF3B30', estr=25)
amber_l = mat('amberl', '#FFC46B', 0.3, emit='#FFC46B', estr=18)
cyan_l = mat('cyanl', '#6FE3E8', 0.2, emit='#6FE3E8', estr=14)
beam = mat('beam', '#6FE3E8', 0.2, emit='#6FE3E8', estr=4)
crystal = mat('crystal', '#66E0EB', 0.1, emit='#66E0EB', estr=9)
glass = mat('glass', '#CFFFE3', 0.05, trans=0.9)
plants = mat('plants', '#3FAF6E', 0.6, emit='#8CF5B5', estr=3)
def dusty(name, col, rough, metal=0.0, dust=0.6, seams=0.0, bumpn=0.12, emit=None, estr=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    t = m.node_tree; b = t.nodes['Principled BSDF']
    def n(tp, **kw):
        x = t.nodes.new(tp)
        for k, v in kw.items():
            if k in x.inputs: x.inputs[k].default_value = v
            else: setattr(x, k, v)
        return x
    L_ = t.links.new
    tcn = n('ShaderNodeTexCoord'); g = n('ShaderNodeNewGeometry')
    sN = n('ShaderNodeSeparateXYZ'); L_(g.outputs['Normal'], sN.inputs['Vector'])
    sG = n('ShaderNodeSeparateXYZ'); L_(tcn.outputs['Generated'], sG.inputs['Vector'])
    up = n('ShaderNodeMapRange'); up.inputs['From Min'].default_value = 0.25; up.inputs['From Max'].default_value = 0.95; L_(sN.outputs['Z'], up.inputs['Value'])
    low = n('ShaderNodeMapRange'); low.inputs['From Min'].default_value = 0.0; low.inputs['From Max'].default_value = 0.35
    low.inputs['To Min'].default_value = 1.0; low.inputs['To Max'].default_value = 0.0; L_(sG.outputs['Z'], low.inputs['Value'])
    nz = n('ShaderNodeTexNoise', Scale=2.2, Detail=8.0, Roughness=0.6); L_(tcn.outputs['Object'], nz.inputs['Vector'])
    nz2 = n('ShaderNodeTexNoise', Scale=0.5, Detail=4.0); L_(tcn.outputs['Object'], nz2.inputs['Vector'])
    m1 = n('ShaderNodeMath', operation='MULTIPLY'); L_(up.outputs['Result'], m1.inputs[0]); m1.inputs[1].default_value = 0.9
    m2 = n('ShaderNodeMath', operation='MULTIPLY'); L_(low.outputs['Result'], m2.inputs[0]); m2.inputs[1].default_value = 0.6
    mx = n('ShaderNodeMath', operation='MAXIMUM'); L_(m1.outputs['Value'], mx.inputs[0]); L_(m2.outputs['Value'], mx.inputs[1])
    nn = n('ShaderNodeMapRange'); nn.inputs['From Min'].default_value = 0.35; nn.inputs['From Max'].default_value = 0.7; L_(nz.outputs['Fac'], nn.inputs['Value'])
    df = n('ShaderNodeMath', operation='MULTIPLY', use_clamp=True); L_(mx.outputs['Value'], df.inputs[0]); L_(nn.outputs['Result'], df.inputs[1])
    df2 = n('ShaderNodeMath', operation='MULTIPLY', use_clamp=True); L_(df.outputs['Value'], df2.inputs[0]); df2.inputs[1].default_value = dust
    vr = n('ShaderNodeValToRGB'); e = vr.color_ramp.elements; e[0].color = tuple(x * 0.8 for x in lin(col)[:3]) + (1,); e[1].color = lin(col)
    L_(nz2.outputs['Fac'], vr.inputs['Fac'])
    cur = vr.outputs['Color']
    ao = n('ShaderNodeAmbientOcclusion', Distance=0.9); ao.samples = 8
    aom = n('ShaderNodeMapRange'); aom.inputs['To Min'].default_value = 0.45; L_(ao.outputs['AO'], aom.inputs['Value'])
    mm = n('ShaderNodeMix', data_type='RGBA', blend_type='MULTIPLY'); mm.inputs['Factor'].default_value = 1.0
    L_(cur, mm.inputs['A']); L_(aom.outputs['Result'], mm.inputs['B']); cur = mm.outputs['Result']
    nrm = None
    if seams:
        br = n('ShaderNodeTexBrick', Scale=seams, **{'Mortar Size': 0.012, 'Mortar Smooth': 0.2})
        br.inputs['Color1'].default_value = (1, 1, 1, 1); br.inputs['Color2'].default_value = (0.93, 0.93, 0.93, 1); br.inputs['Mortar'].default_value = (0, 0, 0, 1)
        L_(tcn.outputs['Object'], br.inputs['Vector'])
        sm = n('ShaderNodeMix', data_type='RGBA', blend_type='MULTIPLY'); sm.inputs['Factor'].default_value = 0.22
        L_(cur, sm.inputs['A']); L_(br.outputs['Color'], sm.inputs['B']); cur = sm.outputs['Result']
        bb = n('ShaderNodeBump', Strength=0.18, Distance=0.01); L_(br.outputs['Fac'], bb.inputs['Height']); nrm = bb.outputs['Normal']
    dm = n('ShaderNodeMix', data_type='RGBA'); L_(df2.outputs['Value'], dm.inputs['Factor']); L_(cur, dm.inputs['A'])
    dc = n('ShaderNodeValToRGB'); e = dc.color_ramp.elements; e[0].color = lin('#A9653F'); e[1].color = lin('#D39A70'); L_(nz.outputs['Fac'], dc.inputs['Fac'])
    L_(dc.outputs['Color'], dm.inputs['B']); L_(dm.outputs['Result'], b.inputs['Base Color'])
    rr = n('ShaderNodeMapRange'); rr.inputs['To Min'].default_value = rough; rr.inputs['To Max'].default_value = 0.96; L_(df2.outputs['Value'], rr.inputs['Value']); L_(rr.outputs['Result'], b.inputs['Roughness'])
    b.inputs['Metallic'].default_value = metal
    nb = n('ShaderNodeBump', Strength=bumpn, Distance=0.05); L_(nz.outputs['Fac'], nb.inputs['Height'])
    if nrm is not None: L_(nrm, nb.inputs['Normal'])
    L_(nb.outputs['Normal'], b.inputs['Normal'])
    if emit:
        b.inputs['Emission Color'].default_value = lin(emit); b.inputs['Emission Strength'].default_value = estr
    return m

hull = dusty('hull', '#C7CCD6', 0.35, 0.15, dust=0.9, seams=0.16)
hull2 = dusty('hull2', '#9EA4AF', 0.45, 0.3, dust=0.9, seams=0.28)
panel = dusty('panel', '#24457F', 0.12, 0.5, dust=0.45, seams=2.2)
yellow = dusty('yellow', '#D8A93A', 0.45, 0.2, dust=0.6)
concrete = dusty('concrete', '#8C6A5A', 0.9, dust=1.0, seams=0.12, bumpn=0.2)
scaffold = dusty('scaf', '#BFB39A', 0.5, 0.5, dust=0.5)
rock = dusty('rock', '#4A2416', 0.95, dust=1.0, bumpn=0.6)
holo = mat('holo', '#6FE3E8', 0.2, emit='#6FE3E8', estr=1.4)
track = rock

# terrain material: layered dirt, dust drifts, basalt patches, gravel, packed paths, strata on cliffs
tm = bpy.data.materials.new('terrain'); tm.use_nodes = True
nt = tm.node_tree; bsdf = nt.nodes['Principled BSDF']
def N_(t, **kw):
    n = nt.nodes.new(t)
    for k, v in kw.items():
        if k in n.inputs: n.inputs[k].default_value = v
        else: setattr(n, k, v)
    return n
def ln(a, b): nt.links.new(a, b)
def ramp(fac, c0, c1, p0=0.0, p1=1.0):
    r = N_('ShaderNodeValToRGB'); e = r.color_ramp.elements
    e[0].position = p0; e[1].position = p1; e[0].color = lin(c0); e[1].color = lin(c1); ln(fac, r.inputs['Fac']); return r.outputs['Color']
def mixc(f, a, b, mode='MIX'):
    m = N_('ShaderNodeMix', data_type='RGBA', blend_type=mode)
    if isinstance(f, float): m.inputs['Factor'].default_value = f
    else: ln(f, m.inputs['Factor'])
    ln(a, m.inputs['A']); ln(b, m.inputs['B']); return m.outputs['Result']
def mathn(op, a, b=None, clamp=True):
    m = N_('ShaderNodeMath', operation=op, use_clamp=clamp)
    if isinstance(a, float): m.inputs[0].default_value = a
    else: ln(a, m.inputs[0])
    if b is not None:
        if isinstance(b, float): m.inputs[1].default_value = b
        else: ln(b, m.inputs[1])
    return m.outputs['Value']
def mrange(v, a, b, c=0.0, d=1.0):
    m = N_('ShaderNodeMapRange'); m.inputs['From Min'].default_value = a; m.inputs['From Max'].default_value = b
    m.inputs['To Min'].default_value = c; m.inputs['To Max'].default_value = d; ln(v, m.inputs['Value']); return m.outputs['Result']
tc = N_('ShaderNodeTexCoord'); co_ = tc.outputs['Object']
geo = N_('ShaderNodeNewGeometry'); sn = N_('ShaderNodeSeparateXYZ'); ln(geo.outputs['Normal'], sn.inputs['Vector'])
sp = N_('ShaderNodeSeparateXYZ'); ln(co_, sp.inputs['Vector'])
vc = N_('ShaderNodeVertexColor', layer_name='mask'); svc = N_('ShaderNodeSeparateColor'); ln(vc.outputs['Color'], svc.inputs['Color'])
nL = N_('ShaderNodeTexNoise', Scale=0.025, Detail=4.0); ln(co_, nL.inputs['Vector'])
nM = N_('ShaderNodeTexNoise', Scale=0.18, Detail=8.0, Roughness=0.6); ln(co_, nM.inputs['Vector'])
nF = N_('ShaderNodeTexNoise', Scale=3.5, Detail=12.0, Roughness=0.65); ln(co_, nF.inputs['Vector'])
nB = N_('ShaderNodeTexNoise', Scale=0.06, Detail=6.0); ln(co_, nB.inputs['Vector']); nB.noise_dimensions = '4D'; nB.inputs['W'].default_value = 3.3
vor = N_('ShaderNodeTexVoronoi', Scale=9.0); ln(co_, vor.inputs['Vector'])
vor2 = N_('ShaderNodeTexVoronoi', Scale=1.6); ln(co_, vor2.inputs['Vector'])
base = ramp(nM.outputs['Fac'], '#7E3A20', '#C87040', 0.35, 0.65)
base = mixc(mrange(nF.outputs['Fac'], 0.35, 0.65), base, ramp(nF.outputs['Fac'], '#7C3A20', '#B35E35'), 'MIX')
basalt = mrange(nB.outputs['Fac'], 0.54, 0.6)
c = mixc(basalt, base, ramp(nM.outputs['Fac'], '#4A2618', '#6A3522'))
grav = mrange(vor.outputs['Distance'], 0.12, 0.02)
c = mixc(mathn('MULTIPLY', grav, 0.55), c, ramp(nF.outputs['Fac'], '#3E1E12', '#5C2C1A'))
flatn = mrange(sn.outputs['Z'], 0.82, 0.98)
drift = mathn('MULTIPLY', mrange(nL.outputs['Fac'], 0.4, 0.55), flatn)
drift = mathn('MULTIPLY', drift, mrange(nM.outputs['Fac'], 0.3, 0.5))
c = mixc(drift, c, ramp(nF.outputs['Fac'], '#D08C5E', '#E8B088'))
c = mixc(mathn('MULTIPLY', svc.outputs['Red'], 0.85), c, ramp(nF.outputs['Fac'], '#6E3A26', '#8E5034'))
c = mixc(mathn('MULTIPLY', svc.outputs['Green'], 0.5), c, ramp(nF.outputs['Fac'], '#9A5A3C', '#B8764E'))
wave = N_('ShaderNodeTexWave', wave_type='BANDS', bands_direction='Z', Scale=0.05, Distortion=3.0, Detail=4.0); ln(co_, wave.inputs['Vector'])
strata = ramp(wave.outputs['Fac'], '#6E3420', '#C98458')
steep = mathn('MAXIMUM', mrange(sp.outputs['Z'], 2.5, 7.0), mrange(sn.outputs['Z'], 0.75, 0.5))
c = mixc(steep, c, strata)
ln(c, bsdf.inputs['Base Color'])
ln(mrange(drift, 0, 1, 0.88, 0.98), bsdf.inputs['Roughness'])
b1 = N_('ShaderNodeBump', Strength=0.5, Distance=0.1); ln(nF.outputs['Fac'], b1.inputs['Height'])
b2 = N_('ShaderNodeBump', Strength=0.45, Distance=0.05); ln(mrange(vor.outputs['Distance'], 0.0, 0.25, 1.0, 0.0), b2.inputs['Height']); ln(b1.outputs['Normal'], b2.inputs['Normal'])
b3 = N_('ShaderNodeBump', Strength=0.3, Distance=0.3); ln(mrange(vor2.outputs['Distance'], 0.0, 0.6, 1.0, 0.0), b3.inputs['Height']); ln(b2.outputs['Normal'], b3.inputs['Normal'])
ln(b3.outputs['Normal'], bsdf.inputs['Normal'])

# ---------------- terrain heightfield
def vnoise(x, y, scale, seed):
    g = np.random.default_rng(seed).random((80, 80))
    X = (x / scale) % 79; Y = (y / scale) % 79
    x0 = np.floor(X).astype(int); y0 = np.floor(Y).astype(int); fx = X - x0; fy = Y - y0
    fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
    a = g[x0, y0]; b = g[x0 + 1, y0]; c = g[x0, y0 + 1]; d = g[x0 + 1, y0 + 1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy

def fbm(x, y, s, seed, oct=5):
    t = 0; amp = 1; tot = 0
    for i in range(oct):
        t += amp * vnoise(x, y, s / (2 ** i), seed + i); tot += amp; amp *= 0.5
    return t / tot

def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1); return t * t * (3 - 2 * t)

N = 520
xs = np.linspace(-220, 220, N); ys = np.linspace(-90, 330, N)
X, Y = np.meshgrid(xs, ys, indexing='ij')
dunes = (fbm(X + 300, Y + 300, 40, 1) - 0.5) * 3.2 + (fbm(X + 500, Y, 6, 11, 4) - 0.5) * 0.5 + (fbm(X, Y + 50, 1.5, 71, 3) - 0.5) * 0.12
r = np.sqrt((X / 46) ** 2 + ((Y - 4) / 30) ** 2)
FOOT = [(0,6,10),(-11,14,4),(-22,9,5),(-25,23,6),(12,12,5),(21,16,3),(-16,-6,7),(-6,-11,6),(4,-10,5),(14,-6,9),(34,2,10),(-29,-5,5),(-4,-24,3),(-20.5,-10.5,3),(0,4,10)]
flat = np.ones_like(X)
for (fx_, fy_, fr) in FOOT:
    flat *= smooth(fr * 0.75, fr + 6, np.sqrt((X - fx_) ** 2 + (Y - fy_) ** 2))
PATHS = [((-4, -60), (0, 2), 3.4), ((0, 2), (-16, -6), 2.6), ((0, 2), (12, -6), 2.6), ((0, 2), (-22, 10), 2.2), ((0, 2), (14, 13), 2.2), ((-16, -6), (-29, -5), 2.0), ((-4, -40), (-25, -70), 2.6)]
pathm = np.zeros_like(X)
for (a, b, w) in PATHS:
    ax, ay = a; bx, by = b; dx, dy = bx - ax, by - ay
    t = np.clip(((X - ax) * dx + (Y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
    dd = np.sqrt((X - ax - t * dx) ** 2 + (Y - ay - t * dy) ** 2)
    pathm = np.maximum(pathm, 1 - smooth(w / 2 - 0.4, w / 2 + 1.4, dd))
und = (fbm(X + 40, Y + 70, 14, 51, 4) - 0.5) * 1.6 + (fbm(X, Y, 3, 61, 3) - 0.5) * 0.25 + (fbm(X + 7, Y + 3, 0.9, 81, 2) - 0.5) * 0.06
plat = und * flat - 0.06 * pathm
outside = -1.6 + dunes
Hh = plat * (1 - smooth(1.0, 1.35, r)) + outside * smooth(1.0, 1.35, r)
m = (fbm(X, Y, 70, 21) ** 1.6) * 34 * smooth(170, 260, Y) + (fbm(X + 900, Y, 50, 31) ** 1.4) * 40 * smooth(120, 200, np.abs(X))
ter = np.floor(m / 4.0) * 4.0 + (np.mod(m, 4.0) / 4.0) ** 4 * 4.0
Hh += ter
verts = np.stack([X.ravel(), Y.ravel(), Hh.ravel()], 1)
ii, jj = np.meshgrid(np.arange(N - 1), np.arange(N - 1), indexing='ij')
a_ = (ii * N + jj).ravel()
faces = np.stack([a_, a_ + N, a_ + N + 1, a_ + 1], 1)
me = bpy.data.meshes.new('terrain'); me.from_pydata(verts.tolist(), [], faces.tolist()); me.update()
tobj = bpy.data.objects.new('terrain', me); sc.collection.objects.link(tobj)
me.materials.append(tm)
me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
ca = me.color_attributes.new('mask', 'FLOAT_COLOR', 'POINT')
padm = np.zeros_like(X)
for (fx_, fy_, fr) in FOOT:
    padm = np.maximum(padm, 1 - smooth(fr * 0.6, fr * 1.1, np.sqrt((X - fx_) ** 2 + (Y - fy_) ** 2)))
cols = np.stack([pathm.ravel(), padm.ravel(), np.zeros(N * N), np.ones(N * N)], 1).astype(np.float32)
ca.data.foreach_set('color', cols.ravel())

def gz(x, y):
    return float(Hh[np.abs(xs - x).argmin(), np.abs(ys - y).argmin()])

# ---------------- base layout (camera looks +Y)
L = {}  # label anchors

# packed-dirt paths are painted into the terrain mask (no planes)
# main pad
cyl((0, 4, 0.02), 9, 0.08, concrete, v=64, bevel=0)

# Command Hab (0,6)
cyl((0, 6, 1.6), 3.2, 9, hull, rot=(0, math.pi / 2, 0))
dome((0, 6, 2.4), 4.2, hull, sy=0.85)
for x in (-6.8, 6.8):
    sph((x, 6, 1.2), 1.9, hull, scale=(1.2, 1, 0.75))
for i in range(-3, 4):
    if i == 0: continue
    box((i * 1.1, 2.85, 1.8), (0.6, 0.1, 0.35), glassw, bevel=0.02)
box((0, 2.7, 0.9), (1.6, 0.4, 1.8), dark, bevel=0.03)
box((0, 2.55, 1.85), (1.4, 0.1, 0.1), amber_l, bevel=0)
rod((0, 6, 5.9), (0, 6, 8.4), 0.05, hull2); sph((0, 6, 8.5), 0.12, red_l)
L['hab'] = (0, 6, 9)

# Comms Array (-11,14): tripod + dish + laser
for ang in (0, 2.1, 4.2):
    rod((-11 + 1.6 * math.cos(ang), 14 + 1.6 * math.sin(ang), 0), (-11, 14, 4.2), 0.12, hull2)
dish = sph((-11, 14, 4.6), 2.6, hull, scale=(1, 1, 0.28))
dish.rotation_euler = (math.radians(-50), 0, math.radians(20))
rod((-11, 14, 4.6), (-10.4, 15.6, 6.0), 0.06, hull2)
sph((-10.4, 15.6, 6.0), 0.18, cyan_l)
rod((-10.4, 15.6, 6.0), (10, 120, 120), 0.07, beam)
L['comms'] = (-11, 14, 7.5)

# Water plant (-22,8)
for (x, y, h, rr) in [(-24, 8, 5, 1.6), (-20.5, 8.5, 4, 1.4), (-22.5, 11.5, 3.5, 1.2)]:
    cyl((x, y, h / 2), rr, h, hull, v=48); dome((x, y, h), rr, hull, sy=0.45)
    box((x, y - rr, h * 0.5), (0.2, 0.08, h * 0.7), dark, bevel=0)
rod((-24, 8, 2), (-20.5, 8.5, 2), 0.18, hull2); rod((-20.5, 8.5, 1.4), (-16, 7, 1.4), 0.18, hull2)
L['water'] = (-22, 9, 6.5)

# Return launcher (-25,17)
cyl((-25, 23, 0.25), 5, 0.5, concrete, v=64)
cyl((-25, 23, 7.5), 0.9, 13, hull, v=48)
cone((-25, 23, 15.2), 0.9, 0.0, 2.4, hull)
cyl((-25, 23, 9), 0.92, 0.5, red_l)
for a in (0, 2.1, 4.2):
    cone((-25 + 0.9 * math.cos(a), 23 + 0.9 * math.sin(a), 1.6), 0.5, 0.05, 2, hull2)
for z in range(0, 15, 3):
    rod((-27.2, 22, z), (-27.2, 22, z + 3), 0.1, scaffold); rod((-27.2, 24, z), (-27.2, 24, z + 3), 0.1, scaffold)
    rod((-27.2, 22, z), (-27.2, 24, z + 3), 0.06, scaffold)
rod((-27.2, 23, 11), (-25.9, 23, 11), 0.12, scaffold)
L['launcher'] = (-25, 23, 17)

# Optics lab (12,12)
cyl((12, 12, 1.2), 3.2, 2.4, hull2, v=64)
dome((12, 12, 2.4), 3.0, hull, sy=0.9)
box((12, 9.4, 4.0), (0.8, 1.0, 3.4), dark, rot=(math.radians(-30), 0, 0), bevel=0.02)
rod((12, 11, 3.6), (13, 7.5, 6.5), 0.35, hull)
L['optics'] = (12, 12, 6)

# Sensor mast (21,16)
for z in range(0, 18, 3):
    for k in range(3):
        a1 = k * 2.094; a2 = (k + 1) * 2.094; s1 = 1.2 - z * 0.05; s2 = 1.2 - (z + 3) * 0.05
        rod((21 + s1 * math.cos(a1), 16 + s1 * math.sin(a1), z), (21 + s2 * math.cos(a1), 16 + s2 * math.sin(a1), z + 3), 0.06, hull2)
        rod((21 + s1 * math.cos(a1), 16 + s1 * math.sin(a1), z), (21 + s2 * math.cos(a2), 16 + s2 * math.sin(a2), z + 3), 0.03, hull2)
sph((21, 16, 18.4), 1.0, hull, scale=(1, 1, 0.4))
cyl((21, 16, 17.8), 0.6, 0.8, hull2)
sph((21, 16, 19.1), 0.12, red_l)
L['mast'] = (21, 16, 20)

# Workshop hangar (-16,-6)
h = cyl((-16, -6, 0), 3.6, 9, hull, rot=(math.pi / 2, 0, math.pi / 2), v=64)
box((-16, -6, -2), (12, 12, 4), concrete, bevel=0)  # hides lower half below ground
box((-16, -10.65, 1.4), (4.2, 0.2, 2.8), dark, bevel=0.02)
box((-16, -10.8, 2.95), (4.2, 0.1, 0.12), amber_l, bevel=0)
rod((-11.5, -3, 0), (-11.5, -3, 8.5), 0.18, yellow); rod((-11.5, -3, 8.5), (-19, -3, 8.5), 0.15, yellow)
rod((-19, -3, 8.5), (-19, -3, 6.5), 0.03, dark); box((-19, -3, 6.3), (0.6, 0.6, 0.4), hull2)
L['workshop'] = (-16, -6, 5)

def rover(x, y, yaw, sc_=1.0):
    c = math.cos(yaw); s = math.sin(yaw)
    def P(dx, dy, dz): return (x + dx * c - dy * s, y + dx * s + dy * c, dz)
    box(P(0, 0, 0.75), (1.4, 2.2, 0.55), hull, rot=(0, 0, yaw), bevel=0.05)
    box(P(0, -0.1, 1.15), (1.7, 1.9, 0.06), panel, rot=(0, 0, yaw), bevel=0.01)
    rod(P(0, 0.8, 1.0), P(0, 0.8, 1.7), 0.05, hull2); box(P(0, 0.8, 1.8), (0.5, 0.25, 0.22), hull, rot=(0, 0, yaw), bevel=0.03)
    for dx in (-0.85, 0.85):
        for dy in (-0.8, 0, 0.8):
            cyl(P(dx, dy, 0.35), 0.35, 0.3, dark, rot=(0, math.pi / 2, yaw), v=24, bevel=0.02)
    box(P(0, -1.11, 0.8), (0.5, 0.04, 0.12), red_l, rot=(0, 0, yaw), bevel=0)

rover(-20.5, -10.5, 0.3)
rover(-4.2, -24, 0.06)

# Refinery (-6,-11)
box((-6, -11, 1.4), (5, 3.4, 2.8), hull2, bevel=0.08)
box((-2.6, -11, 1.0), (2.2, 2.6, 2.0), hull, bevel=0.06)
cyl((-7.4, -10.4, 3.8), 0.45, 5, hull, v=24); cyl((-5.8, -10.4, 3.3), 0.4, 4, hull, v=24)
rod((-2.6, -11, 2.0), (0.2, -9, 4.2), 0.35, hull2)
sph((0.4, -8.9, 4.3), 0.6, crystal, scale=(1, 1, 0.7))
L['refinery'] = (-5, -11, 6.5)

# Greenhouse (4,-10)
cyl((4, -10, 0.25), 3.8, 0.5, hull2, v=64)
dome((4, -10, 0.5), 3.5, glass, sy=0.8)
for (px, py) in [(3, -10.5), (5, -9.5), (4.2, -11.5), (2.8, -9), (5.6, -11)]:
    sph((px, py, 0.9), 0.55, plants, scale=(1, 1, 0.6), seg=16, ring=8)
L['green'] = (4, -10, 4)

# Armoury under construction (14,-6)
box((14, -6, 0.2), (9, 7, 0.4), concrete, bevel=0.03)
box((10.6, -6, 1.6), (2.2, 7, 2.4), hull2, bevel=0.05)  # finished section
box((10.6, -9.55, 1.2), (1.2, 0.1, 1.6), dark, bevel=0)
for gx in (10, 12.2, 14.4, 16.6, 18.4):
    for gy in (-9.5, -6, -2.5):
        rod((gx, gy, 0.4), (gx, gy, 5.6), 0.06, scaffold)
for z in (2.0, 3.8, 5.6):
    for gy in (-9.5, -6, -2.5): rod((10, gy, z), (18.4, gy, z), 0.05, scaffold)
    for gx in (10, 14.4, 18.4): rod((gx, -9.5, z), (gx, -2.5, z), 0.05, scaffold)
for (a, b) in [((12.2, -9.5, 0.4), (14.4, -9.5, 2.0)), ((14.4, -9.5, 2.0), (16.6, -9.5, 3.8)), ((16.6, -9.5, 3.8), (18.4, -9.5, 5.6))]:
    rod(a, b, 0.04, scaffold)
# hologram outline of finished building
for (a, b) in [((9.8, -9.7, 6.4), (18.6, -9.7, 6.4)), ((9.8, -2.3, 6.4), (18.6, -2.3, 6.4)), ((9.8, -9.7, 6.4), (9.8, -2.3, 6.4)), ((18.6, -9.7, 6.4), (18.6, -2.3, 6.4)),
               ((18.6, -9.7, 0.4), (18.6, -9.7, 6.4)), ((18.6, -2.3, 0.4), (18.6, -2.3, 6.4)), ((11.5, -6, 7.6), (17, -6, 7.6)), ((9.8, -6, 6.4), (11.5, -6, 7.6)), ((18.6, -6, 6.4), (17, -6, 7.6))]:
    rod(a, b, 0.035, holo)
# tower crane
rod((20.5, -4, 0), (20.5, -4, 13), 0.22, yellow); rod((24, -4, 13), (11, -4, 13), 0.16, yellow)
rod((20.5, -4, 14.6), (11, -4, 13), 0.04, scaffold); rod((20.5, -4, 14.6), (24, -4, 13), 0.04, scaffold)
box((24, -4, 12.6), (1.4, 1, 0.8), concrete, bevel=0.03)
rod((13.5, -4, 13), (13.5, -4, 8.2), 0.025, dark); box((13.5, -4, 7.8), (2.2, 0.4, 0.7), hull2, bevel=0.03)
sph((20.5, -4, 13.35), 0.12, red_l)
L['armoury'] = (14, -6, 8.5)

# Solar farm (27..40, -6..8)
for i in range(5):
    for j in range(3):
        box((28 + i * 3.1, -4 + j * 4.2, 0.9), (2.8, 1.8, 0.06), panel, rot=(math.radians(25), 0, 0), bevel=0.01)
        rod((28 + i * 3.1, -4 + j * 4.2, 0), (28 + i * 3.1, -4 + j * 4.2, 0.8), 0.05, hull2)
L['solar'] = (34, 0, 3)

# empty plot (-30,-6)
cyl((-29, -5, 0.03), 4.2, 0.06, concrete, v=64, bevel=0)
for k in range(12):
    a = k / 12 * 2 * math.pi; sph((-29 + 4.3 * math.cos(a), -5 + 4.3 * math.sin(a), 0.15), 0.1, amber_l, seg=8, ring=6)
L['plot'] = (-29, -5, 2)

# perimeter lights
for k in range(22):
    a = k / 22 * 2 * math.pi; x = 44 * math.cos(a) * 0.98; y = 4 + 28.5 * math.sin(a) * 0.98
    g_ = gz(x, y); rod((x, y, g_ - 0.2), (x, y, g_ + 1.4), 0.05, hull2); sph((x, y, g_ + 1.5), 0.13, amber_l, seg=8, ring=6)

# rocks + crystals outside the plateau
for k in range(70):
    x = rng.uniform(-110, 110); y = rng.uniform(-60, 90)
    if (x / 46) ** 2 + ((y - 4) / 30) ** 2 < 1.5: continue
    s = rng.uniform(0.4, 2.6)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=s, location=(x, y, gz(x, y) + s * 0.2))
    o = bpy.context.active_object; o.scale = (1, rng.uniform(0.7, 1.3), rng.uniform(0.45, 0.8))
    o.rotation_euler = (0, 0, rng.uniform(0, 6))
    for v in o.data.vertices: v.co *= rng.uniform(0.85, 1.15)
    put(o, rock)
    if rng.random() < 0.3:
        for c in range(3):
            bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.25 * s, radius2=0.02, depth=1.3 * s,
                                            location=(x + s * 0.9 + c * 0.3, y - s * 0.4, gz(x, y) + 0.5 * s),
                                            rotation=(rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), 0))
            put(bpy.context.active_object, crystal, smooth=False)

# pebbles on the plateau, avoiding buildings
foot = [(0,6,10),(-11,14,4),(-22,9,5),(-25,23,6),(12,12,5),(21,16,3),(-16,-6,7),(-6,-11,6),(4,-10,5),(14,-6,9),(34,2,10),(-29,-5,5),(-4,-24,3),(-20.5,-10.5,3)]
for k in range(650):
    x = rng.uniform(-60, 60); y = rng.uniform(-45, 40)
    if any((x-a)**2+(y-b)**2 < r*r for a,b,r in foot): continue
    if abs(x + 2*(y+60)/62) < 2.5 and y < 2: continue
    s_ = rng.uniform(0.08, 0.45)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=s_, location=(x, y, gz(x, y) + s_ * 0.1))
    o = bpy.context.active_object; o.scale = (1, rng.uniform(0.6, 1.3), rng.uniform(0.4, 0.8)); o.rotation_euler = (0, 0, rng.uniform(0, 6))
    put(o, rock, smooth=False)

# volumetric dust: rover trail, low drifts, distant dust devil
VOLS = []
def dust_vol(loc, scale, dens, ns=0.35, rot=(0, 0, 0), col='#D9A07A'):
    bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot); o = bpy.context.active_object; o.scale = scale
    m = bpy.data.materials.new('dust%d' % len(VOLS)); m.use_nodes = True; t = m.node_tree
    t.nodes.remove(t.nodes['Principled BSDF'])
    out = t.nodes['Material Output']; pv = t.nodes.new('ShaderNodeVolumePrincipled')
    pv.inputs['Color'].default_value = lin(col); pv.inputs['Anisotropy'].default_value = 0.55
    tcn = t.nodes.new('ShaderNodeTexCoord')
    nz = t.nodes.new('ShaderNodeTexNoise'); nz.inputs['Scale'].default_value = ns * 4; nz.inputs['Detail'].default_value = 5
    t.links.new(tcn.outputs['Object'], nz.inputs['Vector'])
    gr = t.nodes.new('ShaderNodeTexGradient'); gr.gradient_type = 'SPHERICAL'; t.links.new(tcn.outputs['Object'], gr.inputs['Vector'])
    mr = t.nodes.new('ShaderNodeMapRange'); mr.inputs['From Min'].default_value = 0.45; mr.inputs['From Max'].default_value = 0.75
    t.links.new(nz.outputs['Fac'], mr.inputs['Value'])
    mu = t.nodes.new('ShaderNodeMath'); mu.operation = 'MULTIPLY'; t.links.new(mr.outputs['Result'], mu.inputs[0]); t.links.new(gr.outputs['Fac'], mu.inputs[1])
    mu2 = t.nodes.new('ShaderNodeMath'); mu2.operation = 'MULTIPLY'; t.links.new(mu.outputs['Value'], mu2.inputs[0]); mu2.inputs[1].default_value = dens
    t.links.new(mu2.outputs['Value'], pv.inputs['Density']); t.links.new(pv.outputs['Volume'], out.inputs['Volume'])
    o.data.materials.append(m); VOLS.append(o); return o
dust_vol((-4.7, -36.5, 1.3), (2.8, 9.5, 2.0), 1.1, ns=0.5)
dust_vol((-4.5, -29.8, 0.8), (1.8, 3.0, 1.1), 1.6, ns=0.8)
dust_vol((30, -12, 0.6), (14, 6, 1.3), 0.25, ns=0.25)
dust_vol((-34, -14, 0.6), (12, 6, 1.2), 0.25, ns=0.25)
dust_vol((-48, 135, 14), (5, 5, 18), 0.45, ns=0.3)
dust_vol((-48, 135, 2.5), (11, 11, 4), 0.35, ns=0.3)
dust_vol((20, 170, 4), (90, 16, 6), 0.05, ns=0.12)

# ---------------- world + sun
sun_dir = Vector((math.cos(math.radians(71)) * math.cos(math.radians(1.6)), math.sin(math.radians(71)) * math.cos(math.radians(1.6)), math.sin(math.radians(1.6)))).normalized()
wd = bpy.data.worlds.new('mars'); sc.world = wd; wd.use_nodes = True
wn = wd.node_tree; bg = wn.nodes['Background']
tco = wn.nodes.new('ShaderNodeTexCoord')
nrm = wn.nodes.new('ShaderNodeVectorMath'); nrm.operation = 'NORMALIZE'; wn.links.new(tco.outputs['Generated'], nrm.inputs[0])
sxyz = wn.nodes.new('ShaderNodeSeparateXYZ'); wn.links.new(nrm.outputs['Vector'], sxyz.inputs['Vector'])
mpr = wn.nodes.new('ShaderNodeMapRange'); mpr.inputs['From Min'].default_value = -0.02; mpr.inputs['From Max'].default_value = 0.55
wn.links.new(sxyz.outputs['Z'], mpr.inputs['Value'])
ramp = wn.nodes.new('ShaderNodeValToRGB'); ce = ramp.color_ramp.elements
ce[0].color = lin('#E8A27C'); ce[1].color = lin('#2E2238'); ce.new(0.25).color = lin('#B86C58'); ce.new(0.55).color = lin('#5E3848')
wn.links.new(mpr.outputs['Result'], ramp.inputs['Fac'])
dot = wn.nodes.new('ShaderNodeVectorMath'); dot.operation = 'DOT_PRODUCT'
dot.inputs[1].default_value = sun_dir; wn.links.new(nrm.outputs['Vector'], dot.inputs[0])
clampd = wn.nodes.new('ShaderNodeMath'); clampd.operation = 'MAXIMUM'; clampd.inputs[1].default_value = 0; wn.links.new(dot.outputs['Value'], clampd.inputs[0])
pw = wn.nodes.new('ShaderNodeMath'); pw.operation = 'POWER'; pw.inputs[1].default_value = 25; wn.links.new(clampd.outputs['Value'], pw.inputs[0])
pw2 = wn.nodes.new('ShaderNodeMath'); pw2.operation = 'POWER'; pw2.inputs[1].default_value = 9000; wn.links.new(clampd.outputs['Value'], pw2.inputs[0])
halo = wn.nodes.new('ShaderNodeMix'); halo.data_type = 'RGBA'; halo.blend_type = 'ADD'
wn.links.new(pw.outputs['Value'], halo.inputs['Factor']); wn.links.new(ramp.outputs['Color'], halo.inputs['A'])
halo.inputs['B'].default_value = lin('#7FAEFF')
core = wn.nodes.new('ShaderNodeMix'); core.data_type = 'RGBA'; core.blend_type = 'ADD'
wn.links.new(pw2.outputs['Value'], core.inputs['Factor']); wn.links.new(halo.outputs['Result'], core.inputs['A'])
core.inputs['B'].default_value = (14, 13, 12, 1)
wn.links.new(core.outputs['Result'], bg.inputs['Color']); bg.inputs['Strength'].default_value = 1.15

ld = bpy.data.lights.new('sun', 'SUN'); ld.energy = 6.0; ld.color = lin('#FFD3AE')[:3]; ld.angle = math.radians(1.2)
lo = bpy.data.objects.new('sun', ld); sc.collection.objects.link(lo)
lo.rotation_mode = 'QUATERNION'; lo.rotation_quaternion = (-sun_dir).to_track_quat('-Z', 'Y')
# soft cool fill from the sky dome opposite the sun
fd = bpy.data.lights.new('fill', 'SUN'); fd.energy = 0.7; fd.color = lin('#B9A6C8')[:3]; fd.angle = math.radians(40)
fo = bpy.data.objects.new('fill', fd); sc.collection.objects.link(fo)
fo.rotation_euler = (math.radians(40), 0, math.radians(200))

# ---------------- camera
cd = bpy.data.cameras.new('cam'); cd.lens = 27
co = bpy.data.objects.new('cam', cd); sc.collection.objects.link(co); sc.camera = co
co.location = (-6, -50, 15)
target = Vector((2, 30, 2.5))
co.rotation_mode = 'QUATERNION'; co.rotation_quaternion = (target - co.location).to_track_quat('-Z', 'Y')
cd.clip_end = 2000
cd.dof.use_dof = False
cd.shift_x = 0.13

# ---------------- render settings
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = SAMPLES
sc.cycles.use_adaptive_sampling = True
sc.cycles.use_denoising = True
try: sc.cycles.denoiser = 'OPENIMAGEDENOISE'
except Exception: pass
sc.cycles.max_bounces = 4; sc.cycles.volume_bounces = 1; sc.cycles.volume_step_rate = 2.0; sc.cycles.diffuse_bounces = 2; sc.cycles.glossy_bounces = 2; sc.cycles.transmission_bounces = 4
sc.render.resolution_x = W; sc.render.resolution_y = H; sc.render.resolution_percentage = 100
sc.render.image_settings.file_format = 'PNG'
sc.render.filepath = OUT
try:
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.look = 'AgX - Medium High Contrast'
except Exception as e:
    print('look', e)
sc.view_settings.exposure = 0.45

if PASS == 'depth':
    # distance pass via material override; sky transparent
    dm = bpy.data.materials.new('depth'); dm.use_nodes = True; dn = dm.node_tree
    for n in list(dn.nodes): dn.nodes.remove(n)
    out = dn.nodes.new('ShaderNodeOutputMaterial'); em = dn.nodes.new('ShaderNodeEmission')
    cdat = dn.nodes.new('ShaderNodeCameraData'); mrn = dn.nodes.new('ShaderNodeMapRange')
    mrn.inputs['From Min'].default_value = 0; mrn.inputs['From Max'].default_value = 600
    dn.links.new(cdat.outputs['View Distance'], mrn.inputs['Value'])
    gg = dn.nodes.new('ShaderNodeNewGeometry'); sz = dn.nodes.new('ShaderNodeSeparateXYZ'); dn.links.new(gg.outputs['Position'], sz.inputs['Vector'])
    mh = dn.nodes.new('ShaderNodeMapRange'); mh.inputs['From Min'].default_value = -5; mh.inputs['From Max'].default_value = 45
    dn.links.new(sz.outputs['Z'], mh.inputs['Value'])
    cc = dn.nodes.new('ShaderNodeCombineColor'); dn.links.new(mrn.outputs['Result'], cc.inputs['Red']); dn.links.new(mh.outputs['Result'], cc.inputs['Green'])
    dn.links.new(cc.outputs['Color'], em.inputs['Color'])
    for v in VOLS: v.hide_render = True
    dn.links.new(em.outputs['Emission'], out.inputs['Surface'])
    bpy.context.view_layer.material_override = dm
    sc.render.film_transparent = True
    sc.cycles.samples = 4; sc.cycles.use_denoising = False
    sc.view_settings.view_transform = 'Standard'; sc.view_settings.look = 'None'; sc.view_settings.exposure = 0
    sc.render.image_settings.color_depth = '16'
    sc.render.image_settings.color_mode = 'RGBA'

bpy.context.view_layer.update()
# label anchors in pixels
anch = {}
for k, p in L.items():
    v = world_to_camera_view(sc, co, Vector(p)); anch[k] = (round(v.x * 1600), round((1 - v.y) * 900))
sunv = world_to_camera_view(sc, co, co.location + sun_dir * 1000); anch['sun'] = (round(sunv.x * 1600), round((1 - sunv.y) * 900))
json.dump(anch, open(os.path.join(os.path.dirname(OUT), 'anchors.json'), 'w'))
print('ANCHORS', anch)
bpy.ops.render.render(write_still=True)
print('DONE', OUT)
