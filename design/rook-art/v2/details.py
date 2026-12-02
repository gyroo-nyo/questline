# v6 -> v7: wax seal, mechanical right leg, fuller neck with front lapels. Everything else untouched.
import bpy, bmesh, sys, math, mathutils
from mathutils import Vector
argv = sys.argv[sys.argv.index("--")+1:]; src, out = argv[0], argv[1]
bpy.ops.wm.open_mainfile(filepath=src)
o = bpy.data.objects["Rook"]; me = o.data; M = bpy.data.materials
def hexc(h): return tuple((int(h[i:i+2],16)/255)**2.2 for i in (1,3,5)) + (1,)
def newmat(name, h, rough, metal=0, spec=.5, emit=None, strength=0):
    m = M.get(name) or M.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = hexc(h); b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal
    b.inputs["Specular IOR Level"].default_value = spec
    if emit: b.inputs["Emission Color"].default_value = hexc(emit); b.inputs["Emission Strength"].default_value = strength
    return m
def flat(ob):
    for p in ob.data.polygons: p.use_smooth = False
def link(ob, mat): ob.data.materials.append(mat); ob.parent = o; flat(ob); return ob
def hit_front(x, z):
    ok, p, n, _ = o.ray_cast(Vector((x, -3, z)), Vector((0, 1, 0))); return p, n
def segment(name, a, b, r, sides, mat):
    a, b = Vector(a), Vector(b); d = b - a
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=r, depth=d.length, location=(a+b)/2)
    ob = bpy.context.active_object; ob.name = name; ob.rotation_euler = d.to_track_quat('Z','Y').to_euler(); return link(ob, mat)

# ---------- 1. neck: fuller, so the head sits into the collar like the sheet ----------
def sm(a, b, x): t = min(1, max(0, (x-a)/(b-a))); return t*t*(3-2*t)
ncx, ncy = -0.024, -0.268
mats = [m.name for m in me.materials]
beak = {v for p in me.polygons if mats[p.material_index].startswith("beak") for v in p.vertices}
for v in me.vertices:
    c = v.co
    if v.index in beak or c.y < -0.56: continue
    w = sm(0.36, 0.46, c.z) * (1 - sm(0.58, 0.68, c.z))
    if w: k = 1 + 0.12*w; c.x = ncx + (c.x-ncx)*k; c.y = ncy + (c.y-ncy)*k
me.update(); bpy.context.view_layer.update()

# ---------- 1b. collar: fewer, broader blades that flare out from the shoulders (sheet), not a crown hugging the head ----------
for ob in [ob for ob in bpy.data.objects if ob.name.startswith("CollarShard")]: bpy.data.objects.remove(ob)
NZ, NR = 0.50, 0.29
for k, deg in enumerate(range(-140, 141, 35)):        # 0 = straight back, front left open for the face and seal
    a = math.radians(deg); side = abs(deg)
    h = 0.30 if side <= 105 else 0.20
    d = Vector((math.sin(a), math.cos(a), 0)); t = Vector((d.y, -d.x, 0))
    base = Vector((ncx, ncy, NZ)) + d*NR
    tip = base + Vector((0, 0, h)) + d*(0.17 if side >= 35 else 0.08)
    bw, th = 0.19, 0.04
    mid = base.lerp(tip, 0.45) + d*0.035              # a ridge down the outside face so each blade catches light in two planes
    pts = [base + t*bw/2 - d*th, base - t*bw/2 - d*th, base - t*bw/2 + d*th, base + t*bw/2 + d*th, tip, mid]
    bm = bmesh.new(); vs = [bm.verts.new(p) for p in pts]
    for f in ((0,1,2,3), (0,4,1), (1,4,5,2), (2,5,4), (2,4,5)[::-1] if False else (3,5,4)[::-1], (3,2,5), (3,4,0)):
        try: bm.faces.new([vs[i] for i in f])
        except ValueError: pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m = bpy.data.meshes.new(f"shard{k}"); bm.to_mesh(m); bm.free()
    ob = bpy.data.objects.new(f"CollarShard{k}", m); bpy.context.scene.collection.objects.link(ob)
    link(ob, M["feather2" if k % 2 else "feather1"])

# ---------- 2. lapels: two faceted feather plates forming a V down to the seal ----------
lapel_mat = M["feather2"]
for s in (-1, 1):
    p1, n1 = hit_front(s*0.22, 0.60); p2, n2 = hit_front(s*0.27, 0.47); tip, nt = hit_front(s*0.055, 0.37)
    pts = [p1 + n1*0.02, p2 + n2*0.02, tip + nt*0.018]
    back = [p - (n1+n2+nt).normalized()*0.03 for p in pts]
    bm = bmesh.new(); vs = [bm.verts.new(p) for p in pts + back]
    for f in ((0,1,2), (5,4,3), (0,3,4,1), (1,4,5,2), (2,5,3,0)): bm.faces.new([vs[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m = bpy.data.meshes.new(f"lapel{s}"); bm.to_mesh(m); bm.free()
    ob = bpy.data.objects.new("Lapel" + ("L" if s > 0 else "R"), m); bpy.context.scene.collection.objects.link(ob); link(ob, lapel_mat)

# ---------- 3. wax seal: irregular poured rim, domed, with a pressed ring ----------
old = bpy.data.objects["Seal"]; sloc = old.matrix_world.translation.copy(); bpy.data.objects.remove(old)
p, n = hit_front(0.0, sloc.z)
wax = newmat("wax", "#7A161C", 0.32, spec=0.6)
R, H = 0.072, 0.03
rim = [R*(1 + 0.10*math.sin(3*a + 0.7) + 0.06*math.sin(5*a + 2.1)) for a in [i*2*math.pi/18 for i in range(18)]]
bm = bmesh.new()
def ring(rs, z, scale=1): return [bm.verts.new((r*scale*math.cos(i*2*math.pi/18), r*scale*math.sin(i*2*math.pi/18), z)) for i, r in enumerate(rs)]
r0 = ring(rim, 0); r1 = ring(rim, H*0.85, 0.82); r2 = ring(rim, H*0.55, 0.55); r3 = ring(rim, H*0.75, 0.42)
top = bm.verts.new((0, 0, H*0.8)); bot = bm.verts.new((0, 0, -0.004))
for a, b in ((r0, r1), (r1, r2), (r2, r3)):
    for i in range(18): bm.faces.new([a[i], a[(i+1)%18], b[(i+1)%18], b[i]])
for i in range(18): bm.faces.new([r3[i], r3[(i+1)%18], top]); bm.faces.new([r0[(i+1)%18], r0[i], bot])
m = bpy.data.meshes.new("seal"); bm.to_mesh(m); bm.free()
seal = bpy.data.objects.new("Seal", m); bpy.context.scene.collection.objects.link(seal)
seal.location = p + n*0.004; seal.rotation_euler = n.to_track_quat('Z','Y').to_euler(); link(seal, wax)

# ---------- 4. robotic right leg: hip joint, angled thigh plate, knee with cyan bars, twin shin rods, ankle ----------
for ob in [ob for ob in bpy.data.objects if ob.name.startswith("LegLight")]: bpy.data.objects.remove(ob)
bm = bmesh.new(); bm.from_mesh(me)
gone = [f for f in bm.faces if f.calc_center_median().z < -0.55 and f.calc_center_median().x < -0.03 and f.calc_center_median().y < 0.15]   # whole scanned right leg incl. the lumpy foot
print("scanned leg faces removed", len(gone))
bmesh.ops.delete(bm, geom=gone, context='FACES')
bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(me); bm.free(); flat(o)
# shorter coat, longer legs (sheet: coat hem at 73% of his height, ours was 81%). Only below the belly moves;
# the tail (behind, y > 0.3) and the feet (z < -0.90) stay where they are. Both pieces meet at -0.52 + 0.096*w.
for v in me.vertices:
    c = v.co; w = 1 - sm(0.0, 0.30, c.y)
    if -0.52 <= c.z < -0.20: c.z = -0.20 + (c.z + 0.20) * (1 - 0.30*w)
    elif -0.90 <= c.z < -0.52: c.z = -0.90 + (c.z + 0.90) * (0.38 + 0.096*w) / 0.38
for v in me.vertices:   # the shorter coat came out too thin at the hips (measured 0.27 vs sheet 0.36): fill it back out
    c = v.co; c.x *= 1 + 0.25 * sm(-0.46, -0.38, c.z) * (1 - sm(-0.24, -0.10, c.z))
me.update()
gun = newmat("gunmetal", "#6A737F", 0.28, metal=0.95); joint = newmat("joint", "#2A2F37", 0.4, metal=0.85)
steel = newmat("steel", "#A7AFB9", 0.35, metal=0.6)   # reads as bright metal even in a dim room (the shin in the sheet)
armour = newmat("armour", "#1E232A", 0.35, metal=0.8)
cyan = newmat("cyan_bar", "#5FE3FF", 0.2, emit="#5FE3FF", strength=10)
steel = newmat("steel", "#8C949E", 0.3, metal=0.75)   # toned down: #A7AFB9 read chalk-white on the foot
def cone(name, a, b, r1, r2, sides, mat):
    a, b = Vector(a), Vector(b); d = b - a
    bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=r1, radius2=r2, depth=d.length, location=(a+b)/2)
    ob = bpy.context.active_object; ob.name = name; ob.rotation_euler = d.to_track_quat('Z','Y').to_euler(); return link(ob, mat)
H_ = Vector((-0.17, -0.06, -0.47)); K = Vector((-0.16, 0.0, -0.70)); A = Vector((-0.15, -0.12, -0.925))
segment("LegHip", H_ - Vector((0.06,0,0)), H_ + Vector((0.06,0,0)), 0.075, 8, joint)
# thigh: a wide dark armour plate, broad at the hip and narrower at the knee (sheet)
cone("LegThigh", H_, K, 0.10, 0.07, 4, armour).rotation_euler.rotate_axis('Z', math.radians(45))
for dz in (0.035, 0.06):   # the "=" bars on the outside of the thigh
    c = H_.lerp(K, 0.80) + Vector((0, 0, dz - 0.05)); c.x = K.x - 0.08
    bpy.ops.mesh.primitive_cube_add(size=1, location=c); bar = bpy.context.active_object; bar.name = f"LegLight{dz}"
    bar.scale = (0.01, 0.065, 0.012); bar.rotation_euler = (K-H_).to_track_quat('Z','Y').to_euler(); link(bar, cyan)
# the front slit: placed on the plate's front face along the thigh axis (raycast on an un-updated object missed before)
fc = H_.lerp(K, 0.5); ax = (K - H_).normalized(); fwd = Vector((0, -1, 0)); fwd = (fwd - ax*fwd.dot(ax)).normalized()
bpy.ops.mesh.primitive_cube_add(size=1, location=fc + fwd*0.068); bar = bpy.context.active_object; bar.name = "LegLightFront"
bar.scale = (0.018, 0.012, 0.09); bar.rotation_euler = ax.to_track_quat('Z','Y').to_euler(); link(bar, cyan)
# knee: steel bracket with a dark pin
segment("LegKnee", K - Vector((0.065,0,0)), K + Vector((0.065,0,0)), 0.06, 8, joint)
for sx in (-1, 1): segment(f"LegKneeCap{sx}", K + Vector((sx*0.066,0,0)), K + Vector((sx*0.076,0,0)), 0.045, 8, steel)
# shin: a flat steel blade (not a stick), with a dark piston behind it
cone("LegShin", K, A, 0.055, 0.04, 4, steel).rotation_euler.rotate_axis('Z', math.radians(45))
segment("LegPiston", K + Vector((0, 0.05, -0.03)), A + Vector((0, 0.04, 0.05)), 0.018, 6, joint)
segment("LegAnkle", A - Vector((0.045,0,0)), A + Vector((0.045,0,0)), 0.042, 8, joint)
# mechanical foot: three jointed front talons and one back spur, steel segments, dark pins, sharp claws
G = -0.995
# a dark foot block under the ankle, so the foot sits planted like the sheet
bpy.ops.mesh.primitive_cube_add(size=1, location=(A.x, A.y - 0.01, G + 0.03)); fb = bpy.context.active_object; fb.name = "FootBlock"
fb.scale = (0.10, 0.09, 0.045); link(fb, joint)
for i, deg in enumerate((-30, 0, 30)):
    d = Vector((math.sin(math.radians(deg)), -math.cos(math.radians(deg)), 0)); L = 0.20 if deg == 0 else 0.17
    p0 = Vector((A.x, A.y, G + 0.028)) + d*0.04; p1 = Vector((A.x, A.y, G + 0.024)) + d*L*0.55; p2 = Vector((A.x, A.y, G + 0.02)) + d*L
    segment(f"Toe{i}a", p0, p1, 0.03, 5, steel); segment(f"Toe{i}j", p1 - Vector((d.y, -d.x, 0))*0.032, p1 + Vector((d.y, -d.x, 0))*0.032, 0.026, 6, joint)
    segment(f"Toe{i}b", p1, p2, 0.025, 5, steel); cone(f"Toe{i}c", p2, p2 + d*0.06 + Vector((0, 0, -0.018)), 0.024, 0.0, 5, joint)
p1 = Vector((A.x, A.y + 0.10, G + 0.022)); segment("Spur", Vector((A.x, A.y + 0.03, G + 0.028)), p1, 0.026, 5, steel)
cone("SpurClaw", p1, p1 + Vector((0, 0.05, -0.016)), 0.022, 0.0, 5, joint)
# matte beak: rim lights were glancing off it and turning his face white from the front
for name, h in (("beak", "#14171C"), ("beak_low", "#0C0E12")):
    b = M[name].node_tree.nodes["Principled BSDF"]; b.inputs["Specular IOR Level"].default_value = 0.04; b.inputs["Roughness"].default_value = 0.92; b.inputs["Base Color"].default_value = hexc(h)
bpy.ops.wm.save_as_mainfile(filepath=out + ".blend")
