package io.github.hye6k.morning_routine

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
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

internal class BedtimeReminders(private val context: Context) {
    private val prefs = context.getSharedPreferences("bedtime_reminders", Context.MODE_PRIVATE)
    private val alarms = context.getSystemService(AlarmManager::class.java)
    private val notifications = context.getSystemService(NotificationManager::class.java)

    private data class Reminder(val at: Long, val wakeAt: Long)

    fun configure(config: String) {
        val changed = prefs.getString("config", null) != config
        if (changed) {
            prefs.edit().putString("config", config).apply()
        }
        refresh(scheduleChanged = changed)
    }

    private fun operation(action: String, id: Int, wakeAt: Long = 0): PendingIntent =
        PendingIntent.getBroadcast(
            context, id,
            Intent(context, BedtimeReminderReceiver::class.java).setAction(action)
                .putExtra("wakeAt", wakeAt),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

    fun activeWakeAt(): Long = prefs.getLong("active", 0)

    fun recordSleep(wakeAt: Long): Boolean {
        if (wakeAt <= System.currentTimeMillis() || activeWakeAt() != wakeAt) return false
        if (prefs.getLong("sleepingWakeAt", 0) == wakeAt) return true
        prefs.edit().putLong("sleepingWakeAt", wakeAt).apply()
        refresh()
        return true
    }

    fun confirm(wakeAt: Long) {
        if (prefs.getLong("active", 0) != wakeAt) return
        recordWakeConfirmation(wakeAt)
    }

    fun recordWakeConfirmation(wakeAt: Long) {
        if (wakeAt <= 0 || wakeAt <= prefs.getLong("confirmed", 0)) return
        val edit = prefs.edit()
            .putLong("confirmed", wakeAt)
            .putLong("confirmedAt", System.currentTimeMillis())
        if (prefs.getLong("sleepingWakeAt", 0) == wakeAt) edit.remove("sleepingWakeAt")
        if (prefs.getLong("active", 0) == wakeAt) {
            edit.remove("active")
            notifications.cancel(CARD)
        }
        edit.apply()
        refresh()
    }

    fun confirmationTime(wakeAt: Long): Long? =
        if (prefs.getLong("confirmed", 0) == wakeAt)
            prefs.getLong("confirmedAt", 0).takeIf { it > 0 }
        else null

    fun refresh(scheduleChanged: Boolean = false) {
        val alarm = operation(TICK, CARD)
        val update = operation(UPDATE, CARD + 2)
        alarms.cancel(alarm)
        alarms.cancel(update)
        val config = JSONObject(prefs.getString("config", "{}") ?: "{}")
        val routes = config.optJSONArray("routes") ?: JSONArray()
        if (!config.optBoolean("enabled") || routes.length() == 0) {
            notifications.cancel(CARD)
            prefs.edit().remove("active").remove("postedAt").remove("sleepingWakeAt").apply()
            return
        }

        val now = System.currentTimeMillis()
        val goal = config.getLong("goalMinutes") * MINUTE
        val lead = config.getLong("leadMinutes") * MINUTE
        val confirmed = prefs.getLong("confirmed", 0)
        val reminders = mutableListOf<Reminder>()
        for (offset in -1..8) {
            val day = Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, offset) }
            val weekday = (day.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1
            for (i in 0 until routes.length()) {
                val route = routes.getJSONObject(i)
                val days = route.getJSONArray("days")
                if ((0 until days.length()).none { days.getInt(it) == weekday }) continue
                val wakeAt = (day.clone() as Calendar).apply {
                    set(Calendar.HOUR_OF_DAY, route.getInt("hour"))
                    set(Calendar.MINUTE, route.getInt("minute"))
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }.timeInMillis
                if (wakeAt <= confirmed) continue
                val bedtime = wakeAt - goal
                var at = bedtime - lead
                while (at < bedtime) {
                    reminders.add(Reminder(at, wakeAt))
                    at += 30 * MINUTE
                }
                reminders.add(Reminder(bedtime, wakeAt))
            }
        }
        val active = prefs.getLong("active", 0)
        val current = reminders.lastOrNull { it.wakeAt == active && it.at <= now }
        // Keep an active card until confirmation. If its schedule changed,
        // remove the stale card and use the replacement schedule.
        if (scheduleChanged && active != 0L && reminders.none { it.wakeAt == active }) {
            notifications.cancel(CARD)
            prefs.edit().remove("active").remove("postedAt").remove("sleepingWakeAt").apply()
        }
        val due = current ?: if (prefs.getLong("active", 0) == 0L) {
            reminders.filter { it.at <= now && it.wakeAt > now }.maxByOrNull { it.at }
        } else null
        val sleeping = due != null && now < due.wakeAt &&
            prefs.getLong("sleepingWakeAt", 0) == due.wakeAt
        if (due != null) {
            val activeCard = notifications.activeNotifications.any { it.id == CARD }
            val newReminder = !activeCard || prefs.getLong("active", 0) != due.wakeAt ||
                prefs.getLong("postedAt", 0) != due.at
            val displayMinute = minOf(now, due.wakeAt) / MINUTE
            val modeChanged = prefs.getBoolean("displaySleeping", false) != sleeping
            if ((newReminder || modeChanged || (!sleeping && prefs.getLong("displayMinute", -1) != displayMinute)) &&
                show(due, now, due.wakeAt - goal, silent = sleeping || !newReminder, sleeping = sleeping)
            ) {
                prefs.edit().putLong("active", due.wakeAt).putLong("postedAt", due.at)
                    .putLong("displayMinute", displayMinute).putBoolean("displaySleeping", sleeping).apply()
            }
        }

        val nextReminder = reminders.filter { it.at > now && (!sleeping || it.wakeAt != due?.wakeAt) }.minOfOrNull { it.at }
        val nextUpdate = due?.wakeAt?.takeIf { it > now && prefs.getLong("active", 0) == it }
            ?.let { if (sleeping) it else minOf((now / MINUTE + 1) * MINUTE, it) }
        // Refresh the displayed minutes without waking the device.
        if (nextUpdate != null) {
            try {
                alarms.setExact(AlarmManager.RTC, nextUpdate, update)
            } catch (_: SecurityException) {
                alarms.set(AlarmManager.RTC, nextUpdate, update)
            }
        }
        val next = nextReminder ?: return
        if (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
            try {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, alarm)
                return
            } catch (_: SecurityException) {
                // Exact permission may change between the check and scheduling.
            }
        }
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, alarm)
    }

    private fun show(reminder: Reminder, now: Long, bedtime: Long, silent: Boolean, sleeping: Boolean): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return false
        if (!notifications.areNotificationsEnabled()) return false
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            notifications.createNotificationChannel(
                NotificationChannel(CHANNEL, "취침 안내", NotificationManager.IMPORTANCE_HIGH)
            )
            if (notifications.getNotificationChannel(CHANNEL).importance == NotificationManager.IMPORTANCE_NONE) return false
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_SOUND)
        }
        val open = PendingIntent.getActivity(
            context, CARD,
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .putExtra("open_routine_summary", true),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        builder.setSmallIcon(R.drawable.ic_routine_notification)
            .setBedtimeCard(context, now, bedtime, reminder.wakeAt, sleeping)
            .setOnlyAlertOnce(silent)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setShowWhen(false)
            .setContentIntent(open)
        if (now >= reminder.wakeAt) {
            builder.addAction(Notification.Action.Builder(
                android.graphics.drawable.Icon.createWithResource(context, android.R.drawable.ic_menu_today),
                "기상 확인",
                operation(CONFIRM, CARD + 1, reminder.wakeAt)
            ).build())
        }
        notifications.notify(CARD, builder.build())
        return true
    }

    companion object {
        const val SLEEP = "io.github.hye6k.morning_routine.BEDTIME_SLEEP"
        const val TICK = "io.github.hye6k.morning_routine.BEDTIME_TICK"
        private const val UPDATE = "io.github.hye6k.morning_routine.BEDTIME_UPDATE"
        const val CONFIRM = "io.github.hye6k.morning_routine.BEDTIME_CONFIRM"
        private const val CARD = 4823
        private const val CHANNEL = "bedtime_reminder"
        private const val MINUTE = BEDTIME_MINUTE
    }
}

class BedtimeReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val reminders = BedtimeReminders(context)
        when (intent.action) {
            BedtimeReminders.CONFIRM -> reminders.confirm(intent.getLongExtra("wakeAt", 0))
            BedtimeReminders.SLEEP -> reminders.recordSleep(intent.getLongExtra("wakeAt", 0))
            else -> reminders.refresh()
        }
    }
}
