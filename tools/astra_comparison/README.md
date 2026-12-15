# Studio creature comparison

Run `python tools/astra_comparison/package_place.py build/CreatureLab.rbxlx` from the repository root. Open that local place, press Play and expand **DEV • Creatures** on the right. Pick Stegosaurus or Astra eagle. **Original creature** restores the regular appearance. The standard place builder does not package this menu or its data. The LocalScript also exits outside Studio.

Movement, jump, growth, camera and the collision box belong to the equipped creature. The two comparison models are local visual replacements. They do not grant species abilities or change inventory. Jump to flap or use Preview flight to inspect the wings in place. Sneak previews the posture without slowing gameplay. Fast travel can slide the feet. Long tails and wings can pass through walls beyond the normal collider.

The compressed JSON files are the mesh and action sources for this place. To refresh them, run Blender 5.1 with `-b --factory-startup --python-exit-code 1 -P tools/astra_comparison/export.py -- <folder>`. Supply a folder containing Honeycrest.blend and stegosaurus/build/Stegosaurus.blend. The exporter evaluates the eagle modifiers, retains the Stegosaurus weights and samples its six actions at 30 Hz. It uses the cockatoo track data for the eagle. Colour comes from the source palette or material colours. Plastic and SmoothPlastic approximate Blender shading.

The Stegosaurus uses the ScaleLadder 7.26 stud height. The eagle uses tier-one flyer bulk. The eagle is split across three skins for the triangle limit. First selection constructs the meshes locally, then keeps them cached until the session ends.
