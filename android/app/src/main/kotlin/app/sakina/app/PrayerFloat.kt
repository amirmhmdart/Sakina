package app.sakina.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.view.Gravity
import android.view.WindowManager
import android.widget.TextView
import org.json.JSONObject

/** A separate prayer clock. Its boundary alarm never wakes the device. */
object PrayerFloat {
    private const val WINDOW = 10 * 60_000L
    private const val ENABLED = "prayer_float_enabled"
    private val main = Handler(Looper.getMainLooper())
    private var view: TextView? = null
    private var observing = false
    private val screen = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context, intent: Intent) = refresh(ctx)
    }

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(HomeWidgets.PREFS, Context.MODE_PRIVATE)

    fun set(ctx: Context, enabled: Boolean) {
        prefs(ctx).edit().putBoolean(ENABLED, enabled).apply()
        refresh(ctx)
    }

    fun refresh(context: Context) {
        val ctx = context.applicationContext
        main.removeCallbacksAndMessages(null)
        val alarm = ctx.getSystemService(AlarmManager::class.java)
        val pending = PendingIntent.getBroadcast(ctx, 14310, Intent(ctx, PrayerFloatReceiver::class.java), PendingIntent.FLAG_IMMUTABLE)
        alarm.cancel(pending)
        val enabled = prefs(ctx).getBoolean(ENABLED, false) && FloatOrb.canDraw(ctx)
        if (enabled && !observing) {
            val filter = IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_ON)
                addAction(Intent.ACTION_SCREEN_OFF)
            }
            if (Build.VERSION.SDK_INT >= 33) ctx.registerReceiver(screen, filter, Context.RECEIVER_NOT_EXPORTED)
            else ctx.registerReceiver(screen, filter)
            observing = true
        } else if (!enabled && observing) {
            ctx.unregisterReceiver(screen)
            observing = false
        }
        if (!enabled) {
            hide(ctx)
            return
        }

        val now = System.currentTimeMillis()
        val slots = runCatching {
            val days = JSONObject(prefs(ctx).getString("data2", "{}").orEmpty()).getJSONArray("days")
            buildList {
                for (d in 0 until days.length()) {
                    val prayers = days.getJSONObject(d).getJSONArray("p")
                    for (p in 0 until prayers.length()) {
                        val prayer = prayers.getJSONArray(p)
                        if (prayer.getString(0) != "sunrise") add(prayer.getString(1) to prayer.getLong(2))
                    }
                }
            }
        }.getOrDefault(emptyList())
        val slot = slots.firstOrNull { now >= it.second - WINDOW && now < it.second + WINDOW }
        val next = slot?.second?.plus(WINDOW) ?: slots.firstOrNull { it.second - WINDOW > now }?.second?.minus(WINDOW)
        if (next != null) try {
            alarm.setExact(AlarmManager.RTC, next, pending)
        } catch (_: SecurityException) {
            alarm.set(AlarmManager.RTC, next, pending)
        }

        if (slot == null || !ctx.getSystemService(PowerManager::class.java).isInteractive) {
            hide(ctx)
            return
        }
        fun render() {
            val difference = slot.second - System.currentTimeMillis()
            if (difference <= -WINDOW || difference > WINDOW) {
                refresh(ctx)
                return
            }
            val second = if (difference > 0) (difference + 999) / 1000 else -difference / 1000
            val time = "${FloatOrb.digits((second / 60).toInt())}:${FloatOrb.digits((second % 60).toInt()).padStart(2, '٠')}"
            show(ctx, "${slot.first}\n${if (difference > 0) "−" else "+"}$time")
            if (view != null) main.postDelayed({ render() }, 1000)
        }
        render()
    }

    private fun hide(ctx: Context) {
        view?.let { runCatching { ctx.getSystemService(WindowManager::class.java).removeView(it) } }
        view = null
    }

    private fun show(ctx: Context, label: String) {
        view?.let { it.text = label; return }
        val density = ctx.resources.displayMetrics.density
        val size = (70 * density).toInt()
        val bubble = TextView(ctx).apply {
            text = label
            gravity = Gravity.CENTER
            setTextColor(Color.rgb(255, 235, 208))
            textSize = 13f
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.rgb(42, 25, 52))
                setStroke(density.toInt().coerceAtLeast(1), Color.rgb(255, 196, 138))
            }
        }
        val params = WindowManager.LayoutParams(size, size, WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE, PixelFormat.TRANSLUCENT).apply {
            gravity = Gravity.TOP or Gravity.END
            x = (8 * density).toInt()
            y = (105 * density).toInt()
        }
        runCatching { ctx.getSystemService(WindowManager::class.java).addView(bubble, params) }
            .onSuccess { view = bubble }
    }
}

class PrayerFloatReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = PrayerFloat.refresh(context)
}
