package app.sakina.app

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Bundle
import androidx.activity.ComponentActivity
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
    private var player: MediaPlayer? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val p = runCatching { P.valueOf(intent.getStringExtra("p") ?: "") }.getOrDefault(P.maghrib)
        // the takbir from the watch's own speaker, when it's switched on; the screen stays while it plays
        if (intent.getBooleanExtra("sound", false) && savedInstanceState == null) {
            player = runCatching {
                MediaPlayer().apply {
                    setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
                    // looked up by name: the recording isn't in the public repo (see android/wear/NOT_INCLUDED.md)
                    val id = resources.getIdentifier("takbir", "raw", packageName)
                    resources.openRawResourceFd(id).use { setDataSource(it.fileDescriptor, it.startOffset, it.length) }
                    setOnCompletionListener { finish() }
                    prepare()
                    start()
                }
            }.getOrNull()
        }
        // like the phone: the adhan screen leaves by itself (the notification stays), so the watch goes
        // back to its face and its battery
        window.decorView.postDelayed({ if (!isFinishing && player?.isPlaying != true) finish() }, 15_000)
        window.decorView.postDelayed({ if (!isFinishing) finish() }, 40_000)
        setContent { Rtl { AdhanScreen(p, stop = { stopSound(); finish() }) } }
    }

    private fun stopSound() { runCatching { player?.stop(); player?.release() }; player = null }
    override fun onDestroy() { stopSound(); super.onDestroy() }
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
            Pill("صلّيت", primary = true, width = 128.dp) {
                Store.mark(ctx, p, true)
                ctx.getSystemService(NotificationManager::class.java).cancel(AdhanAlarm.NOTE)
                PhoneLink.refresh(ctx)
                stop()
            }
            Spacer(Modifier.height(6.dp))
            Pill("إيقاف", width = 128.dp) {
                ctx.getSystemService(NotificationManager::class.java).cancel(AdhanAlarm.NOTE)
                PhoneLink.stopPhoneAdhan(ctx)
                stop()
            }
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
        window.decorView.postDelayed({ if (!isFinishing) finish() }, 45_000)
        setContent { Rtl { ReminderScreen(item) { finish() } } }
    }
}

private fun skyOf(i: Item): P = when (i.k) {
    "morning", "sunrise" -> P.fajr
    "evening", "fridayHour" -> P.asr
    "kahf" -> P.dhuhr
    "pre", "iqama", "end" -> i.prayer ?: P.isha
    else -> P.isha
}

private fun iconOf(k: String) = when (k) {
    "morning" -> "sun"; "evening" -> "moon"; "kahf" -> "quran"; "fridayHour" -> "hands"; "wird" -> "book"
    "sunrise" -> "sunrise"; "end" -> "alarm"; "occasion", "whiteDays" -> "cal"; else -> "star"
}

@Composable
fun ReminderScreen(i: Item, close: () -> Unit) {
    val ctx = LocalContext.current
    val dismiss = {
        ctx.getSystemService(NotificationManager::class.java).let { nm -> for (id in listOf(AdhanAlarm.NOTE_SOFT, 79, 80)) nm.cancel(id) }
        close()
    }
    when (i.k) {
        "pre" -> PreScreen(i)
        "iqama" -> Sky(skyOf(i), dim = 0.45f) {
            Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                CandleIcon("mihrab", 36.dp)
                Spacer(Modifier.height(8.dp))
                T("إقامة صلاة", 15.sp, color = SK.candle)
                T(i.prayer?.let { p -> Store.today(ctx).firstOrNull { it.p == p }?.label ?: p.ar } ?: "", 30.sp, weight = FontWeight.Light, lineHeight = 38.sp)
                Spacer(Modifier.height(10.dp))
                Pill("صلّيت", primary = true, width = 128.dp) {
                    i.prayer?.let { Store.mark(ctx, it, true); PhoneLink.refresh(ctx) }
                    dismiss()
                }
            }
        }
        else -> Sky(skyOf(i), dim = 0.55f) {
            val chapter = when (i.k) { "morning" -> 0; "evening" -> 1; else -> null }
            // the adhkar show their first words, from the watch's own sourced list
            val first = chapter?.let { c -> chapters(ctx).getOrNull(c)?.items?.firstOrNull { !it.text.startsWith("اللَّهُ لَا إِلَٰهَ") && !it.text.startsWith("قُلْ") } }
            Column(Modifier.fillMaxSize().padding(horizontal = 26.dp), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                CandleIcon(iconOf(i.k))
                Spacer(Modifier.height(6.dp))
                T(i.title, 19.sp, weight = FontWeight.SemiBold, lineHeight = 24.sp)
                Spacer(Modifier.height(3.dp))
                if (first != null) {
                    T(first.text.let { t -> if (t.length <= 90) t else t.take(90).substringBeforeLast(' ').trimEnd('،', ' ') + " …" }, 16.sp, family = SK.dhikr, color = SK.pearl, lineHeight = 26.sp, modifier = Modifier.heightIn(max = 54.dp))
                    T(first.source, 12.sp, color = SK.text3)
                } else {
                    T(i.body, 15.sp, color = SK.text2, lineHeight = 21.sp)
                }
                Spacer(Modifier.height(8.dp))
                if (chapter != null) Pill("اقرأ", primary = true, width = 118.dp) {
                    ctx.startActivity(Intent(ctx, MainActivity::class.java).putExtra("chapter", chapter).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP))
                    dismiss()
                } else Pill("تمام", primary = true, width = 118.dp) { dismiss() }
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

// ---------------------------------------------------------------- 6 · «التنبيهات»: how the wrist alerts
private val pulseNames = listOf("نبضة التكبير", "هادية", "قوية")

@Composable
fun AlertsPage() {
    val ctx = LocalContext.current
    var v by remember { mutableIntStateOf(0) } // bumps on every change, so the rows redraw
    fun flip(key: String) { Store.set(ctx, key, !Store.on(ctx, key)); AdhanAlarm.arm(ctx); v++ }
    // Android 13+ asks for it; older watches have it on unless the owner switched it off
    val canNotify = ctx.getSystemService(NotificationManager::class.java).areNotificationsEnabled()
    Sky(P.isha, dim = 0.6f) {
        ScalingLazyColumn(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, contentPadding = PaddingValues(horizontal = 14.dp, vertical = 26.dp)) {
            item { T("التنبيهات", 16.sp, color = SK.candle) }
            if (!canNotify) item { T("اسمح لسكينة بالإشعارات من إعدادات الساعة، عشان الأذان يظهر", 13.sp, color = SK.candle, lineHeight = 18.sp) }
            item { Head("الأذان على الساعة") }
            item(key = "pulse$v") {
                Toggle("النبضة", pulseNames[Store.pulse(ctx)], null) {
                    val n = (Store.pulse(ctx) + 1) % 3
                    Store.setPulse(ctx, n); AdhanAlarm.tryPulse(ctx, n); v++
                }
            }
            item(key = "sound$v") { Toggle("صوت من الساعة", "تكبيرتان قصيرتان", Store.on(ctx, "s_sound")) { flip("s_sound") } }
            item(key = "screen$v") { Toggle("الشاشة تنوّر", "تمشي بعد 15 ث", Store.on(ctx, "s_screen")) { flip("s_screen") } }
            item { Head("الصلوات") }
            for (p in P.entries) item(key = "${p.name}$v") {
                val mode = Store.mode(ctx, p)
                val sub = when {
                    mode == 0 -> "مقفولة في الموبايل"
                    mode == 1 -> "تنبيه هادي"
                    Store.on(ctx, "s_sound") -> "أذان + صوت"
                    else -> "أذان"
                }
                Toggle(p.ar, sub, Store.on(ctx, "p_${p.name}") && mode > 0) { if (mode > 0) flip("p_${p.name}") }
            }
            item { Head("على الساعة كمان") }
            item(key = "pre$v") { Toggle("قبل الأذان", "", Store.on(ctx, "pre")) { flip("pre") } }
            item(key = "iq$v") { Toggle("الإقامة", "", Store.on(ctx, "iqama")) { flip("iqama") } }
            item(key = "ad$v") { Toggle("الأذكار", "الصباح والمساء", Store.on(ctx, "adhkar")) { flip("adhkar") } }
            item(key = "more$v") { Toggle("باقي التذكيرات", "الكهف، الورد، المناسبات", Store.on(ctx, "more")) { flip("more") } }
            item { Head("جرّب") }
            item { Toggle("جرّب الأذان", "بعد 10 ثواني · اقفل الشاشة", null) { AdhanAlarm.test(ctx, "adhan", 10_000) } }
            item { Toggle("جرّب قبل الأذان", "دلوقتي", null) { AdhanAlarm.test(ctx, "pre") } }
            item { Toggle("جرّب الإقامة", "دلوقتي", null) { AdhanAlarm.test(ctx, "iqama") } }
            item { Toggle("جرّب الأذكار", "دلوقتي", null) { AdhanAlarm.test(ctx, "morning") } }
            item { T("المواعيد نفسها من إعدادات سكينة على الموبايل", 13.sp, color = SK.text3, lineHeight = 18.sp, modifier = Modifier.padding(top = 6.dp)) }
        }
    }
}

@Composable
private fun Head(t: String) = T(t, 14.sp, color = SK.candle, modifier = Modifier.padding(top = 8.dp, bottom = 2.dp))

/** A glass row with a title, a candle subtitle, and a switch (or none, for a row that cycles). */
@Composable
private fun Toggle(title: String, sub: String, on: Boolean?, tap: () -> Unit) = Row(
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
