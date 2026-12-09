package com.teen.mywatchlist.widgets

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.text.format.DateFormat
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import com.teen.mywatchlist.R
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/** Release calendar widget (#501): the next episodes of the titles in the user's list. */
class CalendarWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        draw(context, manager, ids)
        // A widget without data yet: the running app writes it now.
        if (WidgetStore.snapshot(context) == null) HomeWidgets.changed(context) else HomeWidgets.planNext(context)
    }

    override fun onEnabled(context: Context) = HomeWidgets.changed(context)

    override fun onDisabled(context: Context) = HomeWidgets.changed(context)

    companion object {
        fun draw(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val texts = WidgetStore.snapshot(context)?.texts
            for (id in ids) {
                val views = RemoteViews(context.packageName, R.layout.widget_calendar)
                views.setTextViewText(R.id.widget_calendar_title, texts?.upcoming ?: context.getString(R.string.widget_calendar_label))
                views.setTextViewText(R.id.widget_calendar_empty, texts?.empty ?: context.getString(R.string.widget_calendar_label))
                val service = Intent(context, CalendarWidgetService::class.java).apply {
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                    data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
                }
                views.setRemoteAdapter(R.id.widget_calendar_list, service)
                views.setEmptyView(R.id.widget_calendar_list, R.id.widget_calendar_empty)
                views.setPendingIntentTemplate(R.id.widget_calendar_list, HomeWidgets.openTemplate(context))
                views.setOnClickPendingIntent(
                    R.id.widget_calendar_header, HomeWidgets.openApp(context, "calendar", id, 7_100 + id),
                )
                views.setOnClickPendingIntent(
                    R.id.widget_calendar_empty, HomeWidgets.openApp(context, "calendar", id, 7_100 + id),
                )
                manager.updateAppWidget(id, views)
                manager.notifyAppWidgetViewDataChanged(id, R.id.widget_calendar_list)
            }
        }
    }
}

class CalendarWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = Rows(applicationContext)

    private class Rows(private val context: Context) : RemoteViewsService.RemoteViewsFactory {
        private var rows: List<WidgetEpisode> = emptyList()
        private var texts: WidgetTexts? = null

        override fun onCreate() {}
        override fun onDataSetChanged() {
            val snapshot = WidgetStore.snapshot(context)
            texts = snapshot?.texts
            rows = snapshot?.upcoming(System.currentTimeMillis())?.take(MAX_ROWS) ?: emptyList()
        }

        override fun onDestroy() {}
        override fun getCount() = rows.size
        override fun getViewTypeCount() = 1
        override fun getItemId(position: Int) = rows.getOrNull(position)?.let { it.malId * 10_000L + it.episode } ?: position.toLong()
        override fun hasStableIds() = true
        override fun getLoadingView(): RemoteViews? = null

        override fun getViewAt(position: Int): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_calendar_row)
            val e = rows.getOrNull(position) ?: return views
            val density = context.resources.displayMetrics.density
            val cover = HomeWidgets.cover(e.cover, (40 * density).toInt(), 1.42f, 6 * density)
            if (cover != null) views.setImageViewBitmap(R.id.widget_row_cover, cover)
            else views.setImageViewResource(R.id.widget_row_cover, R.drawable.widget_cover_placeholder)
            views.setTextViewText(R.id.widget_row_title, e.title)
            val label = String.format(texts?.episode ?: "Ep %d", e.episode)
            views.setTextViewText(R.id.widget_row_when, "$label · ${whenText(e.at)}")
            views.setOnClickFillInIntent(
                R.id.widget_row,
                Intent().putExtra(HomeWidgets.EXTRA_PAYLOAD, "anime:${e.malId}"),
            )
            return views
        }

        /** "Today 18:30", "Tomorrow 01:00", "Wed 18:30". */
        private fun whenText(at: Long): String {
            val locale = texts?.locale?.takeIf { it.isNotEmpty() }?.let { Locale.forLanguageTag(it) } ?: Locale.getDefault()
            val time = SimpleDateFormat(if (DateFormat.is24HourFormat(context)) "HH:mm" else "h:mm a", locale).format(Date(at))
            val day = Calendar.getInstance().apply { timeInMillis = at }
            val today = Calendar.getInstance()
            val days = dayIndex(day) - dayIndex(today)
            val dayText = when (days) {
                0 -> texts?.today ?: "Today"
                1 -> texts?.tomorrow ?: "Tomorrow"
                else -> SimpleDateFormat("EEE d", locale).format(Date(at))
                    .replaceFirstChar { if (it.isLowerCase()) it.titlecase(locale) else it.toString() }
            }
            return "$dayText $time"
        }

        private fun dayIndex(c: Calendar) = c.get(Calendar.YEAR) * 400 + c.get(Calendar.DAY_OF_YEAR)
    }

    private companion object {
        const val MAX_ROWS = 40
    }
}
