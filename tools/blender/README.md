# Base hub reference render (CB-003 §8)

Rebuilds `docs/design/11-base-hub-mk4.png`. Needs `pip install bpy numpy pillow`
(about 6 min of CPU at 1600x900). `anchors.json` is written beside the renders.

```sh
cd tools/blender
python3 base_scene.py --w 1600 --s 32 --out ../../out/beauty.png
python3 base_scene.py --w 1600 --pass depth --out ../../out/depth.png
python3 comp.py ../../out/beauty.png ../../out/depth.png ../../out/base.png
```

The in-game diorama (`base/`, `art/base/`) is built in Godot from the same
coordinates; it does not load meshes from these scripts.
