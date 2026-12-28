# Quality Assurance Standard

Grand Conquest follows the Mobin Apps QA baseline. The required GitHub check is **Quality Gate / quality** and runs for relevant pull requests, pushes to `main`, and manual dispatch.

## Automated checks

- Validate that `project.godot`, the Android export preset, the in-game version, and Settings version code agree.
- Validate the shared equirectangular 1000×500 coordinate contract for country seeds, provinces, armies, and air/naval units.
- Check that polygon holes are prepared as point arrays and used by both the fallback renderer and country hit-testing.
- Verify the pinned CShapes 2.0 snapshot for 1 September 1939 and generate the 4096×2048 country atlas.
- Import Godot resources in headless mode to detect missing assets and script parse errors.
- Run historical geometry and atlas regression tests.
- Run camera tests for map zoom, pan, focal-point stability, and spatial culling.
- Run gameplay smoke tests covering map selection, polygon holes, player-versus-AI command ownership, movement, combat, AI, economy, logistics, air/naval operations, diplomacy, and save/load. Failed checks return a non-zero process exit code.
- The Android release workflow separately exports the APK and verifies package/version metadata and the permanent Mobin Apps signing certificate before publication.

## Manual device checks still required

These checks cannot be fully simulated by GitHub-hosted CI:

- Verify map rendering, country and province selection, and touch behaviour on a physical Android device.
- Check zoom and pan performance, FPS, memory use, heat, and orientation on lower-end devices.
- Play a longer scenario to catch state and gameplay issues not covered by smoke tests.
- Verify that the game remains responsive after saving, loading, switching menus, and resuming a long-running scenario.

Passing CI does not replace testing the game on physical Android devices.
