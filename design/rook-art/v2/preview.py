import bpy, sys, math, mathutils
argv = sys.argv[sys.argv.index("--")+1:]; src, out = argv[0], argv[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
objs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
# bounds
pts = [o.matrix_world @ mathutils.Vector(c) for o in objs for c in o.bound_box]
lo = mathutils.Vector([min(p[i] for p in pts) for i in range(3)]); hi = mathutils.Vector([max(p[i] for p in pts) for i in range(3)])
ctr = (lo+hi)/2; size = max(hi-lo)
print("faces", sum(len(o.data.polygons) for o in objs), "dims", tuple(round(v,3) for v in hi-lo))
sc = bpy.context.scene
sc.render.engine = 'BLENDER_WORKBENCH'
sc.display.shading.light = 'STUDIO'; sc.display.shading.color_type = 'SINGLE'
sc.display.shading.single_color = (0.55,0.57,0.62); sc.display.shading.show_cavity = True
sc.render.resolution_x = 600; sc.render.resolution_y = 600; sc.render.film_transparent = False
sc.world = bpy.data.worlds.new("w"); sc.world.color = (0.12,0.12,0.14)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = 'ORTHO'; cam.data.ortho_scale = size*1.15
import os
for k, ang in enumerate([0, 45, 90, 180, 270]):
    a = math.radians(ang); d = size*3
    # gltf: +Y up in Blender after import is Z up; look from -Y (front) rotating around Z
    cam.location = ctr + mathutils.Vector((d*math.sin(a), -d*math.cos(a), 0))
    cam.rotation_euler = (ctr - cam.location).to_track_quat('-Z','Y').to_euler()
    sc.render.filepath = f"{out}_{k}.png"; bpy.ops.render.render(write_still=True)
