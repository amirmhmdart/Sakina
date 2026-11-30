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
import android.media.VolumeProvider
import android.media.session.MediaSession
import android.media.session.PlaybackState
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
 * heads-up notification: tap → the adhan screen, swipe away / «إيقاف» → silence, «صلّيت» → marked.
 */
object Adhan {
    const val PREFS = "sakina_native"
    const val ACTION_FIRE = "app.sakina.app.ADHAN_FIRE"
    const val ACTION_STOP = "app.sakina.app.ADHAN_STOP"
    const val ACTION_PRAYED = "app.sakina.app.ADHAN_PRAYED"
    const val EXTRA_ROUTE = "sakina_route"
    private const val MAX = 60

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

    fun channel(ctx: Context, vibrate: Boolean): String {
        val id = if (vibrate) "adhan_live_v" else "adhan_live_n"
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(id) == null) {
            val c = NotificationChannel(id, "الأذان", NotificationManager.IMPORTANCE_HIGH)
            c.description = "إشعار الأذان العائم: اضغط للشاشة، اسحبه للإيقاف"
            c.setSound(null, null) // the service plays the adhan itself
            c.enableVibration(vibrate)
            if (vibrate) c.vibrationPattern = longArrayOf(0, 900, 500, 900, 500, 900, 1400, 1600)
            c.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            c.setBypassDnd(true) // honoured once the user gives Sakina Do Not Disturb access
            nm.createNotificationChannel(c)
        }
        return id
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
    fun inbox(ctx: Context, action: String, payload: String) {
        val sp = ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val key = "flutter.sakina.inbox.native"
        val arr = try { JSONArray(sp.getString(key, "[]")) } catch (_: Exception) { JSONArray() }
        arr.put(JSONObject().put("a", action).put("p", payload).put("t", System.currentTimeMillis()))
        sp.edit().putString(key, arr.toString()).apply()
        MainActivity.poke()
    }
}

class AdhanReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            Adhan.ACTION_FIRE -> {
                val item = intent.getStringExtra("item") ?: return
                if (Adhan.blockedBySystem(ctx)) return // turned off in Android settings: respect it
                val svc = Intent(ctx, AdhanService::class.java).setAction(Adhan.ACTION_FIRE).putExtra("item", item)
                try {
                    ctx.startForegroundService(svc)
                } catch (e: Exception) {
                    fallback(ctx, JSONObject(item)) // never lose an adhan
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
                HomeWidgets.refreshAll(ctx)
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
    }

    private var player: MediaPlayer? = null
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
        val note = notification(item, prayer, vibrate && !preview, preview)
        if (Build.VERSION.SDK_INT >= 29) startForeground(NOTE_ID, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK) else startForeground(NOTE_ID, note)
        if (!preview) WearSync.adhanNow(this, prayer)

        val am = getSystemService(AUDIO_SERVICE) as AudioManager
        val nm = getSystemService(NotificationManager::class.java)
        val quietPhone = am.ringerMode != AudioManager.RINGER_MODE_NORMAL || nm.currentInterruptionFilter > NotificationManager.INTERRUPTION_FILTER_ALL
        if (quietPhone && !loud && !preview) {
            // the owner chose to respect silent / Do Not Disturb: the notification (and its vibration) only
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
        stream = if (bt) AudioManager.STREAM_MUSIC else AudioManager.STREAM_ALARM
        val attrs = AudioAttributes.Builder().setUsage(if (bt) AudioAttributes.USAGE_MEDIA else AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()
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
        try {
            val mp = MediaPlayer()
            mp.setAudioAttributes(attrs)
            mp.isLooping = challenge // the Fajr challenge: it keeps calling until the sum is solved in the app
            if (sound.startsWith("file:") && File(sound.removePrefix("file:")).exists()) {
                mp.setDataSource(sound.removePrefix("file:"))
            } else {
                var id = resources.getIdentifier(sound.removePrefix("raw:").removePrefix("file:"), "raw", packageName)
                if (id == 0) id = resources.getIdentifier("adhan_alafasy", "raw", packageName)
                resources.openRawResourceFd(id).use { fd -> mp.setDataSource(fd.fileDescriptor, fd.startOffset, fd.length) }
            }
            mp.setOnCompletionListener { finish(keepNote = !preview) }
            mp.setOnErrorListener { _, _, _ -> finish(keepNote = true); true }
            mp.prepare()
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
        val open = PendingIntent.getActivity(this, 8997, Intent(this, MainActivity::class.java).putExtra(Adhan.EXTRA_ROUTE, if (preview) "" else "adhan:$prayer").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP), flags)
        val stop = PendingIntent.getBroadcast(this, 8996, Intent(this, AdhanReceiver::class.java).setAction(Adhan.ACTION_STOP), flags)
        val prayed = PendingIntent.getBroadcast(this, 8995, Intent(this, AdhanReceiver::class.java).setAction(Adhan.ACTION_PRAYED).putExtra("prayer", prayer), flags)
        val b = Notification.Builder(this, ch)
            .setSmallIcon(R.drawable.ic_stat_sakina)
            .setContentTitle(item.optString("title", "الأذان"))
            .setContentText(item.optString("body", ""))
            .setCategory(Notification.CATEGORY_ALARM)
            .setColor(0xFFFFC48A.toInt())
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(open)
            .setDeleteIntent(if (item.optBoolean("challenge", false) && !preview) null else stop) // swipe it away = stop the adhan
            .setOngoing(item.optBoolean("challenge", false) && !preview) // the Fajr challenge can't be swiped away
            .setAutoCancel(!(item.optBoolean("challenge", false) && !preview))
            // with Sakina on the watch, the watch shows its own adhan screen; otherwise the watch mirrors this one
            .setLocalOnly(!preview && WearSync.watchApp(this))
        if (!(item.optBoolean("challenge", false) && !preview)) b.addAction(Notification.Action.Builder(null, "إيقاف", stop).build())
        if (!preview) {
            if (!item.optBoolean("challenge", false)) b.addAction(Notification.Action.Builder(null, "صلّيت", prayed).build())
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

    private var session: MediaSession? = null
    private var volumeWatch: BroadcastReceiver? = null
    private var motion: SensorEventListener? = null

    /** Stopped by a key or a gesture: quiet now, the notification stays to be seen later. */
    private fun stopByHand() {
        if (!playing) return
        android.os.Handler(mainLooper).post { finish(keepNote = true) }
    }

    private fun armStoppers(cfg: JSONObject) {
        val main = android.os.Handler(mainLooper)
        if (cfg.optBoolean("volStop", true)) {
            // while the adhan plays, the volume keys belong to it (screen on or off): any press stops it
            try {
                session = MediaSession(this, "sakina_adhan").apply {
                    setPlaybackToRemote(object : VolumeProvider(VOLUME_CONTROL_RELATIVE, 10, 5) {
                        override fun onAdjustVolume(direction: Int) { stopByHand() }
                        override fun onSetVolumeTo(volume: Int) { stopByHand() }
                    })
                    setPlaybackState(PlaybackState.Builder().setState(PlaybackState.STATE_PLAYING, 0, 1f).build())
                    isActive = true
                }
            } catch (_: Exception) {}
            // some phones still change a stream instead: that counts too (after our own volume change settles)
            main.postDelayed({
                if (!playing) return@postDelayed
                volumeWatch = object : BroadcastReceiver() {
                    override fun onReceive(c: Context, i: Intent) { stopByHand() }
                }.also {
                    if (Build.VERSION.SDK_INT >= 33) registerReceiver(it, IntentFilter("android.media.VOLUME_CHANGED_ACTION"), RECEIVER_NOT_EXPORTED)
                    else registerReceiver(it, IntentFilter("android.media.VOLUME_CHANGED_ACTION"))
                }
            }, 800)
        }
        val flip = cfg.optBoolean("flipStop", true)
        val shake = cfg.optBoolean("shakeStop", false)
        if (flip || shake) {
            val sm = getSystemService(SensorManager::class.java)
            val acc = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return
            var wasUp = false // face down counts only once it was face up while the adhan played
            var downSince = 0L
            var lastShake = 0L
            var shakes = 0
            motion = object : SensorEventListener {
                override fun onSensorChanged(e: SensorEvent) {
                    val (x, y, z) = Triple(e.values[0], e.values[1], e.values[2])
                    val now = System.currentTimeMillis()
                    if (flip) {
                        if (z > 3f) wasUp = true
                        if (wasUp && z < -8.2f) {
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
            }.also { sm.registerListener(it, acc, SensorManager.SENSOR_DELAY_UI) }
        }
    }

    private fun disarmStoppers() {
        session?.let { try { it.isActive = false; it.release() } catch (_: Exception) {} }
        session = null
        volumeWatch?.let { try { unregisterReceiver(it) } catch (_: Exception) {} }
        volumeWatch = null
        motion?.let { getSystemService(SensorManager::class.java).unregisterListener(it) }
        motion = null
    }

    private fun finish(keepNote: Boolean) {
        disarmStoppers()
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
