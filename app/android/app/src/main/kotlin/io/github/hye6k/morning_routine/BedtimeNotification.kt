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
    val wakeLabel = "$date ${DateFormat.getTimeFormat(context).format(Date(wakeAt))} 기상"
    val heading: String
    val message: String
    val title: String
    val detail: String
    when {
        now < bedtime -> {
            val minutes = (bedtime - now + BEDTIME_MINUTE - 1) / BEDTIME_MINUTE
            heading = "수면 목표를 채우려면"
            message = "${durationLabel(minutes)} 안에 자요"
            title = message
            detail = wakeLabel
        }
        now < wakeAt -> {
            val minutes = (wakeAt - now) / BEDTIME_MINUTE
            heading = "지금 자면"
            message = if (minutes > 0) durationLabel(minutes) else "1분 미만"
            title = "지금 자면 $message"
            detail = wakeLabel
        }
        else -> {
            heading = wakeLabel
            message = "일어났다면 기상을 확인해 주세요"
            title = "기상을 확인해 주세요"
            detail = "$wakeLabel 예정"
        }
    }
    val footer = when {
        now < bedtime -> wakeLabel
        now < wakeAt -> "잘 수 있어요"
        else -> null
    }
    val card = RemoteViews(context.packageName, R.layout.notification_bedtime_expanded).apply {
        setTextViewText(R.id.bedtime_heading, heading)
        setTextViewText(R.id.bedtime_message, message)
        if (footer == null) {
            setViewVisibility(R.id.bedtime_footer, View.GONE)
        } else {
            setTextViewText(R.id.bedtime_footer, footer)
        }
    }
    val summary = RemoteViews(context.packageName, R.layout.notification_bedtime_collapsed).apply {
        setTextViewText(R.id.bedtime_title, title)
        setTextViewText(R.id.bedtime_detail, detail)
    }
    return setContentTitle(title)
        .setContentText(detail)
        .setCustomContentView(summary)
        .setCustomBigContentView(card)
        .setStyle(Notification.DecoratedCustomViewStyle())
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
