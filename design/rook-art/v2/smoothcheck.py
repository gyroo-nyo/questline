import bpy, sys, json
argv = sys.argv[sys.argv.index("--")+1:]; bpy.ops.wm.open_mainfile(filepath=argv[0])
sc = bpy.context.scene; rig = bpy.data.objects["RookRig"]; R = json.load(open(argv[0].replace(".blend", "-moves.json")))["moves"]
def snap(f):
    sc.frame_set(f); return {pb.name: (rig.matrix_world @ pb.matrix) for pb in rig.pose.bones}
def diff(a, b): return max(max(abs(x - y) for ra, rb in zip(a[k], b[k]) for x, y in zip(ra, rb)) for k in a)
t1 = R["takeoff"][1]; g0, g1 = R["glide"]; l0 = R["land"][0]
print("takeoff end vs glide start", round(diff(snap(t1), snap(g0)), 4))
print("glide end vs glide start  ", round(diff(snap(g1), snap(g0)), 4))
print("glide start vs land start ", round(diff(snap(g0), snap(l0)), 4))
# frame-to-frame motion of a wing tip and the head through the loop, including the wrap-around
pts = []
for f in list(range(g0, g1 + 1)) + list(range(g0 + 1, g0 + 6)):
    sc.frame_set(f); w = rig.pose.bones["wing_L"]; h = rig.pose.bones["head"]
    pts.append(((rig.matrix_world @ w.tail).copy(), (rig.matrix_world @ h.tail).copy()))
for i, name in ((0, "wing"), (1, "head")):
    v = [(pts[k+1][i] - pts[k][i]).length for k in range(len(pts) - 1)]
    a = [abs(v[k+1] - v[k]) for k in range(len(v) - 1)]
    print(f"{name}: speed max {max(v):.4f}  biggest speed change {max(a):.4f} at step {a.index(max(a))} of {len(a)}  (seam at {g1-g0})")
