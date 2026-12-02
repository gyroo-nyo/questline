# Renders Rook the way the sheet is shot: flat grey studio, big soft key, cool rims, Cycles. Transparent PNGs.
import bpy, sys, math, mathutils
argv = sys.argv[sys.argv.index("--")+1:]; blend, out = argv[0], argv[1]
key_w = float(argv[2]) if len(argv) > 2 else 1.0
bpy.ops.wm.open_mainfile(filepath=blend)
sc = bpy.context.scene; sc.render.engine = 'CYCLES'
prefs = bpy.context.preferences.addons["cycles"].preferences
try:
    prefs.compute_device_type = 'METAL'; prefs.get_devices(); [setattr(d, "use", True) for d in prefs.devices]; sc.cycles.device = 'GPU'
except Exception as e: print("gpu", e)
sc.cycles.samples = 96; sc.cycles.use_denoising = True
sc.render.resolution_x = 700; sc.render.resolution_y = 700; sc.render.resolution_percentage = 100; sc.render.film_transparent = True
sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = 'None'
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.32,0.33,0.36,1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.55
def light(name, loc, power, color, size):
    L = bpy.data.objects.new(name, bpy.data.lights.new(name, 'AREA')); L.data.energy = power; L.data.color = color; L.data.size = size
    L.location = loc; L.rotation_euler = (-mathutils.Vector(loc)).to_track_quat('-Z','Y').to_euler(); sc.collection.objects.link(L); return L
rig = bpy.data.objects.new("lights", None); sc.collection.objects.link(rig)
for L in (light("key", (-3.5,-4,4.5), 650*key_w, (1,1,1), 5), light("rimR", (3,3.2,2), 800, (0.72,0.82,1.0), 2.5),
          light("rimL", (-3,3.2,2), 800, (0.72,0.82,1.0), 2.5), light("top", (0,0.5,5), 300, (0.85,0.9,1), 4)): L.parent = rig
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = 'ORTHO'; cam.data.ortho_scale = 2.38   # matched so his height equals the sheet figures
for k, ang in enumerate([0, 60, 90, 180]):
    a = math.radians(ang); d = 8
    cam.location = (d*math.sin(a), -d*math.cos(a), 0.21)
    cam.rotation_euler = (mathutils.Vector((0,0,0.06)) - cam.location).to_track_quat('-Z','Y').to_euler()
    rig.rotation_euler = (0, 0, a)          # lights turn with the camera, like a studio shoot of each view
    sc.render.filepath = f"{out}_{k}.png"; bpy.ops.render.render(write_still=True)
