"""BD-1349: the mesh triangle reader agrees with the kit data, and the table in tools/mesh_tris.json is current."""
from pathlib import Path
import subprocess, sys, unittest
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import mesh_tris


class MeshTris(unittest.TestCase):
    def test_fbx_matches_kit_data(self):
        kt = mesh_tris.kit_tris()
        self.assertEqual(mesh_tris.count(ROOT / 'assets/blender/world/fbx/world_grass_b.fbx'), kt['world_grass_b'])
        self.assertEqual(mesh_tris.count(ROOT / 'assets/blender/world/fbx/world_landmark_ruins_altar.fbx'), kt['world_landmark_ruins_altar'])

    def test_obj(self):
        self.assertEqual(mesh_tris.obj_tris('v 0 0 0\nf 1 2 3\nf 1 2 3 4\n'), 3)

    def test_table_current(self):
        r = subprocess.run([sys.executable, str(ROOT / 'tools/mesh_tris.py'), '--check'], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)


if __name__ == '__main__':
    unittest.main()
