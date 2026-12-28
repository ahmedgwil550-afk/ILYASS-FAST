# ILYASS FAST — Godot 4.8 implementation notes

## Runtime baseline

- Godot 4.8 stable (December 10, 2026).
- Mobile renderer as the primary phone target.
- Jolt Physics built into the engine.
- RigidBody3D four-ray suspension model, rather than relying on VehicleBody3D for high-fidelity handling.

## Vehicle asset

The supplied Mercedes-AMG GT3 Red Bull GLB is packaged at:

`godot/assets/vehicles/mercedes_benz_amg_gt3_red_bull.glb`

The source model bounds are approximately 4.645 × 1.240 × 2.052 metres. Its longitudinal axis is +X in the GLB, so the runtime visual root rotates it 90 degrees around Y to align with Godot's -Z forward direction. The body collider is a simplified box; the visual wheel pivot positions are estimated from the mesh bounds and must still be checked in the editor.

## Implemented play loop

- Main menu with rotating showroom model and four selectable tracks.
- Procedural closed circuits: Coast, Atlas, Neon City, Desert.
- Static road and side-barrier collision surfaces.
- Four ray suspension probes, spring/damper support, friction-limited tyre forces, front steering, rear drive, braking, clutch disengagement, six-speed automatic ratios, drift grip and nitro boost.
- Three lightweight AI rivals.
- Two-lap race timer, progress indicator, finish result panel and return to menu.
- Touch steering pad, accelerator, brake, clutch, handbrake, boost, camera and pause controls.
- Chase and cockpit cameras.
- Procedural terrain, noise normal maps, roughness/AO texture inputs, water shader, instanced scenery and low-poly mountain silhouettes.
- Day/night transitions, headlights, selective circuit lights and particle hooks for dust, tyre smoke and coastal spray.
- Initial adaptive 3D render scaling and visibility-distance limits for selected scenery.

## Rendering and performance status

| Feature | Status | Notes |
|---|---|---|
| PBR car materials | Uses GLB source | Original imported material setup retained |
| Reflection probe | Implemented | Local showroom/starting-area probe; not a planar mirror |
| Terrain normal detail | Procedural | Normal texture generated at runtime |
| Road roughness/AO maps | Procedural | Basic grayscale textures; needs art-direction tuning |
| Water surface | Shader prototype | Animated wave shading; no physical water simulation |
| GPU instancing | Implemented | Trees/buildings/rocks use MultiMesh |
| Visibility-distance LOD | Basic | Visibility ranges on some scenery; not mesh LOD/HLOD groups |
| Dynamic resolution | Basic | FPS thresholds are not device benchmarks |
| Occlusion culling | Not implemented | Requires measured scene visibility and occluder setup |
| Texture streaming | Not implemented | Current project uses ordinary imported textures |
| Terrain chunk streaming | Not implemented | Current terrain is one static mesh per track |
| HDRI environment | Not implemented | Procedural sky is used |
| Planar reflections | Not implemented | Reflection probe provides local cubemap reflections |
| Volumetric lighting/fog | Not implemented | Basic distance fog only |
| Motion blur / temporal upscaling | Not implemented | Do not enable expensive post effects blindly on mobile |

## Initial budgets (caps / targets, not benchmark claims)

| System | Initial setting | Budget intent |
|---|---:|---|
| Vehicles | 4 rigid bodies × 4 rays | Keep physics body count small |
| Main terrain | 84 × 84 grid | One mesh and one static collision surface per track |
| Palm trees | 220 | Shared MultiMesh meshes; 820 m visibility end |
| Pine trees | 260 | Shared MultiMesh mesh; 720 m visibility end |
| Desert rocks | 190 | Shared MultiMesh mesh; 650 m visibility end |
| Neon buildings | 120 | Single MultiMesh group |
| Circuit lights | 14 | Only enabled at night; one shadow light per five fixtures |
| Player particles | 188 max per active type | AI cars do not emit particles |
| 3D render scale | 0.72–1.00 | Adjust in 0.025–0.06 increments after 2.5 s samples |

These values are design limits, not measured GPU costs. The runtime controller uses FPS as an imperfect proxy and requires real-device profiling for final thresholds.

## Validation

GitHub Actions downloads Godot 4.8 stable, imports the project in headless editor mode, and runs the Node regression suite. This validates parsing/import; it does not prove that vehicle handling, wheel placement, touch hit areas, render quality, thermal behavior, or frame time are correct on a physical phone.


## Final source bundle

The current branch includes all four selected circuit definitions, the actual supplied Mercedes GLB path, touch HUD, custom vehicle simulation and per-theme scenery. The working-tree checks assert the binary model's GLB header and minimum size. The ZIP package contains the GLB asset. Platform export templates/signing and physical-device profiling are intentionally not represented as complete.
