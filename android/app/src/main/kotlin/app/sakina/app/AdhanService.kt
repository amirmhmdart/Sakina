package app.sakina.app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import kotlin.math.roundToInt

/**
 * The adhan player. The adhan used to be only a notification's sound, which Android cuts or skips
 * while the phone is in use. Now an exact alarm (setAlarmClock: never delayed by Doze) starts this
 * foreground service, which plays the adhan on the alarm stream at Sakina's own volume and shows a
 * heads-up notification: tap → the adhan screen, swipe away / «إيقاف» → silence; «صلّيت <the one before>»
 * when the prayer before it is still unmarked.
 */
object Adhan {
    const val PREFS = "sakina_native"
    const val ACTION_FIRE = "app.sakina.app.ADHAN_FIRE"
    const val ACTION_STOP = "app.sakina.app.ADHAN_STOP"
    const val ACTION_PRAYED = "app.sakina.app.ADHAN_PRAYED"
    const val EXTRA_ROUTE = "sakina_route"
    private const val MAX = 60

    fun postAdhanDuaResource(ctx: Context): Int =
        ctx.resources.getIdentifier("post_adhan_shaarawi", "raw", ctx.packageName)

    /** [json]: {"items":[{t, prayer, title, body, sound}], "volume": 0..1 or -1, "loud": bool, "vibrate": bool}. */
    fun schedule(ctx: Context, json: String) {
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        prefs.edit().putString("adhan", json).apply()
        arm(ctx)
    }

    /** (Re)arms every future adhan from the saved plan; called after scheduling and after a reboot. */
    fun arm(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (i in 0 until MAX) {
            PendingIntent.getBroadcast(ctx, 9000 + i, Intent(ctx, AdhanReceiver::class.java).setAction(ACTION_FIRE), PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)?.let { am.cancel(it); it.cancel() }
        }
        val plan = config(ctx) ?: return
        val items = plan.optJSONArray("items") ?: JSONArray()
        val now = System.currentTimeMillis()
        var n = 0
        for (i in 0 until items.length()) {
            val it = items.getJSONObject(i)
            val t = it.getLong("t")
            if (t <= now || n >= MAX) continue
            val fire = Intent(ctx, AdhanReceiver::class.java).setAction(ACTION_FIRE).putExtra("item", it.toString())
            val pi = PendingIntent.getBroadcast(ctx, 9000 + n, fire, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val show = PendingIntent.getActivity(ctx, 8999, Intent(ctx, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
            try {
                am.setAlarmClock(AlarmManager.AlarmClockInfo(t, show), pi)
            } catch (_: SecurityException) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t, pi)
            }
            n++
        }
    }

    fun config(ctx: Context): JSONObject? = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("adhan", null)?.let { try { JSONObject(it) } catch (_: Exception) { null } }

    /**
     * The adhan's channel stays still: the service plays the chosen pulse itself (a channel's pattern
     * can't change once made, and has no strength). [vibrate] is kept for callers.
     */
    @Suppress("UNUSED_PARAMETER")
    fun channel(ctx: Context, vibrate: Boolean): String {
        val id = "adhan_live2"
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(id) == null) {
            // an owner who switched the old channel off in Android's settings keeps it off
            val old = listOf("adhan_live_v", "adhan_live_n").mapNotNull { nm.getNotificationChannel(it) }
            val off = old.isNotEmpty() && old.all { it.importance == NotificationManager.IMPORTANCE_NONE }
            val c = NotificationChannel(id, "الأذان", if (off) NotificationManager.IMPORTANCE_NONE else NotificationManager.IMPORTANCE_HIGH)
            c.description = "إشعار الأذان العائم: اضغط للشاشة، اسحبه للإيقاف"
            c.setSound(null, null) // the service plays the adhan itself
            c.enableVibration(false) // and its pulse
            c.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            c.setBypassDnd(true) // honoured once the user gives Sakina Do Not Disturb access
            nm.createNotificationChannel(c)
            old.forEach { nm.deleteNotificationChannel(it.id) }
        }
        return id
    }

    // ---- the adhan's pulse (timings ms, strength 0–255), the same three as on the watch ----
    /** «نبضة التكبير»: the rhythm of «الله أكبر», three times. */
    private val TAKBIR = longArrayOf(0, 160, 100, 160, 100, 650, 330, 160, 100, 160, 100, 650, 430, 160, 100, 160, 100, 650) to
        intArrayOf(0, 200, 0, 200, 0, 255, 0, 200, 0, 200, 0, 255, 0, 200, 0, 200, 0, 255)
    /** Calm: three long pulses, a pause, one more. */
    private val CALM = longArrayOf(0, 900, 500, 900, 500, 900, 1400, 1600) to intArrayOf(0, 150, 0, 150, 0, 150, 0, 150)
    /** Strong: four long full pulses. */
    private val STRONG = longArrayOf(0, 1000, 300, 1000, 300, 1000, 300, 1000) to intArrayOf(0, 255, 0, 255, 0, 255, 0, 255)

    fun pulse(ctx: Context, which: Int) {
        val v = (if (Build.VERSION.SDK_INT >= 31) ctx.getSystemService(android.os.VibratorManager::class.java)?.defaultVibrator else null)
            ?: ctx.getSystemService(android.os.Vibrator::class.java) ?: return
        if (!v.hasVibrator()) return
        val (t, a) = when (which) { 1 -> CALM; 2 -> STRONG; else -> TAKBIR }
        val effect = if (v.hasAmplitudeControl()) android.os.VibrationEffect.createWaveform(t, a, -1) else android.os.VibrationEffect.createWaveform(t, -1)
        runCatching {
            if (Build.VERSION.SDK_INT >= 33) v.vibrate(effect, android.os.VibrationAttributes.createForUsage(android.os.VibrationAttributes.USAGE_ALARM))
            else @Suppress("DEPRECATION") v.vibrate(effect, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build())
        }
    }

    fun stopPulse(ctx: Context) {
        val v = (if (Build.VERSION.SDK_INT >= 31) ctx.getSystemService(android.os.VibratorManager::class.java)?.defaultVibrator else null)
            ?: ctx.getSystemService(android.os.Vibrator::class.java) ?: return
        runCatching { v.cancel() }
    }

    /**
     * The owner turned the adhan off in Android's own settings (all of Sakina's notifications, or the
     * «الأذان» category): then Sakina stays silent too. It never overrides a system block.
     */
    fun blockedBySystem(ctx: Context): Boolean {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (!nm.areNotificationsEnabled()) return true
        val cfg = config(ctx)
        val ch = nm.getNotificationChannel(channel(ctx, cfg?.optBoolean("vibrate", true) ?: true))
        return ch != null && ch.importance == NotificationManager.IMPORTANCE_NONE
    }

    /** Leaves a note for the Flutter side (applied on next open, or right away if it's running). */
    fun inbox(ctx: Context, action: String, payload: String, at: Long = System.currentTimeMillis()) {
        val sp = ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val key = "flutter.sakina.inbox.native"
        val arr = try { JSONArray(sp.getString(key, "[]")) } catch (_: Exception) { JSONArray() }
        arr.put(JSONObject().put("a", action).put("p", payload).put("t", at))
        sp.edit().putString(key, arr.toString()).apply()
        MainActivity.poke()
    }
}

class AdhanReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            Adhan.ACTION_FIRE -> {
                val item = intent.getStringExtra("item") ?: return
                val alarm = runCatching { JSONObject(item) }.getOrNull() ?: return
                if (alarm.optString("kind") == "wake" && PrayedAsk.prayed(ctx, "fajr")) return
                if (Adhan.blockedBySystem(ctx)) return // turned off in Android settings: respect it
                val svc = Intent(ctx, AdhanService::class.java).setAction(Adhan.ACTION_FIRE).putExtra("item", item)
                try {
                    ctx.startForegroundService(svc)
                } catch (e: Exception) {
                    fallback(ctx, alarm) // never lose an adhan
                }
            }
            Adhan.ACTION_STOP -> ctx.stopService(Intent(ctx, AdhanService::class.java))
            Adhan.ACTION_PRAYED -> {
                Adhan.inbox(ctx, "prayed", intent.getStringExtra("prayer") ?: "")
                ctx.stopService(Intent(ctx, AdhanService::class.java))
                ctx.getSystemService(NotificationManager::class.java).cancel(AdhanService.NOTE_ID)
            }
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED, "android.intent.action.QUICKBOOT_POWERON" -> {
                Adhan.arm(ctx)
                PrayerQuiet.arm(ctx)
                PrayedAsk.arm(ctx)
                HomeWidgets.refreshAll(ctx)
                PrayerFloat.refresh(ctx)
            }
        }
    }

    /** If the service can't start, the old way: a notification that carries the adhan as its sound. */
    private fun fallback(ctx: Context, item: JSONObject) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val s = item.optString("sound")
        val raw = if (s.startsWith("raw:")) s.removePrefix("raw:") else "adhan_alafasy"
        val id = "adhan_fallback_$raw"
        if (nm.getNotificationChannel(id) == null) {
            val c = NotificationChannel(id, "الأذان (احتياطي)", NotificationManager.IMPORTANCE_HIGH)
            c.setSound(Uri.parse("android.resource://${ctx.packageName}/raw/$raw"), AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build())
            nm.createNotificationChannel(c)
        }
        val open = PendingIntent.getActivity(ctx, 8998, Intent(ctx, MainActivity::class.java).putExtra(Adhan.EXTRA_ROUTE, "adhan:" + item.optString("prayer")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        nm.notify(AdhanService.NOTE_ID, Notification.Builder(ctx, id).setSmallIcon(R.drawable.ic_stat_sakina).setContentTitle(item.optString("title")).setContentText(item.optString("body")).setCategory(Notification.CATEGORY_ALARM).setContentIntent(open).setAutoCancel(true).build())
    }
}

class AdhanService : Service() {
    companion object {
        const val NOTE_ID = 5050
        @Volatile var playing = false
        @Volatile var lastPrayer: String = ""
        @Volatile var challengeOn = false
        private var volumeAdjustment: ((Int) -> Unit)? = null

        fun adjustVolumeKey(direction: Int): Boolean {
            if (!playing || challengeOn) return false
            val adjust = volumeAdjustment ?: return false
            adjust(direction)
            return true
        }
    }

    private var player: MediaPlayer? = null
    private var playerLevel = 20
    private var restoreVolume = -1
    private var stream = AudioManager.STREAM_ALARM
    private var focus: AudioFocusRequest? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            Adhan.ACTION_FIRE -> start(JSONObject(intent.getStringExtra("item") ?: "{}"), preview = false)
            "preview" -> start(JSONObject(intent.getStringExtra("item") ?: "{}"), preview = true)
            else -> stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun start(item: JSONObject, preview: Boolean) {
        val cfg = Adhan.config(this) ?: JSONObject()
        val vibrate = cfg.optBoolean("vibrate", true)
        val loud = cfg.optBoolean("loud", true)
        val volume = if (item.has("volume")) item.optDouble("volume", -1.0) else cfg.optDouble("volume", -1.0)
        val prayer = item.optString("prayer", "maghrib")
        lastPrayer = prayer
        playerLevel = 20
        disarmStoppers()
        val note = notification(item, prayer, vibrate && !preview, preview)
        if (Build.VERSION.SDK_INT >= 29) startForeground(NOTE_ID, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK) else startForeground(NOTE_ID, note)
        val wake = item.optString("kind") == "wake" // Personal Fajr wake alarm
        if (!preview && !wake) WearSync.adhanNow(this, prayer)

        val am = getSystemService(AUDIO_SERVICE) as AudioManager
        val nm = getSystemService(NotificationManager::class.java)
        val quietPhone = am.ringerMode != AudioManager.RINGER_MODE_NORMAL || nm.currentInterruptionFilter > NotificationManager.INTERRUPTION_FILTER_ALL
        // the pulse: with the adhan, and alone when the phone is on vibrate (never when fully silent)
        if (vibrate && !preview && am.ringerMode != AudioManager.RINGER_MODE_SILENT) Adhan.pulse(this, cfg.optInt("pulse", 0))
        if (quietPhone && !loud && !preview) {
            // the owner chose to respect silent / Do Not Disturb: the notification (and its pulse) only
            stopForeground(STOP_FOREGROUND_DETACH)
            stopSelf()
            return
        }
        stopPlayer()
        // Bluetooth headphones or speaker connected: the adhan goes there (as media), like the rest of
        // what you're listening to; otherwise the alarm stream, which also rings in silent mode.
        val bt = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS).any {
            it.type == android.media.AudioDeviceInfo.TYPE_BLUETOOTH_A2DP || it.type == android.media.AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                (Build.VERSION.SDK_INT >= 31 && (it.type == android.media.AudioDeviceInfo.TYPE_BLE_HEADSET || it.type == android.media.AudioDeviceInfo.TYPE_BLE_SPEAKER))
        }
        // or the owner chose the media stream (the volume keys reach it with the phone locked)
        val usage = when {
            bt || cfg.optBoolean("media", false) || cfg.optInt("stream") == 2 -> AudioAttributes.USAGE_MEDIA
            cfg.optInt("stream") == 1 -> AudioAttributes.USAGE_NOTIFICATION
            else -> AudioAttributes.USAGE_ALARM
        }
        stream = when (usage) {
            AudioAttributes.USAGE_MEDIA -> AudioManager.STREAM_MUSIC
            AudioAttributes.USAGE_NOTIFICATION -> AudioManager.STREAM_NOTIFICATION
            else -> AudioManager.STREAM_ALARM
        }
        val attrs = AudioAttributes.Builder().setUsage(usage).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()
        // Sakina's own adhan volume: set the stream for the adhan, put the phone's back afterwards
        if (volume >= 0) {
            restoreVolume = am.getStreamVolume(stream)
            val max = am.getStreamMaxVolume(stream)
            try { am.setStreamVolume(stream, (volume * max).roundToInt().coerceIn(1, max), 0) } catch (_: Exception) {}
        }
        // ask other apps to lower their sound (duck) instead of stopping it
        focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK).setAudioAttributes(attrs).build().also { am.requestAudioFocus(it) }
        val sound = item.optString("sound", "raw:adhan_alafasy")
        if (sound.startsWith("tts:")) {
            speak(sound.removePrefix("tts:"), attrs)
            return
        }
        val challenge = item.optBoolean("challenge", false) && !preview
        challengeOn = challenge
        // «مهلة قبل الأذان»: a soft bell first and a few quiet seconds (the notification already says
        // «حان الآن موعد…»), so whoever is somewhere unfit for the adhan can stop it before it starts
        val lead = if (preview || wake) 0 else cfg.optInt("lead", 0).coerceIn(0, 30)
        if (lead > 0) {
            val token = Any()
            leadToken = token
            try {
                val bell = MediaPlayer()
                bell.setAudioAttributes(attrs)
                resources.openRawResourceFd(resources.getIdentifier("tone_pre", "raw", packageName)).use { fd -> bell.setDataSource(fd.fileDescriptor, fd.startOffset, fd.length) }
                bell.setOnCompletionListener { it.release(); if (player === it) player = null }
                bell.prepare(); bell.start()
                player = bell
            } catch (_: Exception) {}
            playing = true
            armStoppers(cfg)
            android.os.Handler(mainLooper).postDelayed({
                if (leadToken !== token) return@postDelayed // stopped during the lead
                leadToken = null
                disarmStoppers()
                begin(item, attrs, sound, challenge, preview, cfg)
            }, lead * 1000L)
            return
        }
        begin(item, attrs, sound, challenge, preview, cfg)
    }

    /** Set while the lead before the adhan runs; cleared when it's stopped by hand. */
    private var leadToken: Any? = null

    private fun begin(
        item: JSONObject,
        attrs: AudioAttributes,
        sound: String,
        challenge: Boolean,
        preview: Boolean,
        cfg: JSONObject,
        postAdhanDua: Boolean = false,
    ) {
        stopPlayer()
        try {
            val mp = MediaPlayer()
            mp.setAudioAttributes(attrs)
            val loop = item.optBoolean("loop", false)
            mp.isLooping = challenge || loop // the Fajr challenge keeps calling until the sum is solved; the wake alarm until stopped
            if (loop && !challenge) android.os.Handler(mainLooper).postDelayed({ if (player === mp) finish(keepNote = true) }, 5 * 60_000L) // never rings for ever
            if (sound.startsWith("file:") && File(sound.removePrefix("file:")).exists()) {
                File(sound.removePrefix("file:")).inputStream().use { mp.setDataSource(it.fd) }
            } else {
                var id = resources.getIdentifier(sound.removePrefix("raw:").removePrefix("file:"), "raw", packageName)
                if (id == 0) id = resources.getIdentifier("adhan_alafasy", "raw", packageName)
                resources.openRawResourceFd(id).use { fd -> mp.setDataSource(fd.fileDescriptor, fd.startOffset, fd.length) }
            }
            mp.setOnCompletionListener { completed ->
                if (player !== completed) return@setOnCompletionListener
                val duaFile = cfg.optString("postAdhanDuaFile").takeIf { it.isNotBlank() && File(it).isFile }
                if (!postAdhanDua && !preview && !loop && item.optString("kind") != "wake" &&
                    sound != "raw:adhan_short" && cfg.optBoolean("postAdhanDua") &&
                    (duaFile != null || Adhan.postAdhanDuaResource(this) != 0)
                ) {
                    disarmStoppers()
                    val dua = if (duaFile == null) "raw:post_adhan_shaarawi" else "file:$duaFile"
                    begin(item, attrs, dua, challenge, preview, cfg, postAdhanDua = true)
                } else {
                    finish(keepNote = !preview)
                }
            }
            mp.setOnErrorListener { _, _, _ -> finish(keepNote = true); true }
            mp.prepare()
            val gain = playerLevel / 20f
            mp.setVolume(gain, gain)
            mp.start()
            player = mp
            playing = true
            if (!challenge) armStoppers(cfg)
            if (preview) android.os.Handler(mainLooper).postDelayed({ if (player === mp) finish(keepNote = false) }, 20000)
        } catch (e: Exception) {
            finish(keepNote = true)
        }
    }

    private fun notification(item: JSONObject, prayer: String, vibrate: Boolean, preview: Boolean): Notification {
        val ch = Adhan.channel(this, vibrate)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val at = item.optLong("t", System.currentTimeMillis())
        val open = PendingIntent.getActivity(this, 8997, Intent(this, MainActivity::class.java).putExtra(Adhan.EXTRA_ROUTE, if (preview) "" else if (item.optString("kind") == "wake") "wake:$prayer:$at" else "adhan:$prayer:$at").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP), flags)
        val stop = PendingIntent.getBroadcast(this, 8996, Intent(this, AdhanReceiver::class.java).setAction(Adhan.ACTION_STOP), flags)
        // no «صلّيت» while the adhan is still calling; but if the prayer before it is still unmarked,
        // one tap marks that one (you don't have to remember it later)
        val prev = item.optString("prev")
        val prevOpen = !preview && prev.isNotEmpty() && !PrayedAsk.prayed(this, prev)
        val prevDone = PendingIntent.getBroadcast(this, 8995, Intent(this, PrayedAskReceiver::class.java).setAction(PrayedAsk.ACTION_PRAYED).putExtra("prayers", prev), flags)
        val body = item.optString("body", "") + if (prevOpen) " · لسه ما علّمتش ${item.optString("prevName", "")}" else ""
        val b = Notification.Builder(this, ch)
            .setSmallIcon(R.drawable.ic_stat_sakina)
            .setContentTitle(item.optString("title", "الأذان"))
            .setContentText(body)
            .setCategory(Notification.CATEGORY_ALARM)
            .setColor(0xFFFFC48A.toInt())
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(open)
            .setDeleteIntent(if (item.optBoolean("challenge", false) && !preview) null else stop) // swipe it away = stop the adhan
            .setOngoing(item.optBoolean("challenge", false) && !preview) // the Fajr challenge can't be swiped away
            .setAutoCancel(!(item.optBoolean("challenge", false) && !preview))
            // with Sakina on the watch, the watch shows its own adhan screen; otherwise the watch mirrors this one
            .setLocalOnly(!preview && WearSync.watchApp(this))
        val reflection = item.optString("reflection")
        if (!preview && item.optString("kind") != "wake" && reflection.isNotBlank()) {
            b.setStyle(Notification.BigTextStyle().bigText(listOf(body, reflection).filter { it.isNotBlank() }.joinToString("\n\n")))
        }
        if (!(item.optBoolean("challenge", false) && !preview)) b.addAction(Notification.Action.Builder(null, "إيقاف", stop).build())
        if (!preview) {
            if (prevOpen && !item.optBoolean("challenge", false)) b.addAction(Notification.Action.Builder(null, "صلّيت ${item.optString("prevName", "")} ✓", prevDone).build())
            b.setFullScreenIntent(open, true) // locked: the adhan screen; in use: a floating heads-up
        }
        if (Build.VERSION.SDK_INT >= 31) b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        return b.build()
    }

    private fun stopPlayer() {
        player?.let { try { it.stop() } catch (_: Exception) {}; it.release() }
        player = null
        playing = false
    }

    private var tts: TextToSpeech? = null

    /** The short alert in words («حان الآن موعد أذان العصر»), spoken by the phone's Arabic voice. */
    private fun speak(text: String, attrs: AudioAttributes) {
        val main = android.os.Handler(mainLooper)
        tts = TextToSpeech(this) { st ->
            val t = tts
            if (st != TextToSpeech.SUCCESS || t == null) {
                main.post { finish(keepNote = true) }
                return@TextToSpeech
            }
            t.language = Locale("ar")
            t.setAudioAttributes(attrs)
            t.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                override fun onStart(id: String?) {}
                override fun onDone(id: String?) { main.post { finish(keepNote = true) } }
                @Deprecated("old API") override fun onError(id: String?) { main.post { finish(keepNote = true) } }
            })
            t.speak(text, TextToSpeech.QUEUE_FLUSH, null, "sakina_adhan")
            main.post { armStoppers(Adhan.config(this) ?: JSONObject()) }
        }
        playing = true
    }

    // ---------- stopping it without opening anything: a volume key, turning the phone over, a shake ----------

    private var motionWakeLock: android.os.PowerManager.WakeLock? = null
    private var volumeWatch: BroadcastReceiver? = null
    private var motion: SensorEventListener? = null

    /** Stopped by a key or a gesture: quiet now, the notification stays to be seen later. */
    private fun stopByHand() {
        val active = player
        android.os.Handler(mainLooper).post {
            if (playing && player === active) {
                Adhan.stopPulse(this)
                finish(keepNote = true)
            }
        }
    }

    private fun armStoppers(cfg: JSONObject) {
        if (!cfg.optBoolean("volStop", true) && cfg.optBoolean("volAdjust", false)) {
            val activePlayer = player
            if (activePlayer != null) {
                volumeAdjustment = { direction ->
                    if (player === activePlayer) {
                        playerLevel = (playerLevel + direction.coerceIn(-1, 1)).coerceIn(0, 20)
                        val gain = playerLevel / 20f
                        activePlayer.setVolume(gain, gain)
                    }
                }
            }
        }
        if (cfg.optBoolean("volStop", true)) {
            // When another app has focus, a system volume change can still stop the local player.
            val readyAt = android.os.SystemClock.elapsedRealtime() + 350
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(c: Context, i: Intent) {
                    if (android.os.SystemClock.elapsedRealtime() >= readyAt) stopByHand()
                }
            }
            try {
                val filter = IntentFilter("android.media.VOLUME_CHANGED_ACTION")
                if (Build.VERSION.SDK_INT >= 33) registerReceiver(receiver, filter, RECEIVER_NOT_EXPORTED)
                else registerReceiver(receiver, filter)
                volumeWatch = receiver
            } catch (_: Exception) {}
        }
        val flip = cfg.optBoolean("flipStop", true)
        val shake = cfg.optBoolean("shakeStop", false)
        if (flip || shake) {
            val sm = getSystemService(SensorManager::class.java)
            val acc = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return
            var canFlip = false // A phone already face down when the adhan starts keeps ringing.
            var downSince = 0L
            var lastShake = 0L
            var shakes = 0
            motion = object : SensorEventListener {
                override fun onSensorChanged(e: SensorEvent) {
                    val (x, y, z) = Triple(e.values[0], e.values[1], e.values[2])
                    val now = e.timestamp / 1_000_000
                    if (flip) {
                        if (z > -4f) canFlip = true
                        if (canFlip && z < -7.5f) {
                            if (downSince == 0L) downSince = now
                            if (now - downSince > 700) stopByHand()
                        } else downSince = 0L
                    }
                    if (shake) {
                        val g = kotlin.math.sqrt(x * x + y * y + z * z) - SensorManager.GRAVITY_EARTH
                        if (g > 11f) {
                            shakes = if (now - lastShake < 900) shakes + 1 else 1
                            lastShake = now
                            if (shakes >= 3) stopByHand()
                        }
                    }
                }
                override fun onAccuracyChanged(s: Sensor?, a: Int) {}
            }
            val listener = motion ?: return
            if (sm.registerListener(listener, acc, SensorManager.SENSOR_DELAY_UI)) {
                val power = getSystemService(android.os.PowerManager::class.java)
                motionWakeLock = power.newWakeLock(
                    android.os.PowerManager.PARTIAL_WAKE_LOCK, "sakina:adhan-motion"
                ).apply { acquire(6 * 60_000L) }
            } else {
                motion = null
            }
        }
    }

    private fun disarmStoppers() {
        volumeAdjustment = null
        volumeWatch?.let { try { unregisterReceiver(it) } catch (_: Exception) {} }
        volumeWatch = null
        motion?.let { getSystemService(SensorManager::class.java).unregisterListener(it) }
        motion = null
        motionWakeLock?.let { if (it.isHeld) it.release() }
        motionWakeLock = null
    }

    private fun finish(keepNote: Boolean) {
        leadToken = null
        disarmStoppers()
        if (!keepNote) Adhan.stopPulse(this) // stopped by hand: the pulse stops with the sound
        challengeOn = false
        tts?.let { try { it.stop(); it.shutdown() } catch (_: Exception) {} }
        tts = null
        stopPlayer()
        val am = getSystemService(AUDIO_SERVICE) as AudioManager
        focus?.let { am.abandonAudioFocusRequest(it) }
        if (restoreVolume >= 0) { try { am.setStreamVolume(stream, restoreVolume, 0) } catch (_: Exception) {}; restoreVolume = -1 }
        stopForeground(if (keepNote) STOP_FOREGROUND_DETACH else STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        if (playing || restoreVolume >= 0) finish(keepNote = false) // stopped by the user
        super.onDestroy()
    }
}
