package app.sakina.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.widget.RemoteViews
import org.json.JSONArray

/** Home-screen widget: the next prayer, its adhan time, and a live countdown (system chronometer). */
class SakinaWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        render(context, manager, ids)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_REFRESH) refreshAll(context)
    }

    companion object {
        const val ACTION_REFRESH = "app.sakina.app.WIDGET_REFRESH"
        private const val PREFS = "sakina_widget"

        fun save(context: Context, json: String) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString("data", json).apply()
            refreshAll(context)
        }

        fun refreshAll(context: Context) {
            val m = AppWidgetManager.getInstance(context)
            val ids = m.getAppWidgetIds(ComponentName(context, SakinaWidget::class.java))
            if (ids.isNotEmpty()) render(context, m, ids)
        }

        private fun render(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("data", "[]") ?: "[]"
            val arr = try { JSONArray(raw) } catch (_: Exception) { JSONArray() }
            val now = System.currentTimeMillis()
            var name = "سكينة"
            var time = "افتح التطبيق مرة"
            var target = 0L
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                if (o.getLong("t") > now) { name = o.getString("n"); time = "الأذان " + o.getString("s"); target = o.getLong("t"); break }
            }
            val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            for (id in ids) {
                val v = RemoteViews(context.packageName, R.layout.sakina_widget)
                v.setTextViewText(R.id.w_name, name)
                v.setTextViewText(R.id.w_time, time)
                if (target > 0) {
                    v.setChronometer(R.id.w_count, SystemClock.elapsedRealtime() + (target - now), null, true)
                    v.setChronometerCountDown(R.id.w_count, true)
                }
                v.setOnClickPendingIntent(R.id.w_root, open)
                manager.updateAppWidget(id, v)
            }
            // wake up right after the prayer to show the next one
            if (target > 0) {
                val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                val pi = PendingIntent.getBroadcast(context, 7, Intent(context, SakinaWidget::class.java).setAction(ACTION_REFRESH), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
                am.set(AlarmManager.RTC, target + 1500, pi)
            }
        }
    }
}
