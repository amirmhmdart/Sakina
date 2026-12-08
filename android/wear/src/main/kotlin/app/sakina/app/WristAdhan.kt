package app.sakina.app

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager

/**
 * The adhan on the wrist, played by the watch itself.
 *
 * Why a service: the adhan used to live inside its full-screen activity (the sound too). Wear OS 5
 * (Android 14) gives the full-screen permission only to alarm and calling apps installed from Google
 * Play (a sideloaded copy keeps it), so the Play build got a small buzz and nothing else: no screen,
 * no sound. Now the exact alarm starts this foreground service (an exact alarm may start one from the
 * background), which:
 *  - posts the adhan notification (full screen when the watch allows it, a heads-up otherwise),
 *  - lights the screen itself when it can't open full screen,
 *  - plays the adhan (or the takbir) on the alarm stream, and the adhan's pulse,
 *  - stops on «إيقاف», on swiping the notification away, or when the recording ends.
 */
class WristAdhan : Service() {
    private var player: MediaPlayer? = null
    private var focus: AudioFocusRequest? = null
    private var wake: PowerManager.WakeLock? = null
    private val main = Handler(Looper.getMainLooper())
    private var prayer: P = P.maghrib

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            STOP -> {
                val stopped = intent.getStringExtra("p") ?: prayer.name
                stopAll(keepNote = false)
                PhoneLink.stopPhoneAdhan(this, stopped)
            }
            STOP_LOCAL -> stopAll(keepNote = false)
            START -> start(runCatching { P.valueOf(intent.getStringExtra("p") ?: "") }.getOrDefault(P.maghrib), intent.getBooleanExtra("test", false))
            else -> stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun start(p: P, test: Boolean) {
        prayer = p
        val note = note(this, p, ongoing = true, test = test)
        if (android.os.Build.VERSION.SDK_INT >= 29) startForeground(AdhanAlarm.NOTE, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        else startForeground(AdhanAlarm.NOTE, note)
        // the screen: Wear OS doesn't always honour full screen (Play builds may not have it, and Android blocks
        // opening an activity from here), so light it ourselves: the adhan card shows, «إيقاف» on it
        if (Store.on(this, "s_screen")) lightScreen(this)
        AdhanAlarm.buzz(this, AdhanAlarm.adhanPulse(this), alarm = true)
        stopPlayer()
        val kind = Store.sound(this, p)
        val res = when (kind) { 2 -> if (p == P.fajr) "fajr_wrist" else "adhan_wrist"; 1 -> "takbir"; else -> null }
        // looked up by name: the recordings aren't in the public repo (see android/wear/NOT_INCLUDED.md)
        val id = res?.let { resources.getIdentifier(it, "raw", packageName) } ?: 0
        if (id == 0) { finishSoon(if (kind == 0) 2_000 else 0); return }
        try {
            val attrs = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()
            val am = getSystemService(AudioManager::class.java)
            focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK).setAudioAttributes(attrs).build().also { am.requestAudioFocus(it) }
            val mp = MediaPlayer()
            mp.setAudioAttributes(attrs)
            mp.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK)
            resources.openRawResourceFd(id).use { mp.setDataSource(it.fileDescriptor, it.startOffset, it.length) }
            mp.setOnCompletionListener { stopAll(keepNote = !test) }
            mp.setOnErrorListener { _, _, _ -> stopAll(keepNote = !test); true }
            mp.prepare()
            mp.start()
            player = mp
            playing = true
            // a test plays half a minute; nothing plays longer than six
            main.postDelayed({ stopAll(keepNote = !test) }, if (test) 30_000 else 6 * 60_000L)
        } catch (_: Exception) {
            stopAll(keepNote = true)
        }
    }

    private fun finishSoon(ms: Long) = main.postDelayed({ stopAll(keepNote = true) }, ms)

    private fun stopPlayer() {
        player?.let { runCatching { it.stop() }; it.release() }
        player = null
        playing = false
        focus?.let { getSystemService(AudioManager::class.java).abandonAudioFocusRequest(it) }
        focus = null
    }

    /** Ends the service; the notification stays (quiet, swipeable) unless [keepNote] is false. */
    private fun stopAll(keepNote: Boolean) {
        main.removeCallbacksAndMessages(null)
        stopPlayer()
        runCatching { wake?.release() }
        stopForeground(STOP_FOREGROUND_REMOVE)
        val nm = getSystemService(NotificationManager::class.java)
        if (keepNote) nm.notify(AdhanAlarm.NOTE, note(this, prayer, ongoing = false)) else nm.cancel(AdhanAlarm.NOTE)
        sendBroadcast(Intent(ENDED).setPackage(packageName))
        stopSelf()
    }

    override fun onDestroy() { main.removeCallbacksAndMessages(null); stopPlayer(); super.onDestroy() }

    companion object {
        const val START = "app.sakina.app.ADHAN_START"
        const val STOP = "app.sakina.app.ADHAN_STOP"
        private const val STOP_LOCAL = "app.sakina.app.ADHAN_STOP_LOCAL"
        const val ENDED = "app.sakina.app.ADHAN_ENDED"
        @Volatile var playing = false

        /** Starts the adhan; false if the watch refused a foreground start (the caller then alerts the old way). */
        fun start(ctx: Context, p: P, test: Boolean): Boolean = runCatching {
            ctx.startForegroundService(Intent(ctx, WristAdhan::class.java).setAction(START).putExtra("p", p.name).putExtra("test", test))
        }.isSuccess

        fun stop(ctx: Context, prayer: P) {
            if (playing) runCatching { ctx.startService(Intent(ctx, WristAdhan::class.java).setAction(STOP_LOCAL)) }
            ctx.getSystemService(NotificationManager::class.java).cancel(AdhanAlarm.NOTE)
            PhoneLink.stopPhoneAdhan(ctx, prayer.name)
        }

        /** Wakes the screen for a few seconds, so the adhan's heads-up shows on a sleeping watch. */
        @Suppress("DEPRECATION")
        fun lightScreen(ctx: Context) = runCatching {
            ctx.getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP or PowerManager.ON_AFTER_RELEASE, "sakina:adhan")
                .acquire(10_000)
        }

        /** The adhan notification: «إيقاف» only (no «صلّيت» while it calls; the watch asks after the iqama). */
        fun note(ctx: Context, p: P, ongoing: Boolean, test: Boolean = false): Notification {
            AdhanAlarm.channels(ctx.getSystemService(NotificationManager::class.java))
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val slot = Store.today(ctx).firstOrNull { it.p == p }
            val label = slot?.label ?: p.ar
            val open = PendingIntent.getActivity(ctx, 4402, Intent(ctx, AdhanActivity::class.java).putExtra("p", p.name).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), flags)
            val stop = PendingIntent.getService(ctx, 4403, Intent(ctx, WristAdhan::class.java).setAction(STOP).putExtra("p", p.name), flags)
            val b = Notification.Builder(ctx, AdhanAlarm.CH)
                .setSmallIcon(R.drawable.ic_stat_sakina)
                .setContentTitle("أذان $label")
                .setContentText(if (p == P.fajr) "الصلاة خيرٌ من النوم" else "حان الآن موعد الصلاة")
                .setCategory(Notification.CATEGORY_ALARM)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setColor(0xFFFFC48A.toInt())
                .setContentIntent(open)
                .setOngoing(ongoing)
                .setAutoCancel(!ongoing)
                .setOnlyAlertOnce(true)
            if (!test) PrayerReflection.forPrayer(ctx, p, slot?.at ?: System.currentTimeMillis())?.let {
                b.setStyle(Notification.BigTextStyle().bigText(it))
            }
            if (ongoing) {
                b.setDeleteIntent(stop)
                b.addAction(Notification.Action.Builder(null, "إيقاف", stop).build())
                if (android.os.Build.VERSION.SDK_INT >= 31) b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            } else b.setTimeoutAfter(2 * 3_600_000L)
            return b.build()
        }
    }
}
