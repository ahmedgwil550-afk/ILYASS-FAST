# ILYASS FAST Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans (inline). Steps use `- [ ]`.

**Goal:** An iPhone arcade racing game (unsigned IPA) with 4 maps, 6 cars, garage, championship and 12 rendering effects.

**Architecture:** A dependency-free WebGL2 renderer and game in `web/`, shown by a small Swift `WKWebView` shell in `ios/`. GitHub Actions (macOS) runs the tests, compiles with `swiftc` and packages the IPA. Game logic is pure JS on a global `IF` namespace so `node --test` can load it.

**Tech stack:** WebGL2, WebAudio, DOM/SVG UI, Swift/UIKit, node:test, Playwright (screenshots).

**Why no engine or library:** package installs are blocked in the authoring environment.

**Deviation from writing-plans:** author and executor are the same session, so the plan fixes interfaces and verification; code lives in the source files, not twice.

## Interfaces

| File | Exports |
|---|---|
| `js/math.js` | `IF.math`: clamp, lerp, smooth, wrapAngle, rng(seed), noise2, fbm, v3.*, m4.* |
| `js/cars.js` | `IF.cars.list[{id,name,price,stats,shape,colors}]`, `IF.cars.byId(id)` |
| `js/tracks.js` | `IF.tracks.list`, `IF.tracks.build(id)` → `{length,half,at(s),project(x,z,hint),ramps,pickups,water}` |
| `js/physics.js` | `IF.physics.create(stats,track,s,d)`, `.step(car,input,track,dt)`, `.collide(cars)`; input = `{steer,throttle,brake,nitro,assist}` |
| `js/ai.js` | `IF.ai.create(opts)`, `.control(ai,car,track,cars,player)` → input |
| `js/race.js` | `IF.race.create(track,cars,laps)`, `.update(race,dt)`, `.order`, `.done` |
| `js/career.js` | `IF.career.fresh()`, `.parse(text)`, `.buy`, `.upgrade`, `.stats`, `.award` |
| `js/gl.js`, `shaders.js`, `renderer.js` | `IF.Renderer(canvas)`: `setScene(scene)`, `render(frame)` |
| `js/geom.js`, `carmodel.js`, `textures.js`, `world.js`, `particles.js` | meshes, procedural textures, scenery, particle pool |
| `js/audio.js`, `input.js`, `ui.js`, `main.js` | sound, touch controls, Arabic UI, game loop |

## Effects → owner

procedural noise (textures.js) · normal-mapped tracks (trail texture + road shader) · roughness map (road material) · AO (baked terrain + car blob) · HDR sky with evening (sky shader + env cubemap) · soft shadows (PCF) · planar reflection (mirror pass) · subsurface snow glow (ground shader) · wheel particles · headlight volumetric cones · motion blur (depth reprojection) · per-map color grade.

## Tasks

- [ ] **1. Logic, test first:** write `tests/logic.test.js` (track closure and projection, acceleration/braking/walls/nitro, AI finishes laps, ranking, save/buy/upgrade), see it fail, implement `math, cars, tracks, physics, ai, race, career`. Run `node --test tests/` → all pass. Commit.
- [ ] **2. Renderer:** `gl, geom, shaders, textures, renderer`. Verify with `node scripts/shoot.js` → no console errors, screenshot shows lit scene. Commit.
- [ ] **3. Cars and maps:** `carmodel, world, particles`. Verify screenshots of all 4 maps and garage. Commit.
- [ ] **4. UI, controls, audio:** `index.html, style.css, input, ui, audio, main`. Verify menu, race HUD, finish screen with `scripts/shoot.js`; drive a full race headlessly. Commit.
- [ ] **5. iOS + CI:** `ios/main.swift, ios/Info.plist, scripts/build_ipa.sh, .github/workflows/build-ipa.yml, scripts/bundle.js`. Verify bundle runs; Swift is verified by CI. Commit.
- [ ] **6. Finish:** finishing-a-development-branch: run tests, present merge/PR options; push when the user's repo exists.
