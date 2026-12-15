"""Rig one species with the shared pipeline and render its rest + pose views.

    blender --background --factory-startup <source.blend> --python tools/blender/creature_rig/rig_species.py -- <species id> <out dir> [pose] [save.blend]

Reads species/<id>.json + its template, builds the skeleton, weights the parts, adds planted-feet IK, renders rest and the pose
(side, 3/4, front) and prints a JSON report (parts weighted, feet lowest point rest vs pose = must stay on the ground)."""
import os
import sys
import json
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import rig_lib  # noqa: E402
from templates import TEMPLATES  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:]
sid, out_dir = args[0], args[1]
pose = args[2] if len(args) > 2 else "sneak"
save = args[3] if len(args) > 3 else None

with open(os.path.join(HERE, "species", sid + ".json"), encoding="utf-8") as f:
    sp = json.load(f)
tpl = TEMPLATES[sp["template"]]
joints = rig_lib.mirrored_joints(sp)
os.makedirs(out_dir, exist_ok=True)

rig_lib.setup_render(sp["ground_z"], joints["Pelvis"][0].y)
arm = rig_lib.build_armature(tpl, joints, sid.capitalize() + "Rig")
weighted = rig_lib.weight_parts(arm, tpl, joints, sp.get("seam_radius", 0.22))
ik = rig_lib.add_ik(arm, tpl, joints)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="POSE")

h = sp["height"]
cy = joints["Pelvis"][0].y
cz = sp["ground_z"] + h * 0.5
views = {"side": ((h * 2.5, cy, cz), (0, cy, cz)), "q34": ((h * 1.8, cy + h * 1.8, cz + h * 0.8), (0, cy, cz - h * 0.1)),
         "front": ((0, cy + h * 2.5, cz), (0, cy, cz))}
feet = [p for p in tpl["parts"] if "Leg" in p]
report = {"species": sid, "pose": pose, "weighted": weighted, "ik": ik, "feet_lowest": {}}

rig_lib.reset_pose(arm)
for k, (loc, tgt) in views.items():
    rig_lib.render(os.path.join(out_dir, f"{sid}_rest_{k}.png"), loc, tgt, h * 1.45)
rest_low = {p: rig_lib.lowest_point(p) for p in feet}

rig_lib.apply_pose(arm, tpl, sp, pose)
for k, (loc, tgt) in views.items():
    rig_lib.render(os.path.join(out_dir, f"{sid}_{pose}_{k}.png"), loc, tgt, h * 1.45)
for p in feet:
    report["feet_lowest"][p] = [round(rest_low[p], 3), round(rig_lib.lowest_point(p), 3)]

bpy.ops.object.mode_set(mode="OBJECT")
if save:
    # export-ready file: rest pose, no IK helpers (the game solves the legs itself), no render-only objects
    rig_lib.reset_pose(arm)
    for pb in arm.pose.bones:
        for c in list(pb.constraints):
            pb.constraints.remove(c)
    keep = {arm.name} | set(tpl["parts"].keys())
    for ob in list(bpy.data.objects):
        if ob.name not in keep:
            bpy.data.objects.remove(ob, do_unlink=True)
    bpy.ops.wm.save_as_mainfile(filepath=save)
print("RIG_REPORT " + json.dumps(report))
