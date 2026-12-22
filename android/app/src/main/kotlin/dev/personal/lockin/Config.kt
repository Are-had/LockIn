package dev.personal.lockin

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

const val KEY = "config"
fun Context.preferences() = getSharedPreferences("lockin", Context.MODE_PRIVATE)

private fun JSONArray?.strings(): Set<String> =
    (0 until (this?.length() ?: 0)).map { this!!.getString(it) }.toSet()

private fun JSONObject.selection(): Selection {
    val full = optBoolean("full")
    return Selection(full, optJSONArray(if (full) "allowed" else "blocked").strings())
}

fun readRules(raw: String): Rules {
    val data = JSONObject(raw)
    val entries = data.optJSONArray("schedules") ?: JSONArray()
    val schedules = (0 until entries.length()).mapNotNull { i ->
        val s = entries.getJSONObject(i)
        if (!s.optBoolean("enabled")) return@mapNotNull null
        Schedule(s.selection(), s.optJSONArray("days").strings().map { it.toInt() }.toSet(),
            s.getInt("start"), s.getInt("end"), s.optString("message"))
    }
    return Rules(data.selection(), data.optLong("until"), schedules,
        data.optString("message", "Remember why you started."), data.optString("theme", "system"))
}
