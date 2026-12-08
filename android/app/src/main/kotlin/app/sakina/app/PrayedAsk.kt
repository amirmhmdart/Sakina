package app.sakina.app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import org.json.JSONArray
import org.json.JSONObject

/**
 * «صلّيت؟»: the app asks so you don't have to remember to mark it.
 *  - «ask»: after the iqama, if the prayer isn't marked yet, a quiet note with «صلّيت ✓» and
 *    «ذكّرني بعد 15 د». At most two asks per prayer a day.
 *  - «recap»: two hours after isha, one note listing what's still unmarked today, «صلّيتهم ✓».
 * Every note checks at the moment it fires whether the prayer was marked meanwhile (in the app, a
 * notification button, a widget or the watch), so it never asks about a prayer already marked.
 * Plan from Flutter: {"items":[{t, kind:"ask"|"recap"|"end", prayer, name, prayers:{fajr:"الفجر",…}}]}.
 */
object PrayedAsk {
    private const val ACTION_FIRE = "app.sakina.app.ASK_FIRE"
    const val ACTION_PRAYED = "app.sakina.app.ASK_PRAYED"
    const val ACTION_SNOOZE = "app.sakina.app.ASK_SNOOZE"
    private const val CH = "prayed_ask"
    private const val MAX = 50
    private const val END = 7320
    private const val REMINDERS = "reminders"
    private const val NOTE = 7300
    private const val RECAP = 7310

    fun schedule(ctx: Context, json: String) {
        ctx.getSharedPreferences(Adhan.PREFS, Context.MODE_PRIVATE).edit().putString("asks", json).apply()
        arm(ctx)
    }

    fun arm(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (i in 0 until MAX) {
            PendingIntent.getBroadcast(ctx, 9600 + i, Intent(ctx, PrayedAskReceiver::class.java).setAction(ACTION_FIRE), PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)?.let { am.cancel(it); it.cancel() }
        }
        val raw = ctx.getSharedPreferences(Adhan.PREFS, Context.MODE_PRIVATE).getString("asks", null) ?: return
        val items = try { JSONObject(raw).optJSONArray("items") ?: JSONArray() } catch (_: Exception) { JSONArray() }
        val now = System.currentTimeMillis()
        var n = 0
        for (i in 0 until items.length()) {
            val it = items.getJSONObject(i)
            val t = it.optLong("t")
            if (t <= now || n >= MAX) continue
            at(ctx, am, 9600 + n, t, it)
            n++
        }
    }

    private fun at(ctx: Context, am: AlarmManager, code: Int, t: Long, item: JSONObject) {
        val pi = PendingIntent.getBroadcast(ctx, code, Intent(ctx, PrayedAskReceiver::class.java).setAction(ACTION_FIRE).putExtra("item", item.toString()), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        try { am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t, pi) } catch (_: SecurityException) { am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t, pi) }
    }

    /** Marked today, from any of the places «صلّيت» can be pressed. */
    fun prayed(ctx: Context, prayer: String): Boolean {
        if (HomeWidgets.prayedToday(ctx)[prayer] == true) return true
        val today = HomeArt.dayKey(System.currentTimeMillis())
        val sp = ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        var v: Boolean? = null
        for (k in listOf("flutter.sakina.inbox", "flutter.sakina.inbox.native", "flutter.sakina.inbox.wear")) {
            val arr = try { JSONArray(sp.getString(k, "[]")) } catch (_: Exception) { continue }
            for (i in 0 until arr.length()) {
                val e = arr.optJSONObject(i) ?: continue
                if (HomeArt.dayKey(e.optLong("t")) != today) continue
                val p = e.optString("p").substringAfterLast(':')
                if (p != prayer) continue
                when (e.optString("a")) { "prayed" -> v = true; "unprayed" -> v = false }
            }
        }
        return v ?: false
    }

    /** Marks it from a note: the same path as the widget's tap (seen by widgets, then the app). */
    fun mark(ctx: Context, prayer: String) {
        if (prayed(ctx, prayer)) return
        val st = ctx.getSharedPreferences(HomeWidgets.PREFS, Context.MODE_PRIVATE)
        val key = "prayed_${HomeArt.dayKey(System.currentTimeMillis())}"
        val o = JSONObject(st.getString(key, "{}")!!)
        o.put(prayer, true)
        st.edit().putString(key, o.toString()).apply()
        Adhan.inbox(ctx, "prayed", prayer)
        HomeWidgets.refreshAll(ctx)
    }

    private fun channel(nm: NotificationManager) {
        if (nm.getNotificationChannel(CH) != null) return
        nm.createNotificationChannel(NotificationChannel(CH, "صلّيت؟", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "سؤال هادي بعد الإقامة لو لسه ما علّمتش، وملخّص آخر اليوم"
        })
    }

    fun fire(ctx: Context, item: JSONObject) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (!nm.areNotificationsEnabled()) return
        channel(nm)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val open = PendingIntent.getActivity(ctx, 7301, Intent(ctx, MainActivity::class.java).putExtra(Adhan.EXTRA_ROUTE, "today"), flags)
        val today = HomeArt.dayKey(System.currentTimeMillis())
        val sp = ctx.getSharedPreferences(Adhan.PREFS, Context.MODE_PRIVATE)
        when (item.optString("kind")) {
            "ask" -> {
                val p = item.optString("prayer")
                if (p.isEmpty() || prayed(ctx, p)) return
                val countKey = "asked_${today}_$p"
                val count = sp.getInt(countKey, 0)
                if (count >= 2) return
                sp.edit().putInt(countKey, count + 1).apply()
                val name = item.optString("name", p)
                val yes = PendingIntent.getBroadcast(ctx, 7302, Intent(ctx, PrayedAskReceiver::class.java).setAction(ACTION_PRAYED).putExtra("prayers", p), flags)
                val later = PendingIntent.getBroadcast(ctx, 7303, Intent(ctx, PrayedAskReceiver::class.java).setAction(ACTION_SNOOZE).putExtra("item", item.toString()), flags)
                val b = Notification.Builder(ctx, CH)
                    .setSmallIcon(R.drawable.ic_stat_sakina)
                    .setColor(0xFFFFC48A.toInt())
                    .setContentTitle("صلّيت $name؟")
                    .setContentText("علّم عليها من هنا، من غير ما تفتح سكينة")
                    .setCategory(Notification.CATEGORY_REMINDER)
                    .setContentIntent(open)
                    .setAutoCancel(true)
                    .setTimeoutAfter(90 * 60_000L)
                    .addAction(Notification.Action.Builder(null, "صلّيت ✓", yes).build())
                if (count == 0) b.addAction(Notification.Action.Builder(null, "ذكّرني بعد 15 د", later).build())
                nm.notify(NOTE, b.build())
            }
            "end" -> {
                val p = item.optString("prayer")
                val day = item.optLong("day", System.currentTimeMillis())
                val marked = if (HomeArt.dayKey(day) == today) prayed(ctx, p)
                    else HomeWidgets.prayedToday(ctx, day)[p] == true
                if (p.isEmpty() || marked) return
                val deadline = item.optLong("t") + 15 * 60_000L
                val remaining = deadline - System.currentTimeMillis()
                if (remaining <= 0) return
                nm.createNotificationChannel(NotificationChannel(REMINDERS, "التذكيرات", NotificationManager.IMPORTANCE_DEFAULT))
                val b = Notification.Builder(ctx, REMINDERS)
                    .setSmallIcon(R.drawable.ic_stat_sakina)
                    .setColor(0xFFFFC48A.toInt())
                    .setContentTitle(item.optString("title"))
                    .setContentText(item.optString("body"))
                    .setCategory(Notification.CATEGORY_REMINDER)
                    .setContentIntent(open)
                    .setAutoCancel(true)
                    .setTimeoutAfter(remaining)
                nm.notify(END, b.build())
            }
            "recap" -> {
                val names = item.optJSONObject("prayers") ?: return
                val left = names.keys().asSequence().filter { !prayed(ctx, it) }.toList()
                if (left.isEmpty()) return
                val list = left.joinToString("، ") { names.optString(it, it) }
                val yes = PendingIntent.getBroadcast(ctx, 7304, Intent(ctx, PrayedAskReceiver::class.java).setAction(ACTION_PRAYED).putExtra("prayers", left.joinToString(",")), flags)
                val b = Notification.Builder(ctx, CH)
                    .setSmallIcon(R.drawable.ic_stat_sakina)
                    .setColor(0xFFFFC48A.toInt())
                    .setContentTitle("يومك قبل ما تنام")
                    .setContentText("لسه ما علّمتش: $list")
                    .setCategory(Notification.CATEGORY_REMINDER)
                    .setContentIntent(open)
                    .setAutoCancel(true)
                    .setTimeoutAfter(4 * 3_600_000L)
                    .addAction(Notification.Action.Builder(null, if (left.size == 1) "صلّيتها ✓" else "صلّيتهم ✓", yes).build())
                nm.notify(RECAP, b.build())
            }
        }
    }

    fun snooze(ctx: Context, item: JSONObject) {
        ctx.getSystemService(NotificationManager::class.java).cancel(NOTE)
        at(ctx, ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager, 9599, System.currentTimeMillis() + 15 * 60_000L, item)
    }

    fun done(ctx: Context, prayers: String) {
        prayers.split(',').filter { it.isNotEmpty() }.forEach { mark(ctx, it) }
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.cancel(NOTE)
        nm.cancel(RECAP)
    }
}

class PrayedAskReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val item = intent.getStringExtra("item")?.let { try { JSONObject(it) } catch (_: Exception) { null } }
        when (intent.action) {
            PrayedAsk.ACTION_PRAYED -> PrayedAsk.done(ctx, intent.getStringExtra("prayers") ?: "")
            PrayedAsk.ACTION_SNOOZE -> item?.let { PrayedAsk.snooze(ctx, it) }
            else -> item?.let { PrayedAsk.fire(ctx, it) }
        }
    }
}
