package app.sakina.app

import android.content.Context
import java.time.DayOfWeek
import java.time.Instant
import java.time.ZoneId
import org.json.JSONObject

internal object PrayerReflection {
    private var entries: JSONObject? = null

    @Synchronized
    fun forPrayer(context: Context, prayer: P, at: Long): String? {
        val date = Instant.ofEpochMilli(at).atZone(ZoneId.systemDefault()).toLocalDate()
        if (prayer.name == "fajr" && date.dayOfWeek == DayOfWeek.FRIDAY) {
            return "من سنّة فجر الجمعة قراءة سورة السجدة كاملة في الركعة الأولى وسورة الإنسان كاملة في الثانية.\nالبخاري (891)"
        }
        val data = entries ?: runCatching {
            context.assets.open("prayer_reflections.json").bufferedReader().use { JSONObject(it.readText()) }
        }.getOrNull()?.also { entries = it } ?: return null
        val list = data.optJSONArray(prayer.name) ?: return null
        if (list.length() == 0) return null
        val civilDay = date.toEpochDay()
        return list.optString(Math.floorMod(civilDay, list.length().toLong()).toInt()).ifBlank { null }
    }
}
