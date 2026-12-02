import bpy, sys, math, mathutils
argv = sys.argv[sys.argv.index("--")+1:]; blend, out = argv[0], argv[1]
bpy.ops.wm.open_mainfile(filepath=blend)
sc = bpy.context.scene; sc.render.engine = 'BLENDER_EEVEE'
sc.render.resolution_x = sc.render.resolution_y = 600
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (0.02,0.022,0.028,1); w.node_tree.nodes["Background"].inputs[1].default_value = 1
def light(name, loc, power, color, size=1.5):
    L = bpy.data.objects.new(name, bpy.data.lights.new(name, 'AREA')); L.data.energy = power; L.data.color = color; L.data.size = size
    L.location = loc; L.rotation_euler = (-mathutils.Vector(loc)).to_track_quat('-Z','Y').to_euler(); sc.collection.objects.link(L)
light("key", (-2.5,-3,3.5), 900, (0.85,0.9,1.0))
light("rim", (2.5,3.5,2.5), 1400, (0.86,0.9,0.95), 1)
light("fill", (3,-2,0), 120, (0.5,0.6,0.8))
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.lens = 85
for k, ang in enumerate([20, 60, 95, 200]) if len(sys.argv) < 99 else []:
    a = math.radians(ang); d = 7.5
    cam.location = (d*math.sin(-a)*-1, -d*math.cos(a), 0.6)
    cam.rotation_euler = (mathutils.Vector((0,0,-0.05)) - cam.location).to_track_quat('-Z','Y').to_euler()
    sc.render.filepath = f"{out}_{k}.png"; bpy.ops.render.render(write_still=True)
