# Filmstrips: 8 evenly spaced frames per move, same studio lights, fast EEVEE, one fixed camera.
import bpy, sys, math, json
from mathutils import Vector
argv = sys.argv[sys.argv.index("--")+1:]
exec(open(__file__.replace("moves_preview.py", "sheet_render.py")).read().split("cam = bpy.data.objects.new")[0])
for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try: sc.render.engine = eng; break
    except TypeError: pass
sc.render.resolution_x = sc.render.resolution_y = 300
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = 'ORTHO'; cam.data.ortho_scale = 6.0
a = math.radians(-40); tgt = Vector((0, 0, 1.0)); cam.location = tgt + Vector((9*math.sin(a), -9*math.cos(a), 1.2))
cam.rotation_euler = (tgt - cam.location).to_track_quat('-Z', 'Y').to_euler(); bpy.data.objects["lights"].rotation_euler = (0, 0, a)
ranges = json.load(open(argv[0].replace(".blend", "-moves.json")))["moves"]
for name, (f0, f1) in ranges.items():
    for i in range(8):
        sc.frame_set(round(f0 + (f1 - f0) * i / 7)); sc.render.filepath = f"{argv[1]}_{name}_{i}.png"; bpy.ops.render.render(write_still=True)
