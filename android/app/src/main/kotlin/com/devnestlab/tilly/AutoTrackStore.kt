package com.devnestlab.tilly

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * The bank apps the user chose to watch, and payment notifications waiting
 * for the app to record them. Stays on the phone; nothing is sent anywhere.
 * The app takes the queue when it opens and then it is cleared.
 */
object AutoTrackStore {
    private const val PREFS = "tilly_autotrack"
    private const val PACKAGES = "packages"
    private const val QUEUE = "queue"
    private const val MAX_QUEUE = 300

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun watched(context: Context): Set<String> =
        prefs(context).getStringSet(PACKAGES, emptySet()) ?: emptySet()

    fun setWatched(context: Context, packages: Set<String>) {
        prefs(context).edit().putStringSet(PACKAGES, HashSet(packages)).apply()
        // Unwatched apps' waiting notifications are dropped too.
        synchronized(this) {
            val kept = JSONArray()
            val queue = queue(context)
            for (i in 0 until queue.length()) {
                val item = queue.getJSONObject(i)
                if (packages.contains(item.optString("package"))) kept.put(item)
            }
            prefs(context).edit().putString(QUEUE, kept.toString()).apply()
        }
    }

    private fun queue(context: Context): JSONArray =
        try {
            JSONArray(prefs(context).getString(QUEUE, "[]"))
        } catch (e: Exception) {
            JSONArray()
        }

    fun add(context: Context, item: JSONObject) = synchronized(this) {
        val queue = queue(context)
        // The same notification can be posted again when it is updated.
        for (i in 0 until queue.length()) {
            if (queue.getJSONObject(i).optString("key") == item.optString("key")) return
        }
        queue.put(item)
        while (queue.length() > MAX_QUEUE) queue.remove(0)
        prefs(context).edit().putString(QUEUE, queue.toString()).apply()
    }

    /** The apps with payments waiting, most recent last. */
    fun pendingApps(context: Context): List<String> = synchronized(this) {
        val queue = queue(context)
        (0 until queue.length()).map { queue.getJSONObject(it).optString("app") }
    }

    fun take(context: Context): List<Map<String, Any?>> = synchronized(this) {
        val queue = queue(context)
        prefs(context).edit().putString(QUEUE, "[]").apply()
        (0 until queue.length()).map { i ->
            val o = queue.getJSONObject(i)
            mapOf(
                "key" to o.optString("key"),
                "package" to o.optString("package"),
                "app" to o.optString("app"),
                "title" to o.optString("title"),
                "text" to o.optString("text"),
                "postedAt" to o.optLong("postedAt"),
                "category" to o.optString("category"),
                "channel" to o.optString("channel"),
            )
        }
    }
}
