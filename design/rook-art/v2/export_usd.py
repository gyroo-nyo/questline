# rook-vN.blend -> USDZ with skeleton + all moves baked on one timeline (60 fps). Gift letter included.
import bpy, sys, json
argv = sys.argv[sys.argv.index("--")+1:]; bpy.ops.wm.open_mainfile(filepath=argv[0])
sc = bpy.context.scene; R = json.load(open(argv[0].replace(".blend", "-moves.json")))["moves"]
sc.frame_start = 1; sc.frame_end = max(v[1] for v in R.values()); sc.render.fps = 60
for o in list(bpy.data.objects):     # studio-only objects stay in Blender
    if o.type in ('CAMERA', 'LIGHT') or o.name in ("lights", "floor", "backdrop"): bpy.data.objects.remove(o)
# SceneKit ignores USD skeletons and point caches, so the skinned body becomes rigid pieces, one per bone,
# overlapping where weights blend (no gap at the neck when the head turns). Each piece follows its bone like the hat does.
rig = bpy.data.objects["RookRig"]; body = bpy.data.objects["Rook"]
rig.data.pose_position = 'REST'; bpy.context.view_layer.update()
groups = {g.index: g.name for g in body.vertex_groups}
for gi, gname in groups.items():
    if gname not in rig.data.bones: continue
    me = body.data.copy(); w = [0.0]*len(me.vertices)
    for v in me.vertices:
        for g in v.groups:
            if g.group == gi: w[v.index] = g.weight
    keep = [p for p in me.polygons if max(w[i] for i in p.vertices) >= 0.2]
    if not keep: continue
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if max(w[v.index] for v in f.verts) < 0.2], context='FACES')
    bm.to_mesh(me); bm.free()
    piece = bpy.data.objects.new(f"Body_{gname}", me); bpy.context.scene.collection.objects.link(piece)
    piece.vertex_groups.clear() if hasattr(piece.vertex_groups, "clear") else None
    mw = body.matrix_world.copy(); piece.parent = rig; piece.parent_type = 'BONE'; piece.parent_bone = gname
    bpy.context.view_layer.update(); piece.matrix_world = mw
    print("piece", gname, len(me.polygons))
bpy.data.objects.remove(body); rig.data.pose_position = 'POSE'; bpy.context.view_layer.update()
bpy.ops.wm.usd_export(filepath=argv[1], export_animation=True, export_armatures=False, export_materials=True,
                      generate_preview_surface=True, convert_orientation=True, xform_op_mode='TOS', export_global_up_selection='Y', export_global_forward_selection='NEGATIVE_Z', selected_objects_only=False, evaluation_mode='RENDER')
print("exported", argv[1], sc.frame_end)
