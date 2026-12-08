package app.sakina.app

import android.content.ComponentName
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private var wear: MethodChannel? = null
        private var adhanCh: MethodChannel? = null
        /** Held so the app-open basmala is never garbage-collected (and cut) mid-word. */
        private var basmala: MediaPlayer? = null
        /** Something (adhan buttons, the watch) left a note in the inbox: tell Flutter if it's running. */
        fun poke() {
            android.os.Handler(android.os.Looper.getMainLooper()).post { try { wear?.invokeMethod("inbox", null) } catch (_: Exception) {} }
        }
    }

    private var pendingRoute: String? = null

    private fun isPrayerAlarmRoute(route: String?): Boolean =
        route?.startsWith("adhan:") == true || route?.startsWith("wake:") == true

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        pendingRoute = intent?.getStringExtra(Adhan.EXTRA_ROUTE)?.takeIf { it.isNotEmpty() }
        super.onCreate(savedInstanceState)
        overLock(isPrayerAlarmRoute(pendingRoute))
        // debug builds: every widget drawn into the cache, to check them pixel by pixel
        if ((applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0) android.os.Handler(mainLooper).postDelayed({ HomeWidgets.shots(this) }, 6000)
        preferHighRefreshRate()
    }

    /**
     * Over the lock screen (and waking it) only while the adhan screen is up. Before, the whole app
     * carried these flags, so after an adhan it could sit lit over the lock screen until someone came.
     */
    private fun overLock(on: Boolean) {
        if (android.os.Build.VERSION.SDK_INT >= 27) { setShowWhenLocked(on); setTurnScreenOn(on) }
        else @Suppress("DEPRECATION") {
            val f = android.view.WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or android.view.WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (on) window.addFlags(f) else window.clearFlags(f)
        }
        if (!on) window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    /** Ask for the screen's fastest mode at the current resolution (90/120 Hz phones), so Flutter isn't held at 60. */
    private fun preferHighRefreshRate() {
        try {
            val d = if (android.os.Build.VERSION.SDK_INT >= 30) display else @Suppress("DEPRECATION") windowManager.defaultDisplay
            d ?: return
            val cur = d.mode
            val best = d.supportedModes.filter { it.physicalWidth == cur.physicalWidth && it.physicalHeight == cur.physicalHeight }.maxByOrNull { it.refreshRate } ?: return
            if (best.refreshRate > cur.refreshRate + 1) {
                window.attributes = window.attributes.also { it.preferredDisplayModeId = best.modeId }
            }
        } catch (_: Exception) {}
    }

    /** While Sakina is visible, route volume keys to the selected adhan action. */
    override fun onKeyDown(keyCode: Int, event: android.view.KeyEvent?): Boolean {
        if ((keyCode == android.view.KeyEvent.KEYCODE_VOLUME_UP || keyCode == android.view.KeyEvent.KEYCODE_VOLUME_DOWN) && AdhanService.playing && !AdhanService.challengeOn) {
            val direction = if (keyCode == android.view.KeyEvent.KEYCODE_VOLUME_UP) 1 else -1
            if (AdhanService.adjustVolumeKey(direction)) return true
            val cfg = Adhan.config(this)
            if (cfg?.optBoolean("volStop", true) != false) {
                sendBroadcast(Intent(this, AdhanReceiver::class.java).setAction(Adhan.ACTION_STOP))
                return true
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (isPrayerAlarmRoute(intent.getStringExtra(Adhan.EXTRA_ROUTE))) overLock(true)
        intent.getStringExtra(Adhan.EXTRA_ROUTE)?.takeIf { it.isNotEmpty() }?.let { adhanCh?.invokeMethod("route", it) }
    }

    override fun onDestroy() {
        wear = null
        adhanCh = null
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        TajweedPdf.register(flutterEngine.dartExecutor.binaryMessenger, cacheDir, File(filesDir, "tajweed"))
        wear = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sakina/wear").also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "sync" -> { WearSync.send(this, call.argument<String>("json") ?: "{}"); result.success(true) }
                    "test" -> { WearSync.test(this, call.argument<String>("kind") ?: "adhan"); result.success(WearSync.watchApp(this)) }
                    else -> result.notImplemented()
                }
            }
        }
        adhanCh = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sakina/adhan").also { ch ->
            ch.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "schedule" -> { Adhan.schedule(this, call.argument<String>("json") ?: "{}"); result.success(true) }
                        "stop" -> {
                            stopService(Intent(this, AdhanService::class.java))
                            getSystemService(android.app.NotificationManager::class.java).cancel(AdhanService.NOTE_ID)
                            result.success(true)
                        }
                        "playing" -> result.success(AdhanService.playing)
                        "hasMotionSensor" -> result.success(
                            getSystemService(android.hardware.SensorManager::class.java)
                                .getDefaultSensor(android.hardware.Sensor.TYPE_ACCELEROMETER) != null
                        )
                        "hasPostAdhanDua" -> result.success(Adhan.postAdhanDuaResource(this) != 0)
                        // the adhan screen is done: hand the phone back to its lock screen and its sleep timer
                        "release" -> {
                            val km = getSystemService(android.app.KeyguardManager::class.java)
                            // ifLocked: only hand back a locked phone (one in use keeps its screen)
                            if (call.argument<Boolean>("ifLocked") != true || km.isKeyguardLocked) {
                                overLock(false)
                                if (call.argument<Boolean>("away") == true && km.isKeyguardLocked) moveTaskToBack(true)
                            }
                            result.success(true)
                        }
                        "preview" -> {
                            startForegroundService(Intent(this, AdhanService::class.java).setAction("preview").putExtra("item", call.argument<String>("json") ?: "{}"))
                            result.success(true)
                        }
                        // fire a real adhan now (the "try it" buttons)
                        "fireNow" -> {
                            startForegroundService(Intent(this, AdhanService::class.java).setAction(Adhan.ACTION_FIRE).putExtra("item", call.argument<String>("json") ?: "{}"))
                            result.success(true)
                        }
                        "quiet" -> { PrayerQuiet.schedule(this, call.argument<String>("json") ?: "{}"); result.success(true) }
                        "pulse" -> { Adhan.pulse(this, call.argument<Int>("which") ?: 0); result.success(true) }
                        "asks" -> { PrayedAsk.schedule(this, call.argument<String>("json") ?: "{}"); result.success(true) }
                        "launchRoute" -> { result.success(pendingRoute); pendingRoute = null }
                        "dndGranted" -> result.success(getSystemService(android.app.NotificationManager::class.java).isNotificationPolicyAccessGranted)
                        "dndAccess" -> {
                            startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("ERR", e.message, null)
                }
            }
        }
        // «أذكار على جنب الشاشة»: config from Dart, and the «draw over other apps» permission
        // «السبحة العائمة» (FloatOrb.kt)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sakina/float").also { ch ->
            FloatOrb.call = { m -> runOnUiThread { try { ch.invokeMethod(m, null) } catch (_: Exception) {} } }
        }.setMethodCallHandler { call, result ->
            when (call.method) {
                "configure" -> { FloatOrb.configure(this, call.argument<String>("json") ?: "{}"); result.success(true) }
                "canDraw" -> result.success(FloatOrb.canDraw(this))
                "prayerTimer" -> { PrayerFloat.set(this, call.argument<Boolean>("enabled") == true); result.success(true) }
                "ask" -> {
                    try { startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName"))) } catch (_: Exception) {}
                    result.success(true)
                }
                "show" -> { FloatOrb.show(this); result.success(FloatOrb.shown) }
                "hide" -> { FloatOrb.hide(this); FloatOrb.closedByHand(this); result.success(true) }
                "shown" -> result.success(FloatOrb.shown)
                "closedByHand" -> result.success(FloatOrb.closedByHand(this))
                "drain" -> result.success(FloatOrb.drain(this))
                "reciting" -> { FloatOrb.reciting = call.argument<Boolean>("on") == true; result.success(true) }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sakina/side").setMethodCallHandler { call, result ->
            when (call.method) {
                "configure" -> { SideDhikr.configure(this, call.argument<String>("json") ?: "{}"); result.success(true) }
                "canDraw" -> result.success(SideDhikr.canDraw(this))
                "ask" -> {
                    try { startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName"))) } catch (_: Exception) {}
                    result.success(true)
                }
                "preview" -> { SideDhikr.configure(this, call.argument<String>("json") ?: "{}"); SideDhikr.show(this); result.success(true) }
                else -> result.notImplemented()
            }
        }
        // magnetic declination at the owner's place: the compass reads magnetic north, the qibla is from true north
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sakina/geo").setMethodCallHandler { call, result ->
            if (call.method == "declination") {
                val lat = call.argument<Double>("lat") ?: 0.0
                val lng = call.argument<Double>("lng") ?: 0.0
                result.success(android.hardware.GeomagneticField(lat.toFloat(), lng.toFloat(), 0f, System.currentTimeMillis()).declination.toDouble())
            } else if (call.method == "place") {
                // the area's own name in Arabic (المعادي، 15 مايو، مدينة نصر), by the phone's geocoder, off the main thread
                val lat = call.argument<Double>("lat") ?: 0.0
                val lng = call.argument<Double>("lng") ?: 0.0
                Thread {
                    val name = try {
                        @Suppress("DEPRECATION")
                        val a = android.location.Geocoder(this, java.util.Locale("ar")).getFromLocation(lat, lng, 1)?.firstOrNull()
                        a?.let { listOf(it.subLocality, it.locality, it.subAdminArea, it.adminArea).firstOrNull { n -> !n.isNullOrBlank() } }
                    } catch (_: Exception) { null }
                    runOnUiThread { result.success(name) }
                }.start()
            } else result.notImplemented()
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sakina/files").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "versionName" -> {
                        @Suppress("DEPRECATION")
                        val info = packageManager.getPackageInfo(packageName, 0)
                        result.success(info.versionName)
                    }
                    // content:// URI for a sound file in app storage, readable by the system's notification player
                    "soundUri" -> {
                        val f = File(call.argument<String>("path")!!)
                        val uri = FileProvider.getUriForFile(this, "$packageName.sounds", f)
                        for (pkg in listOf("com.android.systemui", "android", "com.samsung.android.app.aodservice")) {
                            grantUriPermission(pkg, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        result.success(uri.toString())
                    }
                    // in-app update: hand the downloaded APK to Android's installer
                    "installApk" -> {
                        val f = File(call.argument<String>("path")!!)
                        val uri = FileProvider.getUriForFile(this, "$packageName.sounds", f)
                        startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    }
                    // copy a bundled raw sound to a cache file so the in-app player can preview it
                    "rawFile" -> {
                        val name = call.argument<String>("name")!!
                        val id = resources.getIdentifier(name, "raw", packageName)
                        val out = File(cacheDir, "$name.mp3")
                        if (!out.exists()) resources.openRawResource(id).use { i -> out.outputStream().use { o -> i.copyTo(o) } }
                        result.success(out.absolutePath)
                    }
                    // soft app-open chime, only when the ringer is on (silent / vibrate / DND stay silent)
                    "chime" -> {
                        val am = getSystemService(AUDIO_SERVICE) as AudioManager
                        var played = false
                        if (am.ringerMode == AudioManager.RINGER_MODE_NORMAL) {
                            try {
                                basmala?.release()
                                val id = resources.getIdentifier("intro_basmala", "raw", packageName)
                                val mp = MediaPlayer()
                                mp.setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                                resources.openRawResourceFd(id).use { fd -> mp.setDataSource(fd.fileDescriptor, fd.startOffset, fd.length) }
                                mp.setVolume(0.55f, 0.55f)
                                mp.setOnCompletionListener { it.release(); if (basmala === it) basmala = null }
                                mp.prepare(); mp.start()
                                basmala = mp
                                played = true
                            } catch (_: Exception) {}
                        }
                        result.success(played)
                    }
                    "widget" -> {
                        SakinaWidget.save(this, call.argument<String>("data") ?: "[]")
                        result.success(true)
                    }
                    "widgets" -> {
                        HomeWidgets.save(this, call.argument<String>("data") ?: "{}")
                        result.success(true)
                    }
                    // vendor auto-start screens (Xiaomi, Oppo, Vivo, Huawei); falls back to app settings
                    "autostart" -> {
                        val targets = listOf(
                            ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity"),
                            ComponentName("com.coloros.safecenter", "com.coloros.safecenter.permission.startup.StartupAppListActivity"),
                            ComponentName("com.vivo.permissionmanager", "com.vivo.permissionmanager.activity.BgStartUpManagerActivity"),
                            ComponentName("com.huawei.systemmanager", "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"),
                        )
                        var opened = false
                        for (c in targets) {
                            try {
                                startActivity(Intent().setComponent(c).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); opened = true; break
                            } catch (_: Exception) {}
                        }
                        if (!opened) startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(opened)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("ERR", e.message, null)
            }
        }
    }
}
