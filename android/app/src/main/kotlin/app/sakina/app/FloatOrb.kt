package app.sakina.app

import android.animation.ValueAnimator
import android.content.Context
import android.content.Intent
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.hypot
import kotlin.math.min

/**
 * «السبحة العائمة»: the moon of Sakina floating over any app. A tap counts one dhikr (a light tick),
 * the moon fills with candle light as the round goes on and pulses when it's complete. Drag it
 * anywhere (it settles at the nearest edge), drag it onto the × at the bottom to close it.
 * A long press opens a small card: the dhikr, the round (33 / 100 / 1000), the next prayer,
 * stop the recitation if one is playing, open Sakina, close.
 * In the last 15 minutes before an adhan a thin ring around the moon counts down.
 *
 * No service runs: a visible overlay keeps the process alive by itself (perceptible), so the Play
 * build needs no foreground-service declaration. Counts are kept here and handed to the app's
 * tasbih total when it opens (drain).
 *
 * Config from Dart (prefs "sakina_float", key cfg): {presets: [{t: text, n: round}]}
 */
object FloatOrb {
    private const val PREFS = "sakina_float"
    private var orb: OrbView? = null
    private var orbLp: WindowManager.LayoutParams? = null
    private var panel: View? = null
    private var trash: View? = null
    private val main = Handler(Looper.getMainLooper())

    /** Set by Dart while a recitation is playing, so the card can offer to stop it. */
    var reciting = false

    /** Calls back into the running app (stop the recitation, …); null when the app isn't running. */
    var call: ((String) -> Unit)? = null

    fun canDraw(ctx: Context) = Settings.canDrawOverlays(ctx)
    val shown get() = orb != null

    private fun sp(ctx: Context) = ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun configure(ctx: Context, json: String) {
        sp(ctx).edit().putString("cfg", json).apply()
        orb?.invalidate()
    }

    private fun presets(ctx: Context): JSONArray =
        try { JSONObject(sp(ctx).getString("cfg", "{}") ?: "{}").optJSONArray("presets") ?: JSONArray() } catch (_: Exception) { JSONArray() }

    private fun dhikr(ctx: Context): String {
        val p = presets(ctx)
        if (p.length() == 0) return "سُبْحَانَ اللهِ"
        return p.optJSONObject(sp(ctx).getInt("idx", 0) % p.length())?.optString("t") ?: "سُبْحَانَ اللهِ"
    }

    /** Tasbih counted on the moon since the app last took them. */
    fun drain(ctx: Context): Int {
        val s = sp(ctx)
        val n = s.getInt("added", 0)
        s.edit().putInt("added", 0).apply()
        return n
    }

    private fun font(ctx: Context): Typeface? = try { Typeface.createFromAsset(ctx.assets, "flutter_assets/assets/fonts/IBMPlexSansArabic-Regular.ttf") } catch (_: Exception) { null }

    private fun dp(ctx: Context, v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, ctx.resources.displayMetrics)

    private fun type() = if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE

    fun digits(n: Int) = n.toString().map { if (it in '0'..'9') '٠' + (it - '0') else it }.joinToString("")

    /** The next prayer from the home-screen widget's list: (name, epoch ms), or null. */
    private fun nextPrayer(ctx: Context): Pair<String, Long>? {
        val raw = ctx.getSharedPreferences("sakina_widget", Context.MODE_PRIVATE).getString("data", null) ?: return null
        val now = System.currentTimeMillis()
        return try {
            val a = JSONArray(raw)
            (0 until a.length()).map { a.getJSONObject(it) }.map { it.optString("n") to it.optLong("t") }.firstOrNull { it.second > now }
        } catch (_: Exception) { null }
    }

    private fun buzz(ctx: Context, strong: Boolean) {
        try {
            val v = if (Build.VERSION.SDK_INT >= 31) ctx.getSystemService(VibratorManager::class.java).defaultVibrator else @Suppress("DEPRECATION") ctx.getSystemService(Vibrator::class.java)
            if (Build.VERSION.SDK_INT >= 26) {
                v.vibrate(if (strong) VibrationEffect.createWaveform(longArrayOf(0, 60, 80, 60), -1) else VibrationEffect.createOneShot(12, 120))
            }
        } catch (_: Exception) {}
    }

    fun show(ctx0: Context) {
        val ctx = ctx0.applicationContext
        if (orb != null || !canDraw(ctx)) return
        val wm = ctx.getSystemService(WindowManager::class.java)
        val s = sp(ctx)
        val size = dp(ctx, 62f).toInt()
        val dm = ctx.resources.displayMetrics
        val v = OrbView(ctx)
        val lp = WindowManager.LayoutParams(size, size, type(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS, PixelFormat.TRANSLUCENT).apply {
            gravity = Gravity.TOP or Gravity.START
            x = s.getInt("x", dm.widthPixels - size - dp(ctx, 8f).toInt())
            y = s.getInt("y", (dm.heightPixels * 0.42).toInt())
        }
        try {
            wm.addView(v, lp)
        } catch (_: Exception) { return }
        orb = v; orbLp = lp
        v.alpha = 0f; v.scaleX = 0.6f; v.scaleY = 0.6f
        v.animate().alpha(1f).scaleX(1f).scaleY(1f).setDuration(320).start()
        tick()
    }

    /** Every 30 s while shown: the countdown ring before the adhan. */
    private fun tick() {
        main.removeCallbacksAndMessages("tick")
        val o = orb ?: return
        o.invalidate()
        main.postAtTime({ tick() }, "tick", android.os.SystemClock.uptimeMillis() + 30000)
    }

    fun hide(ctx0: Context) {
        val ctx = ctx0.applicationContext
        val wm = ctx.getSystemService(WindowManager::class.java)
        closePanel(ctx)
        for (v in listOf(orb, trash)) if (v != null) try { wm.removeView(v) } catch (_: Exception) {}
        orb = null; trash = null; orbLp = null
        main.removeCallbacksAndMessages("tick")
        sp(ctx).edit().putBoolean("closedByHand", true).apply()
    }

    /** True once the owner closed the moon from the × (the app then shows its switch as off). */
    fun closedByHand(ctx: Context): Boolean {
        val s = sp(ctx)
        val v = s.getBoolean("closedByHand", false)
        if (v) s.edit().putBoolean("closedByHand", false).apply()
        return v
    }

    private fun count(ctx: Context) {
        val s = sp(ctx)
        val target = s.getInt("target", 33)
        var n = s.getInt("n", 0) + 1
        val done = n >= target
        if (done) n = 0
        s.edit().putInt("n", n).putInt("added", s.getInt("added", 0) + 1).apply()
        val o = orb ?: return
        if (done) {
            buzz(ctx, true)
            o.animate().scaleX(1.18f).scaleY(1.18f).setDuration(140).withEndAction { o.animate().scaleX(1f).scaleY(1f).setDuration(220).start() }.start()
        } else {
            o.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
            buzz(ctx, false)
        }
        o.invalidate()
        (panel as? LinearLayout)?.let { closePanel(ctx); openPanel(ctx) }
    }

    // ── the moon ──────────────────────────────────────────────────────────────────────────────
    private class OrbView(val c: Context) : View(c) {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        private val face = font(c)
        private var downX = 0f; private var downY = 0f; private var lpX = 0; private var lpY = 0
        private var dragging = false; private var longPressed = false
        private val slop = ViewConfiguration.get(c).scaledTouchSlop
        private val long = Runnable { longPressed = true; performHapticFeedback(HapticFeedbackConstants.LONG_PRESS); openPanel(c) }

        override fun onDraw(cv: Canvas) {
            val w = width.toFloat(); val r = w / 2f - dp(c, 5f); val cx = w / 2f; val cy = w / 2f
            val s = sp(c)
            val target = s.getInt("target", 33); val n = s.getInt("n", 0)
            // glass body
            paint.style = Paint.Style.FILL
            paint.shader = RadialGradient(cx, cy - r * 0.4f, r * 1.4f, intArrayOf(0xF5341C4C.toInt(), 0xF5140A22.toInt()), null, Shader.TileMode.CLAMP)
            cv.drawCircle(cx, cy, r, paint)
            // the moon rising: candle light fills from below as the round goes on
            val f = (n.toFloat() / target).coerceIn(0f, 1f)
            if (f > 0f) {
                cv.save()
                cv.clipPath(Path().apply { addCircle(cx, cy, r, Path.Direction.CW) })
                val top = cy + r - 2 * r * f
                paint.shader = LinearGradient(0f, top, 0f, cy + r, intArrayOf(0xCCF2B27A.toInt(), 0xCCB8476E.toInt()), null, Shader.TileMode.CLAMP)
                cv.drawRect(0f, top, w, w, paint)
                cv.restore()
            }
            paint.shader = null
            // rim
            paint.style = Paint.Style.STROKE; paint.strokeWidth = dp(c, 1f); paint.color = 0x66FFC48A
            cv.drawCircle(cx, cy, r, paint)
            // the last 15 minutes before an adhan: a thin ring that empties
            nextPrayer(c)?.let { (_, t) ->
                val left = t - System.currentTimeMillis()
                if (left in 1..15 * 60_000L) {
                    paint.strokeWidth = dp(c, 2f); paint.color = 0xFFFFC48A.toInt(); paint.strokeCap = Paint.Cap.ROUND
                    val rr = r + dp(c, 3f)
                    cv.drawArc(RectF(cx - rr, cy - rr, cx + rr, cy + rr), -90f, 360f * left / (15 * 60_000f), false, paint)
                }
            }
            // the count, and the round under it
            paint.style = Paint.Style.FILL; paint.color = 0xFFF5F1FA.toInt(); paint.textAlign = Paint.Align.CENTER
            paint.typeface = face
            paint.textSize = dp(c, if (n >= 100) 15f else 18f)
            cv.drawText(digits(n), cx, cy + dp(c, 4f), paint)
            paint.textSize = dp(c, 8.5f); paint.color = 0xB3F5F1FA.toInt()
            cv.drawText(digits(target), cx, cy + dp(c, 16f), paint)
        }

        override fun onTouchEvent(e: MotionEvent): Boolean {
            val lp = orbLp ?: return false
            val wm = c.getSystemService(WindowManager::class.java)
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    downX = e.rawX; downY = e.rawY; lpX = lp.x; lpY = lp.y; dragging = false; longPressed = false
                    postDelayed(long, 450)
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = e.rawX - downX; val dy = e.rawY - downY
                    if (!dragging && !longPressed && hypot(dx, dy) > slop * 1.5f) { dragging = true; removeCallbacks(long); closePanel(c); showTrash(c) }
                    if (dragging) {
                        lp.x = lpX + dx.toInt(); lp.y = lpY + dy.toInt()
                        try { wm.updateViewLayout(this, lp) } catch (_: Exception) {}
                        trash?.let { t -> val hot = overTrash(c, e.rawX, e.rawY); t.scaleX = if (hot) 1.25f else 1f; t.scaleY = t.scaleX }
                    }
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    removeCallbacks(long)
                    if (dragging) {
                        val drop = overTrash(c, e.rawX, e.rawY)
                        hideTrash(c)
                        if (drop) { hide(c); return true }
                        settle(c)
                    } else if (!longPressed && e.actionMasked == MotionEvent.ACTION_UP) count(c)
                }
            }
            return true
        }
    }

    /** After a drag the moon settles at the nearest side, and remembers where it was. */
    private fun settle(ctx: Context) {
        val o = orb ?: return; val lp = orbLp ?: return
        val wm = ctx.getSystemService(WindowManager::class.java)
        val dm = ctx.resources.displayMetrics
        val edge = dp(ctx, 6f).toInt()
        val to = if (lp.x + o.width / 2 < dm.widthPixels / 2) edge else dm.widthPixels - o.width - edge
        lp.y = lp.y.coerceIn(dp(ctx, 40f).toInt(), dm.heightPixels - o.height - dp(ctx, 60f).toInt())
        ValueAnimator.ofInt(lp.x, to).setDuration(220).apply {
            addUpdateListener { lp.x = it.animatedValue as Int; try { wm.updateViewLayout(o, lp) } catch (_: Exception) {} }
            start()
        }
        sp(ctx).edit().putInt("x", to).putInt("y", lp.y).apply()
    }

    // ── the × to close ────────────────────────────────────────────────────────────────────────
    private fun showTrash(ctx: Context) {
        if (trash != null) return
        val wm = ctx.getSystemService(WindowManager::class.java)
        val size = dp(ctx, 54f).toInt()
        val t = TextView(ctx).apply {
            text = "✕"; gravity = Gravity.CENTER; setTextColor(0xFFF5F1FA.toInt()); setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
            background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(0xE62A1740.toInt()); setStroke(dp(ctx, 1f).toInt(), 0x66FFC48A) }
        }
        val lp = WindowManager.LayoutParams(size, size, type(), WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE, PixelFormat.TRANSLUCENT).apply {
            gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL; y = dp(ctx, 56f).toInt()
        }
        try { wm.addView(t, lp); trash = t; t.alpha = 0f; t.animate().alpha(1f).setDuration(180).start() } catch (_: Exception) {}
    }

    private fun hideTrash(ctx: Context) {
        trash?.let { try { ctx.getSystemService(WindowManager::class.java).removeView(it) } catch (_: Exception) {} }
        trash = null
    }

    private fun overTrash(ctx: Context, x: Float, y: Float): Boolean {
        val dm = ctx.resources.displayMetrics
        val cx = dm.widthPixels / 2f; val cy = dm.heightPixels - dp(ctx, 56f + 27f)
        return hypot(x - cx, y - cy) < dp(ctx, 70f)
    }

    // ── the card (long press) ─────────────────────────────────────────────────────────────────
    private fun closePanel(ctx: Context) {
        panel?.let { try { ctx.getSystemService(WindowManager::class.java).removeView(it) } catch (_: Exception) {} }
        panel = null
    }

    private fun openPanel(ctx: Context) {
        if (panel != null) { closePanel(ctx); return }
        val o = orb ?: return; val olp = orbLp ?: return
        val wm = ctx.getSystemService(WindowManager::class.java)
        val s = sp(ctx)
        val face = font(ctx)
        val d = { v: Float -> dp(ctx, v).toInt() }
        fun label(text: String, size: Float, color: Int = 0xFFF5F1FA.toInt()) = TextView(ctx).apply {
            this.text = text; setTextColor(color); setTextSize(TypedValue.COMPLEX_UNIT_SP, size); typeface = face
            textDirection = View.TEXT_DIRECTION_RTL; gravity = Gravity.START
        }
        fun chip(text: String, on: Boolean, tap: () -> Unit) = label(text, 13.5f, if (on) 0xFF1A0F28.toInt() else 0xFFF5F1FA.toInt()).apply {
            gravity = Gravity.CENTER
            setPadding(d(12f), d(7f), d(12f), d(7f))
            background = GradientDrawable().apply { cornerRadius = dp(ctx, 14f); setColor(if (on) 0xFFFFC48A.toInt() else 0x22FFFFFF); setStroke(d(1f), 0x33FFC48A) }
            setOnClickListener { tap() }
        }
        fun row(vararg vs: View) = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL; layoutDirection = View.LAYOUT_DIRECTION_RTL
            for ((i, v) in vs.withIndex()) addView(v, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply { if (i > 0) marginStart = d(6f) })
        }
        fun refresh() { closePanel(ctx); o.invalidate(); openPanel(ctx) }

        val box = LinearLayout(ctx).apply {
            orientation = LinearLayout.VERTICAL; layoutDirection = View.LAYOUT_DIRECTION_RTL
            setPadding(d(16f), d(14f), d(16f), d(14f))
            background = GradientDrawable().apply { cornerRadius = dp(ctx, 22f); colors = intArrayOf(0xF62A1740.toInt(), 0xF6160C24.toInt()); setStroke(d(1f), 0x55FFC48A) }
            elevation = dp(ctx, 8f)
        }
        val gap = { h: Float -> View(ctx).also { box.addView(it, LinearLayout.LayoutParams(1, d(h))) } }
        val target = s.getInt("target", 33)
        box.addView(label(dhikr(ctx), 17f).apply { setLineSpacing(0f, 1.2f) })
        box.addView(label("${digits(s.getInt("n", 0))} من ${digits(target)}", 12f, 0xB3F5F1FA.toInt()))
        gap(10f)
        box.addView(row(
            chip("الذكر اللي بعده", false) { val p = presets(ctx); val i = (s.getInt("idx", 0) + 1) % maxOf(1, p.length()); val r = p.optJSONObject(i)?.optInt("n", 0) ?: 0; s.edit().putInt("idx", i).putInt("n", 0).apply { if (r > 0) putInt("target", r) }.apply(); refresh() },
            chip("صفّر", false) { s.edit().putInt("n", 0).apply(); refresh() },
        ))
        gap(6f)
        box.addView(row(*listOf(33, 100, 1000).map { r -> chip(digits(r), r == target) { s.edit().putInt("target", r).putInt("n", minOf(s.getInt("n", 0), r - 1)).apply(); refresh() } }.toTypedArray()))
        nextPrayer(ctx)?.let { (name, t) ->
            val m = ((t - System.currentTimeMillis()) / 60000).toInt()
            val text = if (m < 60) "$name بعد ${maxOf(1, m).let { when (it) { 1 -> "دقيقة"; 2 -> "دقيقتين"; in 3..10 -> "${digits(it)} دقايق"; else -> "${digits(it)} دقيقة" } }}" else "$name بعد ${digits(m / 60)} س و${digits(m % 60)} د"
            gap(12f); box.addView(label(text, 13.5f, 0xFFFFC48A.toInt()))
        }
        gap(10f)
        val bottom = mutableListOf<View>()
        if (reciting && call != null) bottom.add(chip("وقّف التلاوة", false) { call?.invoke("stopRecitation"); reciting = false; refresh() })
        bottom.add(chip("افتح سكينة", false) {
            closePanel(ctx)
            ctx.startActivity(Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT))
        })
        bottom.add(chip("اقفلها", false) { hide(ctx) })
        box.addView(row(*bottom.toTypedArray()))

        val dm = ctx.resources.displayMetrics
        val w = min(d(280f), dm.widthPixels - d(24f))
        val lp = WindowManager.LayoutParams(w, WindowManager.LayoutParams.WRAP_CONTENT, type(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH, PixelFormat.TRANSLUCENT).apply {
            gravity = Gravity.TOP or Gravity.START
            val left = olp.x + o.width / 2 < dm.widthPixels / 2
            x = if (left) olp.x + o.width + d(8f) else olp.x - w - d(8f)
            x = x.coerceIn(d(8f), dm.widthPixels - w - d(8f))
            y = (olp.y - d(40f)).coerceIn(d(40f), dm.heightPixels - d(360f))
        }
        box.setOnTouchListener { _, e -> if (e.actionMasked == MotionEvent.ACTION_OUTSIDE) { closePanel(ctx); true } else false }
        try {
            wm.addView(box, lp); panel = box
            box.alpha = 0f; box.translationY = d(8f).toFloat()
            box.animate().alpha(1f).translationY(0f).setDuration(200).start()
        } catch (_: Exception) {}
    }
}
