# Sheet-matched studio render: grey backdrop, big soft key, strong cool rim, AO, glow on the eye.
import bpy, sys, math, mathutils
argv = sys.argv[sys.argv.index("--")+1:]; blend, out = argv[0], argv[1]
bpy.ops.wm.open_mainfile(filepath=blend)
sc = bpy.context.scene; sc.render.engine = 'BLENDER_EEVEE'; sc.render.resolution_x = sc.render.resolution_y = 700
sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = 'AgX - Medium High Contrast'
try: sc.eevee.use_raytracing = True; sc.eevee.ray_tracing_options.resolution_scale = '1'
except Exception as e: print("rt", e)
sc.eevee.use_shadows = True
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.28,0.28,0.29,1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.35
def light(name, loc, power, color, size):
    L = bpy.data.objects.new(name, bpy.data.lights.new(name, 'AREA')); L.data.energy = power; L.data.color = color; L.data.size = size
    L.location = loc; L.rotation_euler = (-mathutils.Vector(loc)).to_track_quat('-Z','Y').to_euler(); sc.collection.objects.link(L)
light("key", (-3,-3.5,4), 650, (0.95,0.97,1.0), 4)
light("rim", (2.2,3.5,2.2), 2200, (0.8,0.88,1.0), 1.2)
light("rim2", (-2.6,3,1.5), 900, (0.8,0.88,1.0), 1.2)
# backdrop
bpy.ops.mesh.primitive_plane_add(size=40, location=(0,0,-1.0)); fl = bpy.context.active_object
bpy.ops.mesh.primitive_plane_add(size=40, location=(0,6,0), rotation=(math.radians(90),0,0)); wall = bpy.context.active_object
g = bpy.data.materials.new("grey"); g.use_nodes = True; g.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.16,0.16,0.16,1); g.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1
fl.data.materials.append(g); wall.data.materials.append(g)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.lens = 85
for k, ang in enumerate([18, 55, 92]):
    a = math.radians(ang); d = 7.2
    cam.location = (d*math.sin(a), -d*math.cos(a), 0.35)
    cam.rotation_euler = (mathutils.Vector((0,0,-0.02)) - cam.location).to_track_quat('-Z','Y').to_euler()
    sc.render.filepath = f"{out}_{k}.png"; bpy.ops.render.render(write_still=True)
