# v10 -> v11: armature + skin weights. Rest pose = the approved standing Rook (unchanged).
import bpy, sys, math
from mathutils import Vector
argv = sys.argv[sys.argv.index("--")+1:]; src, out = argv[0], argv[1]
bpy.ops.wm.open_mainfile(filepath=src)
sc = bpy.context.scene; o = bpy.data.objects["Rook"]; world = bpy.data.objects["world"]
def sm(a, b, x): t = min(1, max(0, (x-a)/(b-a))); return t*t*(3-2*t)

arm = bpy.data.armatures.new("RookRig"); rig = bpy.data.objects.new("RookRig", arm); sc.collection.objects.link(rig)
rig.parent = world; bpy.context.view_layer.objects.active = rig; bpy.ops.object.mode_set(mode='EDIT')
B = {}
def bone(name, head, tail, parent=None, connect=False):
    b = arm.edit_bones.new(name); b.head = head; b.tail = tail
    if parent: b.parent = B[parent]; b.use_connect = connect
    B[name] = b
bone("root", (0, -0.15, -0.15), (0, -0.15, 0.10))                       # centre of mass: whole-body pitch/roll
bone("body", (0, -0.05, -0.40), (0, -0.25, 0.50), "root")
bone("head", (0, -0.30, 0.52), (0, -0.35, 0.95), "body")
bone("tail", (0, 0.12, -0.30), (0, 0.95, -0.75), "body")
for s, n in ((1, "L"), (-1, "R")):
    hip, knee, ank, toe = ((0.16, 0.0, -0.45), (0.12, -0.06, -0.70), (0.12, -0.10, -0.90), (0.14, -0.30, -0.99)) if s > 0 else \
                          ((-0.17, -0.06, -0.47), (-0.16, 0.0, -0.70), (-0.15, -0.12, -0.925), (-0.15, -0.32, -0.99))
    bone(f"thigh_{n}", hip, knee, "body"); bone(f"shin_{n}", knee, ank, f"thigh_{n}", True); bone(f"foot_{n}", ank, toe, f"shin_{n}", True)
    bone(f"wing_{n}", (s*0.26, -0.12, 0.30), (s*0.26, -0.12, 0.50), "body")
for n, b in B.items():   # stretching the body for flight must not stretch the head, wings or legs
    if n not in ("root", "body"): b.inherit_scale = 'NONE'
bpy.ops.object.mode_set(mode='OBJECT'); bpy.context.view_layer.update()

# skin weights for the scanned body (procedural, smooth bands)
me = o.data; groups = {n: o.vertex_groups.new(name=n) for n in ("body", "head", "tail", "thigh_L", "shin_L", "foot_L")}
for v in me.vertices:
    c = v.co; w = {}
    w["head"] = sm(0.50, 0.64, c.z)
    w["tail"] = sm(0.15, 0.40, c.y) * (1 - sm(-0.25, -0.05, c.z))
    if c.x > 0.03 and c.y < 0.15 and c.z < -0.40:                      # natural left leg
        legness = 1 - sm(-0.48, -0.40, c.z)
        foot = 1 - sm(-0.93, -0.87, c.z); thigh = sm(-0.74, -0.66, c.z); shin = 1 - foot - thigh
        w["thigh_L"], w["shin_L"], w["foot_L"] = legness*thigh, legness*max(0, shin), legness*foot
    w["body"] = max(0.0, 1 - sum(w.values()))
    tot = sum(w.values())
    for n, x in w.items():
        if x > 1e-4: groups[n].add([v.index], x/tot, 'REPLACE')
mw = o.matrix_world.copy(); o.parent = rig; o.matrix_world = mw
mod = o.modifiers.new("rig", 'ARMATURE'); mod.object = rig

# rigid parts ride their bones
def owner(name):
    if name in ("Hat", "EyeDark", "EyeGlow"): return "head"
    if name.startswith(("LegThigh", "LegLight", "LegHip")): return "thigh_R"
    if name.startswith(("LegKnee", "LegShin", "LegPiston")): return "shin_R"
    if name.startswith(("LegAnkle", "FootBlock", "Toe", "Spur")): return "foot_R"
    if name == "WingL": return "wing_L"
    if name == "WingR": return "wing_R"
    return "body"                                                       # collar, lapels, seal
for ob in [ob for ob in bpy.data.objects if ob.parent == o]:
    mw = ob.matrix_world.copy(); ob.parent = rig; ob.parent_type = 'BONE'; ob.parent_bone = owner(ob.name); ob.matrix_world = mw
bpy.context.view_layer.update()
print("parts on bones:", sum(1 for ob in bpy.data.objects if ob.parent == rig and ob.parent_type == 'BONE'))
bpy.ops.wm.save_as_mainfile(filepath=out + ".blend")
