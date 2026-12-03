# Remote diagnostics

Remote crash and performance reporting is disabled and is not included in this game build.

- The Sentry Godot SDK is not downloaded or initialized.
- The project does not read or inject a Sentry DSN.
- The game does not display a diagnostics-consent prompt or send diagnostic events to a third-party service.

Gameplay tests, local development logs, Android APK signing, and release automation remain separate from remote telemetry. Physical-device testing is still necessary for compatibility checks.
