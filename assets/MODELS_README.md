# Low-Poly 3D Model Replacement Guide

All interactive objects, furniture, and characters in **Locked Inside** use a **`ModelSlot` wrapper pattern**:
- The root node holds collision shapes, scripts, audio, and interaction triggers.
- The child node named **`ModelSlot`** holds only the placeholder visual mesh.
- Drop final `.glb` (glTF 2.0 binary) models inside `res://assets/models/` and swap only the child under `ModelSlot`.

## Export Standards (Blender / Blockbench)
- **Format:** `.glb` (glTF 2.0 binary)
- **Scale:** `1 unit = 1 meter`
  - Characters: `1.70 - 1.80 m` tall
  - Doorways: `1.6 m` wide x `2.15 m` tall (generous clearance for mobile navigation)
  - Ceilings: `2.8 m` tall
- **Orientation:** `+Y` up, `-Z` forward
- **Origin / Pivot:**
  - Standing props, furniture, characters: bottom-center `(0, 0, 0)`
  - Doors, wardrobe doors, safe door, fuse box door, yard gate: **hinge edge**
- **Materials:** Share **1 color palette texture (256x256)** or **1-2 atlases (<= 1024x1024)** across props to stay under 40-80 draw calls on low-end mobile devices.

## Folder Mapping
- `res://assets/models/characters/` — 3-5 playable characters (800-1500 tris), Captor (1200-2200 tris), Police silhouette (600-1000 tris)
- `res://assets/models/architecture/` — Modular walls, doorways, windows, boards, doors, stairs, fence, gate
- `res://assets/models/furniture/` — Wardrobe, bed, locker, sofa, tables, desk, safe, fuse box, shelves, kitchen counters
- `res://assets/models/items/` — Key, padlock, crowbar, bolt cutters, fuse, flashlight, battery, bottle, evidence items
- `res://assets/models/exterior/` — Police callbox/cruiser, street lamp, dead trees, silhouette houses

## Central Swap Table
Update mesh paths in `res://scripts/world/placeholder_models.gd` or directly replace the `ModelSlot` child inside each `.tscn` under:
- `res://scenes/actors/`
- `res://scenes/interactables/`
- `res://scenes/props/`
