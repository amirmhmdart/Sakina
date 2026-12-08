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
import java.time.Instant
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
    val group: String get() = when (k) { "pre" -> "pre"; "iqama", "ask" -> "iqama"; "end" -> "end"; "morning", "evening" -> "adhkar"; "tasbih" -> "tasbih"; "sunrise" -> "sunrise"; "kahf", "fridayHour" -> k; else -> "more" }
    /** The prayer it belongs to ("pre:maghrib" → maghrib), if any. */
    val day: String get() = Instant.ofEpochMilli(at).atZone(ZoneId.systemDefault()).toLocalDate().toString()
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
    /** The phone app sent its settings (location, method, alerts): the watch follows them. */
    fun hasPhoneState(ctx: Context) = state(ctx).has("lat")

    /**
     * The phone app is still planning for the wrist (it synced in the last two days). If it was removed,
     * the watch keeps its last place and settings and plans the day's reminders itself.
     */
    fun phoneLive(ctx: Context) = hasPhoneState(ctx) && System.currentTimeMillis() - sp(ctx).getLong("state_at", 0) < 48 * 3_600_000L

    fun lastSync(ctx: Context) = sp(ctx).getLong("state_at", 0L)
    fun usesPhonePlace(ctx: Context) = hasPhoneState(ctx) && (!hasOwnPlace(ctx) || !sp(ctx).getBoolean("own_place_selected", false))
    fun preferPhonePlace(ctx: Context) = sp(ctx).edit().putBoolean("own_place_selected", false).apply()

    fun dhikrProgress(ctx: Context, chapter: Int): Pair<Int, Int> {
        val key = "dhikr_${chapter}_"
        val prefs = sp(ctx)
        if (prefs.getString(key + "day", null) != today()) return 0 to 0
        return prefs.getInt(key + "index", 0) to prefs.getInt(key + "count", 0)
    }

    fun saveDhikrProgress(ctx: Context, chapter: Int, index: Int, count: Int) {
        val key = "dhikr_${chapter}_"
        sp(ctx).edit().putString(key + "day", today()).putInt(key + "index", index).putInt(key + "count", count).apply()
    }

    // ---- the watch on its own (no Sakina on the phone, or an iPhone): its own place and method ----
    fun hasOwnPlace(ctx: Context) = sp(ctx).contains("own_lat")
    /** Somewhere to compute for: the phone's place, or the one set on the watch. */
    fun hasPlace(ctx: Context) = hasPhoneState(ctx) || hasOwnPlace(ctx)
    fun setOwnPlace(ctx: Context, lat: Double, lng: Double, city: String, method: String = methodFor(lat, lng)) =
        sp(ctx).edit().putFloat("own_lat", lat.toFloat()).putFloat("own_lng", lng.toFloat()).putString("own_city", city).putString("own_method", method).putBoolean("own_place_selected", true).apply()
    fun setOwnMethod(ctx: Context, method: String) = sp(ctx).edit().putString("own_method", method).apply()
    fun setOwnHanafi(ctx: Context, v: Boolean) = sp(ctx).edit().putBoolean("own_hanafi", v).apply()
    fun ownHanafi(ctx: Context) = sp(ctx).getBoolean("own_hanafi", false)

    /** The settings times are computed from: the phone's when it sent them, else the watch's own. */
    private fun params(ctx: Context): JSONObject {
        val s = state(ctx)
        if (usesPhonePlace(ctx)) return s
        val p = sp(ctx)
        return JSONObject().apply {
            put("lat", p.getFloat("own_lat", 30.0444f).toDouble()); put("lng", p.getFloat("own_lng", 31.2357f).toDouble())
            put("city", p.getString("own_city", "القاهرة")); put("method", p.getString("own_method", "egyptian")); put("hanafi", p.getBoolean("own_hanafi", false))
        }
    }

    fun city(ctx: Context): String = params(ctx).optString("city", "")
    fun method(ctx: Context): String = params(ctx).optString("method", "egyptian")
    private fun lat(ctx: Context) = params(ctx).optDouble("lat", 30.0444)
    private fun lng(ctx: Context) = params(ctx).optDouble("lng", 31.2357)

    fun saveState(ctx: Context, json: String) {
        val s = try { JSONObject(json) } catch (_: Exception) { return }
        // a phone that hasn't planned its reminders yet in this run sends no list: keep the last one
        if (!s.has("items")) state(ctx).optJSONArray("items")?.let { s.put("items", it) }
        sp(ctx).edit().putString("state", s.toString()).putLong("state_at", System.currentTimeMillis()).apply()
        // the adhan's pulse chosen on the phone: the newer choice wins (the watch can pick its own too)
        val at = s.optLong("pulseAt", 0)
        if (at > sp(ctx).getLong("pulse_at", 0)) sp(ctx).edit().putInt("pulse", s.optInt("pulse", 0)).putLong("pulse_at", at).apply()
        // the phone's marks for today join the watch's own
        if (s.optString("day") == today()) {
            val pr = s.optJSONObject("prayed")
            for (p in P.entries) if (pr?.optBoolean(p.name) == true) mark(ctx, p, true, fromPhone = true)
        }
        val remotePosition = QuranPosition.parse(s.optString("quranPosition"))
        if (remotePosition != null && remotePosition.at > (quranPosition(ctx)?.at ?: 0)) {
            sp(ctx).edit().putString("quran_position", remotePosition.toString()).apply()
        }
    }

    fun today(): String = LocalDate.now().toString()

    // ---- «صلّيت» marks, per day ----
    fun prayed(ctx: Context, p: P): Boolean = sp(ctx).getBoolean("prayed_${today()}_${p.name}", false)
    fun mark(ctx: Context, p: P, v: Boolean, fromPhone: Boolean = false) {
        sp(ctx).edit().putBoolean("prayed_${today()}_${p.name}", v).apply()
        if (!fromPhone && v) PhoneLink.sendProgress(ctx, "prayed", p.name)
    }
    fun prayedCount(ctx: Context) = P.entries.count { prayed(ctx, it) }

    fun finishDhikr(ctx: Context, kind: String) {
        sp(ctx).edit().putString("done_$kind", today()).apply()
        PhoneLink.sendProgress(ctx, "read_$kind", kind)
        PhoneLink.refresh(ctx)
    }

    fun dhikrDone(ctx: Context, kind: String): Boolean {
        val s = state(ctx)
        return sp(ctx).getString("done_$kind", "") == today() ||
            (s.optString("day") == today() && s.optJSONObject("adhkarRead")?.optBoolean(kind) == true)
    }

    internal fun quranPosition(ctx: Context): QuranPosition? =
        QuranPosition.parse(sp(ctx).getString("quran_position", "").orEmpty())

    internal fun saveQuranPosition(ctx: Context, position: QuranPosition) {
        sp(ctx).edit().putString("quran_position", position.toString()).apply()
        PhoneLink.sendProgress(ctx, "quran_position", position.toString())
    }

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
        val s = params(ctx)
        val off = s.optJSONObject("offsets")
        return compute(
            day, s.optDouble("lat", 30.0444), s.optDouble("lng", 31.2357), s.optString("method", "egyptian"), s.optBoolean("hanafi"),
            if (s.has("fajrAngle") && !s.isNull("fajrAngle")) s.getDouble("fajrAngle") else null,
            if (s.has("ishaAngle") && !s.isNull("ishaAngle")) s.getDouble("ishaAngle") else null,
            s.optInt("ishaInterval", 0), s.optString("highLat", "auto"),
            P.entries.associate { it.name to (off?.optInt(it.name, 0) ?: 0) }, s.optInt("dst", 0),
        )
    }

    /** Sunrise on [day] (with the phone's sunrise offset): the end of Fajr, and the first «وقت نهي». */
    fun sunrise(ctx: Context, day: LocalDate = LocalDate.now()): Long {
        val s = params(ctx)
        val t = prayerTimes(day, s.optDouble("lat", 30.0444), s.optDouble("lng", 31.2357), s.optString("method", "egyptian"), s.optBoolean("hanafi"))
        val off = s.optJSONObject("offsets")?.optInt("sunrise", 0) ?: 0
        return t.sunrise.toEpochMilliseconds() + ((off + s.optInt("dst", 0) * 60) * 60_000L)
    }

    private fun prayerTimes(
        day: LocalDate, lat: Double, lng: Double, methodName: String, hanafi: Boolean,
        fajrAngle: Double? = null, ishaAngle: Double? = null, ishaInterval: Int = 0, highLat: String = "auto",
    ): PrayerTimes {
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
            "tehran" -> CalculationMethod.OTHER
            else -> CalculationMethod.EGYPTIAN
        }
        var p = method.parameters
        if (methodName == "tehran") p = p.copy(fajrAngle = 17.7, ishaAngle = 14.0)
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
        return PrayerTimes(Coordinates(lat, lng), DateComponents(day.year, day.monthValue, day.dayOfMonth), p)
    }

    /** Pure: the same parameters as the phone's PrayerEngine (lib/data/prayer.dart). */
    fun compute(
        day: LocalDate, lat: Double, lng: Double, methodName: String = "egyptian", hanafi: Boolean = false,
        fajrAngle: Double? = null, ishaAngle: Double? = null, ishaInterval: Int = 0, highLat: String = "auto",
        offsets: Map<String, Int> = emptyMap(), dst: Int = 0,
    ): List<Slot> {
        val t = prayerTimes(day, lat, lng, methodName, hanafi, fajrAngle, ishaAngle, ishaInterval, highLat)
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

    /**
     * The day's reminders: the phone's plan (pre-adhan, iqama, «صلّيت؟», adhkar, kahf…), plus what the
     * watch plans itself: the sunrise bell, and, with no phone app, a «صلّيت؟» half an hour after each adhan.
     */
    fun items(ctx: Context): List<Item> {
        val a = state(ctx).optJSONArray("items")
        val phone = if (a == null || !phoneLive(ctx) || !usesPhonePlace(ctx)) emptyList() else List(a.length()) { i -> a.getJSONObject(i).let { Item(it.optString("k"), it.optLong("t"), it.optString("title"), it.optString("body"), it.optString("big").ifEmpty { null }, it.optString("pl")) } }
        val own = mutableListOf<Item>()
        val localTimes = !phoneLive(ctx) || !usesPhonePlace(ctx)
        if (hasPlace(ctx)) for (day in listOf(LocalDate.now(), LocalDate.now().plusDays(1))) {
            val sun = sunrise(ctx, day)
            own += Item("sunrise", sun, "الشروق دلوقتي", "انتهى وقت صلاة الفجر", null, "prayer:sunrise")
            if (on(ctx, "tasbih")) for (s in times(ctx, day)) {
                own += Item("tasbih", s.at + 15 * 60_000L, "التسبيح بعد ${s.label}", "افتح العدّاد على الساعة", null, "tasbih")
            }
            if (localTimes && on(ctx, "end")) {
                val t = times(ctx, day).associate { it.p to it.at }
                val maghrib = t.getValue(P.maghrib)
                val nextFajr = times(ctx, day.plusDays(1)).first { it.p == P.fajr }.at
                val ends = mapOf(P.fajr to sun, P.dhuhr to t.getValue(P.asr), P.asr to maghrib,
                    P.maghrib to t.getValue(P.isha), P.isha to (maghrib + (nextFajr - maghrib) / 2))
                for ((prayer, end) in ends) if (end - 15 * 60_000L > t.getValue(prayer)) {
                    own += Item("end", end - 15 * 60_000L, "باقي ربع ساعة على خروج وقت ${prayer.ar}",
                        "لو لسه ما صلّيتش، الحق صلّيها", null, "prayer:${prayer.name}")
                }
            }
            if (localTimes) {
                // the phone planner's times (lib/services/planner.dart): morning 25 min after fajr, evening 30 after asr
                val t = times(ctx, day)
                own += Item("morning", t[0].at + 25 * 60_000L, "أذكار الصباح", "ابدأ يومك بذكر الله", null, "adhkar:morning")
                own += Item("evening", t[2].at + 30 * 60_000L, "أذكار المساء", "قبل المغرب، دقايق مع ذكر الله", null, "adhkar:evening")
                if (day.dayOfWeek == java.time.DayOfWeek.FRIDAY) {
                    own += Item("kahf", t.first { it.p == P.dhuhr }.at - 2 * 3_600_000L,
                        "سورة الكهف", "اقرأ سورة الكهف", null, "quran:18")
                    own += Item("fridayHour", t.first { it.p == P.maghrib }.at - 50 * 60_000L,
                        "آخر ساعة من الجمعة", "افتح الأدعية على الساعة", null, "dua")
                }
                for (s in t) own += Item("ask", s.at + 30 * 60_000L, "صلّيت ${s.label}؟", "علّم عليها من هنا", null, "prayer:${s.p.name}")
            }
        }
        // the watch rings the sunrise itself (with or without the phone), so the phone's copy is left out
        return (phone.filter { it.k != "sunrise" } + own).sortedBy { it.at }
    }

    // ---- أوقات النهي (the phone's Nahy, lib/data/prayer.dart) ----
    /** The three windows today: name, from, to. */
    fun nahyWindows(ctx: Context, day: LocalDate = LocalDate.now()): List<Triple<String, Long, Long>> {
        val t = times(ctx, day)
        val sun = sunrise(ctx, day)
        val dhuhr = t.first { it.p == P.dhuhr }.at
        val maghrib = t.first { it.p == P.maghrib }.at
        return listOf(
            Triple("بعد الشروق", sun, sun + Nahy.AFTER_SUNRISE * 60_000L),
            Triple("قبل الظهر", dhuhr - Nahy.BEFORE_DHUHR * 60_000L, dhuhr),
            Triple("قبل المغرب", maghrib - Nahy.BEFORE_MAGHRIB * 60_000L, maghrib),
        )
    }

    /** The window [now] is in (its end), or null; off when the phone switched the chip off. */
    fun nahyNow(ctx: Context, now: Long = System.currentTimeMillis()): Long? {
        if (!hasPlace(ctx) || !state(ctx).optBoolean("nahy", true)) return null
        return nahyWindows(ctx).firstOrNull { now >= it.second && now < it.third }?.third
    }

    // ---- tasbih phrases: the after-prayer hundred, the phone's six, and the owner's own («ذكر من عندك») ----
    fun tasbihPhrases(ctx: Context): List<Pair<String, Int>> {
        val mine = state(ctx).optJSONArray("tasbihMine")
        val own = if (mine == null) emptyList() else List(mine.length()) { i -> mine.optJSONObject(i)?.let { it.optString("t") to it.optInt("n", 33) } }
            .filterNotNull().filter { it.first.isNotBlank() }
        return TASBIH_FIXED.map { it to 33 } + own
    }
    /** -1 = the after-prayer 33/33/34; otherwise an index into [tasbihPhrases]. */
    fun tasbihPick(ctx: Context) = sp(ctx).getInt("tasbih_pick", -1)
    fun setTasbihPick(ctx: Context, i: Int) = sp(ctx).edit().putInt("tasbih_pick", i).putInt("tasbih", 0).apply()

    /** Old «صلّيت» and «already rang» keys (one set a day) go after a week, so the store stays small. */
    fun prune(ctx: Context) {
        val p = sp(ctx)
        val today = today()
        if (p.getString("pruned", "") == today) return
        val week = LocalDate.now().minusDays(7).toString()
        val twoDays = System.currentTimeMillis() - 2 * 86_400_000L
        val e = p.edit()
        for (k in p.all.keys) {
            val day = Regex("""\d{4}-\d{2}-\d{2}""").find(k)?.value
            if ((k.startsWith("prayed_") || k.startsWith("alerted_")) && day != null && day < week) e.remove(k)
            else if (k.startsWith("alerted_") && day == null && (k.substringAfterLast('_').toLongOrNull() ?: Long.MAX_VALUE) < twoDays) e.remove(k)
        }
        e.putString("pruned", today).apply()
    }

    // ---- the watch's own alert settings (page «التنبيهات») ----
    /** Switches: s_screen (the adhan lights the screen), s_sound (a takbir from the watch), p_<prayer>, pre, iqama, adhkar, more. */
    fun sunriseManagedByPhone(ctx: Context) = state(ctx).optBoolean("sunriseManagedByPhone", false)

    fun on(ctx: Context, key: String): Boolean = when {
        key == "sunrise" && sunriseManagedByPhone(ctx) -> state(ctx).optBoolean("sunriseAlert", false)
        sp(ctx).contains("on_$key") -> sp(ctx).getBoolean("on_$key", true)
        // Phone-planned reminders already reflect the phone preferences. Standalone extras are opt-in.
        key == "sunrise" -> state(ctx).optBoolean("sunriseAlert", false)
        key == "tasbih" || key == "prayerTimer" -> false
        key == "end" -> state(ctx).optBoolean("endReminder", false)
        key == "kahf" -> state(ctx).optBoolean("kahfReminder", false)
        key in listOf("adhkar", "iqama", "pre", "more") -> hasPhoneState(ctx)
        key == "fridayHour" -> state(ctx).optBoolean("fridayHour", false)
        else -> true
    }

    fun favouriteDuas(ctx: Context): Set<String> = sp(ctx).getStringSet("favourite_duas", emptySet()).orEmpty()

    fun toggleFavouriteDua(ctx: Context, dua: Dhikr): Boolean {
        val favourites = favouriteDuas(ctx).toMutableSet()
        val added = if (favourites.remove(dua.key)) false else favourites.add(dua.key)
        sp(ctx).edit().putStringSet("favourite_duas", favourites).apply()
        return added
    }

    /** The watch's own adhan sound: -1 follows the phone (full adhan → full, short → the takbir), 0 none, 1 takbir, 2 the whole adhan. */
    fun soundPick(ctx: Context) = sp(ctx).getInt("sound", -1)
    fun setSoundPick(ctx: Context, v: Int) = sp(ctx).edit().putInt("sound", v).apply()
    /** What rings for [p]: 0 nothing, 1 the takbir, 2 the whole adhan. */
    fun sound(ctx: Context, p: P): Int = soundPick(ctx).takeIf { it >= 0 } ?: when (mode(ctx, p)) { 3 -> 2; 2 -> 1; else -> 0 }
    fun set(ctx: Context, key: String, v: Boolean) = sp(ctx).edit().putBoolean("on_$key", v).apply()

    /** The adhan's pulse: 0 «نبضة التكبير», 1 calm, 2 strong. */
    fun pulse(ctx: Context): Int = sp(ctx).getInt("pulse", 0)
    fun setPulse(ctx: Context, v: Int) = sp(ctx).edit().putInt("pulse", v).putLong("pulse_at", System.currentTimeMillis()).apply()

    fun qibla(ctx: Context): Double = Qibla(Coordinates(lat(ctx), lng(ctx))).direction

    /** The compass's north is magnetic: this turns it to true north here (the phone does the same). */
    fun declination(ctx: Context): Float =
        android.hardware.GeomagneticField(lat(ctx).toFloat(), lng(ctx).toFloat(), 0f, System.currentTimeMillis()).declination

    fun distanceKm(ctx: Context): Long {
        val r = 6371.0
        fun rad(d: Double) = d * Math.PI / 180
        val la1 = lat(ctx); val lo1 = lng(ctx)
        val dLat = rad(21.4225 - la1); val dLng = rad(39.8262 - lo1)
        val a = Math.pow(Math.sin(dLat / 2), 2.0) + Math.cos(rad(la1)) * Math.cos(rad(21.4225)) * Math.pow(Math.sin(dLng / 2), 2.0)
        return (2 * r * Math.asin(Math.sqrt(a))).roundToLong()
    }
}

/** The phone's Nahy windows, in minutes. */
object Nahy { const val AFTER_SUNRISE = 15; const val BEFORE_DHUHR = 10; const val BEFORE_MAGHRIB = 15 }

/** The phone tasbih's six (lib/screens/hisn.dart). */
val TASBIH_FIXED = listOf("سُبْحَانَ اللهِ", "الْحَمْدُ لِلَّهِ", "اللهُ أَكْبَرُ", "لَا إِلَهَ إِلَّا اللهُ", "أَسْتَغْفِرُ اللهَ", "اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ")

/** Methods the watch offers on its own (the phone's names). */
val METHODS = listOf(
    "egyptian" to "الهيئة المصرية", "umm_al_qura" to "أم القرى", "muslim_world_league" to "رابطة العالم الإسلامي",
    "dubai" to "دبي", "kuwait" to "الكويت", "qatar" to "قطر", "karachi" to "كراتشي", "turkey" to "تركيا",
    "singapore" to "سنغافورة", "north_america" to "أمريكا الشمالية",
)

/** The method most of the area's mosques follow (the phone's methodFor, lib/data/settings.dart). */
fun methodFor(lat: Double, lng: Double): String {
    fun box(a: Double, b: Double, c: Double, d: Double) = lat in a..b && lng in c..d
    return when {
        box(22.0, 31.7, 24.7, 36.9) -> "egyptian"
        box(16.0, 32.2, 34.5, 55.7) -> "umm_al_qura"
        box(22.6, 26.1, 51.5, 56.4) -> "dubai"
        box(28.5, 30.1, 46.5, 48.5) -> "kuwait"
        box(24.4, 26.2, 50.7, 51.7) -> "qatar"
        box(35.8, 42.2, 25.6, 44.8) -> "turkey"
        box(24.0, 40.0, 44.0, 63.5) -> "tehran"
        box(23.5, 37.1, 60.8, 77.9) -> "karachi"
        box(-11.0, 7.5, 95.0, 141.0) -> "singapore"
        box(14.0, 72.0, -170.0, -50.0) -> "north_america"
        else -> "muslim_world_league"
    }
}

data class City(val name: String, val lat: Double, val lng: Double, val method: String = "egyptian")

/** The phone's city list (lib/data/settings.dart). */
val CITIES = listOf(
    City("القاهرة", 30.0444, 31.2357), City("الجيزة", 30.0131, 31.2089), City("الإسكندرية", 31.2001, 29.9187),
    City("المنصورة", 31.0409, 31.3785), City("طنطا", 30.7865, 31.0004), City("الزقازيق", 30.5877, 31.5020),
    City("بورسعيد", 31.2653, 32.3019), City("السويس", 29.9668, 32.5498), City("الإسماعيلية", 30.5965, 32.2715),
    City("الفيوم", 29.3084, 30.8428), City("بني سويف", 29.0661, 31.0994), City("المنيا", 28.1099, 30.7503),
    City("أسيوط", 27.1809, 31.1837), City("سوهاج", 26.5591, 31.6957), City("قنا", 26.1551, 32.7160),
    City("الأقصر", 25.6872, 32.6396), City("أسوان", 24.0889, 32.8998), City("الغردقة", 27.2579, 33.8116),
    City("شرم الشيخ", 27.9158, 34.3300),
    City("مكة المكرمة", 21.4225, 39.8262, "umm_al_qura"), City("المدينة المنورة", 24.4672, 39.6111, "umm_al_qura"),
    City("الرياض", 24.7136, 46.6753, "umm_al_qura"), City("جدة", 21.4858, 39.1925, "umm_al_qura"),
    City("دبي", 25.2048, 55.2708, "dubai"), City("أبوظبي", 24.4539, 54.3773, "dubai"), City("الكويت", 29.3759, 47.9774, "kuwait"),
    City("الدوحة", 25.2854, 51.5310, "qatar"), City("عمّان", 31.9454, 35.9284, "muslim_world_league"),
    City("القدس", 31.7683, 35.2137, "muslim_world_league"), City("بيروت", 33.8938, 35.5018, "muslim_world_league"),
    City("بغداد", 33.3152, 44.3661, "muslim_world_league"), City("الخرطوم", 15.5007, 32.5599, "egyptian"),
    City("طرابلس", 32.8872, 13.1913, "egyptian"), City("تونس", 36.8065, 10.1815, "muslim_world_league"),
    City("الجزائر", 36.7538, 3.0588, "muslim_world_league"), City("الدار البيضاء", 33.5731, -7.5898, "muslim_world_league"),
    City("إسطنبول", 41.0082, 28.9784, "turkey"), City("لندن", 51.5072, -0.1276, "muslim_world_league"),
    City("باريس", 48.8566, 2.3522, "muslim_world_league"), City("نيويورك", 40.7128, -74.0060, "north_america"),
)

/** The nearest city on the list, for a name under a located place. */
fun nearestCity(lat: Double, lng: Double): City = CITIES.minBy { (it.lat - lat) * (it.lat - lat) + (it.lng - lng) * (it.lng - lng) }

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
