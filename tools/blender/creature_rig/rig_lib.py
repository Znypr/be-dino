"""Shared creature rig logic (Blender side). Species data in, rigged + weighted + posed model out. Nothing species-specific here:
all of that lives in templates.py (body plan) and species/<id>.json (joint positions, proportions, pose tweaks)."""
import math
import bpy
from mathutils import Vector, Matrix

from templates import TEMPLATES, expand_side


def mirrored_joints(sp: dict) -> dict:
    """Joints for every bone: .L written in the species file, .R mirrored on X (when mirror_x)."""
    j = {k: (Vector(v[0]), Vector(v[1])) for k, v in sp["joints"].items()}
    if sp.get("mirror_x", True):
        for k, (h, t) in list(j.items()):
            if k.endswith(".L"):
                r = k[:-2] + ".R"
                if r not in j:
                    j[r] = (Vector((-h.x, h.y, h.z)), Vector((-t.x, t.y, t.z)))
    return j


def bone_list(tpl: dict) -> dict:
    """Template bones with .S expanded: name -> (parent, connected, deform)."""
    out = {}
    for name, (parent, conn, deform) in tpl["bones"].items():
        for i, n in enumerate(expand_side(name)):
            p = parent
            if p and p.endswith(".S"):
                p = expand_side(p)[i]
            out[n] = (p, conn, deform)
    return out


def build_armature(tpl: dict, joints: dict, name: str = "CreatureRig"):
    bones = bone_list(tpl)
    missing = [b for b in bones if b not in joints]
    if missing:
        raise ValueError(f"species file has no joints for: {missing}")
    # Roblox drops a Bone whose name matches a MeshPart (seen 2026-12-15: bone "Head" vanished next to part "Head")
    clash = sorted(set(bones) & set(tpl["parts"]))
    if clash:
        raise ValueError(f"bone names must differ from part names: {clash}")
    data = bpy.data.armatures.new(name)
    arm = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = data.edit_bones
    for n, (_, _, deform) in bones.items():
        b = eb.new(n); b.head, b.tail = joints[n]; b.use_deform = deform
    for n, (parent, conn, _) in bones.items():
        if parent:
            eb[n].parent = eb[parent]; eb[n].use_connect = conn
    for k in tpl.get("keep_world_rotation", []):
        for n in expand_side(k):
            eb[n].use_inherit_rotation = False
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def _seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def weight_parts(arm, tpl: dict, joints: dict, seam_radius: float):
    """Each mesh part follows only its own chain; seam bones take at most half a vertex, and only within seam_radius of them.
    Own bones blend by inverse distance (power 4), so a joint bends smoothly over a short stretch, not with a crease."""
    report = {}
    for part, rule in tpl["parts"].items():
        ob = bpy.data.objects.get(part)
        if ob is None or ob.type != "MESH":
            report[part] = "missing"
            continue
        own, seam = rule["own"], rule["seam"]
        groups = {n: ob.vertex_groups.new(name=n) for n in own + seam}
        mw = ob.matrix_world
        floor = rule.get("floor")
        floor_z = joints[floor][0].z if floor else None
        for v in ob.data.vertices:
            p = mw @ v.co
            # below the ankle: fully the foot; a 0.12 band above it blends into the normal weights (no step at the ankle)
            fk = 0.0
            if floor:
                fk = max(0.0, min(1.0, 1.0 - (p.z - floor_z) / 0.12))
                if fk >= 1.0:
                    groups[floor].add([v.index], 1.0, "REPLACE")
                    continue
            raw = {}
            for n in own:
                raw[n] = 1.0 / (_seg_dist(p, *joints[n]) + 0.04) ** 4
            tot_own = sum(raw.values())
            for n in seam:
                k = max(0.0, 1.0 - _seg_dist(p, *joints[n]) / seam_radius) ** 2 * 0.5
                if k > 0:
                    raw[n] = tot_own * k / (1 - k)  # share k of the total
            tot = sum(raw.values()) or 1.0
            if fk > 0:
                raw = {n: w / tot * (1 - fk) for n, w in raw.items()}
                raw[floor] = raw.get(floor, 0.0) + fk
                tot = 1.0
            for n, w in raw.items():
                if w / tot > 0.01:
                    groups[n].add([v.index], w / tot, "REPLACE")
        mod = ob.modifiers.new("Armature", "ARMATURE"); mod.object = arm
        ob.parent = arm
        ob.matrix_parent_inverse = arm.matrix_world.inverted()
        report[part] = len(ob.data.vertices)
    return report


def add_ik(arm, tpl: dict, joints: dict):
    """Planted feet: the IK target sits on the ankle (end of the shin) and does not move with the body; knee poles in front."""
    made = []
    for rule in tpl.get("ik", []):
        for n in expand_side(rule["bone"]):
            head, tail = joints[n]
            tgt = bpy.data.objects.new("IK_" + n, None); bpy.context.scene.collection.objects.link(tgt)
            tgt.location = tail
            pole = bpy.data.objects.new("Pole_" + n, None); bpy.context.scene.collection.objects.link(pole)
            pole.location = Vector((head.x, head.y + rule.get("pole_forward", 1.0), head.z))
            c = arm.pose.bones[n].constraints.new("IK")
            c.target, c.pole_target, c.chain_count, c.pole_angle = tgt, pole, rule.get("chain", 2), math.radians(-90)
            made.append(n)
    return made


def reset_pose(arm):
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()


def turn(arm, bone: str, deg_x: float = 0, deg_z: float = 0, move=None):
    """Turn a pose bone (and its children) about its own head around world X (pitch) / Z (yaw); optional world move first."""
    pb = arm.pose.bones[bone]
    bpy.context.view_layer.update()
    m = pb.matrix.copy()
    pivot = m.to_translation()
    r = Matrix.Rotation(math.radians(deg_z), 4, "Z") @ Matrix.Rotation(math.radians(deg_x), 4, "X")
    r = Matrix.Translation(pivot) @ r @ Matrix.Translation(-pivot)
    if move:
        r = Matrix.Translation(Vector(move)) @ r
    pb.matrix = r @ m
    bpy.context.view_layer.update()


def apply_pose(arm, tpl: dict, sp: dict, pose: str, amount: float = 1.0):
    """A template pose, scaled by `amount` (0 = rest, 1 = full) and by the species' pose_tweaks
    ({"sneak": {"Head": {"x": 40}}} replaces a value; {"sneak": {"*": 0.8}} scales the whole pose)."""
    tweaks = sp.get("pose_tweaks", {}).get(pose, {})
    scale = tweaks.get("*", 1.0) * amount
    h = sp.get("height", 1.0)
    for step in tpl["poses"][pose]:
        for n in expand_side(step["bone"]):
            over = tweaks.get(n, tweaks.get(step["bone"], {}))
            x = over.get("x", step.get("x", 0)) * scale
            z = over.get("z", step.get("z", 0)) * scale
            mv = over.get("move", step.get("move"))
            turn(arm, n, x, z, [c * h * scale for c in mv] if mv else None)


def lowest_point(part: str) -> float:
    """Lowest Z of a part with the armature applied (a planted foot keeps its rest value)."""
    ob = bpy.data.objects[part]
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    z = min((ev.matrix_world @ v.co).z for v in me.vertices)
    ev.to_mesh_clear()
    return z


def setup_render(ground_z: float, centre_y: float):
    scene = bpy.context.scene
    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
    scene.render.resolution_x = 760; scene.render.resolution_y = 760
    if not scene.world:
        scene.world = bpy.data.worlds.new("w")
    scene.world.color = (0.82, 0.86, 0.9)
    gm = bpy.data.materials.new("ground"); gm.diffuse_color = (0.42, 0.6, 0.34, 1)
    bpy.ops.mesh.primitive_plane_add(size=14, location=(0, centre_y, ground_z - 0.002)); bpy.context.object.data.materials.append(gm)
    light = bpy.data.lights.new("sun", "SUN"); light.energy = 3.2
    lo = bpy.data.objects.new("sun", light); scene.collection.objects.link(lo); lo.rotation_euler = (math.radians(35), 0, math.radians(35))
    cd = bpy.data.cameras.new("cam"); cd.type = "ORTHO"
    cam = bpy.data.objects.new("cam", cd); scene.collection.objects.link(cam); scene.camera = cam


def render(path: str, loc, target, ortho: float):
    scene = bpy.context.scene
    cam = scene.camera
    cam.data.ortho_scale = ortho
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
