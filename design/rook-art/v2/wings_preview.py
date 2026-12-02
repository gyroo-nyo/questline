# Wing preview in the pose sheet's two flight poses (no rig yet: whole-object rotations only).
import bpy, sys, math, mathutils
from mathutils import Vector
argv = sys.argv[sys.argv.index("--")+1:]
exec(open(__file__.replace("wings_preview.py", "sheet_render.py")).read().split("cam = bpy.data.objects.new")[0])
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.lens = 50
sc.render.resolution_x = 900; sc.render.resolution_y = 640
R = bpy.data.objects["Rook"]; R.rotation_mode = 'XYZ'; WR = bpy.data.objects["WingR"]; WL = bpy.data.objects["WingL"]; r = math.radians
def pose(tilt, dihedral, sweep, pitch):
    R.rotation_euler = (r(tilt), 0, 0)
    for w, s in ((WR, -1), (WL, 1)): w.rotation_euler = (r(pitch), r(-s*dihedral), r(s*sweep))
shots = [("takeoff", (12, 38, 22, 45), -25, 0.1), ("glide", (25, 4, 8, -25), -65, 0.35), ("glide_top", (25, 4, 8, -25), 200, 1.6)]   # first rotation twists the wing about its span
for k, (name, p, ang, el) in enumerate(shots):
    pose(*p); a = r(ang); d = 7.5; tgt = Vector((0, 0, 0.3))
    cam.location = tgt + Vector((d*math.sin(a), -d*math.cos(a), el*2))
    cam.rotation_euler = (tgt - cam.location).to_track_quat('-Z','Y').to_euler(); rig.rotation_euler = (0, 0, a)
    sc.render.filepath = f"{argv[1]}_w{k}.png"; bpy.ops.render.render(write_still=True)

# one wing straight down, to judge its outline
for ob in bpy.data.objects:
    if ob.type == 'MESH' and ob.name != "WingL": ob.hide_render = True
WL.rotation_euler = (0, 0, 0); R.rotation_euler = (0, 0, 0); bpy.context.view_layer.update()
c = WL.matrix_world @ Vector((1.3, 0.5, 0)); cam.data.type = 'ORTHO'; cam.data.ortho_scale = 3.2
cam.location = c + Vector((0, 0, 6)); cam.rotation_euler = (0, 0, 0); rig.rotation_euler = (0, 0, 0)
sc.render.filepath = f"{argv[1]}_w3.png"; bpy.ops.render.render(write_still=True)
