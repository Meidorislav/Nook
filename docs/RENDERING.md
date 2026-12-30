# Rendering Nook on macOS

**Stage 6** uses [RealityRenderer](https://developer.apple.com/documentation/realitykit/realityrenderer) in an `MTKView` on Apple silicon with a macOS 15 deployment target. RealityKit owns the scene, materials and projection. Nook generates light maps when the layout or daylight changes. MetalKit controls frame pacing and gives us an explicit pause. Metal filters and composites the resulting frame before SwiftUI adds the controls.

Stage 0 checks covered Apple’s documentation and the declarations in `RealityKit.swiftinterface`, `RealityFoundation.swiftinterface` and `MTKView.h` from the macOS 26.5 SDK. On the Mac running macOS 26.7.3, the active developer directory pointed to Command Line Tools. `xcrun` could locate neither `metal` nor `xctrace`. Full Xcode and Metal tools were installed for [Stage 1](STAGE-1.md). The [room captures](STAGE-2.md) and [USDZ calibration](FIXTURE.md) cover the initial scene and import path. The [Stage 3 comparison](STAGE-3.md) shows the first production USDZ models in the native panel. Sustained profiling remains open.

## Stage 6 implementation

[CatRig](../Nook/Scene/CatRig.swift) blends joint poses and writes 1,238 triangles into a single reusable RealityKit low-level mesh. The spine, feet, tail, muzzle and eyelids share a coat palette. Facet orientation selects brightness along each color ramp. A sample at the moving cat tints the result. A separate feathered contact shadow fades in flight. The cat is excluded from static light maps so the rug stays clear when it walks away.

[WindowDressing](../Nook/Scene/WindowDressing.swift) animates the pleats and light strand in opening coordinates. Covered windows retain their wall cutouts and cities but stop contributing sunlight, projected shadows and exterior spill. A ledge extends up to 52 cm where furniture permits. Its rendered depth also drives navigation.

The turntable carries record angle and arm position across scene rebuilds. The platter turns once every 1.8 seconds. Lamps and monitor variants change both the visible mesh and the local lighting used by subsequent background bakes.

## Stage 5 implementation

[Relighting](../Nook/Scene/Relighting.swift) captures caster geometry, owner indices and immutable atlas inputs for one layout. When light weights, sun direction or weather change enough to affect the material, one background task renders fresh pixels. The main actor replaces the contents of existing RealityKit textures. Leaves and fan blades share their parent atlas. The room keeps its current lighting while the next set is in flight. Updates start at least 130 ms apart. Camera motion, traffic and raindrops never trigger a bake.

[CitySurface](../Nook/Scene/CitySurface.swift) shares a mipmapped skyline atlas and pipeline across the room. Each opening owns a 450 × 266 Metal texture. The kernel composites three depths with separate parallax, two cloud bands, changing lights, events and precipitation. Rain refracts only city samples. The pane stays behind its wall opening. The initial static panorama remains available during asynchronous setup and on failure.

[RoomMotion](../Nook/Scene/RoomMotion.swift) uses local pivots on the resolved model instances. Leaves sway above the soil, rotors spin inside their cases and short translucent segments trace steam from each mug. Dust placement uses the same visibility maps as the light. See [captures and measurements](STAGE-5.md).

## Stage 4 implementation

Each active daylight opening has two 300 × 180 depth maps. A low key projects the window onto the opposite wall. A steeper projection models light from the upper sky reaching past the display. The sky contribution fades above floor level. Both use the current opening dimensions and sill. The scene rasterizes procedural and imported triangles into both maps. A nine-tap depth comparison filters the silhouette. An owner index prevents acne on the receiving object at the cost of self-shadowing. The two projections are an artistic approximation of a broad light source.

Each procedural face gets a planar patch with duplicated edge texels to protect against atlas bleed. Wood, fabric, the rug and plaster have separate texture functions. Lamps and screen light use the resolved world transforms. Imported props keep their original UVs with an instance tint. Emissive geometry bypasses the diffuse grade. The scene uses unlit RealityKit materials to display these generated colors consistently.

[FinishPass](../Nook/Scene/FinishPass.swift) synchronizes a resolved intermediate sRGB texture with the RealityRenderer queue using a Metal event. It extracts highlights at quarter width and height, applies a Gaussian blur, then adds a subtle halo in linear light. The full-resolution composite preserves the cutaway alpha. SwiftUI remains outside this pass. If Metal Performance Shaders or the optional pipeline is unavailable, the room renders directly into the drawable. See [measurements and limitations](STAGE-4.md).

## Matching the approved style

Use the [morning reference](../Assets/References/morning.png) for the amount of texture filtering. Test low-resolution diffuse maps on angular geometry at full drawable resolution first. Compare with bilinear upscaling of a lower-resolution scene texture if the result is too sharp. Composite SwiftUI controls at native display scale. Reject a pass that blurs the monitor silhouette, chair legs or cat's ears. Keep bloom local to the brightest sources. At sunset and at night preserve the morning material response while changing light and exposure.

## Camera and input

macOS 15 introduced both [OrthographicCameraComponent](https://developer.apple.com/documentation/realitykit/orthographiccameracomponent) and `RealityRenderer` on the Mac. Assign the camera entity to [activeCamera](https://developer.apple.com/documentation/realitykit/realityrenderer/activecamera). Start at 45° azimuth and 30–35° elevation. Fit the projected room bounds, including the base and wall tops, inside the space left by the controls. Change `scale` for zoom. Keep all city layers between the near and far planes throughout the allowed orbit.

Convert pointer coordinates in `MTKView` to the scene viewport, accounting for the Y axis and display scale. Orthographic rays are parallel. The pointer determines the ray origin. Test whether [Entity.scene](https://developer.apple.com/documentation/realitykit/entity/scene) and [Scene.raycast](https://developer.apple.com/documentation/realitykit/scene/raycast(origin:direction:length:query:mask:relativeto:)) are usable in this rendering setup. If the scene is unavailable, intersect the ray with simple volumes in each object's local space. Include occluders and choose the nearest visible object.

## Light and materials

| Subject | Available APIs and minimum macOS versions | Visual test |
| --- | --- | --- |
| Morning sun | [DirectionalLightComponent.Shadow](https://developer.apple.com/documentation/realitykit/directionallightcomponent/shadow) from 10.15, [shadowProjection](https://developer.apple.com/documentation/realitykit/directionallightcomponent/shadow/shadowprojection) from 15 | Compare a fixed projection fitted to the room with the automatic projection. Inspect the window frame shadow, contact at chair legs and shimmer during orbit. |
| Desk lamp | [SpotLightComponent.Shadow](https://developer.apple.com/documentation/realitykit/spotlightcomponent/shadow) and [PointLightComponent](https://developer.apple.com/documentation/realitykit/pointlightcomponent) from 10.15 | Try a shadowed spot on the desk. Restrict the radius of local point lights. SDK 26.5 exposes no equivalent shadow component for PointLight. |
| Fill and reflections | [RealityRenderer.ImageBasedLight](https://developer.apple.com/documentation/realitykit/realityrenderer/imagebasedlight) from 15 | Compare morning and night environment maps on glass, matte ceramic and metal. Check for cool shadows beside the warm lamp. |
| Wood, fabric, metal and emissive surfaces | [PhysicallyBasedMaterial](https://developer.apple.com/documentation/realitykit/physicallybasedmaterial) from 12 | Inspect base color, roughness, metallic, normals, baked occlusion and emission after USDZ import. Tune the spill from the monitor onto the desk separately. |
| Wind and glass | [CustomMaterial](https://developer.apple.com/documentation/realitykit/custommaterial) from 12 | Test a geometry modifier on a curtain with a stationary top edge. In the glass surface shader, distort a separate city texture so drops leave the interior undisturbed. |

**Soft shadow constraint.** Apple lists macOS 27 for SpotLight shadow [quality](https://developer.apple.com/documentation/realitykit/spotlightcomponent/shadow/quality) and [lightSize](https://developer.apple.com/documentation/realitykit/spotlightcomponent/shadow/lightsize), as well as [directional light cascades](https://developer.apple.com/documentation/realitykit/directionallightcomponent/shadow/cascades-swift.property). These controls are absent from the installed SDK. On the current machine, first evaluate dynamic shadow maps alongside baked occlusion at seams and soft indirect lighting on invariant surfaces. Exclude direct sunlight, light from editable openings and shadows from movable objects from the bake. Verify that closing the last opening restores a continuous wall without residual illumination. Compare penumbra width against the chosen concept explicitly.

## Postprocessing

[CameraSettings](https://developer.apple.com/documentation/realitykit/realityrenderer/camerasettings-swift.struct) exposes tone mapping and [antialiasing](https://developer.apple.com/documentation/realitykit/antialiasingmode) from macOS 15. Compare 4× MSAA with antialiasing off on cables, foliage and keycaps at panel size. If using a custom tone mapper, disable the built-in one to avoid compressing highlights twice.

[CameraOutput](https://developer.apple.com/documentation/realitykit/realityrenderer/cameraoutput) exposes color textures and viewports. For color grading and bloom around city lights, render into an intermediate texture, synchronize on the GPU with [MetalEventAction](https://developer.apple.com/documentation/realitykit/realityrenderer/metaleventaction), then run a Metal pass before presentation. Check the texture format and highlight headroom on the device.

The public `CameraOutput` in SDK 26.5 exposes no depth texture. Depth of field, screen-space reflections and correctly occluded light shafts need a separate experiment. One candidate is [ARView.RenderCallbacks](https://developer.apple.com/documentation/realitykit/arview/rendercallbacks-swift.struct) on macOS 12 and later, where [PostProcessContext](https://developer.apple.com/documentation/realitykit/arview/postprocesscontext) exposes color and depth. If testing this route, also measure hidden rendering and frame pacing. The inspected macOS `ARView` interface lacks public equivalents of the `MTKView` pause and frame-rate settings. If quality or energy use falls short, present the comparison and discuss a custom Metal renderer before changing the stack.

## Device checks

1. **Stage 1.** At 480 × 480 pt, verify output texture size at 1× and 2×, moves between displays and equal screen size for identical objects at different depths. Check that clicking overlapping objects selects the nearer one. Save actual panel screenshots.
2. **Stage 1.** While visible, call [updateAndRender](https://developer.apple.com/documentation/realitykit/realityrenderer/updateandrender(deltatime:cameraoutput:whenscheduled:oncomplete:actionsbeforerender:actionsafterrender:)) once per frame. When hidden, set [isPaused](https://developer.apple.com/documentation/metalkit/mtkview/ispaused), keep [enableSetNeedsDisplay](https://developer.apple.com/documentation/metalkit/mtkview/enablesetneedsdisplay) off and stop manual draws, simulation updates and high-frequency timers. Once queued work drains, confirm in Metal System Trace that Nook submits no new frames. On reopen, recompute world time and reset the frame clock.
3. **Stages 2–4.** Lock camera and exposure to compare lighting and materials separately. Then reproduce morning, sunset and rainy night with the corresponding exposures. Compare screenshots with the concepts at panel size and close up. Inspect silhouette readability, floor contact, bevel highlights, wood grain direction and duvet folds. Record differences and retest after fixes.
4. **Stages 4 and 8.** In Release, record the Mac model, display, scale and settings. [preferredFramesPerSecond](https://developer.apple.com/documentation/metalkit/mtkview/preferredframespersecond) expresses a preference. Measure actual FPS and frame times at 60 and 30 FPS, including rain. Use Instruments to compare CPU and memory with the panel open and hidden. Time repeated opens from click to first presented frame. Hidden targets are CPU below 0.5% and no continuous GPU rendering. Aim for at most 250 MB of memory and a warm reopen within 200 ms.
