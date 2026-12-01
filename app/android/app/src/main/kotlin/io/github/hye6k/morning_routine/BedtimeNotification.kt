package io.github.hye6k.morning_routine

import android.app.Notification
import android.content.Context
import android.text.format.DateFormat
import android.view.View
import android.widget.RemoteViews
import java.util.Calendar
import java.util.Date

internal const val BEDTIME_MINUTE = 60_000L

internal fun Notification.Builder.setBedtimeCard(
    context: Context,
    now: Long,
    bedtime: Long,
    wakeAt: Long,
    sleeping: Boolean = false,
): Notification.Builder {
    val wake = Calendar.getInstance().apply { timeInMillis = wakeAt }
    val today = Calendar.getInstance().apply { timeInMillis = now }
    val tomorrow = (today.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, 1) }
    fun Calendar.isSameDay(other: Calendar): Boolean =
        get(Calendar.YEAR) == other.get(Calendar.YEAR) &&
            get(Calendar.DAY_OF_YEAR) == other.get(Calendar.DAY_OF_YEAR)
    val date = when {
        wake.isSameDay(today) -> "오늘"
        wake.isSameDay(tomorrow) -> "내일"
        else -> DateFormat.getDateFormat(context).format(Date(wakeAt))
    }
    val meridiem = if (wake.get(Calendar.AM_PM) == Calendar.AM) "오전" else "오후"
    val wakeLabel = "$date $meridiem ${clockTimeLabel(wake)}"
    val heading: String
    val message: String
    val title: String
    val detail: String
    when {
        sleeping -> {
            heading = ""
            message = "${wakeClockLabel(wake)}에 일어나요"
            title = "${wakeLabel}에 일어나요"
            detail = ""
        }
        now < bedtime -> {
            val minutes = (bedtime - now + BEDTIME_MINUTE - 1) / BEDTIME_MINUTE
            heading = "수면 목표를 채우려면"
            message = "${durationLabel(minutes)} 안에 자요"
            title = message
            detail = "${wakeLabel}에 일어나요"
        }
        now < wakeAt -> {
            val minutes = (wakeAt - now) / BEDTIME_MINUTE
            heading = "지금 자면"
            message = if (minutes > 0) durationLabel(minutes) else "1분 미만"
            title = "지금 자면 $message"
            detail = "${wakeLabel}에 일어나요"
        }
        else -> {
            heading = "$wakeLabel 기상 예정"
            message = "일어났다면 기상을 확인해 주세요"
            title = "기상을 확인해 주세요"
            detail = "${wakeLabel}에 일어날 예정이었어요"
        }
    }
    val card = RemoteViews(context.packageName, R.layout.notification_bedtime_expanded).apply {
        if (sleeping) setViewVisibility(R.id.bedtime_heading, View.GONE)
        setTextViewText(R.id.bedtime_heading, heading)
        setTextViewText(R.id.bedtime_message, message)
        if (sleeping || now >= wakeAt) {
            setViewVisibility(R.id.bedtime_footer, View.GONE)
        } else {
            setTextViewText(R.id.bedtime_footer, "${wakeClockLabel(wake)}에 일어나요")
        }
    }
    val summary = RemoteViews(context.packageName, R.layout.notification_bedtime_collapsed).apply {
        setTextViewText(R.id.bedtime_title, title)
        if (sleeping) setViewVisibility(R.id.bedtime_detail, View.GONE)
        setTextViewText(R.id.bedtime_detail, detail)
    }
    return setContentTitle(title)
        .setContentText(detail)
        .setCustomContentView(summary)
        .setCustomBigContentView(card)
        .setStyle(Notification.DecoratedCustomViewStyle())
}

private fun wakeClockLabel(wake: Calendar): String {
    val hour = wake.get(Calendar.HOUR_OF_DAY)
    val period = when (hour) {
        in 0..5 -> "새벽"
        in 6..9 -> "아침"
        in 10..11 -> "오전"
        12 -> "점심"
        in 13..17 -> "오후"
        in 18..20 -> "저녁"
        else -> "밤"
    }
    return "$period ${clockTimeLabel(wake)}"
}

private fun clockTimeLabel(wake: Calendar): String {
    val hour = wake.get(Calendar.HOUR)
    val minute = wake.get(Calendar.MINUTE)
    val clockHour = if (hour == 0) 12 else hour
    val clockMinute = if (minute == 0) "" else " ${minute}분"
    return "${clockHour}시$clockMinute"
}

private fun durationLabel(minutes: Long): String {
    val hours = minutes / 60
    val remainder = minutes % 60
    return when {
        hours == 0L -> "${remainder}분"
        remainder == 0L -> "${hours}시간"
        else -> "${hours}시간 ${remainder}분"
    }
}
