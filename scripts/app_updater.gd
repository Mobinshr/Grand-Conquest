extends Node

signal status_changed(message: String)
signal update_available(version: String)

const RELEASE_API_URL := "https://api.github.com/repos/Mobinshr/Grand-Conquest/releases/latest"
const APK_MIME_TYPE := "application/vnd.android.package-archive"

var _request: HTTPRequest
var _download_timer: Timer
var _current_version := ""
var _latest_version := ""
var _download_url := ""
var _download_id := -1
var _request_in_flight := false
var _download_manager
var _download_uri
var _java
var _android_runtime


func _ready() -> void:
    _request = HTTPRequest.new()
    _request.timeout = 25.0
    add_child(_request)
    _request.request_completed.connect(_on_release_request_completed)

    _download_timer = Timer.new()
    _download_timer.wait_time = 1.0
    _download_timer.one_shot = false
    add_child(_download_timer)
    _download_timer.timeout.connect(_poll_download)


func check_for_updates(current_version: String) -> void:
    if _request_in_flight:
        status_changed.emit("بررسی نسخه در حال انجام است؛ کمی صبر کنید.")
        return
    _current_version = _normalize_version(current_version)
    _latest_version = ""
    _download_url = ""
    status_changed.emit("در حال بررسی آخرین نسخه در GitHub…")
    var headers := PackedStringArray([
        "Accept: application/vnd.github+json",
        "User-Agent: Grand-Conquest-Updater"
    ])
    var error := _request.request(RELEASE_API_URL, headers, HTTPClient.METHOD_GET)
    if error != OK:
        status_changed.emit("شروع بررسی به‌روزرسانی ممکن نشد. اتصال اینترنت را بررسی کنید.")
    else:
        _request_in_flight = true


func has_available_update() -> bool:
    return not _download_url.is_empty() and is_version_newer(_latest_version, _current_version)


func get_latest_version() -> String:
    return _latest_version


func download_or_install_update() -> void:
    if _download_id > 0 and _download_uri == null:
        status_changed.emit("دانلود همین نسخه از قبل در حال اجراست؛ وضعیت آن را در اعلان‌های اندروید ببینید.")
        return
    if not has_available_update():
        status_changed.emit("نسخهٔ جدیدی برای نصب موجود نیست.")
        return
    if _download_uri != null:
        _open_package_installer()
        return
    if not OS.has_feature("android"):
        var open_error := OS.shell_open(_download_url)
        if open_error == OK:
            status_changed.emit("صفحهٔ دریافت APK باز شد؛ فایل را دریافت و نصب کنید.")
        else:
            status_changed.emit("باز کردن صفحهٔ دریافت APK ممکن نشد.")
        return
    _start_android_download()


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
        status_changed.emit("اتصال به سرور نسخه‌ها برقرار نشد؛ بعداً دوباره تلاش کنید.")
        return
    if response_code != 200:
        status_changed.emit("سرور GitHub پاسخ %s داد؛ بررسی نسخه ناموفق بود." % str(response_code))
        return

    var parsed = JSON.parse_string(body.get_string_from_utf8())
    if not parsed is Dictionary:
        status_changed.emit("اطلاعات نسخهٔ منتشرشده معتبر نیست.")
        return

    var tag := str(parsed.get("tag_name", ""))
    var release_version := _normalize_version(tag)
    if not _is_valid_version(release_version):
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
        status_changed.emit("برای نسخهٔ %s فایل APK سازگار پیدا نشد." % release_version)
        return

    _latest_version = release_version
    _download_url = apk_url
    if is_version_newer(_latest_version, _current_version):
        status_changed.emit("نسخهٔ %s آماده است؛ می‌توانید دریافت و نصب کنید." % _latest_version)
        update_available.emit(_latest_version)
    else:
        status_changed.emit("بازی به‌روز است؛ نسخهٔ نصب‌شده %s است." % _current_version)


func _start_android_download() -> void:
    if not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):
        status_changed.emit("سرویس نصب اندروید در این اجرا در دسترس نیست.")
        return

    _android_runtime = Engine.get_singleton("AndroidRuntime")
    _java = Engine.get_singleton("JavaClassWrapper")
    var activity = _android_runtime.getActivity()
    if activity == null:
        status_changed.emit("فعالیت اصلی اندروید در دسترس نیست.")
        return
    var download_manager = activity.getSystemService("download")
    if download_manager == null:
        status_changed.emit("مدیر دانلود اندروید در دسترس نیست.")
        return

    var uri_class = _java.wrap("android.net.Uri")
    var request_class = _java.wrap("android.app.DownloadManager$Request")
    var environment_class = _java.wrap("android.os.Environment")
    var download_uri = uri_class.parse(_download_url)
    var request = request_class.Request(download_uri)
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

    _download_manager = download_manager
    _download_id = int(_download_manager.enqueue(request))
    if _download_id <= 0:
        status_changed.emit("ثبت دانلود به‌روزرسانی در Android Download Manager ناموفق بود.")
        return

    _download_uri = null
    _download_timer.start()
    status_changed.emit("دانلود نسخهٔ %s شروع شد؛ وضعیت را از اعلان‌های اندروید هم می‌توانید ببینید." % _latest_version)


func _poll_download() -> void:
    if _download_id <= 0 or _download_manager == null:
        _download_timer.stop()
        return

    var query_class = _java.wrap("android.app.DownloadManager$Query")
    var query = query_class.Query()
    query.setFilterById(_download_id)
    var cursor = _download_manager.query(query)
    if cursor == null:
        _download_timer.stop()
        _download_id = -1
        status_changed.emit("بررسی وضعیت دانلود ممکن نشد؛ می‌توانید دوباره تلاش کنید.")
        return

    if not cursor.moveToFirst():
        cursor.close()
        _download_timer.stop()
        _download_id = -1
        status_changed.emit("دانلود در Android Download Manager پیدا نشد؛ دوباره تلاش کنید.")
        return

    var status_index := int(cursor.getColumnIndex("status"))
    if status_index < 0:
        cursor.close()
        _download_timer.stop()
        _download_id = -1
        status_changed.emit("وضعیت دانلود از Android Download Manager قابل خواندن نیست؛ دوباره تلاش کنید.")
        return

    var download_status := int(cursor.getInt(status_index))
    if download_status == 8:
        cursor.close()
        _download_timer.stop()
        _download_uri = _download_manager.getUriForDownloadedFile(_download_id)
        if _download_uri == null:
            _download_id = -1
            status_changed.emit("دانلود کامل شد، اما نشانی امن فایل APK دریافت نشد؛ دوباره تلاش کنید.")
            return
        status_changed.emit("دانلود کامل شد؛ برای باز کردن نصب‌کننده روی «نصب به‌روزرسانی» بزنید.")
    elif download_status == 16:
        var reason_index := int(cursor.getColumnIndex("reason"))
        var reason := int(cursor.getInt(reason_index)) if reason_index >= 0 else -1
        cursor.close()
        _download_timer.stop()
        status_changed.emit("دانلود ناموفق بود (کد %s). دوباره تلاش کنید." % str(reason))
        _download_id = -1
    else:
        cursor.close()


func _open_package_installer() -> void:
    if not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):
        status_changed.emit("سرویس نصب اندروید در دسترس نیست.")
        return

    var activity = _android_runtime.getActivity()
    if activity == null:
        status_changed.emit("فعالیت اصلی اندروید در دسترس نیست.")
        return
    var sdk_class = _java.wrap("android.os.Build$VERSION")
    var sdk_version := int(sdk_class.SDK_INT)
    if sdk_version >= 26:
        var package_manager = activity.getPackageManager()
        if not package_manager.canRequestPackageInstalls():
            var intent_class = _java.wrap("android.content.Intent")
            var uri_class = _java.wrap("android.net.Uri")
            var settings_intent = intent_class.Intent(
                "android.settings.MANAGE_UNKNOWN_APP_SOURCES"
            )
            settings_intent.setData(uri_class.parse("package:" + str(activity.getPackageName())))
            settings_intent.addFlags(0x10000000)
            var open_settings := func() -> void:
                activity.startActivity(settings_intent)
            activity.runOnUiThread(_android_runtime.createRunnableFromGodotCallable(open_settings))
            status_changed.emit("اجازهٔ نصب برنامه از این منبع را در تنظیمات اندروید فعال کنید؛ سپس دوباره «نصب به‌روزرسانی» را بزنید.")
            return

    var intent_class = _java.wrap("android.content.Intent")
    var install_intent = intent_class.Intent("android.intent.action.VIEW")
    install_intent.setDataAndType(_download_uri, APK_MIME_TYPE)
    install_intent.addFlags(0x00000001)
    install_intent.addFlags(0x10000000)
    var open_installer := func() -> void:
        activity.startActivity(install_intent)
    activity.runOnUiThread(_android_runtime.createRunnableFromGodotCallable(open_installer))
    status_changed.emit("نصب‌کنندهٔ اندروید باز شد؛ تأیید نهایی را در پنجرهٔ سیستم انجام دهید.")
