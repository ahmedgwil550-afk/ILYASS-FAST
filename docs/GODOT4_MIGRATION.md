# Godot 4 migration — technical notes

## Engine baseline

- Godot 4.8 stable.
- Mobile renderer for the default phone-oriented project.
- Jolt Physics selected as the built-in 3D physics backend.
- `RigidBody3D` + four downward `RayCast3D` suspension probes and custom tyre forces for a tunable first vehicle prototype.

Godot documents `VehicleBody3D` as having known issues and not being intended for realistic advanced car simulation, so this build uses a custom four-ray wheel force model instead. The supplied model is approximately 4.65 m long, 1.24 m high and 2.05 m wide by its GLB bounds. The script rotates it 90 degrees around Y to align its longitudinal axis with Godot's -Z forward axis. The wheel-pivot detection and axle alignment still require visual confirmation in Godot Editor.

## Implemented vertical slice

- Procedural closed circuit with Catmull-Rom interpolation and road collision.
- Procedural terrain with slope normals and noise-based texture.
- Instanced palm-frond vegetation, low-poly mountains and a shader-driven coastal water surface.
- Four-ray spring/damper suspension, lateral/longitudinal tire forces, friction limiting, speed-sensitive steering, clutch, drift grip tuning, brake and boost.
- Keyboard and touch controls, chase/cockpit camera, three basic AI rivals.
- Day/night cycle, headlights, circuit floodlights, dust and water spray emitters.
- Conservative adaptive 3D render scale controller; thresholds are initial values, not measured device tuning.

## Initial performance budgets (targets, not benchmark results)

| System | Initial target | Strategy |
|---|---:|---|
| Vehicles | 4 rigid bodies × 4 suspension rays | Shared imported GLB resources; compact box collision |
| Road + terrain | 1 road mesh + 1 terrain mesh | Static colliders; terrain flattened near the road |
| Vegetation | 230 trunks + 230 palm crowns | MultiMesh instancing and visibility range culling |
| Mountains | 40 silhouettes | Low-poly meshes and distance visibility |
| Vehicle particles | 120 maximum | GPU particles, player-only emitters |
| Dynamic lights | 2 headlights + 14 circuit lamps | Night activation; only selected lamps cast shadows |
| 3D render scale | 0.72–1.00 | Sample FPS every 2.5 seconds; reduce gradually under load |

These are authored limits, not measured GPU budgets or FPS results.

## Known work remaining

1. Confirm GLB nose orientation, wheel centers, cockpit camera position and visual wheel pivots in the editor.
2. Replace static terrain with streamed heightfield chunks and matching collision.
3. Add true vehicle/scenery LOD meshes, HLOD, texture streaming and robust occlusion strategy.
4. Add a genuine HDR environment asset; optional desktop Forward+ SSAO/SSR/volumetric fog profile; mobile fallback remains necessary.
5. Calibrate tire grip, suspension, braking and wet handling against repeatable telemetry.
6. Profile iPhone/Android GPU time and thermals before shipping final adaptive-resolution thresholds or adding temporal upscaling.

## Verification

GitHub Actions parses/imports the project in Godot headless editor mode and runs the Node.js regression tests. This is not a substitute for visual handling, touch, thermal or frame-time tests on a physical phone.
