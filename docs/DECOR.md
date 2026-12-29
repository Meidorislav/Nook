# Blender desk accessories

The [generator](../Assets/Scripts/build_decor.py) builds three optional items in Blender 5.3.0. Their colors echo the blue chair, orange keys, poster and planter in the [morning reference](../Assets/References/morning.png). All three use a faceted silhouette and the same [128 × 128 gradient palette](../Assets/Blender/Decor.png).

| Model | Width × depth × height (m) | Triangles | Detail |
| --- | --- | ---: | --- |
| [Book](../Assets/Blender/Books.blend) | 0.30 × 0.21 × 0.045 | 454 | One hardcover with page sections, a ribbon, spine trim and a mountain print |
| [Headphones](../Assets/Blender/Headphones.blend) | 0.234 × 0.18 × 0.30 | 1,816 | Layered headband, recessed cushions, copper hinges and a matching dock |
| [Succulent](../Assets/Blender/Succulent.blend) | 0.20 × 0.20 × 0.245 | 560 | Four tiers of folded leaves, stone chips and a tapered pot with a diamond band |

Each saved Blender scene keeps the parts separate for editing. Each [runtime package](../Nook/Resources/Models) contains a single triangulated mesh and one material with an embedded sRGB texture. The roots are `Books`, `Headphones` and `Succulent`. Each root moves as a unit, with no animation clips. Place multiple book instances to build a stack. The generator is deterministic with no random input or hand edits.

## Reproduce

Run from the repository root with `BLENDER` set to the Blender executable. Generation replaces the three Blender files, their shared texture and the three USDZ files. Preserve any manual edits separately before regenerating.

```sh
"$BLENDER" --background --factory-startup --python-exit-code 1 --python Assets/Scripts/build_decor.py
for name in Books Headphones Succulent; do
  asset="Nook/Resources/Models/$name.usdz"
  usdzip --list - "$asset"
  usdcat --layerMetadata "$asset"
  usdtree "$asset"
  usdchecker --arkit --strict "$asset"
done
```

All packages passed strict ARKit validation. Apple USD Tools occasionally emitted the same duplicate `Scope` registration diagnostic seen with the [calibration fixture](FIXTURE.md). The layers specify Y up and one meter per unit. Each source file reopened in Blender with its relative `//Decor.png` image intact.

## Runtime checks

[Decor.swift](../Nook/Scene/Decor.swift) loads the USDZ from the application or SwiftPM bundle. It keeps the geometry, UVs and base texture, applies an unlit material and shifts the tint with the room's daylight. The initial prototype loads synchronously. A larger catalog will need load-time profiling.

[DecorTests](../NookTests/DecorTests.swift) verify the actual imported dimensions and base height to 1 mm before and after a quarter turn, a single textured material per model, and different tints for day and shade. Run the [Xcode or SwiftPM tests](../README.md#tests) on a Mac with Metal.

Standalone RealityRenderer checks used four camera angles in daylight and shade. At 1,000 × 800 px, switching the palette from 64 to 128 px changed the three-quarter view by a mean absolute 0.31 per foreground color channel and at most 2 on a 0–255 scale. The 128 px atlas provides eight rows per swatch for filtering and costs 64 KiB per RGBA8 copy before mipmaps. The three USDZ files total about 126 KiB on disk.
