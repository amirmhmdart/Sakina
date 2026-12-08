package app.sakina.app

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/*
 * What reaches the wrist (design: test/watch_alerts_preview_test.dart): the adhan per prayer,
 * before the adhan, the iqama, the day's reminders, and the page that sets them.
 */

// ---------------------------------------------------------------- Sakina's monoline icons (lib/widgets/ico.dart)
private val icons = mapOf(
    "sun" to "M8 12a4 4 0 1 0 8 0a4 4 0 1 0-8 0M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6L7 7M17 17l1.4 1.4M5.6 18.4L7 17M17 7l1.4-1.4",
    "moon" to "M19.5 14.5A7.5 7.5 0 1 1 9.5 4.5a6 6 0 0 0 10 10z",
    "mihrab" to "M6 21V11c0-3.5 6-7 6-7s6 3.5 6 7v10M3 21h18M10 21v-5a2 2 0 0 1 4 0v5",
    "alarm" to "M12 21a8 8 0 1 0 0-16a8 8 0 1 0 0 16M12 9v4l2.5 1.5M5 3L2 6M19 3l3 3",
    "quran" to "M12 6.5C10 5 7 4.5 4 5v13c3-.5 6 0 8 1.5 2-1.5 5-2 8-1.5V5c-3-.5-6 0-8 1.5zM12 6.5v13",
    "hands" to "M8 21v-5l-3-4.5V6.5a1.5 1.5 0 0 1 3 0V11M16 21v-5l3-4.5V6.5a1.5 1.5 0 0 0-3 0V11M8 11l2.5 3V21M16 11l-2.5 3V21",
    "book" to "M5 4.5A1.5 1.5 0 0 1 6.5 3H19v15H6.5A1.5 1.5 0 0 0 5 19.5zM5 19.5A1.5 1.5 0 0 0 6.5 21H19v-3M9 7h6",
    "star" to "M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8-5.2-2.8-5.2 2.8 1-5.8-4.3-4.1 5.9-.9z",
    "sunrise" to "M3 18h18M7 18a5 5 0 0 1 10 0M12 4v4M9.5 6.5L12 4l2.5 2.5M4.5 12.5l1.5 1M19.5 12.5l-1.5 1",
    "cal" to "M4 6h16v14H4zM4 10h16M8 3v5M16 3v5",
)
private val parsed = mutableMapOf<String, androidx.compose.ui.graphics.Path>()

@Composable
fun Ico(name: String, size: Dp, color: Color) = Canvas(Modifier.size(size)) {
    val path = parsed.getOrPut(name) { PathParser().parsePathString(icons[name] ?: icons.getValue("star")).toPath() }
    val k = this.size.minDimension / 24f
    scale(k, k, pivot = Offset.Zero) { drawPath(path, color, style = Stroke(width = 1.9f, cap = StrokeCap.Round, join = androidx.compose.ui.graphics.StrokeJoin.Round)) }
}

/** The candle disc with an icon, glowing a little. */
@Composable
fun CandleIcon(name: String, size: Dp = 32.dp) = Box(
    Modifier.size(size).shadow(10.dp, CircleShape, ambientColor = SK.candle, spotColor = SK.candle).background(SK.candle, CircleShape),
    contentAlignment = Alignment.Center,
) { Ico(name, size * 0.55f, SK.ink) }

// ---------------------------------------------------------------- the adhan, full screen on the wrist
class AdhanActivity : ComponentActivity() {
    // the adhan rings in its own service (WristAdhan); this screen leaves when it ends, or after 30 s
    // (the sound and the notification carry on), so the watch goes back to its face and its battery
    private val ended = object : android.content.BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) { finish() }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val p = runCatching { P.valueOf(intent.getStringExtra("p") ?: "") }.getOrDefault(P.maghrib)
        androidx.core.content.ContextCompat.registerReceiver(this, ended, android.content.IntentFilter(WristAdhan.ENDED), androidx.core.content.ContextCompat.RECEIVER_NOT_EXPORTED)
        window.decorView.postDelayed({ if (!isFinishing && !WristAdhan.playing) finish() }, 30_000)
        val preview = intent.getBooleanExtra("preview", false)
        setContent { Rtl { AdhanScreen(p, stop = {
            if (!preview) WristAdhan.stop(this, p)
            finish()
        }) } }
    }

    override fun onDestroy() { runCatching { unregisterReceiver(ended) }; super.onDestroy() }
}

@Composable
fun AdhanScreen(p: P, stop: () -> Unit) {
    val ctx = LocalContext.current
    val slot = Store.today(ctx).firstOrNull { it.p == p }
    val friday = slot?.label == "الجمعة"
    val breathe = rememberInfiniteTransition(label = "breathe")
    val b by breathe.animateFloat(0f, 1f, infiniteRepeatable(tween(2400, easing = LinearEasing), RepeatMode.Restart), label = "b")
    Sky(p, dim = 0.3f) {
        // soft rings breathe out from the centre, in time with the pulse
        Canvas(Modifier.fillMaxSize()) {
            val r = size.minDimension / 2
            for (k in 0..1) {
                val f = (b + k * 0.5f) % 1f
                drawCircle(SK.candle.copy(alpha = 0.22f * (1f - f)), r * (0.62f + 0.36f * f), style = Stroke(1.2.dp.toPx()))
            }
        }
        Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
            Spacer(Modifier.height(8.dp))
            T(if (friday) "يوم الجمعة" else "حان الآن موعد", 15.sp, color = SK.candle)
            T("أذان ${slot?.label ?: p.ar}", 28.sp, weight = FontWeight.Light, lineHeight = 36.sp)
            // the fajr adhan's own words (Abu Dawud); al-Jumu'ah 9 on Friday
            when {
                p == P.fajr -> T("الصلاة خيرٌ من النوم", 15.sp, color = SK.text2)
                friday -> T("فاسعوا إلى ذكر الله", 15.sp, color = SK.text2)
                slot != null -> T("${clock(slot.at)} ${ampm(slot.at)}", 15.sp, color = SK.text2)
            }
            Spacer(Modifier.height(10.dp))
            // no «صلّيت» while it's still calling: the watch asks after the iqama instead
            Pill("إيقاف", primary = true, width = 128.dp) { stop() }
            Spacer(Modifier.height(20.dp))
        }
    }
}

// ---------------------------------------------------------------- before the adhan, the iqama, the day's reminders
class ReminderActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val at = intent.getLongExtra("at", 0)
        val k = intent.getStringExtra("k")
        // the phone's planned reminder, or (a «جرّب» test) the one carried in the intent
        val item = Store.items(this).firstOrNull { it.at == at && it.k == k }
            ?: intent.getStringExtra("title")?.let { Item(k ?: "", at, it, intent.getStringExtra("body") ?: "", intent.getStringExtra("big"), intent.getStringExtra("pl") ?: "") }
        if (item == null) { finish(); return }
        val notificationId = intent.getIntExtra("notificationId", -1)
        val close = {
            if (notificationId >= 0) getSystemService(NotificationManager::class.java).cancel(notificationId)
            finish()
        }
        setContent {
            Rtl {
                when (item.k) {
                    "morning", "evening" -> DhikrReader(if (item.k == "morning") 0 else 1, close = close)
                    "kahf" -> WristQuranReader(QuranPosition(18, 1, 0), keepBookmark = false, close)
                    "wird" -> WristQuranReader(Store.quranPosition(this@ReminderActivity) ?: QuranPosition(1, 1, 0), keepBookmark = true, close)
                    "fridayHour" -> DuaReminder(item, close)
                    "tasbih" -> TasbihReminder()
                    else -> ReminderScreen(item, close)
                }
            }
        }
    }
}

private fun skyOf(i: Item): P = when (i.k) {
    "morning", "sunrise" -> P.fajr
    "evening", "fridayHour" -> P.asr
    "kahf" -> P.dhuhr
    "pre", "iqama", "end", "ask" -> i.prayer ?: P.isha
    else -> P.isha
}

private fun iconOf(k: String) = when (k) {
    "morning" -> "sun"; "evening" -> "moon"; "kahf" -> "quran"; "fridayHour" -> "hands"; "wird" -> "book"
    "sunrise" -> "sunrise"; "end" -> "alarm"; "occasion", "whiteDays" -> "cal"; else -> "star"
}

@Composable
fun ReminderScreen(i: Item, close: () -> Unit) {
    val ctx = LocalContext.current
    val dismiss = close
    when (i.k) {
        "pre" -> PreScreen(i)
        "iqama", "ask", "end" -> Sky(skyOf(i), dim = 0.45f) {
            Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                CandleIcon("mihrab", 36.dp)
                Spacer(Modifier.height(8.dp))
                val label = when (i.k) { "iqama" -> "إقامة صلاة"; "end" -> "الوقت قرب يخلص"; else -> "صلّيت؟" }
                T(label, 15.sp, color = SK.candle)
                T(i.prayer?.let { p -> Store.today(ctx).firstOrNull { it.p == p }?.label ?: p.ar } ?: "", 30.sp, weight = FontWeight.Light, lineHeight = 38.sp)
                Spacer(Modifier.height(10.dp))
                Pill("صلّيت", primary = true, width = 128.dp) {
                    if (i.day == Store.today()) {
                        i.prayer?.let { Store.mark(ctx, it, true); PhoneLink.refresh(ctx) }
                    }
                    dismiss()
                }
            }
        }
        else -> Sky(skyOf(i), dim = 0.55f) {
            ScalingLazyColumn(
                Modifier.fillMaxSize(),
                horizontalAlignment = Alignment.CenterHorizontally,
                contentPadding = PaddingValues(horizontal = 24.dp, vertical = 28.dp),
                verticalArrangement = Arrangement.spacedBy(7.dp),
            ) {
                item { CandleIcon(iconOf(i.k)) }
                item { T(i.title, 19.sp, weight = FontWeight.SemiBold, lineHeight = 24.sp) }
                item { T(i.big ?: i.body, 16.sp, color = SK.text2, lineHeight = 25.sp) }
                item { Pill("إغلاق", primary = true, width = 118.dp, onClick = dismiss) }
            }
        }
    }
}

@Composable
private fun DuaReminder(i: Item, close: () -> Unit) {
    val ctx = LocalContext.current
    var chapter by remember { mutableStateOf<Int?>(null) }
    BackHandler { if (chapter != null) chapter = null else close() }
    chapter?.let { DhikrReader(it) { chapter = null }; return }
    Sky(skyOf(i), dim = 0.55f) {
        ScalingLazyColumn(
            Modifier.fillMaxSize(),
            horizontalAlignment = Alignment.CenterHorizontally,
            contentPadding = PaddingValues(horizontal = 22.dp, vertical = 28.dp),
        ) {
            item { T(i.title, 19.sp, color = SK.candle) }
            item { T(i.big ?: i.body, 15.sp, color = SK.text2, lineHeight = 22.sp) }
            for ((index, c) in chapters(ctx).withIndex()) {
                if (c.title.startsWith("دعاء") || c.title.startsWith("أدعية")) {
                    item(key = index) { Toggle(c.title, "", null) { chapter = index } }
                }
            }
        }
    }
}

/** Minutes to the adhan, on a candle ring that empties as it comes. */
@Composable
fun PreScreen(i: Item) {
    val ctx = LocalContext.current
    val p = i.prayer ?: P.maghrib
    val slot = (Store.today(ctx) + Store.times(ctx, java.time.LocalDate.now().plusDays(1))).firstOrNull { it.p == p && it.at >= i.at }
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { delay(5_000); now = System.currentTimeMillis() } }
    // a real reminder comes at most an hour before its adhan; a «جرّب» test (sent now) shows the usual 10 minutes
    val target = slot?.at?.takeIf { it - i.at <= 61 * 60_000 } ?: (i.at + 10 * 60_000)
    val total = (target - i.at).coerceAtLeast(60_000)
    val left = (target - now).coerceAtLeast(0)
    val mins = ((left + 59_999) / 60_000).toInt()
    Sky(p, dim = 0.5f) {
        Canvas(Modifier.fillMaxSize().padding(17.dp)) {
            drawArc(Color.White.copy(alpha = 0.10f), 0f, 360f, false, style = Stroke(3.dp.toPx()))
            drawArc(SK.candle, -90f, 360f * (left.toFloat() / total).coerceIn(0f, 1f), false, style = Stroke(3.dp.toPx(), cap = StrokeCap.Round))
        }
        Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
            T(slot?.label ?: p.ar, 18.sp, color = SK.candle)
            T(if (mins == 0) "دلوقتي" else "$mins", if (mins == 0) 34.sp else 56.sp, weight = FontWeight.ExtraLight, lineHeight = 58.sp)
            if (mins > 0) T(if (mins in 3..10) "دقايق على الأذان" else "دقيقة على الأذان", 15.sp, color = SK.text2)
            T("${clock(target)} ${ampm(target)}", 14.sp, color = SK.text3)
        }
    }
}

// ---------------------------------------------------------------- 6 · «الإعدادات»: the place, and how the wrist alerts
private val pulseNames = listOf("نبضة التكبير", "هادية", "قوية")
private val soundNames = mapOf(-1 to "زي الموبايل", 2 to "الأذان كامل", 1 to "تكبيرتين", 0 to "من غير صوت")

@Composable
fun AlertsPage(tick: Long, pickCity: () -> Unit) {
    val ctx = LocalContext.current
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    var v by remember { mutableIntStateOf(0) } // bumps on every change, so the rows redraw
    fun flip(key: String) { Store.set(ctx, key, !Store.on(ctx, key)); AdhanAlarm.arm(ctx); v++ }
    // Android 13+ asks for it; older watches have it on unless the owner switched it off
    val nm = ctx.getSystemService(NotificationManager::class.java)
    val canNotify = nm.areNotificationsEnabled()
    val phone = Store.phoneLive(ctx)
    var locating by remember { androidx.compose.runtime.mutableStateOf(false) }
    Sky(P.isha, dim = 0.6f) {
        ScalingLazyColumn(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, contentPadding = PaddingValues(horizontal = 14.dp, vertical = 26.dp)) {
            item { T("الإعدادات", 16.sp, color = SK.candle) }
            if (!canNotify) item {
                Toggle("اسمح بالإشعارات", "عشان الأذان يوصلك", null) { openSettings(ctx, android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS) }
            }
            item { Head("المكان") }
            val usingPhone = Store.usesPhonePlace(ctx)
            val sync = Store.lastSync(ctx)
            item {
                val source = if (usingPhone) "موقع الموبايل" else "موقع الساعة"
                val updated = if (sync > 0) "آخر مزامنة: ${java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.SHORT, java.text.DateFormat.SHORT).format(java.util.Date(sync))}" else "لم تتم المزامنة"
                Toggle("${Store.city(ctx)} · $source", updated, null) { pickCity() }
            }
            if (Store.hasPhoneState(ctx) && !usingPhone) item {
                Toggle("استخدم موقع الموبايل", "الموقع من آخر مزامنة", null) { Store.preferPhonePlace(ctx); PhoneLink.refresh(ctx); v++ }
            }
            if (!usingPhone || !phone) {
                item(key = "loc$v") {
                    Toggle(if (locating) "بندوّر…" else "استخدم مكاني", "مرة واحدة، من غير متابعة", null) {
                        if (locating) return@Toggle
                        if (!Where.allowed(ctx)) { pickCity(); return@Toggle }
                        locating = true
                        scope.launch { Where.locate(ctx); locating = false; v++ }
                    }
                }
                item(key = "method$v") {
                    Toggle("طريقة الحساب", METHODS.firstOrNull { it.first == Store.method(ctx) }?.second ?: "الهيئة المصرية", null) {
                        val i = METHODS.indexOfFirst { it.first == Store.method(ctx) }
                        Store.setOwnMethod(ctx, METHODS[(i + 1) % METHODS.size].first); PhoneLink.refresh(ctx); v++
                    }
                }
                item(key = "asr$v") {
                    Toggle("العصر", if (Store.ownHanafi(ctx)) "الحنفي" else "الجمهور", null) {
                        Store.setOwnHanafi(ctx, !Store.ownHanafi(ctx)); PhoneLink.refresh(ctx); v++
                    }
                }
            }
            item { Head("الأذان على الساعة") }
            item(key = "sound$v") {
                // «زي الموبايل» only means something with the phone app; alone, the default is the whole adhan
                Toggle("الصوت", if (Store.soundPick(ctx) == -1 && !phone) "الأذان كامل" else soundNames[Store.soundPick(ctx)] ?: "", null) {
                    val order = listOf(-1, 2, 1, 0)
                    Store.setSoundPick(ctx, order[(order.indexOf(Store.soundPick(ctx)) + 1) % order.size]); v++
                }
            }
            item(key = "pulse$v") {
                Toggle("النبضة", pulseNames[Store.pulse(ctx)], null) {
                    val n = (Store.pulse(ctx) + 1) % 3
                    Store.setPulse(ctx, n); AdhanAlarm.tryPulse(ctx, n); v++
                }
            }
            item(key = "screen$v") { Toggle("إضاءة الشاشة", "عند وصول التنبيه", Store.on(ctx, "s_screen")) { flip("s_screen") } }
            item { Head("الصلوات") }
            for (p in P.entries) item(key = "${p.name}$v") {
                val mode = Store.mode(ctx, p)
                val sub = when {
                    mode == 0 -> "مقفولة في الموبايل"
                    mode == 1 -> "تنبيه هادي"
                    Store.sound(ctx, p) == 2 -> "الأذان كامل"
                    Store.sound(ctx, p) == 1 -> "تكبيرتين"
                    else -> "نبضة بس"
                }
                Toggle(p.ar, sub, Store.on(ctx, "p_${p.name}") && mode > 0) { if (mode > 0) flip("p_${p.name}") }
            }
            item { Head("على الساعة كمان") }
            item(key = "sun$v") {
                if (Store.sunriseManagedByPhone(ctx)) {
                    val status = if (Store.on(ctx, "sunrise")) "الشروق · على الساعة" else "الشروق · حسب إعداد الموبايل"
                    T(status, 12.sp, color = SK.text2)
                } else {
                    Toggle("الشروق", "تنبيه انتهاء وقت الفجر", Store.on(ctx, "sunrise")) { flip("sunrise") }
                }
            }
            if (phone) {
                item(key = "pre$v") { Toggle("قبل الأذان", "", Store.on(ctx, "pre")) { flip("pre") } }
                item(key = "iq$v") { Toggle("الإقامة وصلّيت؟", "", Store.on(ctx, "iqama")) { flip("iqama") } }
            } else item(key = "iq$v") { Toggle("صلّيت؟", "بعد الأذان بنص ساعة", Store.on(ctx, "iqama")) { flip("iqama") } }
            item(key = "end$v") { Toggle("قبل خروج وقت الصلاة", "بربع ساعة، لو ما علّمتش صلّيت", Store.on(ctx, "end")) { flip("end") } }
            item(key = "timer$v") { Toggle("مؤقّت على شاشة اليوم", "عشر دقايق قبل الصلاة وعشر بعدها", Store.on(ctx, "prayerTimer")) { flip("prayerTimer") } }
            item(key = "ad$v") { Toggle("الأذكار", "الصباح والمساء", Store.on(ctx, "adhkar")) { flip("adhkar") } }
            item(key = "kahf$v") { Toggle("سورة الكهف", "تنبيه يوم الجمعة", Store.on(ctx, "kahf")) { flip("kahf") } }
            item(key = "friday$v") { Toggle("أدعية الجمعة", "آخر ساعة قبل المغرب", Store.on(ctx, "fridayHour")) { flip("fridayHour") } }
            item(key = "tasbih$v") { Toggle("تذكير التسبيح", "بعد الصلاة بـ15 دقيقة", Store.on(ctx, "tasbih")) { flip("tasbih") } }
            if (phone) item(key = "more$v") { Toggle("باقي التذكيرات", "الكهف، الورد، المناسبات", Store.on(ctx, "more")) { flip("more") } }
            item { Head("سكينة") }
            item { Toggle("شارك سكينة", "رابط Google Play", null) { shareSakina(ctx, false) } }
            item { Toggle("دعوة الاختبار الداخلي", "للحسابات اللي في قائمة المختبرين", null) { shareSakina(ctx, true) } }
            if (BuildConfig.GITHUB_UPDATES) {
                item { Toggle("تحقّق من تحديث", "إصدارات GitHub", null) { watchReleaseCheck(ctx) } }
            }
            item { Head("جرّب") }
            item { Toggle("معاينة شاشة الأذان", "تفتح الشاشة الآن", null) {
                ctx.startActivity(Intent(ctx, AdhanActivity::class.java).putExtra("p", Store.next(ctx).first.p.name).putExtra("preview", true))
            } }
            item { Toggle("اختبر وصول إشعار الأذان", "بعد 10 ثوانٍ · أغلق الشاشة", null) { AdhanAlarm.test(ctx, "adhan", 10_000) } }
            if (phone) item { Toggle("جرّب قبل الأذان", "دلوقتي", null) { AdhanAlarm.test(ctx, "pre") } }
            item { Toggle("معاينة قارئ الأذكار", "يفتح ورد الصباح الآن", null) {
                ctx.startActivity(Intent(ctx, ReminderActivity::class.java).putExtra("k", "morning").putExtra("title", "أذكار الصباح"))
            } }
            item { Toggle("اختبر وصول إشعار الأذكار", "بعد 10 ثوانٍ", null) { AdhanAlarm.test(ctx, "morning", 10_000) } }
            item { Toggle("اختبر وصول إشعار التسبيح", "بعد 10 ثوانٍ", null) { AdhanAlarm.test(ctx, "tasbih", 10_000) } }
            item {
                T(if (phone) "المواعيد وأوقات التنبيه من إعدادات سكينة على الموبايل" else "سكينة شغالة على الساعة لوحدها، ولو نزّلتها على الموبايل هتتربط بيها",
                    13.sp, color = SK.text3, lineHeight = 18.sp, modifier = Modifier.padding(top = 6.dp))
            }
        }
    }
}

/** Opens one of the watch's settings pages for Sakina (falls back to the app's page). */
private fun openSettings(ctx: Context, action: String) {
    val pkg = ctx.packageName
    val tries = listOf(
        Intent(action).setData(android.net.Uri.parse("package:$pkg")).putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, pkg),
        Intent(action).putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, pkg),
        Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS).setData(android.net.Uri.parse("package:$pkg")),
    )
    for (i in tries) if (runCatching { ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }.isSuccess) return
}

@Composable
private fun Head(t: String) = T(t, 14.sp, color = SK.candle, modifier = Modifier.padding(top = 8.dp, bottom = 2.dp))

/** A glass row with a title, a candle subtitle, and a switch (or none, for a row that cycles). */
@Composable
internal fun Toggle(title: String, sub: String, on: Boolean?, tap: () -> Unit) = Row(
    Modifier.fillMaxWidth().heightIn(min = 50.dp).glass(25.dp).clickable(onClick = tap).padding(horizontal = 16.dp, vertical = 6.dp),
    verticalAlignment = Alignment.CenterVertically,
) {
    Column(Modifier.weight(1f)) {
        T(title, 16.sp, weight = FontWeight.SemiBold, align = androidx.compose.ui.text.style.TextAlign.Start)
        if (sub.isNotEmpty()) T(sub, 13.sp, color = SK.candle, align = androidx.compose.ui.text.style.TextAlign.Start)
    }
    if (on != null) {
        Spacer(Modifier.width(8.dp))
        Box(
            Modifier.size(36.dp, 21.dp).background(if (on) SK.candle else Color.White.copy(alpha = 0.22f), RoundedCornerShape(11.dp)).padding(2.5.dp),
            contentAlignment = if (on) Alignment.CenterEnd else Alignment.CenterStart,
        ) { Box(Modifier.size(16.dp).background(if (on) SK.ink else Color.White.copy(alpha = 0.75f), CircleShape)) }
    }
}

@Composable
private fun TasbihReminder() {
    var picking by remember { mutableStateOf(false) }
    androidx.activity.compose.BackHandler(picking) { picking = false }
    if (picking) TasbihPicker { picking = false } else Tasbih(true) { picking = true }
}

private fun shareSakina(ctx: Context, tester: Boolean) {
    val store = "https://play.google.com/store/apps/details?id=app.sakina.app"
    val text = if (tester) {
        "جرّب سكينة على Wear OS ⌚\nافتح رابط الاختبار بحساب Google المضاف للقائمة، اضغط Become a tester، وثبّتها على ساعتك من المتجر.\nhttps://play.google.com/apps/internaltest/4697836162371306847\n$store"
    } else "سكينة على الساعة ⌚ · الصلاة والقرآن والأذكار\n$store"
    runCatching {
        ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain")
            .putExtra(Intent.EXTRA_TEXT, text), "شارك سكينة").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }.onFailure {
        ctx.getSystemService(android.content.ClipboardManager::class.java)
            .setPrimaryClip(android.content.ClipData.newPlainText("سكينة", text))
        android.widget.Toast.makeText(ctx, "تم نسخ الرابط", android.widget.Toast.LENGTH_SHORT).show()
    }
}

private fun watchReleaseCheck(ctx: Context) {
    Thread {
        val result = runCatching {
            val connection = java.net.URL("https://api.github.com/repos/amirmhmdart/Sakina/releases/latest").openConnection()
            connection.connectTimeout = 6000
            connection.readTimeout = 6000
            val version = connection.getInputStream().bufferedReader().use {
                org.json.JSONObject(it.readText()).getString("tag_name").removePrefix("v")
            }
            val current = ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName.orEmpty()
            val latestParts = version.split('.').map { it.toIntOrNull() ?: 0 }
            val currentParts = current.split('.').map { it.toIntOrNull() ?: 0 }
            val comparison = (0..2).map { index ->
                latestParts.getOrElse(index) { 0 }.compareTo(currentParts.getOrElse(index) { 0 })
            }.firstOrNull { it != 0 } ?: 0
            version.takeIf { comparison > 0 }
        }
        android.os.Handler(android.os.Looper.getMainLooper()).post {
            val version = result.getOrNull()
            if (version == null) {
                android.widget.Toast.makeText(ctx,
                    if (result.isSuccess) "سكينة على آخر إصدار" else "تعذّر التحقق من التحديث",
                    android.widget.Toast.LENGTH_SHORT).show()
            } else {
                android.widget.Toast.makeText(ctx, "إصدار جديد: $version", android.widget.Toast.LENGTH_SHORT).show()
                runCatching {
                    ctx.startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse("https://github.com/amirmhmdart/Sakina/releases/latest"))
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                }
            }
        }
    }.start()
}
