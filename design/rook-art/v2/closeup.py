# Close-ups of the parts the owner flagged: face/neck/seal (front, 3/4) and the robotic leg.
import bpy, sys, math, mathutils
from mathutils import Vector
argv = sys.argv[sys.argv.index("--")+1:]; blend, out = argv[0], argv[1]
sys.argv = [sys.argv[0], "--", blend, out]
exec(open(__file__.replace("closeup.py", "sheet_render.py")).read().split("cam = bpy.data.objects.new")[0])   # same studio + lights
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.lens = 85
shots = [("neck", Vector((0.0, -0.35, 0.55)), 0, 3.2), ("neck34", Vector((0.0, -0.35, 0.55)), -55, 3.2), ("leg", Vector((-0.15, -0.08, -0.72)), -70, 2.6), ("legfront", Vector((-0.15, -0.08, -0.72)), -15, 2.6)]
for name, tgt, ang, d in shots:
    a = math.radians(ang); cam.location = tgt + Vector((d*math.sin(a), -d*math.cos(a), 0.25))
    cam.rotation_euler = (tgt - cam.location).to_track_quat('-Z','Y').to_euler(); rig.rotation_euler = (0, 0, a)
    sc.render.resolution_x = sc.render.resolution_y = 600; sc.render.filepath = f"{out}_{name}.png"; bpy.ops.render.render(write_still=True)
