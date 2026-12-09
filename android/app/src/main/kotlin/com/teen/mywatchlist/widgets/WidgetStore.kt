package com.teen.mywatchlist.widgets

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONObject

/** One episode of the snapshot the app writes (#501). */
data class WidgetEpisode(
    val malId: Int,
    val title: String,
    val cover: String?,
    val episode: Int,
    val at: Long,
)

/** The texts of the widgets, translated by the app. */
data class WidgetTexts(
    val upcoming: String,
    val empty: String,
    val today: String,
    val tomorrow: String,
    val episode: String,
    val pickAnime: String,
    val locale: String,
)

/** What the widgets show: written by the app (in the foreground and by its background job) in
 * Flutter's shared preferences, read here at every update. */
class WidgetSnapshot(
    val episodes: List<WidgetEpisode>,
    val inList: Set<Int>,
    val texts: WidgetTexts,
) {
    /** Episodes still to air, the earliest first. */
    fun upcoming(now: Long) = episodes.filter { it.at > now }.sortedBy { it.at }

    /** The last aired episode of [malId], or null. */
    fun lastAired(malId: Int, now: Long) =
        episodes.filter { it.malId == malId && it.at <= now }.maxOfOrNull { it.episode }

    /** The next airing time after [now], to update the widgets then. */
    fun nextChange(now: Long) = episodes.filter { it.at > now }.minOfOrNull { it.at }

    companion object {
        fun parse(json: String?): WidgetSnapshot? {
            if (json.isNullOrEmpty()) return null
            return try {
                val root = JSONObject(json)
                val list = root.optJSONArray("episodes")
                val episodes = ArrayList<WidgetEpisode>()
                if (list != null) {
                    for (i in 0 until list.length()) {
                        val e = list.optJSONObject(i) ?: continue
                        episodes.add(
                            WidgetEpisode(
                                malId = e.optInt("id"),
                                title = e.optString("title"),
                                cover = e.optString("cover").ifEmpty { null },
                                episode = e.optInt("episode"),
                                at = e.optLong("at"),
                            )
                        )
                    }
                }
                val ids = root.optJSONArray("inList")
                val inList = HashSet<Int>()
                if (ids != null) for (i in 0 until ids.length()) inList.add(ids.optInt(i))
                val t = root.optJSONObject("texts") ?: JSONObject()
                WidgetSnapshot(
                    episodes,
                    inList,
                    WidgetTexts(
                        upcoming = t.optString("upcoming", "Upcoming episodes"),
                        empty = t.optString("empty", "No upcoming episode"),
                        today = t.optString("today", "Today"),
                        tomorrow = t.optString("tomorrow", "Tomorrow"),
                        episode = t.optString("episode", "Ep %d"),
                        pickAnime = t.optString("pickAnime", ""),
                        locale = t.optString("locale", ""),
                    ),
                )
            } catch (e: Exception) {
                null
            }
        }
    }
}

/** A pinned anime widget: which anime, and the last episode the user saw from it. */
data class PinnedAnime(val malId: Int, val title: String, val cover: String?)

object WidgetStore {
    /** The app's shared preferences (shared_preferences' legacy file, keys prefixed "flutter."). */
    private fun flutter(context: Context): SharedPreferences =
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    private fun own(context: Context): SharedPreferences =
        context.getSharedPreferences("mwl_home_widgets", Context.MODE_PRIVATE)

    const val SNAPSHOT_KEY = "flutter.home_widgets_snapshot_v1"

    /** Tells the app's background job whether widgets are on the home screen. */
    fun setActive(context: Context, active: Boolean) {
        flutter(context).edit().putBoolean("flutter.home_widgets_active_v1", active).apply()
    }

    fun snapshot(context: Context) = WidgetSnapshot.parse(flutter(context).getString(SNAPSHOT_KEY, null))

    fun pin(context: Context, widgetId: Int, anime: PinnedAnime, seen: Int?) {
        own(context).edit()
            .putInt("anime_$widgetId", anime.malId)
            .putString("title_$widgetId", anime.title)
            .putString("cover_$widgetId", anime.cover)
            .putInt("seen_$widgetId", seen ?: 0)
            .apply()
    }

    fun anime(context: Context, widgetId: Int): PinnedAnime? {
        val p = own(context)
        val id = p.getInt("anime_$widgetId", 0)
        if (id <= 0) return null
        return PinnedAnime(id, p.getString("title_$widgetId", "") ?: "", p.getString("cover_$widgetId", null))
    }

    fun seen(context: Context, widgetId: Int) = own(context).getInt("seen_$widgetId", 0)

    fun setSeen(context: Context, widgetId: Int, episode: Int) {
        own(context).edit().putInt("seen_$widgetId", episode).apply()
    }

    fun forget(context: Context, widgetId: Int) {
        own(context).edit()
            .remove("anime_$widgetId").remove("title_$widgetId")
            .remove("cover_$widgetId").remove("seen_$widgetId")
            .apply()
    }
}
