class_name ProjectMainLoop
extends SceneTree

var _sentry_initialized := false


func _initialize() -> void:
    # Preserve the normal project entry scene while using the custom main loop
    # required for consent-gated, programmatic Sentry initialization.
    call_deferred("change_scene_to_file", "res://scenes/main.tscn")


func initialize_sentry(dsn: String) -> void:
    if _sentry_initialized or dsn.is_empty():
        return

    _sentry_initialized = true
    SentrySDK.init(func(options: SentryOptions) -> void:
        options.dsn = dsn
        options.environment = "production" if not OS.is_debug_build() else "development"
        options.release = "grand-conquest@" + str(
            ProjectSettings.get_setting("application/config/version", "0.0.0")
        )
        options.traces_sample_rate = 0.10
        options.send_default_pii = false
        options.attach_scene_tree = false

        # FPS/frame-time, rendering, and process-memory metrics.
        options.auto_metrics.enable_frame_metrics = true
        options.auto_metrics.enable_rendering_metrics = true
        options.auto_metrics.enable_memory_metrics = true
        options.auto_metrics.memory_metrics_interval_sec = 60.0
    )
    SentrySDK.add_breadcrumb(SentryBreadcrumb.create("Player opted in to diagnostics"))
