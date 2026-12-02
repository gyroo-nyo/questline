# Pass 2 on the painted model: a hand-modelled hat (sheet proportions) and measured colours.
import bpy, sys, math, mathutils, bmesh
argv = sys.argv[sys.argv.index("--")+1:]; blend, out = argv[0], argv[1]
bpy.ops.wm.open_mainfile(filepath=blend)
o = bpy.data.objects["Rook"]; me = o.data
mi = {m.name: k for k, m in enumerate(me.materials)}
# weld: the glTF round-trip split every triangle's corners apart; join them so edits can't tear the surface
bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
print("open edges at load", sum(1 for e in bm.edges if e.is_boundary)); bm.to_mesh(me); bm.free()
hat_ids = {mi["hat"], mi["band"]}
hv = [me.vertices[v].co.copy() for p in me.polygons if p.material_index in hat_ids for v in p.vertices]
zb = min(v.z for v in hv); zt = max(v.z for v in hv)
c = sum(hv, mathutils.Vector()) / len(hv)
print("old hat z", round(zb,3), round(zt,3), "centre", tuple(round(x,3) for x in c))
# longer, sharper beak (the sheet's is ~20% longer): stretch beak verts forward from its base
bv = {v for p in me.polygons if p.material_index in (mi["beak"], mi["beak_low"]) for v in p.vertices}
base = max(me.vertices[v].co.y for v in bv)
bz = sum(me.vertices[v].co.z for v in bv)/len(bv); bx = sum(me.vertices[v].co.x for v in bv)/len(bv)
for v in bv:   # longer and slimmer, tapering to a sharp point like the sheet
    co = me.vertices[v].co; t = min(1, max(0, (base - co.y)/0.35))
    co.y = base + (co.y - base)*1.22; co.x = bx + (co.x-bx)*(0.78 - 0.25*t); co.z = bz + (co.z-bz)*(0.88 - 0.2*t)
# --- build: the sheet's strong silhouette (measured against it, see compare-v5 width table) ---
def sm(a, b, x): t = min(1, max(0, (x-a)/(b-a))); return t*t*(3-2*t)
def band(x, a, b, c, d): return sm(a, b, x) * (1 - sm(c, d, x))
legs = lambda co: co.z < -0.64 and co.y < 0.06
for v in me.vertices:
    co = v.co
    if v.index in bv or legs(co): continue
    sh = band(co.z, 0.0, 0.14, 0.26, 0.38)                 # shoulders / upper chest +22% wide, +6% deep
    belly = band(co.z, -0.58, -0.48, -0.38, -0.28)          # lower belly tapers like a coat
    co.x *= (1 + 0.14*sh) * (1 - 0.12*belly); co.y = -0.05 + (co.y + 0.05)*(1 + 0.06*sh)
    r = math.hypot(co.x, co.y + 0.30)                       # old collar spikes: pull in close to the neck
    pull = band(co.z, 0.36, 0.44, 0.62, 0.72) * sm(0.20, 0.30, abs(co.x)) * (1 if co.y > -0.58 else 0)
    co.x *= 1 - 0.20*pull
# thicker legs and bigger talons, scaled about each leg's own axis
for side in (-1, 1):
    lv = [v for v in me.vertices if legs(v.co) and v.co.x*side > 0]
    for z0 in [(-1.0 + 0.04*i) for i in range(10)]:
        sl = [v for v in lv if z0 <= v.co.z < z0 + 0.04]
        if not sl: continue
        cx = sum(v.co.x for v in sl)/len(sl); cy = sum(v.co.y for v in sl)/len(sl)
        k = 1.3
        inward = sm(-0.66, -0.78, z0) * 0.30          # bring the stance in (sheet: feet 0.24 x height)
        for v in sl: v.co.x = cx*(1-inward) + (v.co.x-cx)*k; v.co.y = cy + (v.co.y-cy)*k
for ob in bpy.data.objects:
    if ob.name.startswith("LegLight"): ob.scale.x *= 1.3; ob.scale.y *= 1.3; ob.location.x *= 1 - sm(-0.66, -0.78, ob.location.z)*0.30
# longer legs (sheet: coat ends higher, more leg shows): lift everything above the legs, stretch the legs to meet it
LIFT = 0.12; LEG_TOP = -0.64
for v in me.vertices:
    if legs(v.co): v.co.z = -1.0 + (v.co.z + 1.0) * (1 + LIFT/(LEG_TOP + 1.0))
    else: v.co.z += LIFT
for ob in bpy.data.objects:
    if ob.parent == o:
        if ob.name.startswith("LegLight"): ob.location.z = -1.0 + (ob.location.z + 1.0) * (1 + LIFT/(LEG_TOP + 1.0))
        else: ob.location.z += LIFT
zb += LIFT
# remove the scanned hat
bm = bmesh.new(); bm.from_mesh(me)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in hat_ids], context='FACES')
bm.to_mesh(me); bm.free()
def hexc(h): return tuple((int(h[i:i+2],16)/255)**2.2 for i in (1,3,5)) + (1,)
def setc(name, h, rough=None, spec=0.18):
    b = bpy.data.materials[name].node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = hexc(h)
    b.inputs["Specular IOR Level"].default_value = spec   # matte like the sheet: highlights only at the rims
    if rough is not None: b.inputs["Roughness"].default_value = rough
# measured from the sheet (render-calibrated): navy-black feathers, darker chest, grey beak, deep wax red
for n, h in (("feather0","#06080C"),("feather1","#0D1220"),("feather2","#17213D"),("feather3","#1C2848")): setc(n, h, .82)
setc("beak","#23272E",.7); setc("beak_low","#16191E",.7); setc("seal","#8E1F24",.4); setc("leg","#20242B",.6)
setc("hat","#0A0C11",.85); setc("band","#050608",.6)
# new hat: wide flat brim + slightly tapered crown + band, tilted a touch forward and to his left
r_brim, r_crown, h_crown = 0.335, 0.20, 0.15   # measured: brim = 0.79 x body width, as in the sheet
z0 = zb + 0.03
bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=r_brim, depth=0.03, location=(c.x, c.y, z0)); brim = bpy.context.active_object
bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=r_crown, radius2=r_crown*0.86, depth=h_crown, location=(c.x, c.y, z0 + h_crown/2)); crown = bpy.context.active_object
bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=r_crown+0.008, radius2=r_crown*0.97+0.008, depth=0.055, location=(c.x, c.y, z0 + 0.045)); band = bpy.context.active_object
for ob, mat in ((brim, "hat"), (crown, "hat"), (band, "band")): ob.data.materials.append(bpy.data.materials[mat])
bpy.ops.object.select_all(action='DESELECT')
for ob in (brim, crown, band): ob.select_set(True)
bpy.context.view_layer.objects.active = brim; bpy.ops.object.join(); hat = bpy.context.active_object; hat.name = "Hat"
bpy.context.scene.cursor.location = (c.x, c.y, z0); bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
hat.rotation_euler = (math.radians(-3), math.radians(-5), 0)
hat.parent = o
for p in hat.data.polygons: p.use_smooth = False
cy = bpy.data.materials["cyan"].node_tree.nodes["Principled BSDF"]; cy.inputs["Emission Strength"].default_value = 2.5
for ob in list(bpy.data.objects):   # one thin cyan ring at the knee, like the sheet
    if ob.name.startswith("LegLight"):
        if "-0.86" in ob.name: bpy.data.objects.remove(ob)
        else: ob.scale.z = 0.5
setc("metal", "#2E333B", .35); bpy.data.materials["metal"].node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = 0.85
# a new collar: sharp feather shards wrapping the neck, tallest at the sides (framing the face), open at the front
ring = [v.co for v in me.vertices if 0.36 + LIFT < v.co.z < 0.44 + LIFT]
ncx = sum(c.x for c in ring)/len(ring); ncy = sum(c.y for c in ring)/len(ring)
nr = sorted(math.hypot(c.x-ncx, c.y-ncy) for c in ring)[int(len(ring)*0.6)]
print("neck", round(ncx,3), round(ncy,3), round(nr,3))
shards = []
for k, deg in enumerate(range(-130, 131, 26)):            # 0 deg = straight back (+Y)
    a = math.radians(deg); side = abs(deg)
    h = 0.17 + 0.12*math.sin(math.radians(min(side, 120)*1.5 if side < 60 else 90)) - (0.06 if side > 110 else 0)
    bw, th = 0.14, 0.05
    d = mathutils.Vector((math.sin(a), math.cos(a), 0)); t = mathutils.Vector((d.y, -d.x, 0))
    base = mathutils.Vector((ncx, ncy, 0.40 + LIFT)) + d*(nr*0.92)
    lean = d*0.10 + mathutils.Vector((0, 0.03, 0))
    tip = base + mathutils.Vector((0, 0, h)) + lean
    verts = [base + t*bw/2 - d*th, base - t*bw/2 - d*th, base - t*bw/2 + d*th, base + t*bw/2 + d*th, tip]
    bm = bmesh.new(); vs = [bm.verts.new(p) for p in verts]
    for f in ((0,1,2,3), (0,4,1), (1,4,2), (2,4,3), (3,4,0)): bm.faces.new([vs[i] for i in f])
    m = bpy.data.meshes.new(f"shard{k}"); bm.to_mesh(m); bm.free()
    ob = bpy.data.objects.new(f"CollarShard{k}", m); bpy.context.scene.collection.objects.link(ob)
    m.materials.append(bpy.data.materials["feather2" if k % 2 else "feather1"]); ob.parent = o; shards.append(ob)
    for p in m.polygons: p.use_smooth = False
# close every hole in the shell (the scan + decimation left gaps in the face; you could see inside the head)
bm = bmesh.new(); bm.from_mesh(me)
open_edges = [e for e in bm.edges if e.is_boundary]
print("open edges", len(open_edges))
bmesh.ops.holes_fill(bm, edges=open_edges, sides=0)
bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
print("open edges after", sum(1 for e in bm.edges if e.is_boundary))
bm.to_mesh(me); bm.free()
for p in me.polygons: p.use_smooth = False
# re-seat the seal on the new (broader, deeper) chest
me.update(); bpy.context.view_layer.update()
seal = bpy.data.objects["Seal"]
ok, hit, nrm, _ = o.ray_cast(mathutils.Vector((0, -2, 0.23 + LIFT)), mathutils.Vector((0, 1, 0)))
seal.parent = None; seal.location = o.matrix_world @ (hit + nrm*0.012)
seal.rotation_euler = nrm.to_track_quat('Z','Y').to_euler(); seal.parent = o; seal.matrix_parent_inverse = o.matrix_world.inverted()
print("seal at", tuple(round(x,3) for x in hit))
bpy.ops.wm.save_as_mainfile(filepath=out + ".blend")
