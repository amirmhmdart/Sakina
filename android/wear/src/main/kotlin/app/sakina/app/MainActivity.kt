package app.sakina.app

import android.Manifest
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.draw.scale
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.rotary.onRotaryScrollEvent
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import androidx.wear.compose.foundation.lazy.rememberScalingLazyListState
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONArray
import kotlin.math.abs
import kotlin.math.roundToInt

/*
 * Sakina on the watch, design v2 (test/watch_preview_test.dart draws the same screens):
 * one night mood (the isha sky) under every page, the next prayer's sky on the home page,
 * the phone's glass cards, type no smaller than 14 sp, lists that follow the round screen.
 */

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        PhoneLink.hello(this)
        PhoneLink.refresh(this)
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
        val cold = savedInstanceState == null
        setContent { Rtl { Root(splash = cold) } }
    }
}

/** Sakina reads right to left whatever the watch's language is. */
@Composable
fun Rtl(content: @Composable () -> Unit) = CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl, content = content)

@Composable
fun Root(splash: Boolean) {
    var showSplash by remember { mutableStateOf(splash) }
    if (showSplash) Splash { showSplash = false } else App()
}

// ---------------------------------------------------------------- 0 · the logo, in one breath (~1 s)
@Composable
fun Splash(done: () -> Unit) {
    val a = remember { Animatable(0f) }
    val glow = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        // the first frames go to loading fonts and the sky; start the clock once something is on screen
        repeat(3) { androidx.compose.runtime.withFrameNanos { } }
        launch { glow.animateTo(1f, tween(900, easing = FastOutSlowInEasing)) }
        a.animateTo(1f, tween(900, easing = FastOutSlowInEasing))
        delay(500)
        done()
    }
    Box(Modifier.fillMaxSize().background(Color(0xFF0E0816)), contentAlignment = Alignment.Center) {
        Box(Modifier.size(170.dp).alpha(glow.value * 0.5f).background(Brush.radialGradient(listOf(SK.lilac.copy(alpha = 0.22f), Color.Transparent)), CircleShape))
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            // the white logo rises out of nothing: a soft edge of light climbs through it (a mask)
            val f = a.value
            Image(
                painterResource(R.drawable.logo), null,
                Modifier.width(140.dp)
                    .graphicsLayer { compositingStrategy = androidx.compose.ui.graphics.CompositingStrategy.Offscreen; scaleX = 1.04f - 0.04f * f; scaleY = scaleX }
                    .drawWithContent {
                        drawContent()
                        val edge = 1.25f - 1.6f * f
                        drawRect(
                            Brush.verticalGradient(
                                0f to Color.Transparent,
                                (edge).coerceIn(0f, 1f) to Color.Transparent,
                                (edge + 0.35f).coerceIn(0f, 1f) to Color.White,
                                1f to Color.White,
                            ),
                            blendMode = androidx.compose.ui.graphics.BlendMode.DstIn,
                        )
                    },
                colorFilter = ColorFilter.tint(Color.White),
            )
            Spacer(Modifier.height(6.dp))
            T("S A K I N A", 10.sp, color = Color.White.copy(alpha = 0.7f * f), weight = FontWeight.Normal)
        }
    }
}

@Composable
fun App() {
    var chapter by remember { mutableStateOf<Int?>(null) }
    val pager = rememberPagerState { 5 }
    // ticks every 20 s so the countdown and marks stay fresh
    var tick by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { delay(20_000); tick = System.currentTimeMillis() } }

    if (chapter != null) {
        BackHandler { chapter = null }
        DhikrReader(chapter!!) { chapter = null }
        return
    }
    Box(Modifier.fillMaxSize().background(SK.bg)) {
        // pages move the watch's way (swipe right-to-left for the next one): a left-to-right swipe
        // is the system's "close", so the pager stays LTR while every page reads right to left
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            HorizontalPager(pager, Modifier.fillMaxSize()) { page ->
                Rtl {
                    when (page) {
                        0 -> Home(tick)
                        1 -> Prayers(tick)
                        2 -> Tasbih(pager.currentPage == 2)
                        3 -> AdhkarList { chapter = it }
                        else -> QiblaPage(pager.currentPage == 4)
                    }
                }
            }
            // dots follow the swipe (first page on the left) and fade away after a moment, like Wear OS's own
            // pager, so they never sit on top of the content
            var dotsOn by remember { mutableStateOf(true) }
            LaunchedEffect(pager.currentPage, pager.isScrollInProgress) {
                dotsOn = true
                if (!pager.isScrollInProgress) { delay(1800); dotsOn = false }
            }
            val dotsAlpha by animateFloatAsState(if (dotsOn) 1f else 0f, tween(400), label = "dots")
            Row(Modifier.align(Alignment.BottomCenter).padding(bottom = 9.dp).alpha(dotsAlpha), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                for (i in 0 until 5) Box(Modifier.size(if (pager.currentPage == i) 7.dp else 5.dp).background(if (pager.currentPage == i) SK.pearl else SK.pearl.copy(alpha = 0.3f), CircleShape))
            }
        }
    }
}

// ---------------------------------------------------------------- 1 · next prayer
@Composable
fun Home(tick: Long) {
    val ctx = LocalContext.current
    val (next, _) = Store.next(ctx, tick)
    Sky(next.p, dim = 0.12f) {
        Column(Modifier.fillMaxSize().padding(top = 18.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            T(dateLabel(), 14.sp, color = SK.text2)
            Spacer(Modifier.height(2.dp))
            T(next.label, 20.sp, color = SK.candle)
            T(clock(next.at), 54.sp, weight = FontWeight.ExtraLight, lineHeight = 56.sp)
            Box(Modifier.glass(18.dp).padding(horizontal = 14.dp, vertical = 4.dp)) { T(inLabel(next.at, tick), 15.sp) }
            if (!Store.hasPhoneState(ctx)) {
                Spacer(Modifier.height(6.dp))
                T("افتح سكينة على الموبايل مرة", 14.sp, color = SK.text2)
            }
        }
    }
}

// ---------------------------------------------------------------- 2 · today's prayers + «صلّيت»
@Composable
fun Prayers(tick: Long) {
    val ctx = LocalContext.current
    val haptic = LocalHapticFeedback.current
    var version by remember { mutableIntStateOf(0) }
    val slots = Store.today(ctx)
    val (next, _) = Store.next(ctx, tick)
    // open centred on the next prayer (item 0 is the title)
    val state = rememberScalingLazyListState(initialCenterItemIndex = (slots.indexOfFirst { it.p == next.p && it.at == next.at }.takeIf { it >= 0 } ?: 4) + 1)
    Sky(P.isha, dim = 0.3f) {
        ScalingLazyColumn(Modifier.fillMaxSize(), state = state, horizontalAlignment = Alignment.CenterHorizontally, contentPadding = PaddingValues(horizontal = 14.dp, vertical = 26.dp)) {
            // the day's count is the title: the one number this page is for
            item { T("صلّيت ${Store.prayedCount(ctx)} من 5", 16.sp, color = SK.candle) }
            for (s in slots) item(key = "${s.p}$version") {
                val done = Store.prayed(ctx, s.p)
                val isNext = s.p == next.p && s.at == next.at
                val passed = s.at <= tick
                Row(
                    Modifier
                        .fillMaxWidth()
                        .height(48.dp)
                        .glass(24.dp, lit = isNext)
                        .clickable(enabled = passed || done) {
                            Store.mark(ctx, s.p, !done)
                            haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                            PhoneLink.refresh(ctx)
                            version++
                        }
                        .padding(horizontal = 14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    // right to left: the name, then the time, then the check on the far side
                    T(s.label, 18.sp, weight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    T(clock(s.at), 17.sp, color = if (isNext) SK.candle else SK.pearl)
                    Spacer(Modifier.width(10.dp))
                    Check(done)
                }
            }
            item { T("اضغط على الصلاة بعد ما تصلّيها", 13.sp, color = SK.text2, modifier = Modifier.padding(top = 4.dp)) }
        }
    }
}

@Composable
fun Check(done: Boolean) = Box(
    Modifier.size(26.dp).background(if (done) SK.candle else Color.Transparent, CircleShape).border(1.5.dp, if (done) SK.candle else Color.White.copy(alpha = 0.4f), CircleShape),
    contentAlignment = Alignment.Center,
) {
    if (done) Canvas(Modifier.size(13.dp)) {
        val p = Path().apply { moveTo(size.width * 0.1f, size.height * 0.55f); lineTo(size.width * 0.4f, size.height * 0.85f); lineTo(size.width * 0.92f, size.height * 0.15f) }
        drawPath(p, SK.ink, style = Stroke(width = 2.4f.dp.toPx(), cap = StrokeCap.Round))
    }
}

/** A thin candle ring around the round screen: tasbih and dhikr counts. */
@Composable
fun EdgeRing(progress: Float) {
    val p by animateFloatAsState(progress.coerceIn(0f, 1f), label = "ring")
    Canvas(Modifier.fillMaxSize().padding(6.dp)) {
        drawArc(Color.White.copy(alpha = 0.10f), 0f, 360f, false, style = Stroke(6.dp.toPx()))
        drawArc(SK.candle, -90f, 360f * p, false, style = Stroke(6.dp.toPx(), cap = StrokeCap.Round))
    }
}

// ---------------------------------------------------------------- 3 · tasbih (tap anywhere, or turn the bezel)
private val tasbihCycle = listOf("سُبْحَانَ اللَّه" to 33, "الْحَمْدُ لِلَّه" to 33, "اللَّهُ أَكْبَر" to 34)

@Composable
fun Tasbih(active: Boolean) {
    val ctx = LocalContext.current
    val haptic = LocalHapticFeedback.current
    var n by remember { mutableIntStateOf(Store.tasbih(ctx)) }
    var total by remember { mutableIntStateOf(Store.tasbihTotal(ctx)) }
    var acc by remember { mutableFloatStateOf(0f) }
    val focus = remember { FocusRequester() }
    LaunchedEffect(active) { if (active) runCatching { focus.requestFocus() } }

    // n counts through the 100 of the after-prayer tasbih: 33 + 33 + 34
    val stage = when { n < 33 -> 0; n < 66 -> 1; else -> 2 }
    val inStage = n - stage * 33
    val goal = tasbihCycle[stage].second
    fun add() {
        val nx = (n + 1) % 100
        val crossed = nx == 33 || nx == 66 || nx == 0
        n = nx; total++
        Store.setTasbih(ctx, n, 1)
        haptic.performHapticFeedback(if (crossed) HapticFeedbackType.LongPress else HapticFeedbackType.TextHandleMove)
    }
    Sky(P.isha, dim = 0.35f) {
        Box(
            Modifier
                .fillMaxSize()
                .onRotaryScrollEvent { e -> acc += e.verticalScrollPixels; if (abs(acc) > 48f) { acc = 0f; add() }; true }
                .focusRequester(focus)
                .focusable()
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { add() },
            contentAlignment = Alignment.Center,
        ) {
            EdgeRing(inStage.toFloat() / goal)
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                T(tasbihCycle[stage].first, 23.sp, color = SK.lilacSoft, family = SK.dhikr)
                T("$inStage", 68.sp, weight = FontWeight.ExtraLight, lineHeight = 70.sp)
                T("من $goal · المجموع $total", 14.sp, color = SK.text2)
                Spacer(Modifier.height(4.dp))
                T("من الأول", 14.sp, color = SK.lilac, modifier = Modifier.clickable { n = 0; Store.setTasbih(ctx, 0, 0) }.padding(8.dp))
            }
        }
    }
}

// ---------------------------------------------------------------- 4 · adhkar (from the phone's sourced list)
data class Dhikr(val text: String, val count: Int, val source: String)
data class Chapter(val title: String, val items: List<Dhikr>)

private var chaptersCache: List<Chapter>? = null
fun chapters(ctx: android.content.Context): List<Chapter> = chaptersCache ?: run {
    val a = JSONArray(ctx.assets.open("adhkar.json").bufferedReader().readText())
    List(a.length()) { i ->
        val c = a.getJSONObject(i)
        val it = c.getJSONArray("items")
        Chapter(c.getString("title"), List(it.length()) { j -> it.getJSONObject(j).let { d -> Dhikr(d.getString("text"), d.getInt("count"), d.getString("source")) } })
    }.also { chaptersCache = it }
}

@Composable
fun AdhkarList(open: (Int) -> Unit) {
    val ctx = LocalContext.current
    val list = chapters(ctx)
    val hour = java.time.LocalTime.now().hour
    // the chapter whose time it is gets the candle: morning before noon, evening from asr on, sleep at night
    val now = when { hour in 4..11 -> 0; hour in 14..19 -> 1; else -> 2 }
    Sky(P.isha, dim = 0.3f) {
        ScalingLazyColumn(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, contentPadding = PaddingValues(horizontal = 14.dp, vertical = 26.dp)) {
            item { T("الأذكار", 16.sp, color = SK.candle) }
            for ((i, c) in list.withIndex()) item {
                Row(
                    Modifier.fillMaxWidth().height(52.dp).glass(26.dp).clickable { open(i) }.padding(horizontal = 16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    T(c.title, 18.sp, weight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    if (i == now) T("وقتها", 14.sp, color = SK.candle)
                }
            }
        }
    }
}

@Composable
fun DhikrReader(index: Int, close: () -> Unit) {
    val ctx = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val c = chapters(ctx)[index]
    var i by remember { mutableIntStateOf(0) }
    var count by remember { mutableIntStateOf(0) }
    val d = c.items[i]
    val state = rememberScalingLazyListState(initialCenterItemIndex = 0)
    LaunchedEffect(i) { state.scrollToItem(0) }
    Sky(P.fajr, dim = 0.45f) {
        Box(Modifier.fillMaxSize()) {
            EdgeRing(if (d.count <= 1) (if (count >= 1) 1f else 0f) else count.toFloat() / d.count)
            // tap anywhere counts; the bezel scrolls long adhkar
            ScalingLazyColumn(
                Modifier.fillMaxSize().clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {
                    if (count < d.count) {
                        count++
                        if (count >= d.count) {
                            haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                            if (i < c.items.size - 1) { i++; count = 0 } else close()
                        } else haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    }
                },
                state = state,
                horizontalAlignment = Alignment.CenterHorizontally,
                contentPadding = PaddingValues(horizontal = 24.dp, vertical = 28.dp),
            ) {
                item { T("${c.title} · ${i + 1} من ${c.items.size}", 14.sp, color = SK.candle) }
                item { T(d.text, 19.sp, family = SK.dhikr, lineHeight = 34.sp) }
                item { T(d.source, 13.sp, color = SK.text2) }
                item { T(if (d.count > 1) "$count من ${d.count} · اضغط" else "اضغط للي بعده", 15.sp, color = SK.lilacSoft, modifier = Modifier.padding(top = 4.dp)) }
            }
        }
    }
}

// ---------------------------------------------------------------- 5 · qibla
@Composable
fun QiblaPage(active: Boolean) {
    val ctx = LocalContext.current
    val haptic = LocalHapticFeedback.current
    var heading by remember { mutableStateOf<Float?>(null) }
    DisposableEffect(active) {
        val sm = ctx.getSystemService(SensorManager::class.java)
        val sensor = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        val m = FloatArray(9); val o = FloatArray(3)
        val l = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {
                SensorManager.getRotationMatrixFromVector(m, e.values)
                SensorManager.getOrientation(m, o)
                heading = ((Math.toDegrees(o[0].toDouble()) + 360) % 360).toFloat()
            }
            override fun onAccuracyChanged(s: Sensor?, a: Int) {}
        }
        if (active && sensor != null) sm.registerListener(l, sensor, SensorManager.SENSOR_DELAY_UI)
        onDispose { sm.unregisterListener(l) }
    }
    val qibla = Store.qibla(ctx).toFloat()
    val h = heading ?: 0f
    val diff = (((qibla - h) % 360 + 540) % 360 - 180)
    val aligned = heading != null && abs(diff) <= 5
    var was by remember { mutableStateOf(false) }
    LaunchedEffect(aligned) { if (aligned && !was) haptic.performHapticFeedback(HapticFeedbackType.LongPress); was = aligned }
    val rot by animateFloatAsState(-h, label = "r")

    Sky(P.isha, dim = 0.25f) {
        Canvas(Modifier.fillMaxSize().padding(12.dp)) {
            val r = size.minDimension / 2
            val c = Offset(size.width / 2, size.height / 2)
            drawCircle(Color.White.copy(alpha = 0.18f), r, c, style = Stroke(1.5f.dp.toPx()))
            // the dial turns with the watch
            rotate(rot, c) {
                for (i in 0 until 36) {
                    val major = i % 9 == 0
                    rotate(i * 10f, c) {
                        drawLine(Color.White.copy(alpha = if (major) 0.6f else 0.25f), Offset(c.x, c.y - r), Offset(c.x, c.y - r + (if (major) 9 else 4).dp.toPx()), 1.5f.dp.toPx())
                    }
                }
            }
            // the fixed pointer: where the watch faces
            val tri = Path().apply { moveTo(c.x - 8.dp.toPx(), -6.dp.toPx()); lineTo(c.x + 8.dp.toPx(), -6.dp.toPx()); lineTo(c.x, 6.dp.toPx()); close() }
            drawPath(tri, SK.candle)
            // the Kaaba, at the qibla bearing on the turning dial
            rotate(rot + qibla, c) {
                val k = Offset(c.x, c.y - r + 16.dp.toPx()) // on the rim, clear of the text
                drawCircle(Brush.radialGradient(listOf(SK.candle.copy(alpha = if (aligned) 0.6f else 0.32f), Color.Transparent), k, 20.dp.toPx()), 20.dp.toPx(), k)
                val w = 15.dp.toPx(); val hh = 17.dp.toPx()
                val top = Offset(k.x - w / 2, k.y - hh / 2)
                drawRect(Color(0xFF15101A), top, Size(w, hh))
                drawRect(SK.candle, Offset(top.x, top.y + hh * 0.24f), Size(w, hh * 0.14f)) // the gold band of the kiswa
                drawRect(SK.candle.copy(alpha = 0.7f), Offset(k.x - w * 0.12f, top.y + hh * 0.55f), Size(w * 0.24f, hh * 0.45f)) // the door
            }
        }
        Column(Modifier.align(Alignment.Center).padding(top = 10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            T(if (heading == null) "—" else "${abs(diff).roundToInt()}°", 48.sp, weight = FontWeight.ExtraLight, lineHeight = 52.sp)
            T(
                when { heading == null -> "البوصلة مش متاحة"; aligned -> "في اتجاه القبلة"; diff > 0 -> "لِف يمين"; else -> "لِف شمال" },
                16.sp, color = if (aligned) SK.candle else SK.pearl,
            )
            T("${qibla.roundToInt()}° · ${Store.distanceKm(ctx)} كم", 14.sp, color = SK.text2)
        }
    }
}

// ---------------------------------------------------------------- the adhan, full screen on the wrist
class AdhanActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val p = runCatching { P.valueOf(intent.getStringExtra("p") ?: "") }.getOrDefault(P.maghrib)
        // like the phone: the adhan screen leaves by itself after 15 s (the notification stays), so the
        // watch goes back to its face and its battery
        window.decorView.postDelayed({ if (!isFinishing) finish() }, 15_000)
        setContent { Rtl {
            val ctx = LocalContext.current
            val slot = Store.today(ctx).firstOrNull { it.p == p }
            Sky(p, dim = 0.3f) {
                Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                    T("حان الآن موعد", 15.sp, color = SK.candle)
                    T("أذان ${slot?.label ?: p.ar}", 28.sp, weight = FontWeight.Light, lineHeight = 36.sp)
                    if (slot != null) T("${clock(slot.at)} ${ampm(slot.at)}", 15.sp, color = SK.text2)
                    Spacer(Modifier.height(10.dp))
                    Pill("صلّيت", primary = true) {
                        Store.mark(ctx, p, true)
                        ctx.getSystemService(android.app.NotificationManager::class.java).cancel(AdhanAlarm.NOTE)
                        PhoneLink.refresh(ctx)
                        finish()
                    }
                    Spacer(Modifier.height(6.dp))
                    Pill("إيقاف") {
                        ctx.getSystemService(android.app.NotificationManager::class.java).cancel(AdhanAlarm.NOTE)
                        PhoneLink.stopPhoneAdhan(ctx)
                        finish()
                    }
                    Spacer(Modifier.height(22.dp))
                }
            }
        } }
    }
}
