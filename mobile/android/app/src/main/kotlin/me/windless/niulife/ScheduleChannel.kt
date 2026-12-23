package me.windless.niulife

import android.appwidget.AppWidgetManager
import android.content.ClipData
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/// `niulife/schedule`: the timetable snapshot for widgets and reminders,
/// reminder settings, campus notifications, the calendar widget and ICS
/// export. The Dart side is lib/core/platform/schedule_gateway.dart.
internal class ScheduleChannel(private val activity: MainActivity) {
    fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "saveSnapshot" -> {
                    ScheduleStore.save(activity, JSONObject(call.arguments as Map<*, *>))
                    result.success(null)
                }
                "clear" -> { ScheduleStore.clear(activity); result.success(null) }
                "setReminders" -> {
                    val lead = call.argument<Int>("minutesBefore") ?: 10
                    require(lead in 0..60)
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    ScheduleStore.prefs(activity).edit().putBoolean("reminders", enabled)
                        .putInt("lead", lead).apply()
                    ScheduleReminders.reschedule(activity)
                    result.success(!enabled || ScheduleReminders.permitted(activity))
                }
                "setClassNow" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    ScheduleStore.prefs(activity).edit().putBoolean(ClassInProgress.key, enabled).apply()
                    ClassInProgress.refresh(activity)
                    result.success(!enabled || ScheduleReminders.permitted(activity))
                }
                "reminderStatus" -> {
                    val snapshot = ScheduleStore.load(activity)
                    result.success(mapOf(
                        "enabled" to ScheduleStore.prefs(activity).getBoolean("reminders", false),
                        "classNow" to ScheduleStore.prefs(activity).getBoolean(ClassInProgress.key, false),
                        "permitted" to ScheduleReminders.permitted(activity),
                        "semesterStart" to snapshot?.start?.toString(),
                        "semesterEnd" to snapshot?.end?.toString(),
                    ))
                }
                "widgetsInUse" -> {
                    val manager = AppWidgetManager.getInstance(activity)
                    result.success(listOf(
                        "schedule" to ScheduleWidget::class.java,
                        "next" to NextClassWidget::class.java,
                        "week" to WeekWidget::class.java,
                        "calendar" to CalendarWidget::class.java,
                        "quick" to QuickWidget::class.java,
                    ).filter { (_, provider) -> manager.ids(activity, provider).isNotEmpty() }.map { it.first })
                }
                "saveCalendar" -> {
                    CalendarWidgetStore.save(activity, call.argument<List<Map<*, *>>>("events") ?: emptyList())
                    result.success(null)
                }
                "setNotifications" -> {
                    val kind = call.argument<String>("kind") ?: error("Missing kind")
                    val items = call.argument<List<Map<*, *>>>("items") ?: emptyList()
                    CampusNotifications.replace(activity, kind, items)
                    result.success(null)
                }
                "requestNotificationPermission" -> activity.requestNotificationPermission(result)
                "shareCalendar" -> {
                    val ics = call.argument<String>("ics") ?: error("Missing calendar")
                    require(ics.startsWith("BEGIN:VCALENDAR\r\n") && ics.toByteArray().size <= 1024 * 1024)
                    val directory = activity.cacheDir.resolve("calendar_exports").also { it.mkdirs() }
                    directory.listFiles()?.filter { System.currentTimeMillis() - it.lastModified() > 86400000 }
                        ?.forEach { it.delete() }
                    val file = java.io.File.createTempFile("niu-schedule-", ".ics", directory)
                    file.writeText(ics, Charsets.UTF_8)
                    val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.calendar", file)
                    val share = Intent(Intent.ACTION_SEND).setType("text/calendar")
                        .putExtra(Intent.EXTRA_STREAM, uri)
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    share.clipData = ClipData.newRawUri("課表", uri)
                    activity.startActivity(Intent.createChooser(share, "匯出課表"))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) { result.error("schedule_error", e.message, null) }
    }
}
