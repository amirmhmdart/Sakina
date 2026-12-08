package app.sakina.app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Everything that reaches the wrist, on time, from the watch itself (so it works away from the phone):
 * - the adhan: an exact alarm from the watch's own prayer times (the same engine as the phone);
 * - the rest (before the adhan, iqama, adhkar, kahf, wird…): the list the phone planned, sent with its state.
 * The phone's /sakina/adhan message can arrive first; [Store.alerted] makes sure only one buzzes.
 * Each kind has its own pulse, so it can be told apart without looking.
 */
class AdhanAlarm : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            FIRE -> {
                // ring right away, inside onReceive: the watch suspends (and One UI freezes idle apps) within
                // a second, so anything left for later never ran. [Store.alerted] keeps the phone's message
                // from ringing it twice.
                val p = runCatching { P.valueOf(intent.getStringExtra("p") ?: "") }.getOrNull()
                try {
                    if (p != null) alert(ctx, p, test = intent.getBooleanExtra("test", false))
                } finally {
                    PhoneLink.refresh(ctx)
                }
            }
            REMIND -> {
                val at = intent.getLongExtra("at", 0)
                if (at > 0L) {
                    // One wake-up serves every reminder due at this time.
                    for (item in Store.items(ctx)) {
                        if (item.at == at) remind(ctx, item)
                    }
                }
                arm(ctx)
            }
            TEST -> test(ctx, intent.getStringExtra("k") ?: "adhan")
            else -> arm(ctx)
        }
    }

    companion object {
        const val FIRE = "app.sakina.app.WATCH_ADHAN"
        const val REMIND = "app.sakina.app.WATCH_REMIND"
        const val TEST = "app.sakina.app.WATCH_TEST"
        // v3 channels: Wear OS only wakes the screen (and opens full screen) for a "noisy" notification;
        // the v2 channels were silent and still, so the adhan and reminders never woke a sleeping watch
        const val CH = "adhan_wrist3"
        // one channel per kind. One UI Watch refuses an app's own NOTIFICATION-usage vibration (ignored_app_ops)
        // and posts these notes SILENT, so the pulse is played as an ALARM-usage vibration (as the adhan's),
        // and only when Do Not Disturb / bedtime is off
        private const val CH_PRE = "wrist_pre2"
        private const val CH_IQAMA = "wrist_iqama2"
        private const val CH_SOFT = "wrist_soft2"
        const val NOTE = 77
        const val NOTE_SOFT = 78
        private fun noteOf(k: String) = when (k) {
            "pre" -> 79
            "iqama" -> 80
            "ask" -> 81
            "morning" -> 82
            "evening" -> 83
            "tasbih" -> 84
            "sunrise" -> 85
            "kahf" -> 86
            "wird" -> 87
            "fridayHour" -> 88
            "end" -> 89
            else -> NOTE_SOFT
        }
        private fun pulseOf(k: String) = when (k) { "pre" -> PRE; "iqama" -> IQAMA; else -> SOFT }
        private fun channelOf(k: String) = when (k) { "pre" -> CH_PRE; "iqama" -> CH_IQAMA; else -> CH_SOFT }

        // ---- the pulses (timings ms, strength 0–255) ----
        /** «نبضة التكبير»: the rhythm of «الله أكبر», three times. */
        private val TAKBIR = longArrayOf(0, 160, 100, 160, 100, 650, 330, 160, 100, 160, 100, 650, 430, 160, 100, 160, 100, 650)
        private val TAKBIR_A = intArrayOf(0, 200, 0, 200, 0, 255, 0, 200, 0, 200, 0, 255, 0, 200, 0, 200, 0, 255)
        /** Calm: three long pulses, a pause, one more (the phone's pattern). */
        val BUZZ = longArrayOf(0, 900, 500, 900, 500, 900, 1400, 1600)
        private val BUZZ_A = intArrayOf(0, 170, 0, 170, 0, 170, 0, 170)
        /** Strong: four long full pulses. */
        private val STRONG = longArrayOf(0, 1000, 300, 1000, 300, 1000, 300, 1000)
        private val STRONG_A = intArrayOf(0, 255, 0, 255, 0, 255, 0, 255)
        // strong enough to feel on a wrist (the first takes were too faint to notice)
        private val PRE = longArrayOf(0, 140, 160, 140) to intArrayOf(0, 210, 0, 210)
        private val IQAMA = longArrayOf(0, 150, 130, 150, 130, 150) to intArrayOf(0, 230, 0, 230, 0, 230)
        private val SOFT = longArrayOf(0, 420) to intArrayOf(0, 170)

        fun adhanPulse(ctx: Context) = when (Store.pulse(ctx)) { 1 -> BUZZ to BUZZ_A; 2 -> STRONG to STRONG_A; else -> TAKBIR to TAKBIR_A }

        /** Arms the next adhan and the next reminder. */
        fun arm(ctx: Context) {
            val am = ctx.getSystemService(AlarmManager::class.java)
            val now = System.currentTimeMillis()
            Store.prune(ctx)
            // nowhere to compute for yet (first run, no phone app): nothing to ring
            if (!Store.hasPlace(ctx)) return
            // the adhan
            val pi = { p: P? -> PendingIntent.getBroadcast(ctx, 4400, Intent(ctx, AdhanAlarm::class.java).setAction(FIRE).putExtra("p", p?.name), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE) }
            am.cancel(pi(null))
            val next = (Store.today(ctx) + Store.times(ctx, java.time.LocalDate.now().plusDays(1))).firstOrNull { it.at > now && Store.adhanOn(ctx, it.p) }
            if (next != null) {
                val show = PendingIntent.getActivity(ctx, 4401, Intent(ctx, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
                runCatching { am.setAlarmClock(AlarmManager.AlarmClockInfo(next.at, show), pi(next.p)) }
                    .onFailure { runCatching { am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.at, pi(next.p)) } }
            }
            // the next reminder the watch hasn't switched off
            val ri = { i: Item? -> PendingIntent.getBroadcast(ctx, 4410, Intent(ctx, AdhanAlarm::class.java).setAction(REMIND).putExtra("at", i?.at ?: 0L), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE) }
            am.cancel(ri(null))
            val item = Store.items(ctx).firstOrNull { it.at > now && Store.on(ctx, it.group) } ?: return
            runCatching { am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, item.at, ri(item)) }
                .onFailure { runCatching { am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, item.at, ri(item)) } }
        }

        fun channels(nm: NotificationManager) {
            for (old in listOf("adhan_wrist", "adhan_wrist2", "reminders_wrist", "wrist_pre", "wrist_iqama", "wrist_soft")) nm.deleteNotificationChannel(old)
            // a tiny tick makes the channel "noisy" so the watch wakes and shows it; the real pulse is played by
            // Sakina itself as an alarm vibration (One UI Watch mutes an app's own notification vibration)
            fun make(id: String, name: String) {
                if (nm.getNotificationChannel(id) == null) nm.createNotificationChannel(NotificationChannel(id, name, NotificationManager.IMPORTANCE_HIGH).apply {
                    setSound(null, null)
                    enableVibration(true)
                    vibrationPattern = longArrayOf(0, 40)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                })
            }
            make(CH, "الأذان")
            make(CH_PRE, "قبل الأذان")
            make(CH_IQAMA, "الإقامة")
            make(CH_SOFT, "الأذكار والتذكيرات")
        }

        /**
         * «جرّب»: an alert of [kind] (adhan, pre, iqama, morning, evening) exactly as it comes, for the next
         * prayer. [inMs] > 0 sets a real exact alarm (screen off is fine), the way the adhan itself arrives.
         */
        fun test(ctx: Context, kind: String, inMs: Long = 0) {
            if (inMs > 0) {
                val pi = PendingIntent.getBroadcast(ctx, 4420, Intent(ctx, AdhanAlarm::class.java).setAction(TEST).putExtra("k", kind), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                val am = ctx.getSystemService(AlarmManager::class.java)
                runCatching { am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, System.currentTimeMillis() + inMs, pi) }
                return
            }
            val next = Store.next(ctx).first
            val now = System.currentTimeMillis()
            when (kind) {
                "adhan" -> alert(ctx, next.p, test = true)
                "pre" -> remind(ctx, Item("pre", now, "${next.label} بعد 10 دقايق", "الأذان ${clock(now + 10 * 60_000)}", null, "pre:${next.p.name}"), test = true)
                "iqama" -> remind(ctx, Item("iqama", now, "إقامة صلاة ${next.label}", "قوموا إلى الصلاة", null, "iqama:${next.p.name}"), test = true)
                "sunrise" -> remind(ctx, Item("sunrise", now, "تجربة تنبيه الشروق", "انتهى وقت صلاة الفجر", null, "prayer:sunrise"), test = true)
                "tasbih" -> remind(ctx, Item("tasbih", now, "وقت التسبيح", "افتح العدّاد على الساعة", null, "tasbih"), test = true)
                "evening" -> remind(ctx, Item("evening", now, "أذكار المساء", "قبل المغرب، دقايق مع ذكر الله", null, "adhkar:evening"), test = true)
                else -> remind(ctx, Item("morning", now, "أذكار الصباح", "ابدأ يومك بذكر الله", null, "adhkar:morning"), test = true)
            }
        }

        /** The adhan on the wrist. */
        fun alert(ctx: Context, p: P, test: Boolean = false) {
            if (!test && Store.alerted(ctx, "${Store.today()}_${p.name}")) return
            val nm = ctx.getSystemService(NotificationManager::class.java)
            channels(nm)
            val slot = Store.today(ctx).firstOrNull { it.p == p }
            // muted on the phone, or a «tone» prayer: a quiet alert (no screen, no sound, a soft pulse)
            val quiet = !test && ((slot != null && Store.mutedAt(ctx, slot.at)) || Store.mode(ctx, p) < 2)
            // the adhan: its own foreground service rings, lights the screen and plays the recording
            if (!quiet && WristAdhan.start(ctx, p, test)) return
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val open = PendingIntent.getActivity(ctx, 4402, Intent(ctx, AdhanActivity::class.java).putExtra("p", p.name).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), flags)
            val label = slot?.label ?: p.ar
            if (!quiet && Store.on(ctx, "s_screen")) WristAdhan.lightScreen(ctx)
            val b = Notification.Builder(ctx, if (quiet) CH_SOFT else CH)
                .setSmallIcon(R.drawable.ic_stat_sakina)
                .setContentTitle("أذان $label")
                .setContentText(if (p == P.fajr) "الصلاة خيرٌ من النوم" else "حان الآن موعد الصلاة")
                .setCategory(Notification.CATEGORY_ALARM)
                .setColor(0xFFFFC48A.toInt())
                .setContentIntent(open)
                .setAutoCancel(true)
            if (!test) PrayerReflection.forPrayer(ctx, p, slot?.at ?: System.currentTimeMillis())?.let {
                b.setStyle(Notification.BigTextStyle().bigText(it))
            }
            nm.notify(NOTE, b.build())
            if (quiet) { if (nm.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL) buzz(ctx, SOFT, alarm = true) }
            else buzz(ctx, adhanPulse(ctx), alarm = true)
        }

        /** A reminder of the day: a heads-up note and its own pulse; the screen opens on a tap. */
        fun remind(ctx: Context, i: Item, test: Boolean = false) {
            val p = i.prayer
            if (!test) {
                if (!Store.on(ctx, i.group)) return
                if (Store.alerted(ctx, "${i.k}_${i.at}")) return
                // «صلّيت» already: no iqama or «before the time ends» for that prayer
                if (p != null && (i.k == "iqama" || i.k == "end" || i.k == "ask") && Store.prayed(ctx, p)) return
                if ((i.k == "morning" || i.k == "evening") && Store.dhikrDone(ctx, i.k)) return
            }
            val nm = ctx.getSystemService(NotificationManager::class.java)
            channels(nm)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            // a fresh screen each time (an earlier reminder's screen used to come back instead)
            val notificationId = noteOf(i.k)
            val open = PendingIntent.getActivity(ctx, 4404 + notificationId, Intent(ctx, ReminderActivity::class.java).putExtra("at", i.at).putExtra("k", i.k)
                .putExtra("notificationId", notificationId).putExtra("title", i.title).putExtra("body", i.body).putExtra("big", i.big).putExtra("pl", i.payload)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK), flags)
            val b = Notification.Builder(ctx, channelOf(i.k))
                .setSmallIcon(R.drawable.ic_stat_sakina)
                .setContentTitle(i.title)
                .setContentText(i.body)
                .setColor(0xFFFFC48A.toInt())
                .setCategory(Notification.CATEGORY_REMINDER)
                .setContentIntent(open)
                .setAutoCancel(true)
                // Short-lived alerts describe a particular moment, not an activity to do later.
                .setTimeoutAfter(if (i.k == "pre" || i.k == "sunrise") 15 * 60_000L else 2 * 3_600_000L)
            i.big?.let { b.setStyle(Notification.BigTextStyle().bigText(it)) }
            when (i.k) {
                "morning", "evening" -> b.addAction(Notification.Action.Builder(null, "اقرأ الورد", open).build())
                "tasbih" -> b.addAction(Notification.Action.Builder(null, "ابدأ التسبيح", open).build())
                "kahf", "wird" -> b.addAction(Notification.Action.Builder(null, "اقرأ", open).build())
                "fridayHour" -> b.addAction(Notification.Action.Builder(null, "الأدعية", open).build())
            }
            if (p != null && (i.k == "iqama" || i.k == "ask" || i.k == "end")) {
                val prayed = PendingIntent.getBroadcast(ctx, 4500 + notificationId, Intent(ctx, PrayedReceiver::class.java)
                    .putExtra("p", p.name).putExtra("day", i.day).putExtra("notificationId", notificationId), flags)
                b.addAction(Notification.Action.Builder(null, "صلّيت", prayed).build())
            }
            nm.cancel(noteOf(i.k))
            val wakeForReminder = i.k != "sunrise" &&
                (test || nm.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL)
            if (wakeForReminder && Store.on(ctx, "s_screen")) WristAdhan.lightScreen(ctx)
            nm.notify(noteOf(i.k), b.build())
            if (wakeForReminder) buzz(ctx, pulseOf(i.k), alarm = true)
        }

        fun buzz(ctx: Context, pulse: Pair<LongArray, IntArray>, alarm: Boolean) {
            // VibratorManager is Android 12+; Wear OS 3 watches on Android 11 have only Vibrator
            val v = (if (android.os.Build.VERSION.SDK_INT >= 31) ctx.getSystemService(VibratorManager::class.java)?.defaultVibrator else null)
                ?: ctx.getSystemService(Vibrator::class.java) ?: return
            if (!v.hasVibrator()) return
            val effect = if (v.hasAmplitudeControl()) VibrationEffect.createWaveform(pulse.first, pulse.second, -1) else VibrationEffect.createWaveform(pulse.first, -1)
            runCatching {
                if (android.os.Build.VERSION.SDK_INT >= 33) v.vibrate(effect, VibrationAttributes.createForUsage(if (alarm) VibrationAttributes.USAGE_ALARM else VibrationAttributes.USAGE_NOTIFICATION))
                else @Suppress("DEPRECATION") v.vibrate(effect, AudioAttributes.Builder().setUsage(if (alarm) AudioAttributes.USAGE_ALARM else AudioAttributes.USAGE_NOTIFICATION).build())
            }
        }

        /** For the settings page: feel a pulse. */
        fun tryPulse(ctx: Context, which: Int) = buzz(ctx, when (which) { 1 -> BUZZ to BUZZ_A; 2 -> STRONG to STRONG_A; else -> TAKBIR to TAKBIR_A }, alarm = true)
    }
}

/** «صلّيت» from the watch's adhan or iqama notification. */
class PrayedReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val p = runCatching { P.valueOf(intent.getStringExtra("p") ?: "") }.getOrNull() ?: return
        if (intent.getStringExtra("day") == Store.today()) Store.mark(ctx, p, true)
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val id = intent.getIntExtra("notificationId", -1)
        if (id >= 0) nm.cancel(id)
        PhoneLink.refresh(ctx)
    }
}
