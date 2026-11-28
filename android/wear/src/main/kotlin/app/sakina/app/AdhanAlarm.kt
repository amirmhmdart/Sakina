package app.sakina.app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/**
 * The adhan on the wrist. Two ways in, one alert:
 * - connected: the phone's AdhanService sends /sakina/adhan the moment it rings;
 * - away from the phone: this exact alarm, armed from the watch's own prayer times.
 * [Store.alerted] makes sure only one of them buzzes.
 */
class AdhanAlarm : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        if (intent.action != FIRE) { arm(ctx); return }
        val p = runCatching { P.valueOf(intent.getStringExtra("p") ?: "") }.getOrNull()
        val done = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try {
                // give the phone's own message a moment; if the phone isn't around, the watch rings itself
                kotlinx.coroutines.delay(2500)
                if (p != null && !PhoneLink.phoneConnected(ctx)) alert(ctx, p)
            } finally {
                arm(ctx)
                done.finish()
            }
        }
    }

    companion object {
        const val FIRE = "app.sakina.app.WATCH_ADHAN"
        private const val CH = "adhan_wrist"
        const val NOTE = 77
        /** Three long calm pulses, a pause, one more: the same pattern as the phone. */
        val BUZZ = longArrayOf(0, 900, 500, 900, 500, 900, 1400, 1600)

        fun arm(ctx: Context) {
            val am = ctx.getSystemService(AlarmManager::class.java)
            val pi = { p: P? -> PendingIntent.getBroadcast(ctx, 4400, Intent(ctx, AdhanAlarm::class.java).setAction(FIRE).putExtra("p", p?.name), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE) }
            am.cancel(pi(null))
            val now = System.currentTimeMillis()
            val next = (Store.today(ctx) + Store.times(ctx, java.time.LocalDate.now().plusDays(1))).firstOrNull { it.at > now && Store.adhanOn(ctx, it.p) } ?: return
            val show = PendingIntent.getActivity(ctx, 4401, Intent(ctx, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
            runCatching { am.setAlarmClock(AlarmManager.AlarmClockInfo(next.at, show), pi(next.p)) }
                .onFailure { runCatching { am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.at, pi(next.p)) } }
        }

        fun alert(ctx: Context, p: P) {
            if (Store.alerted(ctx, "${Store.today()}_${p.name}")) return
            val nm = ctx.getSystemService(NotificationManager::class.java)
            if (nm.getNotificationChannel(CH) == null) {
                nm.createNotificationChannel(NotificationChannel(CH, "الأذان", NotificationManager.IMPORTANCE_HIGH).apply {
                    enableVibration(true)
                    vibrationPattern = BUZZ
                    setSound(null, null)
                })
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val open = PendingIntent.getActivity(ctx, 4402, Intent(ctx, AdhanActivity::class.java).putExtra("p", p.name).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), flags)
            val prayed = PendingIntent.getBroadcast(ctx, 4403, Intent(ctx, PrayedReceiver::class.java).putExtra("p", p.name), flags)
            val label = Store.today(ctx).firstOrNull { it.p == p }?.label ?: p.ar
            nm.notify(NOTE, Notification.Builder(ctx, CH)
                .setSmallIcon(R.drawable.ic_stat_sakina)
                .setContentTitle("أذان $label")
                .setContentText("حان الآن موعد الصلاة")
                .setCategory(Notification.CATEGORY_ALARM)
                .setColor(0xFFFFC48A.toInt())
                .setFullScreenIntent(open, true)
                .setContentIntent(open)
                .setAutoCancel(true)
                .addAction(Notification.Action.Builder(null, "صلّيت", prayed).build())
                .build())
            buzz(ctx)
        }

        fun buzz(ctx: Context) {
            val v = ctx.getSystemService(VibratorManager::class.java)?.defaultVibrator ?: ctx.getSystemService(Vibrator::class.java)
            runCatching { v?.vibrate(VibrationEffect.createWaveform(BUZZ, -1)) }
        }
    }
}

/** «صلّيت» from the watch's adhan notification. */
class PrayedReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val p = runCatching { P.valueOf(intent.getStringExtra("p") ?: "") }.getOrNull() ?: return
        Store.mark(ctx, p, true)
        ctx.getSystemService(NotificationManager::class.java).cancel(AdhanAlarm.NOTE)
        PhoneLink.refresh(ctx)
    }
}
