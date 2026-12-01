# Quality Assurance Standard

This repository follows the Mobin Apps QA baseline.

## Automated checks

The **Quality Gate** workflow runs for pull requests targeting `main`, every push to `main`, and manual dispatch. The check is named **Quality Gate / quality**.

- Rebuild the September 1939 map data.
- Validate `project.godot`, Android export metadata, the in-game version display, and README release metadata with `tools/validate_version.py`.
- Import project resources and launch the game headlessly.
- Run the gameplay smoke-test script.
- The Android release workflow repeats version validation, gameplay checks, APK export, package/version validation, and permanent signing-certificate verification before publishing.

## Manual device checks still required

- Verify touch selection, map panning/zooming, country selection, unit movement and time controls on an Android device.
- Check performance, memory use, rendering and orientation on lower-end devices.
- Play a longer scenario to catch state and gameplay issues not covered by smoke tests.

Passing CI does not replace testing the game on physical Android devices.
