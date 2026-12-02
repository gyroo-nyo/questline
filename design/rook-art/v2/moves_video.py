# Every 2nd frame (60 -> 30 fps) of all moves, EEVEE, same studio, transparent PNGs.
import bpy, sys, math, json
from mathutils import Vector
argv = sys.argv[sys.argv.index("--")+1:]
exec(open(__file__.replace("moves_video.py", "sheet_render.py")).read().split("cam = bpy.data.objects.new")[0])
for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try: sc.render.engine = eng; break
    except TypeError: pass
sc.render.resolution_x = sc.render.resolution_y = 640
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = 'ORTHO'; cam.data.ortho_scale = 5.2
a = math.radians(-40); tgt = Vector((0, 0, 0.9)); cam.location = tgt + Vector((9*math.sin(a), -9*math.cos(a), 1.2))
cam.rotation_euler = (tgt - cam.location).to_track_quat('-Z', 'Y').to_euler(); bpy.data.objects["lights"].rotation_euler = (0, 0, a)
ranges = json.load(open(argv[0].replace(".blend", "-moves.json")))["moves"]
for name, (f0, f1) in ranges.items():
    for f in list(range(f0, f1 + 1, 2)) + ([f1] if (f1 - f0) % 2 else []):   # always include the last frame
        sc.frame_set(f); sc.render.filepath = f"{argv[1]}/{name}_{f:04d}.png"; bpy.ops.render.render(write_still=True)
