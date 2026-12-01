package app.sakina.app

import android.content.Context
import com.batoulapps.adhan2.CalculationMethod
import com.batoulapps.adhan2.Coordinates
import com.batoulapps.adhan2.HighLatitudeRule
import com.batoulapps.adhan2.Madhab
import com.batoulapps.adhan2.PrayerAdjustments
import com.batoulapps.adhan2.PrayerTimes
import com.batoulapps.adhan2.Qibla
import com.batoulapps.adhan2.data.DateComponents
import org.json.JSONObject
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.roundToLong

/** The five prayers the watch tracks, with their Arabic names. */
enum class P(val ar: String) { fajr("الفجر"), dhuhr("الظهر"), asr("العصر"), maghrib("المغرب"), isha("العشاء") }

data class Slot(val p: P, val at: Long, val label: String)

/** A reminder the phone planned for the wrist: pre-adhan, iqama, adhkar, kahf, wird, sunrise… */
data class Item(val k: String, val at: Long, val title: String, val body: String, val big: String?, val payload: String) {
    /** The watch's own switch this reminder answers to. */
    val group: String get() = when (k) { "pre" -> "pre"; "iqama" -> "iqama"; "morning", "evening" -> "adhkar"; else -> "more" }
    /** The prayer it belongs to ("pre:maghrib" → maghrib), if any. */
    val prayer: P? get() = runCatching { P.valueOf(payload.substringAfter(':')) }.getOrNull()
}

/**
 * Everything the watch knows. Settings come from the phone (Data Layer); times are computed here,
 * on the watch, with the same parameters as the phone: Egyptian method tuned to AlMosaly
 * (Fajr 20°, Isha 17.5°, no extra minute on Dhuhr), so it keeps working away from the phone.
 */
object Store {
    private const val PREFS = "sakina_wear"
    private fun sp(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun state(ctx: Context): JSONObject = try { JSONObject(sp(ctx).getString("state", "{}")!!) } catch (_: Exception) { JSONObject() }
    fun hasPhoneState(ctx: Context) = state(ctx).has("lat")

    fun saveState(ctx: Context, json: String) {
        val s = try { JSONObject(json) } catch (_: Exception) { return }
        // a phone that hasn't planned its reminders yet in this run sends no list: keep the last one
        if (!s.has("items")) state(ctx).optJSONArray("items")?.let { s.put("items", it) }
        sp(ctx).edit().putString("state", s.toString()).apply()
        // the phone's marks for today join the watch's own
        if (s.optString("day") == today()) {
            val pr = s.optJSONObject("prayed") ?: return
            for (p in P.entries) if (pr.optBoolean(p.name)) mark(ctx, p, true, fromPhone = true)
        }
    }

    fun today(): String = LocalDate.now().toString()

    // ---- «صلّيت» marks, per day ----
    fun prayed(ctx: Context, p: P): Boolean = sp(ctx).getBoolean("prayed_${today()}_${p.name}", false)
    fun mark(ctx: Context, p: P, v: Boolean, fromPhone: Boolean = false) {
        sp(ctx).edit().putBoolean("prayed_${today()}_${p.name}", v).apply()
        if (!fromPhone && v) PhoneLink.sendPrayed(ctx, p)
    }
    fun prayedCount(ctx: Context) = P.entries.count { prayed(ctx, it) }

    // ---- tasbih ----
    fun tasbih(ctx: Context) = sp(ctx).getInt("tasbih", 0)
    fun tasbihTotal(ctx: Context) = sp(ctx).getInt("tasbih_total", 0)
    fun setTasbih(ctx: Context, n: Int, addTotal: Int) = sp(ctx).edit().putInt("tasbih", n).putInt("tasbih_total", tasbihTotal(ctx) + addTotal).apply()

    // ---- adhan alerts already shown (so the phone's message and the watch's own alarm never both buzz) ----
    fun alerted(ctx: Context, key: String): Boolean {
        val k = "alerted_$key"
        if (sp(ctx).getBoolean(k, false)) return true
        sp(ctx).edit().putBoolean(k, true).apply()
        return false
    }

    // ---- prayer times ----
    fun times(ctx: Context, day: LocalDate): List<Slot> {
        val s = state(ctx)
        val off = s.optJSONObject("offsets")
        return compute(
            day, s.optDouble("lat", 30.0444), s.optDouble("lng", 31.2357), s.optString("method", "egyptian"), s.optBoolean("hanafi"),
            if (s.has("fajrAngle") && !s.isNull("fajrAngle")) s.getDouble("fajrAngle") else null,
            if (s.has("ishaAngle") && !s.isNull("ishaAngle")) s.getDouble("ishaAngle") else null,
            s.optInt("ishaInterval", 0), s.optString("highLat", "auto"),
            P.entries.associate { it.name to (off?.optInt(it.name, 0) ?: 0) }, s.optInt("dst", 0),
        )
    }

    /** Pure: the same parameters as the phone's PrayerEngine (lib/data/prayer.dart). */
    fun compute(
        day: LocalDate, lat: Double, lng: Double, methodName: String = "egyptian", hanafi: Boolean = false,
        fajrAngle: Double? = null, ishaAngle: Double? = null, ishaInterval: Int = 0, highLat: String = "auto",
        offsets: Map<String, Int> = emptyMap(), dst: Int = 0,
    ): List<Slot> {
        val method = when (methodName) {
            "umm_al_qura" -> CalculationMethod.UMM_AL_QURA
            "muslim_world_league" -> CalculationMethod.MUSLIM_WORLD_LEAGUE
            "karachi" -> CalculationMethod.KARACHI
            "dubai" -> CalculationMethod.DUBAI
            "kuwait" -> CalculationMethod.KUWAIT
            "qatar" -> CalculationMethod.QATAR
            "singapore" -> CalculationMethod.SINGAPORE
            "turkey" -> CalculationMethod.TURKEY
            "north_america" -> CalculationMethod.NORTH_AMERICA
            "moon_sighting_committee" -> CalculationMethod.MOON_SIGHTING_COMMITTEE
            else -> CalculationMethod.EGYPTIAN
        }
        var p = method.parameters
        // matched to AlMosaly: Fajr 20°, Isha 17.5°, no extra minute on Dhuhr
        if (method == CalculationMethod.EGYPTIAN) p = p.copy(fajrAngle = 20.0, ishaAngle = 17.5, methodAdjustments = PrayerAdjustments())
        p = p.copy(madhab = if (hanafi) Madhab.HANAFI else Madhab.SHAFI)
        if (fajrAngle != null) p = p.copy(fajrAngle = fajrAngle)
        if (ishaAngle != null) p = p.copy(ishaAngle = ishaAngle, ishaInterval = 0)
        if (ishaInterval > 0) p = p.copy(ishaInterval = ishaInterval)
        p = p.copy(highLatitudeRule = when (highLat) {
            "seventh" -> HighLatitudeRule.SEVENTH_OF_THE_NIGHT
            "twilight" -> HighLatitudeRule.TWILIGHT_ANGLE
            "middle" -> HighLatitudeRule.MIDDLE_OF_THE_NIGHT
            else -> if (kotlin.math.abs(lat) > 48) HighLatitudeRule.SEVENTH_OF_THE_NIGHT else HighLatitudeRule.MIDDLE_OF_THE_NIGHT
        })
        val t = PrayerTimes(Coordinates(lat, lng), DateComponents(day.year, day.monthValue, day.dayOfMonth), p)
        fun at(p: P, ms: Long) = ms + (((offsets[p.name] ?: 0) + dst * 60) * 60_000L)
        val friday = day.dayOfWeek == java.time.DayOfWeek.FRIDAY
        return listOf(
            Slot(P.fajr, at(P.fajr, t.fajr.toEpochMilliseconds()), P.fajr.ar),
            Slot(P.dhuhr, at(P.dhuhr, t.dhuhr.toEpochMilliseconds()), if (friday) "الجمعة" else P.dhuhr.ar),
            Slot(P.asr, at(P.asr, t.asr.toEpochMilliseconds()), P.asr.ar),
            Slot(P.maghrib, at(P.maghrib, t.maghrib.toEpochMilliseconds()), P.maghrib.ar),
            Slot(P.isha, at(P.isha, t.isha.toEpochMilliseconds()), P.isha.ar),
        )
    }

    fun today(ctx: Context) = times(ctx, LocalDate.now())

    /** The next prayer from now (rolls to tomorrow's Fajr), and the one after it. */
    fun next(ctx: Context, now: Long = System.currentTimeMillis()): Pair<Slot, Slot> {
        val all = today(ctx) + times(ctx, LocalDate.now().plusDays(1))
        val i = all.indexOfFirst { it.at > now }.coerceAtLeast(0)
        return all[i] to all[(i + 1).coerceAtMost(all.size - 1)]
    }

    /** Whether this prayer rings an adhan on the phone (mode 2 or 3). */
    /** The phone's sky family (0 dawn, 1 day, 2 sunset, 3 night), or -1 to follow the time. */
    fun family(ctx: Context): Int = state(ctx).optInt("family", -1)

    /** The phone's mode for this prayer: 0 silent, 1 tone, 2 short adhan, 3 full adhan. */
    fun mode(ctx: Context, p: P): Int = state(ctx).optJSONObject("alerts")?.optInt(p.name, 3) ?: 3

    /** Whether the wrist alerts at this prayer: the phone alerts at all, and the watch didn't switch it off. */
    fun adhanOn(ctx: Context, p: P): Boolean = mode(ctx, p) >= 1 && on(ctx, "p_${p.name}")

    /** The phone's «mute the adhan until…» (0 = not muted). */
    fun mutedAt(ctx: Context, at: Long): Boolean = at < state(ctx).optLong("muteUntil", 0)

    fun items(ctx: Context): List<Item> {
        val a = state(ctx).optJSONArray("items") ?: return emptyList()
        return List(a.length()) { i -> a.getJSONObject(i).let { Item(it.optString("k"), it.optLong("t"), it.optString("title"), it.optString("body"), it.optString("big").ifEmpty { null }, it.optString("pl")) } }
            .sortedBy { it.at }
    }

    // ---- the watch's own alert settings (page «التنبيهات») ----
    /** Switches: s_screen (the adhan lights the screen), s_sound (a takbir from the watch), p_<prayer>, pre, iqama, adhkar, more. */
    fun on(ctx: Context, key: String): Boolean = sp(ctx).getBoolean("on_$key", key != "s_sound")
    fun set(ctx: Context, key: String, v: Boolean) = sp(ctx).edit().putBoolean("on_$key", v).apply()

    /** The adhan's pulse: 0 «نبضة التكبير», 1 calm, 2 strong. */
    fun pulse(ctx: Context): Int = sp(ctx).getInt("pulse", 0)
    fun setPulse(ctx: Context, v: Int) = sp(ctx).edit().putInt("pulse", v).apply()

    fun qibla(ctx: Context): Double {
        val s = state(ctx)
        return Qibla(Coordinates(s.optDouble("lat", 30.0444), s.optDouble("lng", 31.2357))).direction
    }

    fun distanceKm(ctx: Context): Long {
        val s = state(ctx)
        val r = 6371.0
        fun rad(d: Double) = d * Math.PI / 180
        val la1 = s.optDouble("lat", 30.0444); val lo1 = s.optDouble("lng", 31.2357)
        val dLat = rad(21.4225 - la1); val dLng = rad(39.8262 - lo1)
        val a = Math.pow(Math.sin(dLat / 2), 2.0) + Math.cos(rad(la1)) * Math.cos(rad(21.4225)) * Math.pow(Math.sin(dLng / 2), 2.0)
        return (2 * r * Math.asin(Math.sqrt(a))).roundToLong()
    }
}

private val zone: ZoneId get() = ZoneId.systemDefault()
private val hm = DateTimeFormatter.ofPattern("h:mm")
fun clock(ms: Long): String = hm.format(java.time.Instant.ofEpochMilli(ms).atZone(zone))
fun ampm(ms: Long): String = if (java.time.Instant.ofEpochMilli(ms).atZone(zone).hour < 12) "ص" else "م"

private val days = mapOf(1 to "الاثنين", 2 to "الثلاثاء", 3 to "الأربعاء", 4 to "الخميس", 5 to "الجمعة", 6 to "السبت", 7 to "الأحد")
private val months = listOf("يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر")
fun dateLabel(d: LocalDate = LocalDate.now()) = "${days[d.dayOfWeek.value]} ${d.dayOfMonth} ${months[d.monthValue - 1]}"

/** "بعد 47 دقيقة" / "بعد ساعة و10 دقايق". */
fun inLabel(ms: Long, now: Long = System.currentTimeMillis()): String {
    val m = ((ms - now) / 60_000).coerceAtLeast(0)
    return when {
        m < 1 -> "دلوقتي"
        m < 60 -> "بعد $m دقيقة"
        m % 60 == 0L -> "بعد ${m / 60} ساعة"
        else -> "بعد ${m / 60} س و${m % 60} د"
    }
}
