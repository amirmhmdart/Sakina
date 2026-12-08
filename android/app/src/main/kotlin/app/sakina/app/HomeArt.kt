package app.sakina.app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.TextUtils
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * Draws Sakina's ten home-screen widgets into bitmaps, in the app's own design language:
 * aubergine glass, candle for time, lilac for touch, Plex for UI, the mushaf hands for adhkar and Qur'an,
 * the living sky for the prayer widgets, and the paintings' light grain over everything.
 * All drawing is in dp (the canvas is scaled by the density).
 */
object HomeArt {
    // ---- tokens (theme.dart) ----
    const val PEARL = 0xFFF5F1FA.toInt()
    const val LILAC = 0xFFC9B6FF.toInt()
    const val LILAC_SOFT = 0xFFE2D6FF.toInt()
    const val LILAC_DEEP = 0xFF9B82F0.toInt()
    const val CANDLE = 0xFFFFC48A.toInt()
    const val NIGHT = 0xFF120A1C.toInt()
    const val INK = 0xFF1A0F2A.toInt()
    val T2 = a(PEARL, 0.86f) // readable over any wallpaper (was 0.74)
    val T3 = a(PEARL, 0.72f) // (was 0.60)
    val SEP = Color.argb(20, 255, 255, 255)

    fun a(c: Int, alpha: Float): Int = Color.argb((alpha.coerceIn(0f, 1f) * 255).roundToInt(), Color.red(c), Color.green(c), Color.blue(c))
    fun mix(x: Int, y: Int, t: Float): Int {
        val u = t.coerceIn(0f, 1f)
        return Color.argb(
            (Color.alpha(x) + (Color.alpha(y) - Color.alpha(x)) * u).roundToInt(),
            (Color.red(x) + (Color.red(y) - Color.red(x)) * u).roundToInt(),
            (Color.green(x) + (Color.green(y) - Color.green(x)) * u).roundToInt(),
            (Color.blue(x) + (Color.blue(y) - Color.blue(x)) * u).roundToInt(),
        )
    }

    // ---- fonts (bundled with the Flutter assets) ----
    private val faces = HashMap<String, Typeface>()
    private fun face(ctx: Context, file: String): Typeface = faces.getOrPut(file) {
        try { Typeface.createFromAsset(ctx.assets, "flutter_assets/assets/fonts/$file") } catch (_: Exception) { Typeface.DEFAULT }
    }
    fun plex(ctx: Context, w: Int): Typeface = face(ctx, when {
        w <= 200 -> "IBMPlexSansArabic-ExtraLight.ttf"
        w <= 300 -> "IBMPlexSansArabic-Light.ttf"
        w <= 400 -> "IBMPlexSansArabic-Regular.ttf"
        w <= 500 -> "IBMPlexSansArabic-Medium.ttf"
        else -> "IBMPlexSansArabic-SemiBold.ttf"
    })
    fun dhikr(ctx: Context) = face(ctx, "UthmanTN1-Ver10.otf")
    fun hafs(ctx: Context) = face(ctx, "UthmanTN1-Ver10.otf") // the old Hafs face is gone from the app

    // ---- the data the app hands over ----
    class Prayer(val key: String, val label: String, val t: Long)
    class Day(val o: JSONObject) {
        val key: String = o.optString("d")
        val weekday: String = o.optString("wd")
        val greg: String = o.optString("g")
        val hDay = o.optInt("hd")
        val hMonth: String = o.optString("hm")
        val hYear = o.optInt("hy")
        val occasion: Pair<String, Int>? = o.optJSONArray("occ")?.let { Pair(it.getString(0), it.getInt(1)) }
        val prayers: List<Prayer> = (o.optJSONArray("p") ?: JSONArray()).let { arr -> (0 until arr.length()).map { val p = arr.getJSONArray(it); Prayer(p.getString(0), p.getString(1), p.getLong(2)) } }
        fun at(k: String): Long = prayers.firstOrNull { it.key == k }?.t ?: 0L
    }

    class Data(val o: JSONObject) {
        val days: List<Day> = (o.optJSONArray("days") ?: JSONArray()).let { arr -> (0 until arr.length()).map { Day(arr.getJSONObject(it)) } }
        val ok get() = days.isNotEmpty()
        fun dayOf(now: Long): Day? {
            val k = dayKey(now)
            return days.firstOrNull { it.key == k } ?: days.lastOrNull { it.key < k } ?: days.firstOrNull()
        }
        /** The next obligatory prayer (sunrise excluded), rolling into the following days. */
        fun next(now: Long): Prayer? {
            for (d in days) for (p in d.prayers) if (p.key != "sunrise" && p.t > now) return p
            return null
        }
        /** The last obligatory prayer that has started (for the rings and arcs). */
        fun previous(now: Long): Prayer? {
            var last: Prayer? = null
            for (d in days) for (p in d.prayers) if (p.key != "sunrise" && p.t <= now) last = p
            return last
        }
    }

    fun dayKey(t: Long): String {
        val c = Calendar.getInstance().apply { timeInMillis = t }
        return "%04d-%02d-%02d".format(java.util.Locale.US, c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH))
    }
    fun minutesOf(t: Long): Float {
        val c = Calendar.getInstance().apply { timeInMillis = t }
        return c.get(Calendar.HOUR_OF_DAY) * 60f + c.get(Calendar.MINUTE) + c.get(Calendar.SECOND) / 60f
    }
    /** 4:55 (12-hour clock, like the app). */
    fun clock(t: Long): String {
        val c = Calendar.getInstance().apply { timeInMillis = t }
        val h = c.get(Calendar.HOUR_OF_DAY) % 12
        return "${if (h == 0) 12 else h}:%02d".format(java.util.Locale.US, c.get(Calendar.MINUTE))
    }
    fun ampm(t: Long): String = if (Calendar.getInstance().apply { timeInMillis = t }.get(Calendar.HOUR_OF_DAY) < 12) "ص" else "م"

    /** Minutes left, rounded up so «بعد 0 دقيقة» never shows before the adhan. */
    fun minutesLeft(now: Long, t: Long): Int = (((t - now) + 59_999) / 60_000).toInt().coerceAtLeast(0)
    /** «26 د» / «1:26 س». */
    /** «26د» / «8س 37د»: never «8:37», which reads like a clock time. */
    fun shortLeft(m: Int): String = if (m < 60) "$m د" else if (m % 60 == 0) "${m / 60} س" else "${m / 60} س ${m % 60} د"
    /** «26 دقيقة» / «ساعة و26 دقيقة». */
    fun longLeft(m: Int): String {
        if (m < 60) return "$m دقيقة"
        val h = m / 60
        val r = m % 60
        val hs = when (h) { 1 -> "ساعة"; 2 -> "ساعتين"; in 3..10 -> "$h ساعات"; else -> "$h ساعة" }
        return if (r == 0) hs else "$hs و$r ${if (r in 3..10) "دقايق" else "دقيقة"}"
    }

    // ---- text ----
    fun paint(ctx: Context, size: Float, color: Int, weight: Int = 400, face: Typeface? = null): TextPaint = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
        textSize = size
        this.color = color
        typeface = face ?: plex(ctx, weight)
        // a soft shade under every letter, so the widgets stay legible on bright wallpapers
        setShadowLayer(3f, 0f, 1f, 0x59000000)
    }
    /** One line. [anchor]: the x of its right edge (RIGHT), left edge (LEFT) or centre (CENTER); [y] is the baseline. */
    fun line(c: Canvas, text: String, x: Float, y: Float, p: TextPaint, align: Paint.Align = Paint.Align.RIGHT, maxW: Float = 0f) {
        p.textAlign = align
        val s = if (maxW > 0 && p.measureText(text) > maxW) TextUtils.ellipsize(text, p, maxW, TextUtils.TruncateAt.END).toString() else text
        c.drawText(s, x, y, p)
    }
    /** Wrapped right-to-left text. Returns its height. */
    fun block(c: Canvas, text: CharSequence, right: Float, top: Float, width: Float, p: TextPaint, maxLines: Int = Int.MAX_VALUE, spacing: Float = 1f, align: Layout.Alignment = Layout.Alignment.ALIGN_NORMAL): Float {
        val l = layout(text, width, p, maxLines, spacing, align)
        c.save()
        c.translate(right - width, top)
        l.draw(c)
        c.restore()
        return l.height.toFloat()
    }
    fun layout(text: CharSequence, width: Float, p: TextPaint, maxLines: Int = Int.MAX_VALUE, spacing: Float = 1f, align: Layout.Alignment = Layout.Alignment.ALIGN_NORMAL): StaticLayout {
        p.textAlign = Paint.Align.LEFT
        return StaticLayout.Builder.obtain(text, 0, text.length, p, max(1, width.toInt()))
            .setAlignment(align)
            .setTextDirection(TextDirectionHeuristics.RTL)
            .setLineSpacing(0f, spacing)
            .setIncludePad(false)
            .setMaxLines(maxLines)
            .setEllipsize(TextUtils.TruncateAt.END)
            .build()
    }

    // ---- surfaces ----
    /** The widget body: aubergine glass with a top sheen and a hairline (the app's Glass). */
    /** The app's frosted glass for this render: the painting's soft copy (set by HomeWidgets.render). */
    var frost: Bitmap? = null

    fun card(c: Canvas, w: Float, h: Float, r: Float = 28f) {
        val box = RectF(0f, 0f, w, h)
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.shader = LinearGradient(0f, 0f, 0f, h, 0xFF2A1843.toInt(), 0xFF160C23.toInt(), Shader.TileMode.CLAMP)
        c.drawRoundRect(box, r, r, p)
        frost?.let { f ->
            // the same frosted glass as in the app: the soft painting, deepened so every word reads
            c.save(); clipCard(c, w, h, r)
            val sc = max(w / f.width, h / f.height)
            val iw = f.width * sc; val ih = f.height * sc
            c.drawBitmap(f, null, RectF((w - iw) / 2, -ih * 0.18f, (w + iw) / 2, ih * 0.82f), Paint(Paint.FILTER_BITMAP_FLAG))
            c.drawRect(box, Paint().apply { shader = LinearGradient(0f, 0f, 0f, h, a(0xFF120A1C.toInt(), 0.52f), a(0xFF120A1C.toInt(), 0.74f), Shader.TileMode.CLAMP) })
            c.restore()
        }
        p.shader = LinearGradient(0f, 0f, 0f, h * 0.45f, a(Color.WHITE, 0.06f), a(Color.WHITE, 0f), Shader.TileMode.CLAMP)
        c.drawRoundRect(box, r, r, p)
        edge(c, w, h, r)
    }
    fun edge(c: Canvas, w: Float, h: Float, r: Float = 28f) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = 1f; color = a(Color.WHITE, 0.08f) }
        c.drawRoundRect(RectF(0.5f, 0.5f, w - 0.5f, h - 0.5f), r, r, p)
        // the lit top edge
        p.shader = LinearGradient(0f, 0f, w, 0f, intArrayOf(a(Color.WHITE, 0f), a(Color.WHITE, 0.16f), a(Color.WHITE, 0f)), null, Shader.TileMode.CLAMP)
        c.save()
        c.clipRect(0f, 0f, w, r)
        c.drawRoundRect(RectF(0.5f, 0.5f, w - 0.5f, h - 0.5f), r, r, p)
        c.restore()
    }
    /** Clip everything after this to the card's shape. */
    fun clipCard(c: Canvas, w: Float, h: Float, r: Float = 28f) {
        val path = Path().apply { addRoundRect(RectF(0f, 0f, w, h), r, r, Path.Direction.CW) }
        c.clipPath(path)
    }

    private var grainTile: Bitmap? = null
    /** The paintings' light grain. */
    fun grain(c: Canvas, w: Float, h: Float, alpha: Int = 11) {
        val tile = grainTile ?: Bitmap.createBitmap(128, 128, Bitmap.Config.ARGB_8888).also { bmp ->
            val r = java.util.Random(5)
            val px = IntArray(128 * 128) { val v = r.nextInt(256); Color.argb(255, v, v, v) }
            bmp.setPixels(px, 0, 128, 0, 0, 128, 128)
            grainTile = bmp
        }
        val p = Paint().apply { shader = BitmapShader(tile, Shader.TileMode.REPEAT, Shader.TileMode.REPEAT); this.alpha = alpha }
        c.drawRect(0f, 0f, w, h, p)
    }
    fun pill(c: Canvas, box: RectF, fill: Int, fill2: Int, stroke: Int, radius: Float = -1f) {
        val r = if (radius < 0) box.height() / 2 else radius
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.shader = LinearGradient(0f, box.top, 0f, box.bottom, fill, fill2, Shader.TileMode.CLAMP)
        c.drawRoundRect(box, r, r, p)
        p.shader = null
        p.style = Paint.Style.STROKE
        p.strokeWidth = 1f
        p.color = stroke
        c.drawRoundRect(box, r, r, p)
    }
    fun glow(c: Canvas, x: Float, y: Float, r: Float, color: Int, alpha: Float) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.shader = RadialGradient(x, y, r, intArrayOf(a(color, alpha), a(color, 0f)), floatArrayOf(0f, 0.65f), Shader.TileMode.CLAMP)
        c.drawCircle(x, y, r, p)
    }
    fun bar(c: Canvas, l: Float, r: Float, y: Float, frac: Float, color: Int) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = a(Color.WHITE, 0.08f) }
        c.drawRoundRect(RectF(l, y, r, y + 3f), 1.5f, 1.5f, p)
        p.color = color
        // RTL: progress grows from the right
        c.drawRoundRect(RectF(r - (r - l) * frac.coerceIn(0f, 1f), y, r, y + 3f), 1.5f, 1.5f, p)
    }
    /** A true crescent: the lit limb (half a circle) closed by the terminator (half an ellipse). */
    fun crescent(c: Canvas, x: Float, y: Float, r: Float, color: Int, soft: Boolean = true) {
        c.save()
        c.translate(x, y)
        c.rotate(if (soft) 31f else -20f)
        val path = Path().apply {
            moveTo(0f, -r)
            arcTo(RectF(-r, -r, r, r), -90f, 180f, false)
            arcTo(RectF(-r * 0.42f, -r, r * 0.42f, r), 90f, -180f, false)
            close()
        }
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.shader = RadialGradient(r * 0.6f, 0f, r * 1.2f, mix(color, Color.WHITE, 0.3f), color, Shader.TileMode.CLAMP)
        c.drawPath(path, p)
        c.restore()
    }

    // ---- the living sky (same keyframes as lib/widgets/live_sky.dart) ----
    class Look(val top: Int, val mid: Int, val hor: Int, val orb: Int, val glow: Float, val sun: Boolean, val x: Float, val el: Float)

    fun look(day: Day?, now: Long): Look {
        fun mm(k: String, fallback: Float): Float = day?.at(k)?.takeIf { it > 0 }?.let { minutesOf(it) } ?: fallback
        val fajr = mm("fajr", 300f); val sunrise = mm("sunrise", 390f); val dhuhr = mm("dhuhr", 703f); val asr = mm("asr", 876f); val maghrib = mm("maghrib", 1015f); val isha = mm("isha", 1097f)
        val m = minutesOf(now)
        val k = mutableListOf(
            floatArrayOf(0f) to intArrayOf(0x170e36, 0x2a1858, 0x4a2c7e, 0xece6ff) to 0.12f,
            floatArrayOf(fajr - 30) to intArrayOf(0x180e38, 0x2c1a5c, 0x512f84, 0xece6ff) to 0.12f,
            floatArrayOf(fajr) to intArrayOf(0x120a26, 0x2e1848, 0x86407a, 0xffa0b8) to 0.60f,
            floatArrayOf(sunrise) to intArrayOf(0x170e30, 0x3d2160, 0xc95f7c, 0xffb08a) to 0.85f,
            floatArrayOf(sunrise + 70) to intArrayOf(0x1b1236, 0x45296a, 0xb0668a, 0xffc896) to 0.78f,
            floatArrayOf(dhuhr) to intArrayOf(0x1c1236, 0x472d6c, 0xa06a8e, 0xffd9a8) to 0.78f,
            floatArrayOf(asr) to intArrayOf(0x1d1236, 0x4a2a6c, 0xb96f84, 0xffcf98) to 0.80f,
            floatArrayOf(maghrib - 20) to intArrayOf(0x1b0f32, 0x45205e, 0xd24f69, 0xff6e5e) to 0.95f,
            floatArrayOf(maghrib + 8) to intArrayOf(0x150b29, 0x2f1847, 0x7d2d5b, 0xff5c66) to 0.55f,
            floatArrayOf(isha) to intArrayOf(0x160d33, 0x2a1755, 0x4b2b7a, 0xece6ff) to 0.20f,
            floatArrayOf(1440f) to intArrayOf(0x170e36, 0x2a1858, 0x4a2c7e, 0xece6ff) to 0.12f,
        )
        for (i in 1 until k.size) if (k[i].first.first[0] <= k[i - 1].first.first[0]) k[i].first.first[0] = k[i - 1].first.first[0] + 0.5f
        var i = 0
        while (i < k.size - 2 && k[i + 1].first.first[0] <= m) i++
        val (a0, ga) = k[i]; val (b0, gb) = k[i + 1]
        val u = ((m - a0.first[0]) / (b0.first[0] - a0.first[0])).coerceIn(0f, 1f)
        val e = u * u * (3 - 2 * u)
        fun col(j: Int) = mix(0xFF000000.toInt() or a0.second[j], 0xFF000000.toInt() or b0.second[j], e)
        val sun: Boolean; val x: Float; val el: Float
        if (m >= fajr - 30 && m <= maghrib + 25) {
            sun = true
            val v = (m - sunrise) / (maghrib - sunrise)
            x = 0.64f + (0.36f - 0.64f) * v.coerceIn(-0.1f, 1.1f)
            el = if (v < 0) -0.2f + (m - fajr + 30) / (sunrise - fajr + 30) * 0.2f else if (v > 1) -(v - 1) * 1.4f else sin(PI * v).toFloat()
        } else {
            sun = false
            val nm = (if (m < fajr) m + 1440 else m) - isha
            val v = (nm / ((fajr + 1440) - isha)).coerceIn(0f, 1f)
            x = 0.68f + (0.32f - 0.68f) * v
            el = 0.35f + 0.45f * sin(PI * v).toFloat()
        }
        return Look(col(0), col(1), col(2), col(3), max(0.22f, ga + (gb - ga) * e), sun, x, el)
    }

    // ---- the app's own paintings (assets/sky/v2), the same one the app shows ----
    private val paintings = HashMap<Int, android.graphics.Bitmap?>()

    /** The painting for now: the owner's fixed one, or (on «تلقائي») the family of this hour. */
    fun painting(ctx: Context, d: Data?, now: Long): Pair<android.graphics.Bitmap, Float>? {
        val sky = d?.o?.optJSONObject("sky") ?: return null
        val n = sceneFor(sky, d, now)
        if (n !in 1..20) return null
        val crest = sky.optJSONObject("crest")?.optDouble("$n", 0.41)?.toFloat() ?: 0.41f
        val bmp = paintings.getOrPut(n) {
            try {
                ctx.assets.open("flutter_assets/assets/sky/v2/p%02d.webp".format(java.util.Locale.US, n)).use {
                    android.graphics.BitmapFactory.decodeStream(it, null, android.graphics.BitmapFactory.Options().apply { inSampleSize = 2 })
                }
            } catch (_: Exception) { null }
        } ?: return null
        return bmp to crest
    }

    private val frosts = HashMap<Int, Bitmap?>()
    /** The pre-blurred copy of the painting for now (assets/sky/v2/pNN_blur.webp). */
    fun frosted(ctx: Context, d: Data?, now: Long): Bitmap? {
        val sky = d?.o?.optJSONObject("sky") ?: return null
        val n = sceneFor(sky, d, now)
        if (n !in 1..20) return null
        return frosts.getOrPut(n) {
            try { ctx.assets.open("flutter_assets/assets/sky/v2/p%02d_blur.webp".format(java.util.Locale.US, n)).use { android.graphics.BitmapFactory.decodeStream(it) } } catch (_: Exception) { null }
        }
    }

    private fun sceneFor(sky: org.json.JSONObject, d: Data, now: Long): Int {
        val fixed = sky.optInt("fixed", 0)
        if (fixed != 0) return fixed
        val fam = sky.optJSONArray("fam") ?: return 0
        val day = d.dayOf(now)
        val f = if (day == null) 3 else when {
            now < day.at("fajr") -> 3
            now < day.at("sunrise") + 50 * 60_000L -> 0
            now < day.at("asr") -> 1
            now < day.at("isha") -> 2
            else -> 3
        }
        return fam.optInt(f, 3)
    }

    /** Draws the painting to cover the widget, its land line ([crest]) meeting [horizon]. */
    fun drawPainting(c: Canvas, w: Float, h: Float, bmp: android.graphics.Bitmap, crest: Float, horizon: Float) {
        val sc = max(w / bmp.width, h / bmp.height)
        val iw = bmp.width * sc; val ih = bmp.height * sc
        val top = (horizon - crest * ih).coerceIn(h - ih, 0f)
        val left = (w - iw) / 2
        c.drawBitmap(bmp, null, RectF(left, top, left + iw, top + ih), Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG))
    }

    /** The sky as a painting inside a widget: [hz] is the horizon's y, [rise] how high the orb climbs. */
    fun sky(c: Canvas, w: Float, h: Float, l: Look, hz: Float, rise: Float, orbR: Float) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.shader = LinearGradient(0f, 0f, 0f, hz * 1.1f, intArrayOf(l.top, l.mid, l.hor), floatArrayOf(0f, 0.6f, 1f), Shader.TileMode.CLAMP)
        c.drawRect(0f, 0f, w, h, p)
        val ox = l.x * w
        val oy = hz - l.el * rise
        val night = (1 - l.glow * 3.4f).coerceIn(0f, 1f)
        if (night > 0.02f) {
            val r = java.util.Random(11)
            val sp = Paint(Paint.ANTI_ALIAS_FLAG)
            for (s in 0 until 70) {
                val x = r.nextFloat() * w; val y = r.nextFloat().pow(1.5f) * hz * 0.9f; val z = r.nextFloat()
                var al = (if (z > 0.95f) 1f else 0.45f + r.nextFloat() * 0.35f) * night * (1 - (y / hz).pow(2) * 0.75f)
                if (!l.sun) al *= (hypot(x - ox, y - oy) / w / 0.22f).coerceIn(0.15f, 1f)
                sp.color = a(0xFFF4F0FF.toInt(), al)
                c.drawCircle(x, y, if (z > 0.95f) 1.3f else 0.6f, sp)
            }
        }
        p.shader = RadialGradient(ox, oy, w, intArrayOf(a(l.orb, 0.5f * l.glow), a(l.orb, 0.16f * l.glow), a(l.orb, 0f)), floatArrayOf(0f, 0.3f, 1f), Shader.TileMode.CLAMP)
        c.drawRect(0f, 0f, w, h, p)
        val hazeTop = hz - h * 0.18f
        p.shader = LinearGradient(0f, hazeTop, 0f, hz + 4f, a(l.hor, 0f), a(mix(l.hor, l.orb, 0.35f), 0.45f * l.glow + 0.1f), Shader.TileMode.CLAMP)
        c.drawRect(0f, hazeTop, w, hz + 4f, p)
        if (l.sun) {
            p.shader = RadialGradient(ox, oy, orbR * 2.6f, intArrayOf(a(l.orb, 0.42f), a(l.orb, 0.12f), a(l.orb, 0f)), floatArrayOf(0f, 0.45f, 1f), Shader.TileMode.CLAMP)
            c.drawCircle(ox, oy, orbR * 2.6f, p)
            p.shader = RadialGradient(ox, oy, orbR, intArrayOf(mix(l.orb, 0xFFFFFAF0.toInt(), 0.35f), a(l.orb, 0.98f), a(l.orb, 0.88f), a(l.orb, 0f)), floatArrayOf(0f, 0.62f, 0.88f, 1f), Shader.TileMode.CLAMP)
            c.drawCircle(ox, oy, orbR, p)
        } else {
            val mr = orbR * 0.47f
            p.shader = RadialGradient(ox, oy, mr * 5, intArrayOf(0x33E8E0FF, 0x33E8E0FF, 0x00E8E0FF), floatArrayOf(0f, 0.12f, 1f), Shader.TileMode.CLAMP)
            c.drawCircle(ox, oy, mr * 5, p)
            crescent(c, ox, oy, mr, 0xFFE6DEFA.toInt())
        }
        p.shader = null
        // two thin clouds, lit from the orb's side
        val lit = mix(l.orb, l.hor, 0.35f); val shade = mix(l.mid, NIGHT, 0.25f)
        for ((cx, cy, cw) in listOf(Triple(0.22f, 0.38f, 0.5f), Triple(0.74f, 0.62f, 0.42f))) {
            val x = cx * w; val y = cy * hz
            val near = (1 - hypot(x - ox, y - oy) / (w * 0.9f)).coerceIn(0f, 1f)
            val cp = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = a(mix(shade, lit, 0.35f + 0.65f * near), (0.5f * (0.55f + 0.45f * l.glow) * (0.45f + 0.55f * near)))
                maskFilter = BlurMaskFilter(w * 0.02f, BlurMaskFilter.Blur.NORMAL)
            }
            c.drawOval(RectF(x - cw * w / 2, y - h * 0.025f, x + cw * w / 2, y + h * 0.025f), cp)
        }
        // far domes, then the near dome with its rim of light
        val far = mix(mix(l.mid, l.hor, 0.45f), NIGHT, 0.35f)
        val fp = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = far; maskFilter = BlurMaskFilter(max(1f, w * 0.006f), BlurMaskFilter.Blur.NORMAL) }
        c.drawOval(RectF(-w * 1.35f, hz - h * 0.06f, w * 0.65f, hz + h * 0.8f), fp)
        c.drawOval(RectF(w * 0.35f, hz - h * 0.05f, w * 2.25f, hz + h * 0.8f), fp)
        val dome = RectF(-w * 0.5f, hz - h * 0.09f, w * 1.5f, hz + h * 1.2f)
        val np = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(0f, dome.top, 0f, h, intArrayOf(mix(mix(l.mid, NIGHT, 0.5f), l.orb, 0.06f * l.glow), mix(l.mid, NIGHT, 0.75f), NIGHT), floatArrayOf(0f, 0.3f, 1f), Shader.TileMode.CLAMP)
            maskFilter = BlurMaskFilter(max(0.8f, w * 0.004f), BlurMaskFilter.Blur.NORMAL)
        }
        c.drawOval(dome, np)
        val rim = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE; strokeWidth = max(1.2f, w * 0.008f)
            shader = RadialGradient(ox, oy, w * 0.75f, a(l.orb, 0.55f * l.glow), a(l.orb, 0f), Shader.TileMode.CLAMP)
            maskFilter = BlurMaskFilter(max(0.6f, w * 0.004f), BlurMaskFilter.Blur.NORMAL)
        }
        c.drawArc(dome, 194f, 152f, false, rim)
    }

    // ---- small shared pieces ----
    fun dots(c: Canvas, cx: Float, cy: Float, r: Float, n: Int, on: Int, accent: Int) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        for (i in 0 until n) {
            val ang = -PI / 2 - i * 2 * PI / n // counter-clockwise from the top (right to left)
            val x = cx + r * cos(ang).toFloat(); val y = cy + r * sin(ang).toFloat()
            val lit = i < on
            if (i == on - 1) {
                glow(c, x, y, 10f, accent, 0.55f)
                p.color = accent; c.drawCircle(x, y, 4.6f, p)
            } else {
                p.color = if (lit) LILAC else a(Color.WHITE, 0.12f)
                c.drawCircle(x, y, if (lit) 3.8f else 3.1f, p)
            }
        }
    }

    fun check(c: Canvas, cx: Float, cy: Float, s: Float, color: Int) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = 1.8f; this.color = color; strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND }
        val path = Path().apply { moveTo(cx - s * 0.32f, cy + s * 0.03f); lineTo(cx - s * 0.08f, cy + s * 0.27f); lineTo(cx + s * 0.36f, cy - s * 0.24f) }
        c.drawPath(path, p)
    }

    fun dash(): DashPathEffect = DashPathEffect(floatArrayOf(2f, 5f), 0f)

    fun counted(n: Int): String = when {
        n <= 1 -> "مرة واحدة"
        n == 2 -> "مرتين"
        n in 3..10 -> "$n مرات"
        n == 100 -> "مئة مرة"
        else -> "$n مرة"
    }

    fun clampF(v: Float, lo: Float, hi: Float) = min(hi, max(lo, v))
}
