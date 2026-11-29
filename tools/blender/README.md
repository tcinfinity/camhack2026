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

# Martian boss (`art/enemies/martian_boss_game.glb`)

`build_boss.py` sculpts the boss from code (no input files). It writes into the
current directory, so run it from a scratch folder. The game LOD uses a 0.007
voxel (about 82k triangles, 2.2 MB); keep only `martian_boss_game.glb`.

```sh
mkdir -p out/boss && cd out/boss
uv run --no-project --with numpy --with scikit-image --with scipy \
  python ../../tools/blender/build_boss.py 0.007
cp martian_boss_game.glb ../../art/enemies/
```

# Martian boss (`art/enemies/martian_boss_game.glb`)

`build_boss.py` sculpts the boss from code (no input files). It writes into the
current directory, so run it from a scratch folder. The game LOD uses a 0.007
voxel (about 82k triangles, 2.2 MB); keep only `martian_boss_game.glb`.
In game, use `art/enemies/pursuer.tscn` (`Pursuer`) for the 2.4 m running boss.

```sh
mkdir -p out/boss && cd out/boss
uv run --no-project --with numpy --with scikit-image --with scipy \
  python ../../tools/blender/build_boss.py 0.007
cp martian_boss_game.glb ../../art/enemies/
```
