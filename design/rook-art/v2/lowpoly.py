import bpy, sys
argv = sys.argv[sys.argv.index("--")+1:]; src, dst = argv[0], argv[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
o = [o for o in bpy.context.scene.objects if o.type=='MESH'][0]
bpy.context.view_layer.objects.active = o
n0 = len(o.data.polygons)
m = o.modifiers.new("d", 'DECIMATE'); m.ratio = 5000/n0
bpy.ops.object.modifier_apply(modifier="d")
for p in o.data.polygons: p.use_smooth = False
print("faces", n0, "->", len(o.data.polygons))
bpy.ops.export_scene.gltf(filepath=dst, use_selection=False)
