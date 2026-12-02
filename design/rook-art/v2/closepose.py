# close 3/4 shots of chosen moves every 4th frame (EEVEE), camera follows the rig
import bpy, sys, math, json
from mathutils import Vector
argv = sys.argv[sys.argv.index("--")+1:]
exec(open(__file__.replace("closepose.py", "sheet_render.py")).read().split("cam = bpy.data.objects.new")[0])
for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try: sc.render.engine = eng; break
    except TypeError: pass
sc.render.resolution_x = sc.render.resolution_y = 300
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.type = 'ORTHO'
L = bpy.data.objects["lights"]; R = json.load(open(argv[0].replace(".blend", "-moves.json")))["moves"]; rig = bpy.data.objects["RookRig"]
for name in argv[3].split(","):
    f0, f1 = R[name]
    for f in range(f0, f1 + 1, 4):
        sc.frame_set(f); t = rig.matrix_world @ rig.pose.bones["body"].head + Vector((0, 0, 0.35)); a = math.radians(-40)
        cam.location = t + Vector((9*math.sin(a), -9*math.cos(a), 0.8)); cam.data.ortho_scale = 3.6
        cam.rotation_euler = (t - cam.location).to_track_quat('-Z', 'Y').to_euler(); L.rotation_euler = (0, 0, a)
        sc.render.filepath = f"{argv[1]}_{name}_{f:04d}.png"; bpy.ops.render.render(write_still=True)
