# Crash, performance, and compatibility monitoring

Grand Conquest uses the official Sentry Godot SDK (2.5.1) through an opt-in prompt.

## Collected after the player agrees

- GDScript/runtime errors and native crash reports.
- Release and platform information.
- Sampled tracing (10%).
- FPS and frame-time, rendering, video-memory, process-memory, object-count, and node-count metrics.
- Android ANR detection (provided by the Sentry Android integration).

The game stores the player's consent locally in `user://diagnostics.cfg`. Selecting **فعلاً نه** leaves monitoring off; the prompt can be answered later. Scene-tree attachments and default PII collection are disabled. Also enable **Prevent Storing of IP Addresses** in the Sentry project's Security & Privacy settings.

## Enable reporting

1. Create a dedicated Sentry project named `Grand Conquest` in your Sentry organization and copy its DSN.
2. In GitHub, open **Settings → Secrets and variables → Actions** for this repository.
3. Add repository secret `SENTRY_DSN` with the Grand Conquest project's DSN.
4. Run **Android APK build** and install the new APK.
5. Accept the in-game diagnostics prompt.

The Sentry addon is fetched from the official 2.5.1 release during CI; it is not vendored into this repository. Android export uses Godot's Gradle build template, which is required by the Sentry Android integration.

## Limitations

Performance data is captured only after consent and is aggregated at intervals; it is not a continuous screen recording. Testing on physical Android devices remains necessary.

CI note: The project tracks the minimal Godot global script class registry so clean GitHub runners can resolve `ProjectMainLoop` without opening the editor.
