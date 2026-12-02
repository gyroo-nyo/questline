# v11 -> v12: the 9 moves as keyframes on the rig (60 fps), laid out one after another; ranges in moves.json.
import bpy, sys, math, json, random
from mathutils import Vector, Quaternion, Matrix
argv = sys.argv[sys.argv.index("--")+1:]; src, out = argv[0], argv[1]
bpy.ops.wm.open_mainfile(filepath=src)
sc = bpy.context.scene; sc.render.fps = 60
rig = bpy.data.objects["RookRig"]; P = rig.pose.bones; r = math.radians
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
def E(x=0, y=0, z=0): return Matrix.Rotation(r(z), 3, 'Z') @ Matrix.Rotation(r(y), 3, 'Y') @ Matrix.Rotation(r(x), 3, 'X')
def reset():
    rig.scale = (1, 1, 1)
    for pb in P: pb.rotation_mode = 'QUATERNION'; pb.rotation_quaternion = Quaternion(); pb.scale = (1, 1, 1); pb.location = (0, 0, 0)
def upd(): bpy.context.view_layer.update()
def world(name, R):
    upd(); pb = P[name]; head = pb.matrix.translation.copy()
    pb.matrix = Matrix.Translation(head) @ (R @ pb.bone.matrix_local.to_3x3()).to_4x4()
def pitch(deg): P["root"].rotation_quaternion = Quaternion((P["root"].bone.matrix_local.to_3x3().inverted() @ X).normalized(), r(deg))
def lift(z, x=0.0): P["root"].location = P["root"].bone.matrix_local.to_3x3().inverted() @ Vector((x, 0, z))
BACK = Vector((0, 0.15, -0.07))   # open wings hinge on the upper back, not under the collar (rest joint sits at the neck)
def shift(n, v):
    pb = P[f"wing_{n}"]; pb.location = pb.location + pb.bone.matrix_local.to_3x3().inverted() @ v
def wings_spread(raise_=0, sweep=0, twist=0, scale=1.0):
    for n, s in (("L", 1), ("R", -1)): world(f"wing_{n}", E(z=s*sweep, y=-s*raise_) @ E(x=twist)); P[f"wing_{n}"].scale = (scale,)*3; shift(n, BACK)
MIR = Matrix(((-1, 0, 0), (0, 1, 0), (0, 0, 1)))
REST = {}
def rest_frames():   # each wing object's rest orientation, measured once at the rest pose
    reset(); upd()
    for n in ("L", "R"): REST[n] = bpy.data.objects[f"Wing{n}"].matrix_world.to_3x3().normalized()
def fold_rot(span, chord):
    """Rotation taking the left wing's rest frame (span, chord) to a target frame; right wing = mirror image."""
    d0 = REST["L"] @ Vector((1, 0, 0)); c0 = REST["L"] @ Vector((0, 1, 0)); c0 = (c0 - d0*c0.dot(d0)).normalized()
    t = Vector(span).normalized(); c = Vector(chord); c = (c - t*c.dot(t)).normalized()
    M0 = Matrix((d0, c0, d0.cross(c0))).transposed(); M = Matrix((t, c, t.cross(c))).transposed()
    RL = M @ M0.transposed(); return {"L": RL, "R": MIR @ RL @ MIR}
def wings_to(R, scale, inward=0.0, back=0.0):
    for n, s in (("L", 1), ("R", -1)):
        world(f"wing_{n}", R[n]); P[f"wing_{n}"].scale = (scale,)*3; shift(n, Vector((-s*inward, 0, 0)) + BACK*back)
# folded: span runs back-down along the back, feathers hang down, small and sunk into the body (the coat is his folded wing)
def wings_folded(): wings_to(fold_rot((0.0, 0.7, -0.71), (0, -0.71, -0.7)), 0.42, 0.09)
# half-open: lifted out of the back, span going out-and-back, feathers trailing; bridges folded -> spread without a snap
def wings_half(): wings_to(fold_rot((0.55, 0.65, 0.1), (0.0, 0.55, -0.85)), 0.75, 0.03, 0.6)
def wings_hidden(): wings_folded()      # wings never vanish any more
def legs(thigh, shin, foot):
    for n in ("L", "R"): world(f"thigh_{n}", E(x=thigh)); world(f"shin_{n}", E(x=shin)); world(f"foot_{n}", E(x=foot))
def crouch(depth=0.06): lift(-depth); legs(-30, 30, 0)

# --- poses (each starts from reset) ---
def stand(): wings_hidden()
def breathe(): wings_hidden(); P["body"].scale = (1.015, 1.0, 1.015); world("head", E(x=-3))
def snap(): wings_hidden(); world("head", E(z=-50, x=-6))
def hop_crouch(): wings_hidden(); crouch()
def hop_air(h): wings_hidden(); lift(h); legs(-40, 60, 70)
def hop_fall(h): wings_hidden(); lift(h); legs(-10, 10, 10)
def to_crouch_folded(): crouch(); wings_folded()
def up(h, raise_, twist, p=45): pitch(p); lift(h); world("head", E(x=8)); world("tail", E(x=12)); wings_spread(raise_, 22, twist); legs(15, 30, 80)
def glide(h, bob=0, roll=0):
    q = P["root"].bone.matrix_local.to_3x3().inverted()
    P["root"].rotation_quaternion = Quaternion((q @ Y).normalized(), r(roll)) @ Quaternion((q @ X).normalized(), r(72)); lift(h); P["body"].scale = (0.88, 1.22, 0.88); world("head", E(x=12)); world("tail", E(x=22)); wings_spread(-22 + bob, 6, 0); legs(62, 58, 150)
GLIDE_T = 1.6
def glide_at(t):   # one continuous loop: every curve is at a turning point at t=0, so the seam has no hitch
    ph = 2*math.pi*t/GLIDE_T; glide(1.3 + 0.04*math.cos(ph), 4*math.cos(ph), 3*math.cos(2*ph))
def brake(h): pitch(15); lift(h); world("head", E(x=-5)); world("tail", E(x=-20)); wings_spread(30, -25, -35); legs(-40, -20, -30)
def touch(): crouch(); wings_folded(); world("head", E(x=-4))
def flap(h, down): lift(h); world("head", E(z=25 if down else -25)); wings_spread(-25 if down else 4, 15, 20 if down else -10)   # upstroke stops short of vertical; legs(-20, 40, 40)
def bow(): wings_hidden(); world("head", E(x=25)); P["body"].scale = (1, 0.97, 1)
def jitter(seed):
    wings_hidden(); rnd = random.Random(seed); lift(rnd.uniform(-0.02, 0.03), rnd.uniform(-0.06, 0.06))
    rig.scale = (rnd.choice((1, 0.85, 1.1)), 1, rnd.choice((1, 0.9, 1.05))); world("head", E(z=rnd.uniform(-20, 20)))   # whole-rig scale: head/legs ignore body scale
def squash(): wings_hidden(); rig.scale = (0.05, 0.05, 1.12)   # thin dark vertical sliver (a flat squash lit up grey)
def gone(): wings_hidden(); rig.scale = (0.001, 0.001, 0.001)

# --- the gift: a sealed letter, keyed in world space ---
bpy.ops.mesh.primitive_cube_add(size=1); letter = bpy.context.active_object; letter.name = "Gift"
letter.scale = (0.26, 0.18, 0.015)
m = bpy.data.materials.new("paper"); m.use_nodes = True; m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.55, 0.47, 0.36, 1)
letter.data.materials.append(m)
bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.035, depth=0.012); seal = bpy.context.active_object; seal.name = "GiftSeal"
seal.data.materials.append(bpy.data.materials["wax"]); seal.parent = letter; seal.location = (0, 0, 0.9); seal.scale = (1/0.17, 1/0.12, 1/0.012); seal.scale = (0.035/0.035/0.17*0.17*5.9, 8.3, 1)
seal.scale = (1/0.26*1.6, 1/0.18*1.6, 1)        # undo parent's non-uniform scale on x/y
letter.parent = bpy.data.objects["world"]
def beak_tip():
    upd(); pb = P["head"]; return rig.matrix_world @ (pb.matrix @ pb.bone.matrix_local.inverted() @ Vector((0, -1.12, 0.66)))

# --- moves: (seconds, pose) ---
MOVES = {
    "idle":     [(0, stand), (1.2, breathe), (2.4, stand)],
    "headsnap": [(0, stand), (0.07, snap), (0.55, snap), (0.95, stand)],
    "hop":      [(0, stand), (0.12, hop_crouch), (0.30, lambda: hop_air(0.35)), (0.45, lambda: hop_fall(0.12)), (0.53, hop_crouch), (0.70, stand)],
    "takeoff":  [(0, stand), (0.12, hop_crouch), (0.2, to_crouch_folded), (0.3, lambda: (crouch(0.03), lift(0.1), wings_half())), (0.42, lambda: up(0.5, 22, 20)), (0.55, lambda: up(0.8, -20, 35)),
                 (0.7, lambda: up(1.05, 30, 20)), (0.95, lambda: glide_at(0))],
    "glide":    [(i*0.1, (lambda t=i*0.1: glide_at(t))) for i in range(17)],
    "land":     [(0, lambda: glide_at(0)), (0.35, lambda: brake(0.35)), (0.5, lambda: (lift(0.08), legs(-20, 10, 0), wings_half())), (0.6, touch), (0.85, stand)],
    "startled": [(0, stand), (0.06, lambda: (lift(0.06), wings_half())), (0.12, lambda: flap(0.15, False)), (0.22, lambda: flap(0.2, True)), (0.32, lambda: flap(0.22, False)),
                 (0.42, lambda: flap(0.14, True)), (0.5, lambda: (lift(0.05), wings_half())), (0.58, touch), (0.7, stand)],
    "dropgift": [(0, stand), (0.25, stand), (0.55, bow), (0.75, bow), (1.2, stand)],
    "glitch":   [(0, stand)] + [(0.05 + 0.05*i, (lambda i=i: jitter(i))) for i in range(7)] + [(0.45, squash), (0.52, gone)],
}
CONST = {"glitch"}                       # stepped, pixel-snappy
under = bpy.data.materials.new("wing_under"); under.use_nodes = True
bs = under.node_tree.nodes["Principled BSDF"]; bs.inputs["Base Color"].default_value = (0.02, 0.025, 0.042, 1)   # dark navy, a step lighter than the top so the feathers read
bs.inputs["Roughness"].default_value = 0.85; bs.inputs["Specular IOR Level"].default_value = 0.1   # no white flash at grazing light
for n in ("WingL", "WingR"):
    me = bpy.data.objects[n].data; me.materials.append(under); k = len(me.materials) - 1
    for p in me.polygons:
        if p.normal.z < -0.3: p.material_index = k
rest_frames()
start, ranges, prevq = 1, {}, {}
letter.scale = (0.001,)*3; letter.keyframe_insert("scale", frame=0)
for name, keys in MOVES.items():
    f0 = start
    for t, pose in keys:
        f = f0 + round(t * 60); sc.frame_set(f); reset(); pose(); upd()
        for pb in P:
            q = pb.rotation_quaternion.copy()
            if pb.name in prevq and prevq[pb.name].dot(q) < 0: q.negate(); pb.rotation_quaternion = q
            prevq[pb.name] = q.copy()
            for path in ("rotation_quaternion", "location", "scale"): pb.keyframe_insert(path, frame=f)
        rig.keyframe_insert("scale", frame=f)
        if name == "dropgift":           # letter appears in the beak, rides the bow, drops to the ground in front
            if t == 0: letter.scale = (0.001,)*3; letter.keyframe_insert("scale", frame=f)
            if t >= 0.25:
                letter.scale = (0.26, 0.18, 0.015); letter.keyframe_insert("scale", frame=f)
                letter.location = beak_tip(); letter.rotation_euler = (r(70), 0, 0); letter.keyframe_insert("location", frame=f); letter.keyframe_insert("rotation_euler", frame=f)
    if name == "dropgift":
        f = f0 + round(1.0*60); letter.location = (0, -0.75, -0.985); letter.rotation_euler = (0, 0, r(12))
        letter.keyframe_insert("location", frame=f); letter.keyframe_insert("rotation_euler", frame=f)
        f = f0 + round(1.3*60); letter.keyframe_insert("location", frame=f); letter.scale = (0.001,)*3; letter.keyframe_insert("scale", frame=f-1)
        letter.scale = (0.26, 0.18, 0.015); letter.keyframe_insert("scale", frame=f-2)
    end = f0 + round(keys[-1][0] * 60) + (round(0.3*60) if name == "dropgift" else 0)
    ranges[name] = [f0, end]; start = end + 20
act = rig.animation_data.action
for fc in (act.fcurves if hasattr(act, "fcurves") else []):
    pass
# stepped interpolation for the glitch range
def set_interp(action, lo, hi, kind):
    try: curves = action.fcurves
    except AttributeError: curves = [fc for layer in action.layers for strip in layer.strips for bag in strip.channelbags for fc in bag.fcurves]
    for fc in curves:
        for k in fc.keyframe_points:
            if lo <= k.co.x <= hi: k.interpolation = kind
set_interp(act, *ranges["glitch"], 'CONSTANT'); set_interp(rig.animation_data.action, *ranges["glitch"], 'CONSTANT')
sc.frame_start, sc.frame_end = 1, start
json.dump({"fps": 60, "moves": ranges}, open(out + "-moves.json", "w"), indent=1)
print("moves", ranges)
bpy.ops.wm.save_as_mainfile(filepath=out + ".blend")
