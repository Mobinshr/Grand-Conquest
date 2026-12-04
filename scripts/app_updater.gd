extends Node

signal status_changed(message: String)
signal update_available(version: String)
signal download_state_changed(state: String)

const RELEASE_API_URL := "https://api.github.com/repos/Mobinshr/Grand-Conquest/releases/latest"
const APK_MIME_TYPE := "application/vnd.android.package-archive"

var _request: HTTPRequest
var _download_timer: Timer
var _current_version := ""
var _latest_version := ""
var _latest_release_notes := ""
var _download_url := ""
var _download_id := -1
var _request_in_flight := false
var _download_manager
var _download_uri
var _java
var _android_runtime
var _permission_timer: Timer
var _awaiting_install_permission := false
var _last_progress_percent := -1
var _download_state := "idle"


func _ready() -> void:
    _request = HTTPRequest.new()
    _request.timeout = 45.0
    _request.use_threads = true
    _request.max_redirects = 12
    add_child(_request)
    _request.request_completed.connect(_on_release_request_completed)

    _download_timer = Timer.new()
    _download_timer.wait_time = 1.0
    _download_timer.one_shot = false
    add_child(_download_timer)
    _download_timer.timeout.connect(_poll_download)

    _permission_timer = Timer.new()
    _permission_timer.wait_time = 1.0
    _permission_timer.one_shot = false
    add_child(_permission_timer)
    _permission_timer.timeout.connect(_resume_install_after_permission)

func check_for_updates(current_version: String) -> void:
    if _request_in_flight:
        status_changed.emit("بررسی نسخه در حال انجام است؛ کمی صبر کنید.")
        return
    _current_version = _normalize_version(current_version)
    _latest_version = ""
    _download_url = ""
    status_changed.emit("در حال بررسی آخرین نسخه در GitHub…")
    _set_download_state("checking")
    var headers := PackedStringArray([
        "Accept: application/vnd.github+json",
        "User-Agent: Grand-Conquest-Updater",
        "X-GitHub-Api-Version: 2022-11-28"
    ])
    var error := _request.request(RELEASE_API_URL, headers, HTTPClient.METHOD_GET)
    if error != OK:
        _set_download_state("failed")
        status_changed.emit("شروع بررسی به‌روزرسانی ممکن نشد (کد %s). اتصال اینترنت را بررسی کنید." % str(error))
    else:
        _request_in_flight = true

func has_available_update() -> bool:
    return not _download_url.is_empty() and is_version_newer(_latest_version, _current_version)


func get_latest_version() -> String:
    return _latest_version


func get_latest_release_notes() -> String:
    return _latest_release_notes


func download_or_install_update() -> void:
    if _download_id > 0 and _download_uri == null:
        status_changed.emit("دانلود همین نسخه در حال انجام است؛ درصد دریافت در همین بخش نمایش داده می‌شود.")
        return
    if not has_available_update():
        status_changed.emit("نسخهٔ جدیدی برای نصب موجود نیست.")
        return
    if _download_uri != null:
        _open_package_installer()
        return
    if not OS.has_feature("android"):
        _open_external_download("این دستگاه نصب‌کنندهٔ داخلی اندروید را ندارد")
        return
    _start_android_download()

func _set_download_state(state: String) -> void:
    _download_state = state
    download_state_changed.emit(state)


func get_download_state() -> String:
    return _download_state


func _check_java_call(step_name: String) -> bool:
    if _java == null:
        return false
    var exception = _java.get_exception()
    if exception == null:
        return true
    var details := str(exception.toString())
    push_warning("Grand Conquest updater Java error (%s): %s" % [step_name, details])
    status_changed.emit("خطای سرویس اندروید در مرحلهٔ «%s»: %s" % [step_name, details])
    return false


func _open_external_download(reason: String) -> void:
    var error := OS.shell_open(_download_url)
    if error == OK:
        _set_download_state("external_download")
        status_changed.emit("%s؛ صفحهٔ دریافت رسمی باز شد. پس از دانلود، فایل APK را نصب کنید." % reason)
    else:
        _set_download_state("failed")
        status_changed.emit("%s؛ باز کردن صفحهٔ دریافت هم ناموفق بود (کد %s)." % [reason, str(error)])


func _fail_download(message: String) -> void:
    _download_timer.stop()
    _download_id = -1
    _download_uri = null
    _set_download_state("failed")
    status_changed.emit("%s برای تلاش دوباره، دکمهٔ دریافت را بزنید." % message)


func _resume_install_after_permission() -> void:
    if not _awaiting_install_permission or _download_uri == null:
        _permission_timer.stop()
        return
    if not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):
        return
    _android_runtime = Engine.get_singleton("AndroidRuntime")
    _java = Engine.get_singleton("JavaClassWrapper")
    var activity = _android_runtime.getActivity()
    if not _check_java_call("بررسی بازگشت از تنظیمات") or activity == null:
        return
    var package_manager = activity.getPackageManager()
    if not _check_java_call("بررسی مجوز نصب") or package_manager == null:
        return
    if package_manager.canRequestPackageInstalls():
        _permission_timer.stop()
        _awaiting_install_permission = false
        _open_package_installer()


static func extract_release_notes(body: String) -> String:
    var changes: Array[String] = []
    for raw_line in body.split("\\n"):
        var line := str(raw_line).strip_edges()
        if line.is_empty() or line.begins_with("#"):
            continue
        var normalized := line.trim_prefix("- ").trim_prefix("* ").replace("**", "").strip_edges()
        if normalized.is_empty():
            continue
        if normalized.begins_with("App version:") or normalized.begins_with("Version code:") or normalized.begins_with("Package:") or normalized.begins_with("Minimum Android:") or normalized.begins_with("Release tag:") or normalized.begins_with("APK file:") or normalized.begins_with("Commit:"):
            continue
        changes.append(line)
    if changes.is_empty():
        return "بهبودهای این نسخه"
    return "\\n".join(changes)


static func is_version_newer(candidate: String, current: String) -> bool:
    if not _is_valid_version(candidate) or not _is_valid_version(current):
        return false
    var left := _version_parts(candidate)
    var right := _version_parts(current)
    var count: int = maxi(left.size(), right.size())
    for index in range(count):
        var left_part := int(left[index]) if index < left.size() else 0
        var right_part := int(right[index]) if index < right.size() else 0
        if left_part > right_part:
            return true
        if left_part < right_part:
            return false
    return false


static func _version_parts(value: String) -> PackedStringArray:
    var cleaned := value.strip_edges().trim_prefix("v").trim_prefix("V")
    return cleaned.split(".", false)


static func _is_valid_version(value: String) -> bool:
    var parts := _version_parts(value)
    if parts.size() != 3:
        return false
    for part in parts:
        if not part.is_valid_int() or int(part) < 0:
            return false
    return true


func _normalize_version(value: String) -> String:
    var normalized := value.strip_edges()
    normalized = normalized.replace("۰", "0").replace("۱", "1").replace("۲", "2")
    normalized = normalized.replace("۳", "3").replace("۴", "4").replace("۵", "5")
    normalized = normalized.replace("۶", "6").replace("۷", "7").replace("۸", "8")
    normalized = normalized.replace("۹", "9")
    return normalized.trim_prefix("v").trim_prefix("V")


func _on_release_request_completed(
    result: int,
    response_code: int,
    _headers: PackedStringArray,
    body: PackedByteArray
) -> void:
    _request_in_flight = false
    if result != HTTPRequest.RESULT_SUCCESS:
        _set_download_state("failed")
        status_changed.emit("اتصال به سرور نسخه‌ها برقرار نشد؛ بعداً دوباره تلاش کنید.")
        return
    if response_code != 200:
        _set_download_state("failed")
        status_changed.emit("سرور GitHub پاسخ %s داد؛ بررسی نسخه ناموفق بود." % str(response_code))
        return

    var parsed = JSON.parse_string(body.get_string_from_utf8())
    if not parsed is Dictionary:
        _set_download_state("failed")
        status_changed.emit("اطلاعات نسخهٔ منتشرشده معتبر نیست.")
        return

    var tag := str(parsed.get("tag_name", ""))
    var release_version := _normalize_version(tag)
    if not _is_valid_version(release_version):
        _set_download_state("failed")
        status_changed.emit("شماره نسخه در اطلاعات انتشار پیدا نشد.")
        return

    var apk_url := ""
    var expected_asset := "grand-conquest-v%s.apk" % release_version
    for asset in parsed.get("assets", []):
        if asset is Dictionary and str(asset.get("name", "")) == expected_asset:
            var candidate_url := str(asset.get("browser_download_url", ""))
            var expected_prefix := "https://github.com/Mobinshr/Grand-Conquest/releases/download/%s/" % tag
            if candidate_url.begins_with(expected_prefix):
                apk_url = candidate_url
                break
    if apk_url.is_empty():
        _set_download_state("failed")
        status_changed.emit("برای نسخهٔ %s فایل APK سازگار پیدا نشد." % release_version)
        return

    _latest_version = release_version
    _latest_release_notes = extract_release_notes(str(parsed.get("body", "")))
    _download_url = apk_url
    if is_version_newer(_latest_version, _current_version):
        _set_download_state("available")
        status_changed.emit("نسخهٔ جدید آمادهٔ دریافت است.")
        update_available.emit(_latest_version)
    else:
        _set_download_state("up_to_date")
        status_changed.emit("بازی به‌روز است.")


func _start_android_download() -> void:
    if not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):
        _open_external_download("سرویس داخلی اندروید در این اجرا در دسترس نیست")
        return

    _android_runtime = Engine.get_singleton("AndroidRuntime")
    _java = Engine.get_singleton("JavaClassWrapper")
    var activity = _android_runtime.getActivity()
    if not _check_java_call("گرفتن فعالیت اندروید") or activity == null:
        _open_external_download("دسترسی به فعالیت اندروید ممکن نشد")
        return

    var download_manager = activity.getSystemService("download")
    if not _check_java_call("دسترسی به مدیر دانلود اندروید") or download_manager == null:
        _open_external_download("مدیر دانلود اندروید در دسترس نیست")
        return

    var uri_class = _java.wrap("android.net.Uri")
    var request_class = _java.wrap("android.app.DownloadManager$Request")
    var environment_class = _java.wrap("android.os.Environment")
    if not _check_java_call("آماده‌سازی کلاس‌های دانلود"):
        _open_external_download("آماده‌سازی دانلود داخلی ناموفق بود")
        return

    var download_uri = uri_class.parse(_download_url)
    if not _check_java_call("ساخت نشانی دانلود") or download_uri == null:
        _open_external_download("نشانی دانلود قابل آماده‌سازی نیست")
        return

    var request = request_class.Request(download_uri)
    if not _check_java_call("ساخت درخواست دانلود") or request == null:
        _open_external_download("درخواست دانلود اندروید ساخته نشد")
        return

    request.setTitle("Grand Conquest — نسخهٔ %s" % _latest_version)
    request.setDescription("دریافت به‌روزرسانی بازی")
    request.setMimeType(APK_MIME_TYPE)
    request.setNotificationVisibility(1)
    request.setAllowedOverMetered(true)
    request.setAllowedOverRoaming(false)
    request.setDestinationInExternalFilesDir(
        activity,
        environment_class.DIRECTORY_DOWNLOADS,
        "grand-conquest-update-%s.apk" % _latest_version
    )
    if not _check_java_call("تنظیم مقصد دانلود"):
        _open_external_download("تنظیم مقصد دانلود داخلی ناموفق بود")
        return

    _download_manager = download_manager
    _download_id = int(_download_manager.enqueue(request))
    if not _check_java_call("شروع دانلود") or _download_id <= 0:
        _download_id = -1
        _open_external_download("ثبت دانلود در Android Download Manager ناموفق بود")
        return

    _download_uri = null
    _last_progress_percent = -1
    _download_timer.start()
    _set_download_state("downloading")
    status_changed.emit("دانلود نسخهٔ %s آغاز شد؛ درصد دریافت در همین بخش به‌روزرسانی می‌شود." % _latest_version)

func _poll_download() -> void:
    if _download_id <= 0 or _download_manager == null:
        _download_timer.stop()
        return

    var query_class = _java.wrap("android.app.DownloadManager$Query")
    var query = query_class.Query()
    query.setFilterById(_download_id)
    var cursor = _download_manager.query(query)
    if not _check_java_call("خواندن وضعیت دانلود") or cursor == null:
        _fail_download("وضعیت دانلود از Android Download Manager خوانده نشد")
        return

    if not cursor.moveToFirst():
        cursor.close()
        _fail_download("دانلود در Android Download Manager پیدا نشد")
        return

    var status_index := int(cursor.getColumnIndex("status"))
    if status_index < 0:
        cursor.close()
        _fail_download("ستون وضعیت دانلود قابل خواندن نیست")
        return

    var download_status := int(cursor.getInt(status_index))
    if download_status == 8:
        cursor.close()
        _download_timer.stop()
        _download_uri = _download_manager.getUriForDownloadedFile(_download_id)
        if not _check_java_call("دریافت نشانی امن فایل") or _download_uri == null:
            _fail_download("دانلود کامل شد، اما نشانی امن فایل APK دریافت نشد")
            return
        _set_download_state("ready_to_install")
        status_changed.emit("دانلود نسخهٔ %s کامل شد؛ نصب‌کننده در حال باز شدن است." % _latest_version)
        _open_package_installer()
    elif download_status == 16:
        var reason_index := int(cursor.getColumnIndex("reason"))
        var reason := int(cursor.getInt(reason_index)) if reason_index >= 0 else -1
        cursor.close()
        _fail_download("دانلود ناموفق بود (کد %s)." % str(reason))
    else:
        var downloaded_index := int(cursor.getColumnIndex("bytes_so_far"))
        var total_index := int(cursor.getColumnIndex("total_size"))
        if downloaded_index >= 0 and total_index >= 0:
            var downloaded_bytes := int(cursor.getLong(downloaded_index))
            var total_bytes := int(cursor.getLong(total_index))
            if total_bytes > 0:
                var progress := clampi(roundi(float(downloaded_bytes) / float(total_bytes) * 100.0), 0, 100)
                if progress != _last_progress_percent:
                    _last_progress_percent = progress
                    status_changed.emit("در حال دانلود نسخهٔ %s — %s٪" % [
                        _latest_version,
                        str(progress)
                    ])
        cursor.close()

func _open_package_installer() -> void:
    if _download_uri == null:
        status_changed.emit("فایل نصب هنوز آماده نیست.")
        return
    if not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):
        _open_external_download("سرویس نصب داخلی اندروید در دسترس نیست")
        return

    _android_runtime = Engine.get_singleton("AndroidRuntime")
    _java = Engine.get_singleton("JavaClassWrapper")
    var activity = _android_runtime.getActivity()
    if not _check_java_call("گرفتن فعالیت اندروید") or activity == null:
        _open_external_download("باز کردن نصب‌کنندهٔ اندروید ممکن نشد")
        return

    var sdk_class = _java.wrap("android.os.Build$VERSION")
    var sdk_version := int(sdk_class.SDK_INT)
    if not _check_java_call("خواندن نسخهٔ اندروید"):
        _open_external_download("بررسی مجوز نصب ممکن نشد")
        return

    if sdk_version >= 26:
        var package_manager = activity.getPackageManager()
        if not _check_java_call("دسترسی به تنظیمات نصب") or package_manager == null:
            _open_external_download("تنظیمات اجازهٔ نصب قابل دسترسی نیست")
            return
        if not package_manager.canRequestPackageInstalls():
            var intent_class = _java.wrap("android.content.Intent")
            var uri_class = _java.wrap("android.net.Uri")
            var settings_intent = intent_class.Intent(
                "android.settings.MANAGE_UNKNOWN_APP_SOURCES"
            )
            settings_intent.setData(uri_class.parse("package:" + str(activity.getPackageName())))
            settings_intent.addFlags(0x10000000)
            if not _check_java_call("آماده‌سازی تنظیمات اجازهٔ نصب"):
                _open_external_download("باز کردن تنظیمات اجازهٔ نصب ممکن نشد")
                return
            var open_settings := func() -> void:
                activity.startActivity(settings_intent)
            activity.runOnUiThread(_android_runtime.createRunnableFromGodotCallable(open_settings))
            if not _check_java_call("باز کردن تنظیمات اجازهٔ نصب"):
                _open_external_download("تنظیمات اجازهٔ نصب باز نشد")
                return
            _awaiting_install_permission = true
            _permission_timer.start()
            _set_download_state("awaiting_permission")
            status_changed.emit("اجازهٔ نصب برنامه از Grand Conquest را فعال کنید؛ پس از بازگشت به بازی نصب‌کننده خودکار باز می‌شود.")
            return

    _awaiting_install_permission = false
    _permission_timer.stop()
    var intent_class = _java.wrap("android.content.Intent")
    var install_intent = intent_class.Intent("android.intent.action.VIEW")
    install_intent.setDataAndType(_download_uri, APK_MIME_TYPE)
    install_intent.addFlags(0x00000001)
    install_intent.addFlags(0x10000000)
    if not _check_java_call("آماده‌سازی نصب‌کننده"):
        _open_external_download("ساخت درخواست نصب اندروید ناموفق بود")
        return
    var open_installer := func() -> void:
        activity.startActivity(install_intent)
    activity.runOnUiThread(_android_runtime.createRunnableFromGodotCallable(open_installer))
    if not _check_java_call("باز کردن نصب‌کننده"):
        _open_external_download("نصب‌کنندهٔ اندروید باز نشد")
        return
    _set_download_state("installing")
    status_changed.emit("نصب‌کنندهٔ اندروید باز شد؛ تأیید نهایی را در پنجرهٔ سیستم انجام دهید.")
