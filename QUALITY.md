# Quality Assurance Standard

Grand Conquest uses the Mobin Apps QA baseline. The required GitHub check is **Quality Gate / quality** and it executes real project checks; it is not a placeholder status.

## Automated checks

The Quality Gate and Android release workflow run the following checks before an APK can be published:

- Validate version consistency, Android package metadata, persistent settings and map-renderer safeguards.
- Generate or restore the dated CShapes 2.0 map; verify country IDs, geometry coordinates, polygon rings and the 4096x2048 RGBA atlas.
- Run Python regression tests for historical projection, antimeridian splitting, transparent polygon holes and localized country names.
- Import the Godot project in headless editor mode to catch missing resources and GDScript parse errors.
- Run the gameplay smoke suite covering map camera behaviour, unit movement, combat, AI, economy, diplomacy, air/naval operations and save/load.
- Export the Android APK, sign it with the permanent certificate, and verify V1/V2/V3 signatures, package name, version and minimum Android API before publishing.

The generated historical map is cached by the builder and seed-data fingerprints. A builder or country-seed change invalidates that cache.

## Manual device checks still required

- Verify touch selection, map panning/zooming, country selection, unit movement and time controls on a physical Android device.
- Check frame rate, memory use, rendering and orientation on lower-end devices.
- Play a longer scenario to catch state and gameplay issues not covered by automated smoke tests.

Passing CI does not replace testing the game on physical Android devices.
