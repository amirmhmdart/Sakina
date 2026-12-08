package app.sakina.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.graphics.Shader
import android.os.Bundle
import android.text.Layout
import android.widget.RemoteViews
import app.sakina.app.HomeArt.CANDLE
import app.sakina.app.HomeArt.LILAC
import app.sakina.app.HomeArt.LILAC_SOFT
import app.sakina.app.HomeArt.PEARL
import app.sakina.app.HomeArt.SEP
import app.sakina.app.HomeArt.T2
import app.sakina.app.HomeArt.T3
import app.sakina.app.HomeArt.a
import org.json.JSONObject
import kotlin.math.max
import kotlin.math.min

/**
 * Sakina's ten home-screen widgets. Each one is a picture drawn by [HomeArt] from the data the app
 * hands over (ten days ahead), redrawn every minute while the screen is on, and on every tap.
 */
object HomeWidgets {
    const val PREFS = "sakina_widget"
    const val ACTION_TICK = "app.sakina.app.WIDGET_TICK"
    const val ACTION_TAP = "app.sakina.app.WIDGET_TAP"

    enum class Kind(val cls: Class<out AppWidgetProvider>, val layout: Int) {
        NEXT(SakinaWidget::class.java, R.layout.widget_image),
        HIJRI(HijriWidget::class.java, R.layout.widget_image),
        LINE(LineWidget::class.java, R.layout.widget_image),
        FIVE(FiveWidget::class.java, R.layout.widget_image),
        SUN(SunPathWidget::class.java, R.layout.widget_image),
        TODAY(TodayWidget::class.java, R.layout.widget_image),
        DHIKR(DhikrWidget::class.java, R.layout.widget_dhikr),
        TASBIH(TasbihWidget::class.java, R.layout.widget_image),
        WIRD(WirdWidget::class.java, R.layout.widget_image),
        PRAYED(PrayedWidget::class.java, R.layout.widget_prayed),
        AYAH(AyahWidget::class.java, R.layout.widget_image),
    }

    /** The app's data (JSON from lib/services/home_widgets.dart). */
    fun save(ctx: Context, json: String) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString("data2", json).apply()
        refreshAll(ctx)
        PrayerFloat.refresh(ctx)
    }

    private fun data(ctx: Context): HomeArt.Data? {
        val raw = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("data2", null) ?: return null
        return try { HomeArt.Data(JSONObject(raw)).takeIf { it.ok } } catch (_: Exception) { null }
    }

    fun refreshAll(ctx: Context) {
        val m = AppWidgetManager.getInstance(ctx)
        var any = false
        for (k in Kind.values()) {
            val ids = m.getAppWidgetIds(ComponentName(ctx, k.cls))
            if (ids.isNotEmpty()) { any = true; update(ctx, m, k, ids) }
        }
        if (any) scheduleTick(ctx)
    }

    fun update(ctx: Context, m: AppWidgetManager, k: Kind, ids: IntArray) {
        val d = data(ctx)
        val now = System.currentTimeMillis()
        for (id in ids) {
            try {
                val opts = m.getAppWidgetOptions(id)
                val v = RemoteViews(ctx.packageName, k.layout)
                v.setImageViewBitmap(R.id.w_img, render(ctx, k, opts, d, now))
                wire(ctx, k, v, d, now)
                m.updateAppWidget(id, v)
            } catch (_: Exception) {}
        }
    }

    /** Size in dp: portrait width is the minimum, portrait height the maximum. */
    private fun sizeDp(k: Kind, o: Bundle?): Pair<Float, Float> {
        val (dw, dh) = when (k) {
            Kind.NEXT, Kind.HIJRI, Kind.TASBIH -> 180f to 180f
            Kind.LINE, Kind.FIVE, Kind.PRAYED -> 340f to 90f
            Kind.SUN, Kind.DHIKR, Kind.WIRD, Kind.AYAH -> 340f to 180f
            Kind.TODAY -> 340f to 380f
        }
        val w = o?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)?.takeIf { it > 0 }?.toFloat() ?: dw
        val h = o?.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)?.takeIf { it > 0 }?.toFloat() ?: dh
        return w to h
    }

    fun render(ctx: Context, k: Kind, opts: Bundle?, d: HomeArt.Data?, now: Long, density: Float = ctx.resources.displayMetrics.density): Bitmap {
        val (w, h) = sizeDp(k, opts)
        // stay well under the RemoteViews bitmap budget on big tablets
        val scale = min(density, 1_600_000f.let { budget -> kotlin.math.sqrt(budget / (w * h)) })
        val bmp = Bitmap.createBitmap(max(1, (w * scale).toInt()), max(1, (h * scale).toInt()), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.scale(scale, scale)
        val st = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        HomeArt.frost = HomeArt.frosted(ctx, d, now)
        when (k) {
            Kind.NEXT -> Draw.next(ctx, c, w, h, d, now)
            Kind.HIJRI -> Draw.hijri(ctx, c, w, h, d, now)
            Kind.LINE -> Draw.line(ctx, c, w, h, d, now)
            Kind.FIVE -> Draw.five(ctx, c, w, h, d, now)
            Kind.SUN -> Draw.sun(ctx, c, w, h, d, now)
            Kind.TODAY -> Draw.today(ctx, c, w, h, d, now)
            Kind.DHIKR -> Draw.dhikr(ctx, c, w, h, d, now, st)
            Kind.TASBIH -> Draw.tasbih(ctx, c, w, h, d, st)
            Kind.WIRD -> Draw.wird(ctx, c, w, h, d)
            Kind.PRAYED -> Draw.prayed(ctx, c, w, h, d, now, prayedMap(ctx, d, now))
            Kind.AYAH -> Draw.ayah(ctx, c, w, h, d, now)
        }
        return bmp
    }

    // ---- taps ----
    private fun open(ctx: Context, route: String, code: Int): PendingIntent =
        PendingIntent.getActivity(ctx, code, Intent(ctx, MainActivity::class.java).putExtra(Adhan.EXTRA_ROUTE, route).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private fun tap(ctx: Context, k: Kind, what: String, code: Int): PendingIntent =
        PendingIntent.getBroadcast(ctx, code, Intent(ctx, k.cls).setAction(ACTION_TAP).putExtra("what", what), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private fun wire(ctx: Context, k: Kind, v: RemoteViews, d: HomeArt.Data?, now: Long) {
        when (k) {
            Kind.TASBIH -> v.setOnClickPendingIntent(R.id.w_root, tap(ctx, k, "count", 7101))
            Kind.DHIKR -> {
                v.setOnClickPendingIntent(R.id.w_root, tap(ctx, k, "count", 7201))
                v.setOnClickPendingIntent(R.id.w_open, open(ctx, "adhkar:" + Draw.dhikrChapter(d, now), 7202))
            }
            Kind.PRAYED -> {
                v.setOnClickPendingIntent(R.id.w_root, open(ctx, "", 7300))
                // the zones run left to right; the prayers right to left
                val zones = intArrayOf(R.id.w_z0, R.id.w_z1, R.id.w_z2, R.id.w_z3, R.id.w_z4)
                val keys = listOf("isha", "maghrib", "asr", "dhuhr", "fajr")
                for (i in 0 until 5) v.setOnClickPendingIntent(zones[i], tap(ctx, k, keys[i], 7310 + i))
            }
            Kind.AYAH -> {
                val y = Draw.ayahOf(d, now)
                v.setOnClickPendingIntent(R.id.w_root, open(ctx, if (y != null) "read:${y.optInt("s")}:${y.optInt("a")}" else "", 7500))
            }
            Kind.WIRD -> {
                val r = d?.o?.optJSONObject("read")
                v.setOnClickPendingIntent(R.id.w_root, open(ctx, if (r != null) "read:${r.optInt("s")}:${r.optInt("a")}" else "quran:1", 7400))
            }
            else -> v.setOnClickPendingIntent(R.id.w_root, open(ctx, "", 7000 + k.ordinal))
        }
    }

    fun onTap(ctx: Context, k: Kind, what: String) {
        val st = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val d = data(ctx)
        val now = System.currentTimeMillis()
        when (k) {
            Kind.TASBIH -> {
                val phases = d?.o?.optJSONArray("tasbih")?.length() ?: 3
                var phase = st.getInt("tasbih_phase", 0)
                var n = st.getInt("tasbih_n", 0) + 1
                val target = d?.o?.optJSONArray("tasbih")?.optJSONArray(phase)?.optInt(1, 33) ?: 33
                if (n > target) { n = 1; phase = (phase + 1) % phases }
                st.edit().putInt("tasbih_phase", phase).putInt("tasbih_n", n).apply()
            }
            Kind.DHIKR -> {
                val ch = Draw.dhikrChapter(d, now)
                val items = d?.o?.optJSONObject("adhkar")?.optJSONObject(ch)?.optJSONArray("items") ?: return
                val key = "dhikr_${ch}_${HomeArt.dayKey(now)}"
                val (idx, n) = st.getString(key, "0:0")!!.split(":").let { it[0].toInt() to it[1].toInt() }
                if (idx >= items.length()) return
                val target = items.getJSONArray(idx).optInt(1, 1)
                var i = idx; var c = n + 1
                if (c >= target) { i++; c = 0 }
                st.edit().putString(key, "$i:$c").apply()
                if (i >= items.length() && (ch == "morning" || ch == "evening")) Adhan.inbox(ctx, "read_$ch", "")
            }
            Kind.PRAYED -> {
                val map = prayedMap(ctx, d, now)
                val was = map[what] ?: false
                val key = "prayed_${HomeArt.dayKey(now)}"
                val o = JSONObject(st.getString(key, "{}")!!)
                o.put(what, !was)
                st.edit().putString(key, o.toString()).apply()
                Adhan.inbox(ctx, if (was) "unprayed" else "prayed", what)
            }
            else -> {}
        }
        val m = AppWidgetManager.getInstance(ctx)
        update(ctx, m, k, m.getAppWidgetIds(ComponentName(ctx, k.cls)))
    }

    /** Today's prayers marked, from the app, with the widget's own taps on top. */
    fun prayedToday(ctx: Context, at: Long = System.currentTimeMillis()): Map<String, Boolean> = prayedMap(ctx, data(ctx), at)

    fun prayedMap(ctx: Context, d: HomeArt.Data?, now: Long): Map<String, Boolean> {
        val out = HashMap<String, Boolean>()
        val today = HomeArt.dayKey(now)
        d?.o?.optJSONObject("prayed")?.let { p ->
            if (p.optString("day") == today) p.optJSONObject("map")?.let { m -> m.keys().forEach { out[it] = m.optBoolean(it) } }
        }
        val local = JSONObject(ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("prayed_$today", "{}")!!)
        local.keys().forEach { out[it] = local.optBoolean(it) }
        return out
    }

    /** Every widget at its default size, into the app's cache (to check them pixel by pixel on a test phone). */
    fun shots(ctx: Context) {
        val dir = java.io.File(ctx.cacheDir, "widget_shots").apply { mkdirs() }
        val d = data(ctx)
        val now = System.currentTimeMillis()
        for (k in Kind.values()) {
            try {
                java.io.FileOutputStream(java.io.File(dir, "${k.ordinal + 1}_${k.name.lowercase()}.png")).use { render(ctx, k, null, d, now, 3f).compress(Bitmap.CompressFormat.PNG, 100, it) }
            } catch (_: Exception) {}
        }
    }

    /** Redraw on the next minute (non-waking: it waits for the screen to come on). */
    fun scheduleTick(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = PendingIntent.getBroadcast(ctx, 7999, Intent(ctx, WidgetTick::class.java).setAction(ACTION_TICK), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val next = (System.currentTimeMillis() / 60_000 + 1) * 60_000 + 300
        try { am.setExact(AlarmManager.RTC, next, pi) } catch (_: Exception) { am.set(AlarmManager.RTC, next, pi) }
    }
}

class WidgetTick : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        // not exported: only the system clock (and a rooted test shell) can reach this
        if (intent.action == "app.sakina.app.WIDGET_SHOTS") HomeWidgets.shots(ctx) else HomeWidgets.refreshAll(ctx)
    }
}

/** One provider per widget (each needs its own class to appear in the picker). */
abstract class ArtWidget(private val kind: HomeWidgets.Kind) : AppWidgetProvider() {
    override fun onUpdate(ctx: Context, m: AppWidgetManager, ids: IntArray) {
        HomeWidgets.update(ctx, m, kind, ids)
        HomeWidgets.scheduleTick(ctx)
    }
    override fun onAppWidgetOptionsChanged(ctx: Context, m: AppWidgetManager, id: Int, o: Bundle) = HomeWidgets.update(ctx, m, kind, intArrayOf(id))
    override fun onReceive(ctx: Context, intent: Intent) {
        super.onReceive(ctx, intent)
        when (intent.action) {
            HomeWidgets.ACTION_TAP -> HomeWidgets.onTap(ctx, kind, intent.getStringExtra("what") ?: "")
            SakinaWidget.ACTION_REFRESH -> HomeWidgets.refreshAll(ctx)
        }
    }
}

class HijriWidget : ArtWidget(HomeWidgets.Kind.HIJRI)
class LineWidget : ArtWidget(HomeWidgets.Kind.LINE)
class FiveWidget : ArtWidget(HomeWidgets.Kind.FIVE)
class SunPathWidget : ArtWidget(HomeWidgets.Kind.SUN)
class TodayWidget : ArtWidget(HomeWidgets.Kind.TODAY)
class DhikrWidget : ArtWidget(HomeWidgets.Kind.DHIKR)
class TasbihWidget : ArtWidget(HomeWidgets.Kind.TASBIH)
class WirdWidget : ArtWidget(HomeWidgets.Kind.WIRD)
class PrayedWidget : ArtWidget(HomeWidgets.Kind.PRAYED)
class AyahWidget : ArtWidget(HomeWidgets.Kind.AYAH)

/** The pictures. Sizes are in dp; every layout follows the approved v2 designs. */
object Draw {
    private const val P = 20f

    private fun empty(ctx: Context, c: Canvas, w: Float, h: Float, msg: String = "افتح سكينة مرة عشان يظهر هنا") {
        HomeArt.card(c, w, h)
        HomeArt.block(c, msg, w - P, h / 2 - 12f, w - 2 * P, HomeArt.paint(ctx, 13f, T2), maxLines = 3, align = Layout.Alignment.ALIGN_CENTER)
    }

    private fun nextInfo(d: HomeArt.Data, now: Long): Triple<HomeArt.Prayer, Int, Float>? {
        val n = d.next(now) ?: return null
        val prev = d.previous(now)
        val left = HomeArt.minutesLeft(now, n.t)
        val frac = if (prev != null) ((now - prev.t).toFloat() / (n.t - prev.t)).coerceIn(0f, 1f) else 0f
        return Triple(n, left, frac)
    }

    /**
     * The prayer whose time has come and isn't marked yet: the widgets keep it («أذّن من 12 دقيقة»)
     * so you can tell if you'll still catch the jamaa, until «صلّيت» — or until the next one is near
     * (a quarter of an hour), or three hours have passed. Returns it and the minutes since its adhan.
     */
    private fun pending(ctx: Context, d: HomeArt.Data, now: Long): Pair<HomeArt.Prayer, Int>? {
        val prev = d.previous(now) ?: return null
        if (HomeArt.dayKey(prev.t) != HomeArt.dayKey(now)) return null
        val since = ((now - prev.t) / 60_000).toInt()
        if (since > 180) return null
        val n = d.next(now)
        if (n != null && HomeArt.minutesLeft(now, n.t) <= 15) return null
        if (HomeWidgets.prayedToday(ctx)[prev.key] == true) return null
        return prev to since
    }

    /** «من 12 دقيقة» / «من دلوقتي». */
    private fun sinceText(m: Int) = if (m < 1) "دلوقتي" else "من " + HomeArt.longLeft(m)

    // 1 · الصلاة الجاية (2×2): the living sky of this very minute
    fun next(ctx: Context, c: Canvas, w: Float, h: Float, d: HomeArt.Data?, now: Long) {
        val info = d?.let { nextInfo(it, now) } ?: return empty(ctx, c, w, h)
        val (n, left, _) = info
        val pend = pending(ctx, d, now)
        c.save(); HomeArt.clipCard(c, w, h)
        // the app's painting of this hour (or the owner's pick); the drawn sky only if it can't load
        HomeArt.painting(ctx, d, now)?.let { (bmp, crest) -> HomeArt.drawPainting(c, w, h, bmp, crest, h * 0.8f) } ?: HomeArt.look(d.dayOf(now), now).let { l ->
            HomeArt.sky(c, w, h, HomeArt.Look(l.top, l.mid, l.hor, l.orb, l.glow, l.sun, 0.2f + l.x * 0.3f, l.el), h * 0.8f, h * 0.17f, w * 0.13f)
        }
        val p = Paint().apply { shader = LinearGradient(0f, 0f, 0f, h, intArrayOf(a(HomeArt.NIGHT, 0.62f), a(HomeArt.NIGHT, 0.1f), a(HomeArt.NIGHT, 0.4f)), floatArrayOf(0f, 0.5f, 1f), Shader.TileMode.CLAMP) }
        c.drawRect(0f, 0f, w, h, p)
        HomeArt.grain(c, w, h)
        c.restore()
        HomeArt.edge(c, w, h)
        if (pend != null) {
            // its time has come and it isn't marked: how long ago the adhan was, and what comes next
            val (p0, since) = pend
            HomeArt.line(c, "حان وقت", w - P, P + 11f, HomeArt.paint(ctx, 11.5f, CANDLE))
            HomeArt.line(c, p0.label, w - P, P + 41f, HomeArt.paint(ctx, 24f, PEARL), maxW = w - 2 * P)
            HomeArt.line(c, "أذّن " + sinceText(since), w - P, P + 60f, HomeArt.paint(ctx, 12f, CANDLE), maxW = w - 2 * P)
            HomeArt.line(c, "${n.label} ${HomeArt.clock(n.t)} ${HomeArt.ampm(n.t)}", w - P, h - P - 18f, HomeArt.paint(ctx, 12f, T2), maxW = w - 2 * P)
            HomeArt.line(c, "صلّيت؟ علّم من سكينة", w - P, h - P, HomeArt.paint(ctx, 11f, T3), maxW = w - 2 * P)
            return
        }
        HomeArt.line(c, "الصلاة الجاية", w - P, P + 11f, HomeArt.paint(ctx, 11.5f, LILAC))
        HomeArt.line(c, n.label, w - P, P + 41f, HomeArt.paint(ctx, 24f, PEARL), maxW = w - 2 * P)
        // the prayer's time is what people look for: it's the big number; the countdown is the small line
        HomeArt.line(c, "بعد " + HomeArt.longLeft(left), w - P, P + 60f, HomeArt.paint(ctx, 12f, CANDLE), maxW = w - 2 * P)
        val big = HomeArt.paint(ctx, 40f, PEARL, 200)
        val num = HomeArt.clock(n.t)
        HomeArt.line(c, num, w - P, h - P, big)
        HomeArt.line(c, HomeArt.ampm(n.t), w - P - big.measureText(num) - 6f, h - P - 2f, HomeArt.paint(ctx, 15f, T2))
    }

    // 2 · التقويم الهجري (2×2)
    fun hijri(ctx: Context, c: Canvas, w: Float, h: Float, d: HomeArt.Data?, now: Long) {
        val day = d?.dayOf(now) ?: return empty(ctx, c, w, h)
        HomeArt.card(c, w, h)
        c.save(); HomeArt.clipCard(c, w, h)
        HomeArt.glow(c, 44f, 44f, 90f, LILAC_SOFT, 0.16f)
        c.restore()
        HomeArt.crescent(c, 37f, 37f, 13f, a(LILAC_SOFT, 0.92f), soft = false)
        HomeArt.line(c, day.weekday, w - P, P + 11f, HomeArt.paint(ctx, 11.5f, LILAC))
        val big = HomeArt.paint(ctx, min(58f, h * 0.31f), PEARL, 200)
        HomeArt.line(c, "${day.hDay}", w - P, P + 16f + big.textSize * 0.92f, big)
        val my = P + 16f + big.textSize * 0.92f + 24f
        HomeArt.line(c, day.hMonth, w - P, my, HomeArt.paint(ctx, 15f, PEARL), maxW = w - 2 * P)
        HomeArt.line(c, "${day.hYear} · ${day.greg}", w - P, my + 18f, HomeArt.paint(ctx, 11.5f, T3), maxW = w - 2 * P)
        val ly = h - P - 22f
        c.drawRect(P, ly, w - P, ly + 1f, Paint().apply { color = SEP })
        val o = day.occasion
        val t = HomeArt.paint(ctx, 12f, T2)
        if (o == null) HomeArt.line(c, day.greg, w - P, h - P, t)
        else {
            val (name, days) = o
            when (days) {
                0 -> HomeArt.line(c, "النهارده $name", w - P, h - P, HomeArt.paint(ctx, 12f, CANDLE))
                1 -> HomeArt.line(c, "بكره $name", w - P, h - P, HomeArt.paint(ctx, 12f, CANDLE))
                else -> {
                    val cp = HomeArt.paint(ctx, 12f, CANDLE)
                    HomeArt.line(c, "$days", w - P, h - P, cp)
                    HomeArt.line(c, "يوم على $name", w - P - cp.measureText("$days") - 4f, h - P, t, maxW = w - 2 * P - 30f)
                }
            }
        }
    }

    // 3 · سطر شفاف (4×1): no background, a soft shadow so it reads on any wallpaper
    fun line(ctx: Context, c: Canvas, w: Float, h: Float, d: HomeArt.Data?, now: Long) {
        val info = d?.let { nextInfo(it, now) }
        val shadow = { p: Paint -> p.setShadowLayer(10f, 0f, 1f, a(Color.BLACK, 0.6f)); p }
        if (info == null) {
            HomeArt.line(c, "افتح سكينة مرة", w - P, h / 2 + 7f, shadow(HomeArt.paint(ctx, 18f, PEARL)) as android.text.TextPaint)
            return
        }
        val (n0, left0, _) = info
        val pend = pending(ctx, d, now)
        val n = pend?.first ?: n0
        val day = d.dayOf(now)!!
        val name = shadow(HomeArt.paint(ctx, 21f, PEARL)) as android.text.TextPaint
        val cy = h / 2
        HomeArt.line(c, n.label, w - P, cy + 2f, name)
        val rel = if (pend != null) "أذّن " + (if (pend.second < 1) "دلوقتي" else "من " + HomeArt.shortLeft(pend.second)) else "بعد " + HomeArt.shortLeft(left0)
        HomeArt.line(c, rel, w - P - name.measureText(n.label) - 7f, cy + 2f, shadow(HomeArt.paint(ctx, 21f, 0xFFFFD3A8.toInt())) as android.text.TextPaint)
        HomeArt.line(c, "${day.weekday} · ${day.hDay} ${day.hMonth}", w - P, cy + 22f, shadow(HomeArt.paint(ctx, 12f, a(Color.WHITE, 0.86f))) as android.text.TextPaint)
        HomeArt.line(c, HomeArt.clock(n.t), P, cy + 13f, shadow(HomeArt.paint(ctx, 36f, PEARL, 300)) as android.text.TextPaint, Paint.Align.LEFT)
    }

    // 4 · الخمس صلوات (4×1)
    fun five(ctx: Context, c: Canvas, w: Float, h: Float, d: HomeArt.Data?, now: Long) {
        val info = d?.let { nextInfo(it, now) } ?: return empty(ctx, c, w, h)
        val (n0, left0, _) = info
        // a prayer whose time came and isn't marked keeps the light (with how long ago it was called)
        val pend = pending(ctx, d, now)
        val n = pend?.first ?: n0
        val left = left0
        // the day whose five prayers to show: the next prayer's day
        val day = d.days.firstOrNull { dd -> dd.prayers.any { it.t == n.t } } ?: d.dayOf(now)!!
        HomeArt.card(c, w, h)
        val list = day.prayers.filter { it.key != "sunrise" }.take(5)
        val pad = 10f
        val weights = list.map { if (it.t == n.t) 1.6f else 1f }
        val unit = (w - 2 * pad) / weights.sum()
        var x = w - pad
        for ((i, p) in list.withIndex()) {
            val cw = unit * weights[i]
            val cx = x - cw / 2
            val on = p.t == n.t
            if (on) {
                HomeArt.pill(c, RectF(x - cw + 2f, pad, x - 2f, h - pad), a(CANDLE, 0.20f), a(CANDLE, 0.06f), a(CANDLE, 0.34f), 18f)
                val r = RectF(x - cw + 2f, pad, x - 2f, h - pad)
                c.save(); c.clipRect(r)
                HomeArt.line(c, p.label, cx, h / 2 - 12f, HomeArt.paint(ctx, 12f, CANDLE), Paint.Align.CENTER)
                HomeArt.line(c, HomeArt.clock(p.t), cx, h / 2 + 9f, HomeArt.paint(ctx, 20f, CANDLE), Paint.Align.CENTER)
                HomeArt.line(c, if (pend != null) (if (pend.second < 1) "دلوقتي" else "من " + HomeArt.shortLeft(pend.second)) else "بعد " + HomeArt.shortLeft(left), cx, h / 2 + 25f, HomeArt.paint(ctx, 11f, T2), Paint.Align.CENTER)
                c.restore()
            } else {
                HomeArt.line(c, p.label, cx, h / 2 - 6f, HomeArt.paint(ctx, 12f, T3), Paint.Align.CENTER)
                HomeArt.line(c, HomeArt.clock(p.t), cx, h / 2 + 15f, HomeArt.paint(ctx, 18f, T2, 300), Paint.Align.CENTER)
            }
            x -= cw
        }
    }

    // 5 · رحلة الشمس (4×2): the day as an arc over a horizon; the sun at its true place
    fun sun(ctx: Context, c: Canvas, w: Float, h: Float, d: HomeArt.Data?, now: Long) {
        val info = d?.let { nextInfo(it, now) } ?: return empty(ctx, c, w, h)
        val (n, left, _) = info
        val day = d.dayOf(now)!!
        val sx = w / 386f; val sy = h / 198f
        val hz = 104f * sy
        c.save(); HomeArt.clipCard(c, w, h)
        val bg = Paint().apply { shader = LinearGradient(0f, 0f, 0f, h, intArrayOf(0xFF2C1844.toInt(), 0xFF3C1F4E.toInt(), 0xFF1A0E28.toInt(), 0xFF140B20.toInt()), floatArrayOf(0f, 0.52f, 0.53f, 1f), Shader.TileMode.CLAMP) }
        c.drawRect(0f, 0f, w, h, bg)
        c.drawRect(0f, hz - 44f * sy, w, hz, Paint().apply { shader = LinearGradient(0f, hz - 44f * sy, 0f, hz, a(0xFFFF8A6A.toInt(), 0f), a(0xFFFF8A6A.toInt(), 0.22f), Shader.TileMode.CLAMP) })
        // the path: quadratic from sunrise (right) to maghrib (left), tails below the horizon for fajr and isha
        fun q(t: Float): Pair<Float, Float> {
            val x0 = 312f; val y0 = 104f; val cx = 193f; val cy = -20f; val x1 = 74f; val y1 = 104f
            val u = 1 - t
            return (u * u * x0 + 2 * u * t * cx + t * t * x1) * sx to (u * u * y0 + 2 * u * t * cy + t * t * y1) * sy
        }
        fun tail(right: Boolean, t: Float): Pair<Float, Float> { // below the horizon, easing down
            val x = if (right) 312f + 60f * t else 74f - 60f * t
            val y = 104f + 44f * t * t * 0.6f + 26f * t
            return x * sx to min(y, 178f) * sy
        }
        val dash = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = 1.4f; color = a(Color.WHITE, 0.16f); pathEffect = HomeArt.dash() }
        val full = Path()
        tail(true, 1f).let { full.moveTo(it.first, it.second) }
        for (i in 9 downTo 0) tail(true, i / 10f).let { full.lineTo(it.first, it.second) }
        for (i in 1..40) q(i / 40f).let { full.lineTo(it.first, it.second) }
        for (i in 1..10) tail(false, i / 10f).let { full.lineTo(it.first, it.second) }
        c.drawPath(full, dash)
        c.drawRect(0f, hz, w, hz + 0.8f, Paint().apply { color = a(Color.WHITE, 0.18f) })

        val sunrise = day.at("sunrise"); val maghrib = day.at("maghrib"); val fajr = day.at("fajr"); val isha = day.at("isha")
        fun posOf(t: Long): Pair<Float, Float> = when {
            t in sunrise..maghrib -> q((t - sunrise).toFloat() / (maghrib - sunrise))
            t < sunrise -> tail(true, ((sunrise - t) / 12_000_000f).coerceIn(0f, 0.6f))
            else -> tail(false, ((t - maghrib) / 12_000_000f).coerceIn(0f, 0.6f))
        }
        // the lit part of the arc so far, and the sun
        if (now in sunrise..maghrib) {
            val tNow = (now - sunrise).toFloat() / (maghrib - sunrise)
            val lit = Path()
            q(0f).let { lit.moveTo(it.first, it.second) }
            for (i in 1..40) q(tNow * i / 40f).let { lit.lineTo(it.first, it.second) }
            val (ex, ey) = q(tNow)
            c.drawPath(lit, Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = 2.2f; strokeCap = Paint.Cap.ROUND; shader = LinearGradient(312f * sx, 0f, ex, 0f, a(LILAC, 0.35f), CANDLE, Shader.TileMode.CLAMP) })
            c.save(); c.clipRect(0f, 0f, w, hz)
            HomeArt.glow(c, ex, ey, 54f * sx, 0xFFFFB27E.toInt(), 0.85f)
            c.drawCircle(ex, ey, 8.5f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFFFE6CC.toInt() })
            c.restore()
        } else if (now in fajr until sunrise || now in maghrib until isha + 3_600_000) {
            val (ex, ey) = posOf(now)
            HomeArt.glow(c, ex, ey, 24f, 0xFFFF8A6A.toInt(), 0.35f)
            c.drawCircle(ex, ey, 5f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = a(0xFFFFB27E.toInt(), 0.7f) })
        }
        c.restore()
        // the five prayers on the path
        val tp = HomeArt.paint(ctx, 11f, T3)
        val dot = Paint(Paint.ANTI_ALIAS_FLAG)
        for (p in day.prayers) {
            if (p.key == "sunrise") continue
            val (x, y) = posOf(p.t)
            val on = p.t == n.t
            dot.color = if (on) CANDLE else a(PEARL, 0.55f)
            c.drawCircle(x, y, if (on) 4.5f else 3f, dot)
            val lp = if (on) HomeArt.paint(ctx, 11f, CANDLE) else tp
            val above = y < hz - 6f
            HomeArt.line(c, p.label, x, if (above) y - 9f else y + 17f, lp, Paint.Align.CENTER)
        }
        HomeArt.edge(c, w, h)
        val title = HomeArt.paint(ctx, 15f, PEARL)
        HomeArt.line(c, n.label, w - P, h - 16f, title)
        HomeArt.line(c, "بعد " + HomeArt.longLeft(left), w - P - title.measureText(n.label) - 5f, h - 16f, HomeArt.paint(ctx, 15f, CANDLE))
        HomeArt.line(c, HomeArt.clock(n.t) + " " + HomeArt.ampm(n.t), P, h - 16f, HomeArt.paint(ctx, 12f, T3), Paint.Align.LEFT)
    }

    // 6 · اليوم · الكبير (4×4)
    fun today(ctx: Context, c: Canvas, w: Float, h: Float, d: HomeArt.Data?, now: Long) {
        val info = d?.let { nextInfo(it, now) } ?: return empty(ctx, c, w, h)
        val (n0, left, _) = info
        val pend = pending(ctx, d, now)
        val n = pend?.first ?: n0
        val day = d.days.firstOrNull { dd -> dd.prayers.any { it.t == n.t } } ?: d.dayOf(now)!!
        val today = d.dayOf(now)!!
        val listTop = h * 0.5f
        c.save(); HomeArt.clipCard(c, w, h)
        c.drawRect(0f, 0f, w, h, Paint().apply { shader = LinearGradient(0f, 0f, 0f, h, 0xFF2A1843.toInt(), 0xFF160C23.toInt(), Shader.TileMode.CLAMP) })
        c.save(); c.clipRect(0f, 0f, w, listTop + 12f)
        HomeArt.painting(ctx, d, now)?.let { (bmp, crest) -> HomeArt.drawPainting(c, w, listTop + 12f, bmp, crest, listTop * 0.86f) }
            ?: HomeArt.sky(c, w, listTop + 12f, HomeArt.look(today, now), listTop * 0.9f, listTop * 0.16f, w * 0.08f)
        c.restore()
        c.drawRect(0f, 0f, w, h, Paint().apply { shader = LinearGradient(0f, 0f, 0f, h, intArrayOf(a(HomeArt.NIGHT, 0.5f), a(HomeArt.NIGHT, 0f), a(0xFF160C23.toInt(), 0f), a(0xFF160C23.toInt(), 0.97f), 0xFF160C23.toInt()), floatArrayOf(0f, 0.26f, 0.38f, 0.52f, 1f), Shader.TileMode.CLAMP) })
        HomeArt.grain(c, w, h)
        c.restore()
        HomeArt.edge(c, w, h)
        HomeArt.line(c, if (pend != null) "حان وقت" else "الصلاة الجاية", w - P, P + 11f, HomeArt.paint(ctx, 11.5f, if (pend != null) CANDLE else LILAC))
        HomeArt.line(c, "${today.hDay} ${today.hMonth}", P, P + 11f, HomeArt.paint(ctx, 11.5f, T2), Paint.Align.LEFT)
        HomeArt.line(c, n.label, w - P, P + 52f, HomeArt.paint(ctx, 30f, PEARL))
        val sub = HomeArt.paint(ctx, 15f, T2)
        val lead = if (pend != null) "أذّن " else "بعد "
        HomeArt.line(c, lead, w - P, P + 82f, sub)
        val cn = HomeArt.paint(ctx, 22f, CANDLE, 300)
        val numTxt = if (pend != null) sinceText(pend.second) else HomeArt.longLeft(left)
        val x1 = w - P - sub.measureText(lead)
        HomeArt.line(c, numTxt, x1, P + 82f, cn, maxW = x1 - P)
        HomeArt.line(c, if (pend != null) "${n0.label} " + HomeArt.clock(n0.t) + " " + HomeArt.ampm(n0.t) + " · صلّيت؟ علّم من سكينة" else "الأذان " + HomeArt.clock(n.t) + " " + HomeArt.ampm(n.t), w - P, P + 106f, sub, maxW = w - 2 * P)
        // the day's six times
        val rows = day.prayers
        val rh = min(31f, (h - listTop - 16f) / rows.size)
        var y = listTop + 4f
        for (p in rows) {
            val on = p.t == n.t
            if (on) HomeArt.pill(c, RectF(12f, y, w - 12f, y + rh - 2f), a(CANDLE, 0.16f), a(CANDLE, 0.05f), a(CANDLE, 0.3f))
            val col = if (on) CANDLE else a(PEARL, 0.66f)
            val tp = HomeArt.paint(ctx, 14f, col, if (on) 400 else 300)
            HomeArt.line(c, p.label, w - 24f, y + rh / 2 + 4f, HomeArt.paint(ctx, 14f, col))
            HomeArt.line(c, HomeArt.clock(p.t) + " " + HomeArt.ampm(p.t), 24f, y + rh / 2 + 4f, tp, Paint.Align.LEFT)
            y += rh
        }
    }

    /** Which adhkar the time of day calls for. */
    fun dhikrChapter(d: HomeArt.Data?, now: Long): String {
        val day = d?.dayOf(now) ?: return "morning"
        val fajr = day.at("fajr"); val dhuhr = day.at("dhuhr"); val asr = day.at("asr"); val isha = day.at("isha")
        return when {
            now in fajr until dhuhr -> "morning"
            now in dhuhr until asr -> "after"
            now in asr until isha -> "evening"
            else -> "sleep"
        }
    }

    private fun streakLabel(d: HomeArt.Data?, key: String, now: Long): String {
        val streak = d?.o?.optJSONObject(key) ?: return ""
        val day = streak.optString("day")
        val yesterday = java.util.Calendar.getInstance().apply {
            timeInMillis = now
            add(java.util.Calendar.DAY_OF_YEAR, -1)
        }
        if (day != HomeArt.dayKey(now) && day != HomeArt.dayKey(yesterday.timeInMillis)) return ""
        val count = streak.optInt("count")
        return when (count) {
            0 -> ""
            1 -> "يوم متتابع"
            2 -> "يومان متتابعان"
            in 3..10 -> "$count أيام متتابعة"
            else -> "$count يومًا متتابعًا"
        }
    }

    // 7 · ذكر الوقت (4×2): tap to count, the title opens the chapter
    fun dhikr(ctx: Context, c: Canvas, w: Float, h: Float, d: HomeArt.Data?, now: Long, st: android.content.SharedPreferences) {
        val ch = dhikrChapter(d, now)
        val chapter = d?.o?.optJSONObject("adhkar")?.optJSONObject(ch) ?: return empty(ctx, c, w, h)
        val items = chapter.optJSONArray("items") ?: return empty(ctx, c, w, h)
        HomeArt.card(c, w, h)
        val title = chapter.optString("title")
        val tp = HomeArt.paint(ctx, 11.5f, LILAC_SOFT)
        val pw = tp.measureText(title) + 22f
        HomeArt.pill(c, RectF(w - P - pw, P - 2f, w - P, P + 20f), a(LILAC, 0.26f), a(LILAC, 0.10f), a(LILAC, 0.40f))
        HomeArt.line(c, title, w - P - 11f, P + 13f, tp)
        val streak = streakLabel(d, "adhkarStreak", now)
        HomeArt.line(c, streak, P, P + 13f, HomeArt.paint(ctx, 10f, T2), Paint.Align.LEFT, maxW = max(0f, w - 2 * P - pw - 6f))
        val (idx, n) = st.getString("dhikr_${ch}_${HomeArt.dayKey(now)}", "0:0")!!.split(":").let { it[0].toInt() to it[1].toInt() }
        if (idx >= items.length()) {
            HomeArt.line(c, "تمّت ✓", w - P, h / 2 + 10f, HomeArt.paint(ctx, 26f, PEARL, 300))
            HomeArt.line(c, "تقبّل الله · المس العنوان عشان تقراها تاني", w - P, h / 2 + 32f, HomeArt.paint(ctx, 11.5f, T3), maxW = w - 2 * P)
            return
        }
        if (streak.isEmpty()) HomeArt.line(c, "${idx + 1} من ${items.length()}", P, P + 13f, HomeArt.paint(ctx, 11.5f, T3), Paint.Align.LEFT)
        val it = items.getJSONArray(idx)
        val text = it.optString(0); val count = it.optInt(1, 1); val source = it.optString(2)
        // the dhikr in the mushaf hand: as large as fits, never cut mid-word (long ones end with …)
        val top = P + 30f
        val bottomLimit = h - P - 34f
        var size = 30f
        var lay = HomeArt.layout(text, w - 2 * P, HomeArt.paint(ctx, size, PEARL, face = HomeArt.dhikr(ctx)), spacing = 1.05f)
        while ((lay.height > bottomLimit - top) && size > 14f) {
            size -= 1f
            lay = HomeArt.layout(text, w - 2 * P, HomeArt.paint(ctx, size, PEARL, face = HomeArt.dhikr(ctx)), spacing = 1.05f)
        }
        val lines = max(1, ((bottomLimit - top) / (lay.height.toFloat() / lay.lineCount)).toInt())
        val used = HomeArt.block(c, text, w - P, top, w - 2 * P, HomeArt.paint(ctx, size, PEARL, face = HomeArt.dhikr(ctx)), maxLines = lines, spacing = 1.05f)
        HomeArt.line(c, HomeArt.counted(count) + " · " + source, w - P, min(top + used + 14f, h - P - 20f), HomeArt.paint(ctx, 11.5f, T3), maxW = w - 2 * P)
        // progress through this dhikr
        val nx = HomeArt.paint(ctx, 17f, LILAC_SOFT, 300)
        val rest = HomeArt.paint(ctx, 17f, T3, 300)
        val tail = " / $count"
        HomeArt.line(c, tail, P + rest.measureText(tail), h - P + 2f, rest, Paint.Align.RIGHT)
        HomeArt.line(c, "$n", P + rest.measureText(tail) - rest.measureText(tail) - 0f, h - P + 2f, nx, Paint.Align.RIGHT)
        val barL = P + rest.measureText(tail) + 14f
        HomeArt.bar(c, barL, w - P, h - P - 4f, n.toFloat() / count, LILAC)
    }

    // 8 · السبحة (2×2): tap anywhere to count; 33 beads light up
    fun tasbih(ctx: Context, c: Canvas, w: Float, h: Float, d: HomeArt.Data?, st: android.content.SharedPreferences) {
        HomeArt.card(c, w, h)
        val arr = d?.o?.optJSONArray("tasbih")
        val phase = st.getInt("tasbih_phase", 0)
        val n = st.getInt("tasbih_n", 0)
        val phrase = arr?.optJSONArray(phase)?.optString(0) ?: "سُبْحَانَ اللَّهِ"
        val target = arr?.optJSONArray(phase)?.optInt(1, 33) ?: 33
        val cx = w / 2; val cy = h / 2
        val r = min(w, h) * 0.39f
        HomeArt.dots(c, cx, cy, r, target, n, LILAC)
        HomeArt.line(c, "$n", cx, cy + 10f, HomeArt.paint(ctx, min(46f, r * 0.7f), PEARL, 200), Paint.Align.CENTER)
        HomeArt.line(c, phrase, cx, cy + 34f, HomeArt.paint(ctx, 15f, LILAC_SOFT, face = HomeArt.dhikr(ctx)), Paint.Align.CENTER, maxW = r * 1.6f)
    }

    // 9 · وِردك (4×2): straight back to the exact ayah
    /** Today's «آية اليوم» from the app's week of picks. */
    fun ayahOf(d: HomeArt.Data?, now: Long): JSONObject? {
        val arr = d?.o?.optJSONArray("ayat") ?: return null
        val k = HomeArt.dayKey(now)
        var last: JSONObject? = null
        for (i in 0 until arr.length()) { val y = arr.getJSONObject(i); if (y.optString("d") == k) return y; if (y.optString("d") < k) last = y }
        return last ?: arr.optJSONObject(0)
    }

    // 11 · آية اليوم (4×2): the day's ayah in the mushaf hand, on the hour's own painting
    fun ayah(ctx: Context, c: Canvas, w: Float, h: Float, d: HomeArt.Data?, now: Long) {
        val y = ayahOf(d, now) ?: return empty(ctx, c, w, h)
        HomeArt.card(c, w, h)
        c.save(); HomeArt.clipCard(c, w, h)
        HomeArt.painting(ctx, d, now)?.let { (bmp, crest) -> HomeArt.drawPainting(c, w, h, bmp, crest, h * 0.9f) }
        c.drawRect(0f, 0f, w, h, Paint().apply { color = a(HomeArt.NIGHT, 0.62f) })
        HomeArt.glow(c, w / 2, h * 0.15f, w * 0.5f, CANDLE, 0.10f)
        HomeArt.grain(c, w, h, 8)
        c.restore()
        HomeArt.edge(c, w, h)
        HomeArt.line(c, "آية اليوم", w - P, P + 11f, HomeArt.paint(ctx, 11.5f, LILAC))
        // the ayah, centred, as large as the card allows (three lines at most)
        val text = "﴿" + y.optString("text") + "﴾"
        val top = P + 24f
        val room = h - top - P - 22f
        var size = 24f
        var lay: android.text.StaticLayout
        while (true) {
            lay = HomeArt.layout(text, w - 2 * P, HomeArt.paint(ctx, size, PEARL, face = HomeArt.hafs(ctx)), 3, 1f, Layout.Alignment.ALIGN_CENTER)
            if (lay.height <= room && lay.lineCount <= 3 || size <= 15f) break
            size -= 1.5f
        }
        c.save(); c.translate(P, top + (room - lay.height) / 2); lay.draw(c); c.restore()
        HomeArt.line(c, "${y.optString("name")} · ${y.optInt("a")}", w / 2, h - P, HomeArt.paint(ctx, 11.5f, CANDLE), Paint.Align.CENTER)
    }

    fun wird(ctx: Context, c: Canvas, w: Float, h: Float, d: HomeArt.Data?) {
        HomeArt.card(c, w, h)
        c.save(); HomeArt.clipCard(c, w, h)
        HomeArt.glow(c, 30f, 6f, 150f, CANDLE, 0.22f)
        HomeArt.glow(c, 70f, -20f, 120f, LILAC, 0.12f)
        HomeArt.grain(c, w, h, 8)
        c.restore()
        val r = d?.o?.optJSONObject("read")
        if (r == null) {
            HomeArt.line(c, "وِردك", w - P, P + 11f, HomeArt.paint(ctx, 11.5f, LILAC))
            HomeArt.line(c, "ابدأ من الفاتحة", w - P, P + 44f, HomeArt.paint(ctx, 20f, PEARL))
            HomeArt.line(c, "المس عشان تفتح المصحف", w - P, P + 66f, HomeArt.paint(ctx, 12f, T3))
            return
        }
        HomeArt.line(c, "كمّل من مكان ما وقفت", w - P, P + 11f, HomeArt.paint(ctx, 11.5f, LILAC))
        val streak = streakLabel(d, "quranStreak", System.currentTimeMillis())
        HomeArt.line(c, streak, P, P + 11f, HomeArt.paint(ctx, 10f, T2), Paint.Align.LEFT, maxW = max(0f, w / 2 - P))
        val nameP = HomeArt.paint(ctx, 20f, PEARL)
        val name = "سورة " + r.optString("name")
        HomeArt.line(c, name, w - P, P + 40f, nameP)
        HomeArt.line(c, "· آية ${r.optInt("a")} · ص ${r.optInt("page")}", w - P - nameP.measureText(name) - 5f, P + 40f, HomeArt.paint(ctx, 13f, T3))
        // the ayah in the Madinah mushaf font, on one line that fades out at its end
        val ay = HomeArt.paint(ctx, 22f, T2, face = HomeArt.hafs(ctx))
        val box = RectF(P, P + 48f, w - P, P + 86f)
        val id = c.saveLayer(box, null)
        HomeArt.line(c, r.optString("text"), w - P, P + 78f, ay)
        c.drawRect(box, Paint().apply {
            shader = LinearGradient(box.left, 0f, box.left + box.width() * 0.25f, 0f, Color.BLACK, Color.TRANSPARENT, Shader.TileMode.CLAMP)
            xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_OUT)
        })
        c.restoreToCount(id)
        val k = r.optJSONObject("khatma")
        val small = HomeArt.paint(ctx, 11.5f, T2)
        if (k != null) {
            HomeArt.line(c, "الختمة · الجزء ${k.optInt("juz")}", w - P, h - P - 12f, small)
            val leftToday = k.optInt("left")
            HomeArt.line(c, if (leftToday <= 0) "خلّصت ورد النهارده ✓" else "فاضل ${when (leftToday) { 1 -> "صفحة"; 2 -> "صفحتين"; in 3..10 -> "$leftToday صفحات"; else -> "$leftToday صفحة" }} النهارده", P, h - P - 12f, small, Paint.Align.LEFT)
            HomeArt.bar(c, P, w - P, h - P - 1f, k.optDouble("pct", 0.0).toFloat(), LILAC)
        } else {
            HomeArt.line(c, "الجزء ${r.optInt("juz")}", w - P, h - P, small)
            HomeArt.line(c, "المس وكمّل", P, h - P, HomeArt.paint(ctx, 11.5f, LILAC_SOFT), Paint.Align.LEFT)
        }
    }

    // 10 · صلّيت؟ (4×1): tap a prayer to mark it (the same «صلّيت» as the watch)
    fun prayed(ctx: Context, c: Canvas, w: Float, h: Float, d: HomeArt.Data?, now: Long, map: Map<String, Boolean>) {
        HomeArt.card(c, w, h)
        val keys = listOf("fajr", "dhuhr", "asr", "maghrib", "isha")
        val labels = d?.dayOf(now)?.prayers?.associate { it.key to it.label } ?: mapOf("fajr" to "الفجر", "dhuhr" to "الظهر", "asr" to "العصر", "maghrib" to "المغرب", "isha" to "العشاء")
        val next = d?.next(now)?.takeIf { HomeArt.dayKey(it.t) == HomeArt.dayKey(now) }?.key
        val done = keys.count { map[it] == true }
        // count block on the right
        val big = HomeArt.paint(ctx, 26f, PEARL, 200)
        val small = HomeArt.paint(ctx, 14f, T3, 200)
        HomeArt.line(c, "/5", w - P, h / 2 + 4f, small)
        HomeArt.line(c, "$done", w - P - small.measureText("/5"), h / 2 + 4f, big)
        HomeArt.line(c, "النهارده", w - P, h / 2 + 20f, HomeArt.paint(ctx, 11f, T3))
        val zoneR = w - P - 74f
        c.drawRect(zoneR, h / 2 - 22f, zoneR + 1f, h / 2 + 22f, Paint().apply { color = SEP })
        // five equal zones between P and zoneR, fajr on the right
        val zw = (zoneR - 4f - P) / 5f
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        for ((i, k) in keys.withIndex()) {
            val cx = zoneR - 4f - zw * (i + 0.5f)
            val cy = h / 2 - 7f
            when {
                map[k] == true -> {
                    p.style = Paint.Style.FILL
                    p.shader = LinearGradient(0f, cy - 15f, 0f, cy + 15f, a(LILAC, 0.34f), a(LILAC, 0.16f), Shader.TileMode.CLAMP)
                    c.drawCircle(cx, cy, 15f, p); p.shader = null
                    p.style = Paint.Style.STROKE; p.strokeWidth = 1f; p.color = a(LILAC, 0.5f)
                    c.drawCircle(cx, cy, 14.5f, p)
                    HomeArt.check(c, cx, cy, 14f, LILAC_SOFT)
                }
                k == next -> {
                    HomeArt.glow(c, cx, cy, 26f, CANDLE, 0.3f)
                    p.style = Paint.Style.STROKE; p.strokeWidth = 1.5f; p.color = CANDLE
                    c.drawCircle(cx, cy, 14.25f, p)
                }
                else -> {
                    p.style = Paint.Style.STROKE; p.strokeWidth = 1.5f; p.color = a(Color.WHITE, 0.18f)
                    c.drawCircle(cx, cy, 14.25f, p)
                }
            }
            HomeArt.line(c, labels[k] ?: k, cx, cy + 31f, HomeArt.paint(ctx, 11f, if (k == next) CANDLE else T3), Paint.Align.CENTER)
        }
    }
}
