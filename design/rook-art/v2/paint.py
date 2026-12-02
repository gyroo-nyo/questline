# Paints Rook by region with his palette (flat colour per face), saves .blend + .glb.
# Model faces -Y (beak), up +Z; his right = -X (robotic leg), glowing eye on his left (+X).
import bpy, sys, random, mathutils
argv = sys.argv[sys.argv.index("--")+1:]; src, out = argv[0], argv[1]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=src)
o = [o for o in bpy.context.scene.objects if o.type=='MESH'][0]; o.name = "Rook"
me = o.data; me.materials.clear()
def hexc(h): return tuple((int(h[i:i+2],16)/255)**2.2 for i in (1,3,5)) + (1,)
def mat(name, h, rough=.55, metal=0., emit=None, strength=0.):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = hexc(h); b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal
    if emit: b.inputs["Emission Color"].default_value = hexc(emit); b.inputs["Emission Strength"].default_value = strength
    me.materials.append(m); return len(me.materials)-1
FEATHER = [mat(f"feather{i}", h, .8) for i,h in enumerate(["#0B0D12","#10141E","#151B2B","#1A2340"])]
HAT, BAND, BEAK, BEAK2 = mat("hat","#15171C",.85), mat("band","#08090C",.6), mat("beak","#3A3F48",.4), mat("beak_low","#262A32",.45)
SEAL, EYE, EYEDARK = mat("seal","#B3262E",.35), mat("eye","#F4F8FF",.2,0,"#F4F8FF",12), mat("eye_dark","#050608",.15)
LEG, METAL, LIGHT = mat("leg","#2B2F36",.6), mat("metal","#8C939E",.3,1.), mat("cyan","#5FE3FF",.2,0,"#5FE3FF",8)
rnd = random.Random(1124)
seal_c = mathutils.Vector((0, -0.58, 0.23))
for p in me.polygons:
    c, n = p.center, p.normal
    i = FEATHER[1]              # faceted sheen: per-face value jitter
    if abs(n.x) > .55 and -0.55 < c.z < 0.25 and c.y > -0.35: i = FEATHER[2]   # wing panels read bluer
    if c.z > 0.745: i = BAND if 0.795 < c.z < 0.835 and abs(c.x) < .19 else HAT
    if c.y < -0.625 and 0.42 < c.z < 0.67: i = BEAK if n.z > -0.2 else BEAK2
    if (c - seal_c).length < 0.075 and n.y < -0.3: i = SEAL
    for sx, m in ((1, EYE), (-1, EYEDARK)):
        if c.x*sx > 0.18 and (mathutils.Vector((c.y, c.z)) - mathutils.Vector((-0.49, 0.69))).length < 0.06: i = m
    if c.z < -0.64 and c.y < 0.06:
        i = LEG
        if c.x < -0.02:   # his right leg is the machine
            i = METAL
            if -0.79 < c.z < -0.73 and n.x < -0.5: i = LIGHT
    p.material_index = i
    p.use_smooth = False
# Proportions to match the sheet: head + hat 18% bigger (soft falloff at the neck), hat brim 12% wider.
def smooth(a, b, x): t = min(1, max(0, (x-a)/(b-a))); return t*t*(3-2*t)
P = mathutils.Vector((0, -0.35, 0.40)); K = 0.18
grow = lambda v: P + (v-P)*(1 + K*smooth(0.38, 0.50, v.z))
for v in me.vertices: v.co = grow(v.co.copy())
hat = [v for v in me.vertices if v.co.z > grow(mathutils.Vector((0,-0.4,0.77))).z]
hc = sum((v.co for v in hat), mathutils.Vector()) / max(1, len(hat))
for v in hat: v.co.x = hc.x + (v.co.x-hc.x)*1.12; v.co.y = hc.y + (v.co.y-hc.y)*1.12
me.update()
# The eyes are their own small gems (so the glow reads, and they can blink and pulse later).
bpy.context.view_layer.update()
for sx, m in ((1, EYE), (-1, EYEDARK)):
    eyep = grow(mathutils.Vector((0, -0.49, 0.69)))
    ok, hit, nrm, _ = o.ray_cast(mathutils.Vector((sx*2, eyep.y, eyep.z)), mathutils.Vector((-sx, 0, 0)))
    print("eye hit", sx, ok, tuple(round(v,3) for v in hit))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=6, radius=0.04, location=hit - mathutils.Vector((sx*0.012, 0, 0)))
    e = bpy.context.active_object; e.name = "EyeGlow" if sx > 0 else "EyeDark"; e.data.materials.append(me.materials[m]); e.parent = o
# The wax seal: a real round disc on his chest, not painted triangles.
for p in me.polygons:
    if p.material_index == SEAL: p.material_index = FEATHER[1]
ok, hit, nrm, _ = o.ray_cast(mathutils.Vector((0, -2, 0.23)), mathutils.Vector((0, 1, 0)))
bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.062, depth=0.03, location=hit + nrm*0.008)
seal = bpy.context.active_object; seal.name = "Seal"; seal.rotation_euler = nrm.to_track_quat('Z','Y').to_euler()
seal.data.materials.append(me.materials[SEAL]); seal.parent = o
# The robotic right leg: gunmetal, with two thin cyan rings (knee, ankle).
me.materials[METAL].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = hexc("#4A505A")
for z in (-0.74, -0.86):
    leg = [o.matrix_world @ v.co for v in me.vertices if v.co.x < -0.02 and abs(v.co.z - z) < 0.02 and v.co.y < 0.06 and abs(v.co.x) < 0.3]
    if not leg: continue
    c = sum(leg, mathutils.Vector()) / len(leg); r = max((mathutils.Vector((v.x-c.x, v.y-c.y)).length for v in leg)) + 0.006
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=r, depth=0.018, location=(c.x, c.y, z))
    ring = bpy.context.active_object; ring.name = f"LegLight{z}"; ring.data.materials.append(me.materials[LIGHT]); ring.parent = o
bpy.ops.wm.save_as_mainfile(filepath=out + ".blend")
bpy.ops.export_scene.gltf(filepath=out + ".glb")
print("painted", {m.name: sum(1 for p in me.polygons if p.material_index == k) for k, m in enumerate(me.materials)})
