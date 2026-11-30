package app.sakina.app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import org.json.JSONArray
import org.json.JSONObject

/**
 * «صامت وقت الصلاة»: a little after each adhan the phone goes silent (or vibrate) by itself,
 * and when the prayer is over it goes back to exactly how it was, unless you changed it meanwhile.
 * Needs Do Not Disturb access (Android asks for it before an app may silence the ringer).
 */
object PrayerQuiet {
    const val ACTION_ON = "app.sakina.app.QUIET_ON"
    const val ACTION_OFF = "app.sakina.app.QUIET_OFF"
    private const val MAX = 40
    private const val NOTE = 4471
    private const val CHANNEL = "prayer_quiet"

    /** [json]: {"on": bool, "vibrate": bool, "items": [{"s": start ms, "e": end ms, "p": "dhuhr", "n": "الظهر"}]}. */
    fun schedule(ctx: Context, json: String) {
        ctx.getSharedPreferences(Adhan.PREFS, Context.MODE_PRIVATE).edit().putString("quiet", json).apply()
        arm(ctx)
    }

    private fun plan(ctx: Context): JSONObject? = ctx.getSharedPreferences(Adhan.PREFS, Context.MODE_PRIVATE).getString("quiet", null)?.let { try { JSONObject(it) } catch (_: Exception) { null } }

    fun granted(ctx: Context) = ctx.getSystemService(NotificationManager::class.java).isNotificationPolicyAccessGranted

    fun arm(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (i in 0 until MAX * 2) {
            PendingIntent.getBroadcast(ctx, 9500 + i, Intent(ctx, QuietReceiver::class.java), PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)?.let { am.cancel(it); it.cancel() }
        }
        val p = plan(ctx) ?: return
        if (!p.optBoolean("on")) {
            // switched off while the phone was silenced by us: put it back now
            if (active(ctx) != null) restore(ctx)
            return
        }
        val items = p.optJSONArray("items") ?: JSONArray()
        val now = System.currentTimeMillis()
        var n = 0
        for (i in 0 until items.length()) {
            val it = items.getJSONObject(i)
            val s = it.getLong("s"); val e = it.getLong("e")
            if (e <= now || n >= MAX) continue
            fun at(t: Long, action: String, code: Int) {
                val pi = PendingIntent.getBroadcast(ctx, code, Intent(ctx, QuietReceiver::class.java).setAction(action).putExtra("item", it.toString()), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                try { am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t, pi) } catch (_: SecurityException) { am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t, pi) }
            }
            if (s > now) at(s, ACTION_ON, 9500 + n * 2) else if (active(ctx) == null) on(ctx, it) // we're inside a prayer right now
            at(e, ACTION_OFF, 9501 + n * 2)
            n++
        }
    }

    /** The item we silenced the phone for, if any. */
    private fun active(ctx: Context): JSONObject? = ctx.getSharedPreferences(Adhan.PREFS, Context.MODE_PRIVATE).getString("quiet_active", null)?.let { try { JSONObject(it) } catch (_: Exception) { null } }

    fun on(ctx: Context, item: JSONObject) {
        val p = plan(ctx) ?: return
        if (!p.optBoolean("on") || !granted(ctx)) return
        if (System.currentTimeMillis() >= item.optLong("e")) return
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val prev = am.ringerMode
        val target = if (p.optBoolean("vibrate")) AudioManager.RINGER_MODE_VIBRATE else AudioManager.RINGER_MODE_SILENT
        if (prev == target || prev == AudioManager.RINGER_MODE_SILENT) return // already quiet: nothing to do, nothing to restore
        try { am.ringerMode = target } catch (_: Exception) { return }
        ctx.getSharedPreferences(Adhan.PREFS, Context.MODE_PRIVATE).edit()
            .putString("quiet_active", JSONObject().put("prev", prev).put("set", target).put("e", item.optLong("e")).toString()).apply()
        note(ctx, item)
    }

    /** Back to how the phone was, but only if you didn't change the ringer yourself in the meantime. */
    fun restore(ctx: Context) {
        val st = ctx.getSharedPreferences(Adhan.PREFS, Context.MODE_PRIVATE)
        val a = active(ctx) ?: return
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (am.ringerMode == a.optInt("set")) try { am.ringerMode = a.optInt("prev", AudioManager.RINGER_MODE_NORMAL) } catch (_: Exception) {}
        st.edit().remove("quiet_active").apply()
        ctx.getSystemService(NotificationManager::class.java).cancel(NOTE)
    }

    /** A quiet note while it lasts, with a button to bring the sound back now. */
    private fun note(ctx: Context, item: JSONObject) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "صامت وقت الصلاة", NotificationManager.IMPORTANCE_LOW).apply {
                description = "الموبايل صامت لحد ما الصلاة تخلص"
                setSound(null, null)
                enableVibration(false)
            })
        }
        val back = PendingIntent.getBroadcast(ctx, 9599, Intent(ctx, QuietReceiver::class.java).setAction(ACTION_OFF).putExtra("manual", true), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val vib = plan(ctx)?.optBoolean("vibrate") == true
        val n = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_sakina)
            .setColor(0xFFFFC48A.toInt())
            .setContentTitle(if (vib) "الموبايل هزاز وقت صلاة ${item.optString("n")}" else "الموبايل صامت وقت صلاة ${item.optString("n")}")
            .setContentText("هيرجع لوحده الساعة ${HomeArt.clock(item.optLong("e"))}")
            .setOngoing(true)
            .setShowWhen(false)
            .setTimeoutAfter(item.optLong("e") - System.currentTimeMillis() + 60_000)
            .addAction(Notification.Action.Builder(null, "رجّع الصوت دلوقتي", back).build())
            .build()
        nm.notify(NOTE, n)
    }
}

class QuietReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            PrayerQuiet.ACTION_ON -> intent.getStringExtra("item")?.let { PrayerQuiet.on(ctx, JSONObject(it)) }
            PrayerQuiet.ACTION_OFF -> PrayerQuiet.restore(ctx)
        }
    }
}
