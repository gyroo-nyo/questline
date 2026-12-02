# Big deliberate facets: collapse to N faces, then merge near-coplanar triangles into larger planes.
import bpy, sys, math
argv = sys.argv[sys.argv.index("--")+1:]; src, dst, n = argv[0], argv[1], int(argv[2])
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=src)
o = [o for o in bpy.context.scene.objects if o.type=='MESH'][0]; bpy.context.view_layer.objects.active = o
m = o.modifiers.new("c", 'DECIMATE'); m.ratio = n/len(o.data.polygons); bpy.ops.object.modifier_apply(modifier="c")
m = o.modifiers.new("p", 'DECIMATE'); m.decimate_type = 'DISSOLVE'; m.angle_limit = math.radians(6); bpy.ops.object.modifier_apply(modifier="p")
m = o.modifiers.new("t", 'TRIANGULATE'); bpy.ops.object.modifier_apply(modifier="t")
print("faces", len(o.data.polygons))
bpy.ops.export_scene.gltf(filepath=dst)
