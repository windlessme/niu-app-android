package me.windless.niulife

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.core.view.WindowCompat

class MainActivity : FlutterActivity() {
    private val registrationDocuments by lazy { RegistrationDocuments(this) }
    private val scheduleWallpaper by lazy { ScheduleWallpaper(this) }
    private val scheduleChannel by lazy { ScheduleChannel(this) }
    private var permissionResult: MethodChannel.Result? = null
    private var locationResult: MethodChannel.Result? = null
    private val locationPermissions = arrayOf(
        Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
    private fun locationPermitted() = locationPermissions.any {
        checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "niulife/registration")
            .setMethodCallHandler { call, result ->
                registrationDocuments.handle(call.method, call.argument<ByteArray>("bytes"), result)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "niulife/wallpaper")
            .setMethodCallHandler { call, result ->
                scheduleWallpaper.handle(call.method, call.argument<ByteArray>("bytes"),
                    call.argument<String>("target"), result)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "niulife/files")
            .setMethodCallHandler { call, result ->
                if (call.method != "open") return@setMethodCallHandler result.notImplemented()
                try {
                    result.success(DownloadedFiles.open(this, call.argument<String>("path")!!))
                } catch (_: Exception) { result.error("file_error", "無法開啟檔案", null) }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "niulife/app")
            .setMethodCallHandler { call, result ->
                if (call.method == "requestLocation") {
                    when {
                        locationPermitted() -> result.success(true)
                        locationResult != null -> result.error("busy", "Permission request in progress", null)
                        else -> {
                            locationResult = result
                            requestPermissions(locationPermissions, 201)
                        }
                    }
                    return@setMethodCallHandler
                }
                if (call.method != "version") return@setMethodCallHandler result.notImplemented()
                try {
                    val info = packageManager.getPackageInfo(packageName, 0)
                    val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode
                        else @Suppress("DEPRECATION") info.versionCode.toLong()
                    result.success(mapOf("name" to (info.versionName ?: ""), "build" to code.toString()))
                } catch (e: Exception) { result.error("version_error", e.message, null) }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "niulife/schedule")
            .setMethodCallHandler(scheduleChannel::handle)
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        // Android 15+ draws edge to edge for apps targeting 35; older
        // versions get the same layout, which the Flutter UI already pads.
        // enableEdgeToEdge sets the bar colours, deprecated on 15+, so it
        // only runs before it; Play flags those calls (as Flutter guards its own).
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.VANILLA_ICE_CREAM) {
            WindowCompat.enableEdgeToEdge(window)
        } else {
            // What enableEdgeToEdge did here: no scrim behind 3-button navigation.
            window.isNavigationBarContrastEnforced = false
        }
        super.onCreate(savedInstanceState)
        // FCM posts announcement pushes here (the manifest's default channel).
        getSystemService(android.app.NotificationManager::class.java).createNotificationChannel(
            android.app.NotificationChannel("announcements_v1", "App 公告",
                android.app.NotificationManager.IMPORTANCE_DEFAULT))
    }
    /// POST_NOTIFICATIONS on Android 13+; answers once the user chose.
    fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= 33 && !ScheduleReminders.permitted(this)) {
            if (permissionResult != null) result.error("busy", "Permission request in progress", null)
            else {
                permissionResult = result
                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 200)
            }
        } else result.success(ScheduleReminders.permitted(this))
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        registrationDocuments.onResult(requestCode, resultCode, data)
    }
    override fun onResume() {
        super.onResume()
        ScheduleReminders.reschedule(this)
        ClassInProgress.refresh(this)
        CampusNotifications.reschedule(this)
        ScheduleWidget.refresh(this)
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 201) {
            locationResult?.success(locationPermitted())
            locationResult = null
        }
        if (requestCode == 200) {
            permissionResult?.success(ScheduleReminders.permitted(this))
            permissionResult = null
            ScheduleReminders.reschedule(this)
            ClassInProgress.refresh(this)
        }
    }
}
