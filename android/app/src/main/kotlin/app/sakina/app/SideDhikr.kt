package app.sakina.app

import android.animation.ObjectAnimator
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/**
 * «أذكار على جنب الشاشة»: a small card slides in at the side of the screen, over whatever app is open,
 * shows one dhikr and slides away by itself (after a time that follows its length) or when tapped.
 *
 * Light on purpose: no service runs. One alarm wakes a receiver, which shows the card only if the
 * screen is on and Sakina may draw over other apps, then sets the next alarm. Nothing at all happens
 * outside the hours the owner chose, or with the screen off.
 *
 * Config (from Dart, prefs "sakina_side"): {on, every (s), from, to (minutes of the day),
 * pool: [text], morning: {from, to (epoch ms), items: [text]}, evening: {...}}
 */
object SideDhikr {
    private const val PREFS = "sakina_side"
    const val ACTION = "app.sakina.app.SIDE_DHIKR"

    fun configure(ctx: Context, json: String) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString("cfg", json).apply()
        arm(ctx, first = true)
    }

    private fun cfg(ctx: Context): JSONObject? = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("cfg", null)?.let { try { JSONObject(it) } catch (_: Exception) { null } }

    fun canDraw(ctx: Context) = Settings.canDrawOverlays(ctx)

    fun arm(ctx: Context, first: Boolean = false) {
        val am = ctx.getSystemService(AlarmManager::class.java)
        val pi = PendingIntent.getBroadcast(ctx, 7301, Intent(ctx, SideDhikrReceiver::class.java).setAction(ACTION), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        am.cancel(pi)
        val c = cfg(ctx) ?: return
        if (!c.optBoolean("on", false)) return
        val every = c.optLong("every", 300).coerceAtLeast(30) * 1000
        var at = System.currentTimeMillis() + if (first) 15000 else every
        // outside the chosen hours: sleep until they start
        val from = c.optInt("from", 8 * 60)
        val to = c.optInt("to", 22 * 60)
        val cal = Calendar.getInstance().apply { timeInMillis = at }
        val m = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        val inside = if (from <= to) m in from until to else (m >= from || m < to)
        if (!inside) {
            cal.set(Calendar.HOUR_OF_DAY, from / 60); cal.set(Calendar.MINUTE, from % 60); cal.set(Calendar.SECOND, 0)
            if (cal.timeInMillis <= at) cal.add(Calendar.DAY_OF_YEAR, 1)
            at = cal.timeInMillis
        }
        // inexact is fine (a few seconds late is nothing here) and kinder to the battery
        am.setAndAllowWhileIdle(AlarmManager.RTC, at, pi)
    }

    /** The next text: the morning / evening adhkar in order inside their windows, otherwise the pool in turn. */
    private fun next(ctx: Context, c: JSONObject): String? {
        val sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        for (k in listOf("morning", "evening")) {
            val w = c.optJSONObject(k) ?: continue
            if (now in w.optLong("from")..w.optLong("to")) {
                val items = w.optJSONArray("items") ?: JSONArray()
                val key = "i_${k}_${w.optLong("from")}"
                val i = sp.getInt(key, 0)
                if (i < items.length()) {
                    sp.edit().putInt(key, i + 1).apply()
                    return items.optString(i)
                }
            }
        }
        val pool = c.optJSONArray("pool") ?: return null
        if (pool.length() == 0) return null
        val i = sp.getInt("i_pool", 0) % pool.length()
        sp.edit().putInt("i_pool", i + 1).apply()
        return pool.optString(i)
    }

    fun show(ctx: Context) {
        val c = cfg(ctx) ?: return
        val pm = ctx.getSystemService(PowerManager::class.java)
        if (!c.optBoolean("on", false) || !pm.isInteractive || !canDraw(ctx)) return
        val text = next(ctx, c) ?: return
        val wm = ctx.getSystemService(WindowManager::class.java)
        val dp = { v: Float -> TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, ctx.resources.displayMetrics) }
        val tv = TextView(ctx).apply {
            this.text = text
            setTextColor(0xFFF5F1FA.toInt())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            setLineSpacing(0f, 1.25f)
            textDirection = View.TEXT_DIRECTION_RTL
            maxLines = 5
            setPadding(dp(16f).toInt(), dp(12f).toInt(), dp(16f).toInt(), dp(12f).toInt())
            background = GradientDrawable().apply {
                cornerRadius = dp(20f)
                colors = intArrayOf(0xF22A1740.toInt(), 0xF2160C24.toInt())
                setStroke(dp(1f).toInt(), 0x55FFC48A)
            }
            elevation = dp(6f)
        }
        val lp = WindowManager.LayoutParams(
            (ctx.resources.displayMetrics.widthPixels * 0.72).toInt(),
            WindowManager.LayoutParams.WRAP_CONTENT,
            if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.END or Gravity.CENTER_VERTICAL
            x = dp(10f).toInt()
            y = -dp(120f).toInt()
        }
        val main = Handler(Looper.getMainLooper())
        var gone = false
        val dismiss = Runnable {
            if (gone) return@Runnable
            gone = true
            ObjectAnimator.ofFloat(tv, "alpha", 1f, 0f).setDuration(350).apply {
                addListener(object : android.animation.AnimatorListenerAdapter() {
                    override fun onAnimationEnd(a: android.animation.Animator) { try { wm.removeView(tv) } catch (_: Exception) {} }
                })
                start()
            }
        }
        tv.setOnClickListener { dismiss.run() }
        try {
            tv.alpha = 0f
            tv.translationX = dp(40f)
            wm.addView(tv, lp)
            tv.animate().alpha(1f).translationX(0f).setDuration(380).start()
            // reading time: about half a second a word, between 4 and 14 seconds
            val words = text.split(' ').size
            main.postDelayed(dismiss, (words * 480L).coerceIn(4000L, 14000L))
        } catch (_: Exception) {}
    }
}

class SideDhikrReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            SideDhikr.ACTION -> {
                SideDhikr.show(ctx)
                SideDhikr.arm(ctx)
            }
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> SideDhikr.arm(ctx, first = true)
        }
    }
}
