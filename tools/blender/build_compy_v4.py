"""BD-1387 Compy V4 (owner pick 2026-12-10, variant D): the Roblox Cube3D Compy with its explicit 7-part split, rebuilt as a parts
model for the game's low-poly route (docs/169: parts only, origins at the joints, embedded textures, no vertex colours).

Source: the owner-approved ServerStorage.CompyRig_Master (3x scale) in the showcase place. Its meshes and 1024 px textures were read in
a scratch Studio with EditableMesh / EditableImage and written out as OBJ (Roblox mesh space, 1 unit = 1 stud at scale 1) plus PNG
(game sizes: Head/Body/Tail 512/512/256, limbs 256) into assets/blender/creatures/textures/compy_v4/. Part placement and joints below
are the master's part positions and Motor6D C1 offsets divided by 3.

Why this split keeps the eyes on the head (BD-1387 root cause): the old generated Compy v1 cut a thin 0.31-stud "head" slab (eyes) off
the top of a body part that also held the snout, so the animator turned the eyes about a guessed box corner while the rest of the face
stayed on the body. Here Head is the whole skull (eyes, nostrils, jaw) and turns about the real neck joint.

Run (headless, CPU):
  blender --background --factory-startup --python tools/blender/build_compy_v4.py -- <dir with Head.obj ...> <out.blend>
"""
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC = os.path.abspath(argv[0])
OUT = os.path.abspath(argv[1])
TEX_DIR = os.path.join(os.path.dirname(OUT), "textures", "compy_v4")
MASTER_SCALE = 3.0

# Roblox master (3x): part centre and the joint point (Motor6D: part position + C1). Roblox (x, y, z) -> Blender (x, -z, y).
PARTS = {
    "Body": ((0.002, 1.448, -5.003), None),
    "Head": ((0.009, 4.162, -6.865), (-0.014, -1.507, 0.821)),
    "Tail": ((0.001, 0.704, -2.772), (-0.006, 0.450, -1.322)),
    "LeftLeg": ((-1.314, -1.017, -4.726), "top"),
    "RightLeg": ((1.307, -1.017, -4.727), "top"),
    "LeftArm": ((-1.423, 0.380, -6.366), "top"),
    "RightArm": ((1.425, 0.380, -6.368), "top"),
}


def to_blender(p):
    return Vector((p[0], -p[2], p[1])) / MASTER_SCALE


def material(name):
    mat = bpy.data.materials.new("Compy_V4_" + name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 1.0
    for key in ("Specular IOR Level", "Specular"):
        if key in bsdf.inputs:
            bsdf.inputs[key].default_value = 0.0
    tex = nt.nodes.new("ShaderNodeTexImage")
    path = os.path.join(TEX_DIR, "compy_v4_%s.png" % name.lower())
    img = bpy.data.images.load(path, check_existing=False)
    img.pack()
    img.filepath_raw = "//textures/compy_v4/compy_v4_%s.png" % name.lower()  # public repo: no local paths in the .blend
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def main():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    total = 0
    for name, (centre, joint) in PARTS.items():
        bpy.ops.wm.obj_import(filepath=os.path.join(SRC, name + ".obj"))  # default axes: OBJ Y-up -> Blender Z-up, same map as to_blender
        ob = bpy.context.selected_objects[0]
        ob.name = ob.data.name = name
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)  # the importer's axis turn goes into the vertices
        me = ob.data
        lo = Vector([min(v.co[i] for v in me.vertices) for i in range(3)])
        hi = Vector([max(v.co[i] for v in me.vertices) for i in range(3)])
        mid = (lo + hi) / 2
        world_mid = to_blender(centre)
        if joint is None:
            pivot = world_mid
        elif joint == "top":  # the animator turns arms and legs about the top centre of their box (LowPolyAnimator.pivotFor)
            pivot = world_mid + Vector((0, 0, (hi.z - lo.z) / 2))
        else:
            pivot = world_mid + Vector((joint[0], -joint[2], joint[1])) / MASTER_SCALE
        # mesh space -> model space with the part's origin at its joint (exported as the MeshPart PivotOffset, read as LPJoint)
        for v in me.vertices:
            v.co = v.co - mid + world_mid - pivot
        ob.location = pivot
        if me.color_attributes:
            for attr in list(me.color_attributes):
                me.color_attributes.remove(attr)
        me.materials.clear()
        me.materials.append(material(name))
        tris = sum(len(p.vertices) - 2 for p in me.polygons)
        total += tris
        print("COMPY_V4 part %-8s tris %5d origin %s size %s" % (name, tris, tuple(round(x, 3) for x in pivot), tuple(round(x, 3) for x in (hi - lo))))
    bpy.context.view_layer.update()
    zs = [(ob.matrix_world @ v.co).z for ob in bpy.data.objects if ob.type == "MESH" for v in ob.data.vertices]
    print("COMPY_V4 total tris %d height %.3f" % (total, max(zs) - min(zs)))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
    print("COMPY_V4 saved", OUT)


main()
