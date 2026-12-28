# Nook 3D asset quality guide

This is the proposed acceptance process for stages 2–6. Blender 5.3.0 started successfully in background mode and Apple USD Tools 0.25.2 are available. The stage 0 smoke test exported Blender’s factory cube to a temporary USDZ with orientation conversion, triangulation and no cameras, lights or world material. The package contained a USDC layer with Y up, one meter per unit, a root X rotation of −90°, UVs, normals, no subdivision and a USD Preview Surface. The ARKit strict validator returned success on five consecutive reruns. An intermittent duplicate Scope registration diagnostic also appeared during USD tool checks with exit code zero. Capture stderr alongside status and investigate any recurrence on production assets. This test covers file structure only.

## Visual target

Use the [approved morning reference](../Assets/References/morning.png) at panel scale. Keep edges angular and the texture detail soft. Spend triangles where a silhouette changes, especially around the cat's ears, joints and tail, the folds of the blanket, chair legs and plant leaves. Preserve hard face breaks intentionally. Avoid smoothing every edge, subdividing flat surfaces or adding a generic faceted pattern to textures. Check the contemporary flat monitor, mechanical keys and fan rings at normal size.

Start with small painted diffuse maps, bilinear filtering and mipmaps. Compare at least two texture resolutions on the same asset. Use subtle color variation and restrained roughness. Retain the difference between fabric, painted metal and timber. Avoid noisy microdetail and full-screen blur. Check that the lighting does not erase the low-poly planes.

## Source files and reproducibility

Build original models with the Blender Python API. Keep generators in `Assets/Scripts/`, editable `.blend` files and source textures in `Assets/Blender/`, and exported `.usdz` packages in `Nook/Resources/Models/`. Store concept art in `Assets/References/`. Only runtime resources belong in the app bundle.

Document the Blender version, generation command, parameters, random seed, dimensions, movable nodes and clip names for each model. Preserve hand edits in the source file and document how to reproduce them. A clean export must match the original dimensions, materials, hierarchy and appearance. Compare scene contents because archive metadata can vary.

## Scale, geometry and detail

- Model in meters with Z up in Blender. Convert once on export to `-Z Forward / Y Up`. Verify `metersPerUnit = 1` and `upAxis = "Y"` in USD. Place the room origin at the center of the finished floor and furniture origins at the center of the footprint at floor level.
- The first calibrated export test should combine an asymmetric object, a one-meter reference, directional wood grain, metal and a rotating hinge. Check handedness, reference height within 1 mm and hinge motion in RealityKit. Resolve any discrepancies in the exporter before building more models.
- Give each object a stable root and keep movable parts separate. For example, `DeskLamp` contains an `ArmPivot` at the hinge and a `Bulb` marking the light position. Merge static parts sharing a material within the same object when they do not need separate interaction.
- Check normals, smooth highlights, UV seams, degenerate faces, overlapping surfaces and contact points. Use a single chamfer only where it improves the silhouette or lighting. Show end grain on boards, sag between fabric supports and folds along the duvet silhouette. Route cables around furniture. Vary leaf size and curvature.
- Finalize smoothing and triangulation on the export copy before baking normals. Set `subdivisionScheme = none` for the finished mesh. Convert cable curves to polygon meshes. Check thin two-sided surfaces from both directions.

## Materials and animation

[Blender 5.3's USD exporter](https://docs.blender.org/manual/en/5.3/files/import_export/usd.html) approximates simple Principled BSDF graphs with USD Preview Surface. Bake complex procedural materials into texture maps. Use the `st` UV set and check texel density, island padding and grain direction. Include textures inside the USDZ with relative paths.

| Texture | Acceptance check |
|---|---|
| Base color, sRGB | Wood and fabric contain no baked sunlight or night reflections. |
| Roughness, metallic, AO, Non-Color | Matte wood reads differently from metal and glazed ceramic. Contact shading preserves detail at night. |
| Normal, Non-Color, OpenGL (+Y) | Raised details stay convex as the light moves. |
| Emission | Screens and lamps remain legible at night. Check illumination on nearby furniture separately. |

[Apple's USD guidance](https://developer.apple.com/documentation/usd/creating-usd-files-for-apple-devices) recommends the metallic PBR workflow. The [RealityKit import matrix](https://developer.apple.com/documentation/usd/validating-usd-files) excludes standard USD cameras, lights, BasisCurves, displacement and per-vertex animation. Create the camera and lights in Nook. Test glass and rain effects separately in the engine.

For the cat, start with one skeleton, a short breathing loop and a blink using relative shape keys. Blender's USD exporter does not support Bendy Bones or absolute shape keys. Check skeleton and material bindings, joint weights, extreme poses and the loop seam. Test bones or blend shapes for curtains. Check that the record rotates smoothly around the spindle.

## Acceptance checks for each change

1. **Validate the package.** Export to `.usdz`, then inspect its contents, metadata, hierarchy and compatibility. The commands below use the planned lamp asset as an example. Investigate every warning. The local validator checks only the first sample of time-varying attributes.
2. **Load in Nook.** [Load the Entity hierarchy asynchronously](https://developer.apple.com/documentation/realitykit/loading-entities-from-a-file). Check names, bounds, materials, clips and pointer selection. Play entire animations. Quick Look offers a preliminary preview on macOS 26. Verify the final result in the app.
3. **Compare the visuals.** Attach actual app screenshots at 480 × 480 pt, the display scale and a close-up of the changed object to the PR. As each lighting preset becomes available, repeat each capture with the same camera, time, weather and pose across builds. Compare against the approved concepts and previous build. Check silhouettes, contact shadows, highlights, texture and contrast. Inspect intersections and transparency sorting at maximum zoom and both limits of camera rotation.
4. **Measure the cost.** Compare visible triangles, draw calls, texture memory, frame time and load time against the previous build on the same Mac. Optimize repeated details and texture sizes first. Get approval for any visible reduction in quality.

```sh
asset=Nook/Resources/Models/DeskLamp.usdz
usdzip --list - "$asset"
usdcat --layerMetadata "$asset"
usdtree --attributes "$asset"
usdchecker --arkit --strict "$asset"
```
