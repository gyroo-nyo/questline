# v9 -> v10: two spread wings (pose-sheet style: separated primary "fingers", secondaries, navy coverts), one object each,
# origin at the shoulder so the rig can fold/spread them. Body is untouched.
import bpy, bmesh, sys, math
from mathutils import Vector
argv = sys.argv[sys.argv.index("--")+1:]; src, out = argv[0], argv[1]
bpy.ops.wm.open_mainfile(filepath=src)
o = bpy.data.objects["Rook"]; M = bpy.data.materials
def wmat(name, h, rough):
    m = M.get(name) or M.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = tuple((int(h[i:i+2],16)/255)**2.2 for i in (1,3,5)) + (1,)
    b.inputs["Roughness"].default_value = rough; b.inputs["Specular IOR Level"].default_value = 0.04; return m   # matte: grazing light turned the tops grey
# up-facing wing tops catch the studio's top light far more than the body does, so they get darker bases than feather1/2
mats = [wmat("wing_dark", "#05070B", 0.92), wmat("wing_navy", "#0C1222", 0.9), wmat("wing_dark", "#05070B", 0.92)]

def blade(bm, root, d, length, width, th, mi, lift=0.0, full=0.93):
    """A faceted feather: kite outline in the wing plane, raised ridge on top and bottom."""
    d = d.normalized(); n = Vector((0, 0, 1)); t = d.cross(n).normalized()
    tip = root + d*length + n*lift
    outline = [root + t*width*0.5, root + d*length*full + t*width*0.5, tip, root + d*length*full - t*width*0.5, root - t*width*0.5]   # full width most of the way, blunt end (only fingers taper)
    c = root + d*length*0.4
    T = bm.verts.new(c + n*th); B = bm.verts.new(c - n*th); vs = [bm.verts.new(p) for p in outline]
    for i in range(len(vs)):
        a, b = vs[i], vs[(i+1) % len(vs)]
        for f in ((a, b, T), (b, a, B)):
            face = bm.faces.new(f); face.material_index = mi
    return tip

def build_wing():
    bm = bmesh.new()
    W = Vector((0.52, 0.02, 0.0))                        # wrist
    blade(bm, Vector((0, 0, 0)), W, W.length + 0.10, 0.24, 0.05, 0, full=0.6)      # leading-edge arm
    for i in range(8):                                   # secondaries: long, overlapping, pointing back
        blade(bm, Vector((0.0 + i*0.075, 0.03, -0.006)), Vector((0.08 + i*0.035, 1, 0)), 0.66 - i*0.012, 0.30, 0.014, 0)
    for i, (ang, L) in enumerate(((0, 1.06), (6, 1.04), (12, 0.99), (18, 0.92), (25, 0.84), (32, 0.76), (40, 0.68))):
        a = math.radians(ang)                            # primaries: separated fingers fanning from the wrist
        blade(bm, W + Vector((-0.02*i, 0.03*i, -0.004*i)), Vector((math.cos(a), math.sin(a), 0)), L, 0.20, 0.013, 0, lift=0.025*(6-i)/6, full=0.55)
    for i in range(8):                                   # greater coverts, navy
        blade(bm, Vector((0.01 + i*0.07, 0.01, 0.022)), Vector((0.15 + i*0.035, 1, 0)), 0.40, 0.26, 0.013, 1)
    for i in range(6):                                   # lesser coverts near the arm
        blade(bm, Vector((0.02 + i*0.09, -0.01, 0.04)), Vector((0.25 + i*0.04, 1, 0)), 0.24, 0.22, 0.012, 0)
    for i, ang in enumerate((3, 11, 19, 27, 35)):      # primary coverts over the base of the fingers
        a = math.radians(ang)
        blade(bm, W + Vector((-0.06, 0.02*i, 0.03)), Vector((math.cos(a), math.sin(a), 0)), 0.44 - i*0.03, 0.20, 0.012, 1 if i % 2 else 0)
    for v in bm.verts: v.co *= 1.6                       # span ~2.6: longer than his standing height, like the pose sheet
    for v in bm.verts:   # crow wing shape: arm arches up, hand droops, back edge curls down (flat boards read as planks)
        x, y = max(0.0, v.co.x), v.co.y
        v.co.z += 0.12*x - 0.06*x*x - 0.07*(max(0.0, y)/0.9)**2
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm

for side, name in ((-1, "WingR"), (1, "WingL")):          # his right is -X
    bm = build_wing()
    if side < 0:
        for v in bm.verts: v.co.x = -v.co.x
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    m = bpy.data.meshes.new(name); bm.to_mesh(m); bm.free()
    for mt in mats: m.materials.append(mt)
    for p in m.polygons: p.use_smooth = False
    ob = bpy.data.objects.new(name, m); bpy.context.scene.collection.objects.link(ob); ob.parent = o
    ob.location = (side*0.26, -0.12, 0.30)                 # shoulder, upper back
    ob.rotation_euler = (0, math.radians(-side*28), math.radians(side*10))   # spread pose: raised and swept back a little
    print(name, len(m.polygons), "faces")
bpy.ops.wm.save_as_mainfile(filepath=out + ".blend")
