import bpy, sys, json
argv = sys.argv[sys.argv.index("--")+1:]; bpy.ops.wm.open_mainfile(filepath=argv[0])
sc = bpy.context.scene; rig = bpy.data.objects["RookRig"]; R = json.load(open(argv[0].replace(".blend", "-moves.json")))["moves"]
def snap(f):
    sc.frame_set(f); m = {pb.name: (rig.matrix_world @ pb.matrix) for pb in rig.pose.bones}; m["_rig"] = rig.matrix_world.copy(); return m
def diff(a, b): return max(max(abs(x - y) for ra, rb in zip(a[k], b[k]) for x, y in zip(ra, rb)) for k in a)
i0, i1 = R["idle"]
for name, a, b in [("idle loop end->start", i1, i0), ("land end->idle", R["land"][1], i0), ("headsnap start=idle", R["headsnap"][0], i0),
                   ("headsnap end->idle", R["headsnap"][1], i0), ("idle->takeoff start", i0, R["takeoff"][0]), ("glitch start=idle", R["glitch"][0], i0),
                   ("hop end->idle", R["hop"][1], i0)]:
    print(f"{name:24s} {diff(snap(a), snap(b)):.4f}")
