# (1) standing from 4 sides, (2) every 60fps frame of the unfold/fold windows. EEVEE, studio lights.
import bpy, sys, math, json
from mathutils import Vector
argv = sys.argv[sys.argv.index("--")+1:]
exec(open(__file__.replace("wingcheck.py", "sheet_render.py")).read().split("cam = bpy.data.objects.new")[0])
for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try: sc.render.engine = eng; break
    except TypeError: pass
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.type = 'ORTHO'
L = bpy.data.objects["lights"]; R = json.load(open(argv[0].replace(".blend", "-moves.json")))["moves"]
def aim(ang, scale, z, el=1.0):
    a = math.radians(ang); t = Vector((0, 0, z)); cam.location = t + Vector((9*math.sin(a), -9*math.cos(a), el)); cam.data.ortho_scale = scale
    cam.rotation_euler = (t - cam.location).to_track_quat('-Z', 'Y').to_euler(); L.rotation_euler = (0, 0, a)
sc.render.resolution_x = sc.render.resolution_y = 400; sc.frame_set(R["idle"][0])
for k, ang in enumerate((0, -60, 90, 180)):
    aim(ang, 2.6, 0.0); sc.render.filepath = f"{argv[1]}_stand{k}.png"; bpy.ops.render.render(write_still=True)
sc.render.resolution_x = sc.render.resolution_y = 240
for name, t0, t1 in (("takeoff", 0.1, 0.6), ("startled", 0.0, 0.7), ("land", 0.3, 0.85)):
    f0 = R[name][0]
    for f in range(f0 + round(t0*60), f0 + round(t1*60) + 1, 2):
        sc.frame_set(f); aim(-40, 5.2, 0.9, 1.2); sc.render.filepath = f"{argv[1]}_{name}_{f:04d}.png"; bpy.ops.render.render(write_still=True)
