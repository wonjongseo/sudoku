package com.dailygrid.daily_sudoku

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import java.util.Calendar

object DailyReminder {
    private const val CHANNEL = "daily_puzzle"
    private const val ALARM = "com.dailygrid.daily_sudoku.REMINDER"
    private fun prefs(context: Context) = context.getSharedPreferences("daily_reminder", Context.MODE_PRIVATE)
    private fun alarmIntent(context: Context) = PendingIntent.getBroadcast(
        context, 393, Intent(context, ReminderReceiver::class.java).setAction(ALARM),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )
    fun allowed(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= 33 && context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
        // The framework permission query was added in API 24. On API 23,
        // Android itself enforces any user-disabled notifications.
        if (Build.VERSION.SDK_INT < 24) return true
        return (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).areNotificationsEnabled()
    }
    fun configure(context: Context, minutes: Int?): Boolean {
        if (minutes != null && (minutes !in 0..1439 || !allowed(context))) return false
        prefs(context).edit().putInt("minutes", minutes ?: -1).apply()
        reschedule(context)
        return true
    }
    fun reschedule(context: Context) {
        val alarm = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pending = alarmIntent(context)
        alarm.cancel(pending)
        val minutes = prefs(context).getInt("minutes", -1)
        if (minutes !in 0..1439) return
        val now = Calendar.getInstance()
        val next = (now.clone() as Calendar).apply {
            set(Calendar.HOUR_OF_DAY, minutes / 60)
            set(Calendar.MINUTE, minutes % 60)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (!after(now)) add(Calendar.DAY_OF_YEAR, 1)
        }
        // Best-effort local scheduling. No exact-alarm or background service permission.
        alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, pending)
    }
    fun refreshChannel(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val existing = manager.getNotificationChannel(CHANNEL) ?: return
        existing.name = NativeSurfaces.localizedContext(context).getString(R.string.native_reminder_channel)
        manager.createNotificationChannel(existing)
    }

    fun deliver(context: Context) {
        reschedule(context)
        if (!allowed(context) || prefs(context).getInt("minutes", -1) < 0) return
        val localDay = Calendar.getInstance().let { "${it.get(Calendar.YEAR)}-${it.get(Calendar.DAY_OF_YEAR)}" }
        if (prefs(context).getString("delivered", "") == localDay) return
        val snapshot = NativeSurfaces.snapshot(context)
        if (snapshot.optString("day") == NativeSurfaces.today() && snapshot.optString("dailyStatus") == "completed") return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val localized = NativeSurfaces.localizedContext(context)
        if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(
            NotificationChannel(CHANNEL, localized.getString(R.string.native_reminder_channel), NotificationManager.IMPORTANCE_DEFAULT)
        )
        val pending = PendingIntent.getActivity(context, 394, NativeSurfaces.routeIntent(context, "daily"),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL) else Notification.Builder(context)
        manager.notify(394, builder.setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(localized.getString(R.string.native_app_name)).setContentText(localized.getString(R.string.native_reminder_body))
            .setAutoCancel(true).setContentIntent(pending).build())
        prefs(context).edit().putString("delivered", localDay).apply()
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == "com.dailygrid.daily_sudoku.REMINDER") DailyReminder.deliver(context)
        else DailyReminder.reschedule(context)
    }
}
