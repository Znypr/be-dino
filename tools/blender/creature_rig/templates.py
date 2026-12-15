"""Shared body-plan templates for the creature rig pipeline (owner 2026-12-15: 35 creatures, Compy is the proof of concept).

A template knows the SHAPE of a skeleton and how it moves, never where a species' joints are:
- bones: name -> (parent, connected, deform). Joint positions come from species/<id>.json ("joints": name -> [head, tail]).
- mirrored: bones written once with ".S" that exist as ".L" (left, -X) and ".R" (right, +X).
- parts: which original mesh part may follow which bones (its own chain + the seam neighbour); seam bones only take
  vertices right at the seam, so the pieces stay joined and keep their shape.
- ik: leg chains solved with planted feet (shin -> foot target at the ankle, knee pole in front).
- poses: named static poses as world-axis turns in degrees, applied parent first. X turns pitch (negative = nose down);
  "move" shifts a bone in model units x the species height. A species can scale or override any value ("pose_tweaks").

Axes everywhere: Z up, +Y forward (the head), left = -X. Same as the game's part files (build_compy_v4.py).
"""

THEROPOD = {
    "id": "theropod",
    "about": "two-legged dinos with small arms: compy, raptor, gallimimus, T-rex, ...",
    "bones": {
        "Root": (None, False, False),
        "Pelvis": ("Root", False, True),
        "Spine": ("Pelvis", True, True),
        "Neck1": ("Spine", True, True),
        "Neck2": ("Neck1", True, True),
        "Skull": ("Neck2", True, True),
        "Tail1": ("Pelvis", False, True),
        "Tail2": ("Tail1", True, True),
        "Tail3": ("Tail2", True, True),
        "Tail4": ("Tail3", True, True),
        "Thigh.S": ("Pelvis", False, True),
        "Shin.S": ("Thigh.S", True, True),
        "Foot.S": ("Shin.S", True, True),
        "UpperArm.S": ("Spine", False, True),
        "Forearm.S": ("UpperArm.S", True, True),
    },
    # feet stay flat on the ground whatever the shin does
    "keep_world_rotation": ["Foot.S"],
    "parts": {
        "Body": {"own": ["Pelvis", "Spine", "Neck1", "Neck2"], "seam": ["Thigh.L", "Thigh.R", "Tail1", "UpperArm.L", "UpperArm.R"]},
        "Head": {"own": ["Skull"], "seam": ["Neck2"]},
        "Tail": {"own": ["Tail1", "Tail2", "Tail3", "Tail4"], "seam": ["Pelvis"]},
        # floor: every vertex below that bone's head (the ankle) follows it fully - the heel stays with the planted foot
        "LeftLeg": {"own": ["Thigh.L", "Shin.L", "Foot.L"], "seam": ["Pelvis"], "floor": "Foot.L"},
        "RightLeg": {"own": ["Thigh.R", "Shin.R", "Foot.R"], "seam": ["Pelvis"], "floor": "Foot.R"},
        "LeftArm": {"own": ["UpperArm.L", "Forearm.L"], "seam": ["Spine"]},
        "RightArm": {"own": ["UpperArm.R", "Forearm.R"], "seam": ["Spine"]},
    },
    "ik": [{"bone": "Shin.S", "chain": 2, "pole_forward": 1.0}],
    "poses": {
        # owner ref 2026-12-15: low stalking raptor - pelvis down on bent legs (feet planted), torso tipped forward, neck long and
        # low, head level, arms tucked under the chest, tail straight back for balance
        "sneak": [
            {"bone": "Pelvis", "x": -22, "move": [0, 0.013, -0.113]},
            {"bone": "Spine", "x": -18},
            {"bone": "Neck1", "x": -14},
            {"bone": "Neck2", "x": -8},
            {"bone": "Skull", "x": 52},
            {"bone": "Tail1", "x": 18},
            {"bone": "Tail2", "x": 4},
            {"bone": "Tail3", "x": 3},
            {"bone": "UpperArm.S", "x": 38},
            {"bone": "Forearm.S", "x": -55},
        ],
    },
}

TEMPLATES = {"theropod": THEROPOD}


def expand_side(name: str) -> list[str]:
    """'Thigh.S' -> ['Thigh.L', 'Thigh.R']; anything else -> [name]."""
    if name.endswith(".S"):
        return [name[:-2] + ".L", name[:-2] + ".R"]
    return [name]
