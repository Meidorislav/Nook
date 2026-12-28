# Blender to RealityKit calibration

The [gauge](../Assets/Fixtures/Gauge.usdz) is a standalone pipeline test. Its editable [Blender source](../Assets/Blender/Gauge.blend) uses a relative link to [Oak.png](../Assets/Blender/Oak.png). None of these files ship in the app.

## Reproduce

Run from the repository root with Blender 5.3.0, Apple USD Tools and Xcode. Set `BLENDER` to the Blender executable. Generation replaces the three fixture files. The [generator](../Assets/Scripts/build_fixture.py) contains all dimensions and a deterministic grain function with no random input or hand edits.

```sh
"$BLENDER" --background --factory-startup --python-exit-code 1 --python Assets/Scripts/build_fixture.py
asset=Assets/Fixtures/Gauge.usdz
usdzip --list - "$asset"
usdcat --layerMetadata "$asset"
usdtree --attributes "$asset"
usdchecker --arkit --strict "$asset"

export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
out=$(mktemp -d)
xcrun swiftc -parse-as-library Assets/Scripts/check_fixture.swift -o "$out/check"
"$out/check"
```

## Verification

Blender exported three triangulated meshes with 296 triangles total, no subdivision, no lights or cameras and two USD Preview Surface materials. The package contains `Gauge.usdc` and `textures/Oak.png` (64 × 256, vertical grain, `st` UVs). The `Gauge` root converts Z up to Y up once. USD reports one meter per unit. The pointer is driven by code and has no baked clips.

The [RealityKit check](../Assets/Scripts/check_fixture.swift) loaded the USDZ with `Entity(contentsOf:)` on macOS and tested the following with a 1 mm tolerance.

| Check | Result |
| --- | --- |
| Meter board, 0.13 × 1 × 0.08 m in world space | Base at Y = 0, measured height 0.99999994 m |
| Materials | Board base texture present, metallic 0. Axle and pointer metallic 1 |
| Handedness | Front pivot at (0, 0.65, 0.065) m. Local −Y maps to world +Z |
| Hinge motion | Seven poses from 0° to 90° in 15° steps. The tip travels from X = 0.35 m to Y = 0.9999999 m. The axle stays fixed |

All five consecutive strict ARKit checks returned success with exit code zero. Apple USD Tools intermittently printed a duplicate UsdShade registration diagnostic for `Scope` or `Mesh;MaterialBindingAPI`. A separate minimal USDA containing only an Xform and two empty scopes reproduced the Scope diagnostic. Keep stderr visible on future exports. This test covers geometry, materials and transforms in RealityKit. In-app lighting and appearance need a separate capture for each production model.
