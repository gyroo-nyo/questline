# Poses Rook with the rig like the pose sheet and renders each one (same studio as sheet_render).
import bpy, sys, math
from mathutils import Vector, Quaternion
argv = sys.argv[sys.argv.index("--")+1:]
exec(open(__file__.replace("rig_preview.py", "sheet_render.py")).read().split("cam = bpy.data.objects.new")[0])
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.lens = 50
sc.render.resolution_x = 900; sc.render.resolution_y = 640
rig = bpy.data.objects["RookRig"]; P = rig.pose.bones; r = math.radians
X, Y, Z = Vector((1, 0, 0)), Vector((0, 0, 1)) * 0 + Vector((0, 1, 0)), Vector((0, 0, 1))
def reset():
    for pb in P: pb.rotation_mode = 'QUATERNION'; pb.rotation_quaternion = Quaternion(); pb.scale = (1, 1, 1); pb.location = (0, 0, 0)
def rot(name, axis, deg):   # rotate a bone about an armature-space axis (as it was at rest)
    pb = P[name]; a = pb.bone.matrix_local.to_3x3().inverted() @ axis
    pb.rotation_quaternion = Quaternion(a.normalized(), r(deg)) @ pb.rotation_quaternion
from mathutils import Matrix
def E(x=0, y=0, z=0): return (Matrix.Rotation(r(z), 3, 'Z') @ Matrix.Rotation(r(y), 3, 'Y') @ Matrix.Rotation(r(x), 3, 'X'))
def world(name, R):
    """Give a bone a final orientation in world space (R = rotation from its rest pose), wherever its parents moved it."""
    bpy.context.view_layer.update(); pb = P[name]
    head = pb.matrix.translation.copy()
    pb.matrix = Matrix.Translation(head) @ (R @ pb.bone.matrix_local.to_3x3()).to_4x4()
def wings(raise_, sweep, twist):            # relative to the built spread pose (28 deg up, 10 deg back)
    for n, s in (("L", 1), ("R", -1)): world(f"wing_{n}", E(z=s*sweep, y=-s*raise_) @ E(x=twist))
def legs(thigh, shin, foot):                # +X rotation swings a hanging bone backwards
    for n in ("L", "R"): world(f"thigh_{n}", E(x=thigh)); world(f"shin_{n}", E(x=shin)); world(f"foot_{n}", E(x=foot))
def fold_wings():
    for n in ("L", "R"): P[f"wing_{n}"].scale = (0.001, 0.001, 0.001)
poses = {
    "perch":    lambda: fold_wings(),
    "headturn": lambda: (fold_wings(), world("head", E(z=-50, x=-6))),
    "takeoff":  lambda: (rot("root", X, 45), world("head", E(x=8)), world("tail", E(x=12)), wings(4, 30, 40), legs(15, 30, 80)),
    "glide":    lambda: (rot("root", X, 72), setattr(P["body"], "scale", (0.88, 1.22, 0.88)), world("head", E(x=12)), world("tail", E(x=22)), wings(-22, 6, 0), legs(62, 58, 150)),
}
shots = [("perch", -40, 0.3, 7.0), ("headturn", -40, 0.3, 7.0), ("takeoff", 30, 0.9, 8.5), ("glide", -60, 0.7, 8.0)]
for k, (name, ang, el, d) in enumerate(shots):
    reset(); poses[name](); bpy.context.view_layer.update()
    a = r(ang); tgt = Vector((0, 0, 0.25))
    cam.location = tgt + Vector((d*math.sin(a), -d*math.cos(a), el*2))
    cam.rotation_euler = (tgt - cam.location).to_track_quat('-Z', 'Y').to_euler(); rig.rotation_euler = (0, 0, 0)
    globals()["rig_lights"] = None
    bpy.data.objects["lights"].rotation_euler = (0, 0, a)
    sc.render.filepath = f"{argv[1]}_{k}.png"; bpy.ops.render.render(write_still=True)
