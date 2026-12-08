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
import androidx.compose.foundation.layout.heightIn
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
        if (android.os.Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
        val cold = savedInstanceState == null
        // a reminder's «اقرأ» opens straight on its adhkar chapter
        val chapter = intent.getIntExtra("chapter", -1).takeIf { it >= 0 }
        val openWird = intent.getStringExtra("section") == "wird"
        setContent { Rtl { Root(splash = cold && chapter == null && !openWird, chapter = chapter, openWird = openWird) } }
    }
}

/** Sakina reads right to left whatever the watch's language is. */
@Composable
fun Rtl(content: @Composable () -> Unit) = CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl, content = content)

@Composable
fun Root(splash: Boolean, chapter: Int? = null, openWird: Boolean = false) {
    val ctx = LocalContext.current
    val prefs = remember { ctx.getSharedPreferences("sakina_release_notes", android.content.Context.MODE_PRIVATE) }
    val version = remember {
        @Suppress("DEPRECATION")
        ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName.orEmpty()
    }
    val notesKey = "seen_$version"
    var showSplash by remember { mutableStateOf(splash) }
    var showNotes by remember { mutableStateOf(chapter == null && !openWird && !prefs.getBoolean(notesKey, false)) }
    when {
        showSplash -> Splash { showSplash = false }
        showNotes -> WatchWhatsNew(version) {
            prefs.edit().putBoolean(notesKey, true).apply()
            showNotes = false
        }
        else -> App(chapter, openWird)
    }

}

@Composable
private fun WatchWhatsNew(version: String, close: () -> Unit) {
    BackHandler(onBack = close)
    val cards = listOf(
        "شارك سكينة من الساعة" to "من إعدادات الساعة، شارك رابط المتجر أو دعوة الاختبار.",
        "القرآن على الساعة" to "افتح القرآن من الأذكار، وكمّل من آخر آية محفوظة.",
        "عبارة متجددة مع الأذان" to "وسّع إشعار الأذان لقراءة عبارة الصلاة ومصدرها لو كانت آية أو حديث.",
        "أذكار أكتر" to "اقرأ أذكار الصباح والمساء والنوم ومجموعات الأدعية من الساعة.",
        "قبل خروج الوقت" to "التذكير بيتخطّى الصلاة اللي علّمت عليها إنك صلّيتها.",
        "مكان الساعة واختبار التنبيهات" to "راجع مصدر المواقيت وآخر مزامنة، وجرّب التنبيهات من إعدادات الساعة."
    )
    Sky(P.fajr, dim = 0.45f) {
        ScalingLazyColumn(
            Modifier.fillMaxSize(),
            horizontalAlignment = Alignment.CenterHorizontally,
            contentPadding = PaddingValues(horizontal = 22.dp, vertical = 25.dp)
        ) {
            item { T("الجديد في $version", 18.sp, color = SK.candle) }
            for ((title, body) in cards) item {
                Column(Modifier.fillMaxWidth().padding(vertical = 4.dp).glass(16.dp).padding(horizontal = 11.dp, vertical = 8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally) {
                    T(title, 15.sp, color = SK.pearl)
                    T(body, 13.sp, color = SK.text2, lineHeight = 18.sp)
                }
            }
            item { Pill("افتح سكينة", primary = true, width = 126.dp, onClick = close) }
        }
    }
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

private const val PAGES = 6

@Composable
fun App(openChapter: Int? = null, openWird: Boolean = false) {
    var chapter by remember { mutableStateOf(openChapter) }
    var selectedDua by remember { mutableStateOf<Pair<Int, Int>?>(null) }
    // a page over the pager: «nahy», «place» (where the times are for), «tasbih» (pick a dhikr)
    var sheet by remember { mutableStateOf(if (openWird) "wird" else null) }
    val pager = rememberPagerState { PAGES }
    // ticks every 20 s so the countdown and marks stay fresh
    var tick by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { delay(20_000); tick = System.currentTimeMillis() } }

    selectedDua?.let { (chapterIndex, duaIndex) ->
        BackHandler { selectedDua = null }
        DhikrReader(chapterIndex, duaIndex) { selectedDua = null }
        return
    }
    if (chapter != null) {
        BackHandler { chapter = null }
        DhikrReader(chapter!!) { chapter = null }
        return
    }
    val ctx = LocalContext.current
    // first run with no phone app: where to compute for, before anything else
    if (tick > 0 && !Store.hasPlace(ctx) && sheet == null) {
        Welcome(pickCity = { sheet = "place" }, done = { tick = System.currentTimeMillis() })
        return
    }
    when (sheet) {
        "nahy" -> { BackHandler { sheet = null }; NahyPage(); return }
        "place" -> { BackHandler { sheet = null }; CityPicker { sheet = null; tick = System.currentTimeMillis() }; return }
        "tasbih" -> { BackHandler { sheet = null }; TasbihPicker { sheet = null }; return }
        "quran" -> { WristQuranLibrary { sheet = null }; return }
        "wird" -> {
            BackHandler { sheet = null }
            val bookmark = remember { Store.quranPosition(ctx) ?: QuranPosition(1, 1, 0L) }
            WristQuranReader(bookmark, keepBookmark = true) { sheet = null }
            return
        }
    }
    Box(Modifier.fillMaxSize().background(SK.bg)) {
        // pages move the watch's way (swipe right-to-left for the next one): a left-to-right swipe
        // is the system's "close", so the pager stays LTR while every page reads right to left
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            HorizontalPager(pager, Modifier.fillMaxSize()) { page ->
                Rtl {
                    when (page) {
                        0 -> Home(tick) { sheet = "nahy" }
                        1 -> Prayers(tick)
                        2 -> Tasbih(pager.currentPage == 2) { sheet = "tasbih" }
                        3 -> AdhkarList(openQuran = { sheet = "quran" }, openDua = { c, d -> selectedDua = c to d }) { chapter = it }
                        4 -> QiblaPage(pager.currentPage == 4)
                        else -> AlertsPage(tick) { sheet = "place" }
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
                for (i in 0 until PAGES) Box(Modifier.size(if (pager.currentPage == i) 7.dp else 5.dp).background(if (pager.currentPage == i) SK.pearl else SK.pearl.copy(alpha = 0.3f), CircleShape))
            }
        }
    }
}

// ---------------------------------------------------------------- 1 · next prayer
@Composable
fun Home(tick: Long, openNahy: () -> Unit) {
    val ctx = LocalContext.current
    val (next, _) = Store.next(ctx, tick)
    val nahy = Store.nahyNow(ctx, tick)
    val prayerTimer = if (Store.on(ctx, "prayerTimer")) (Store.today(ctx) + next).minByOrNull {
        kotlin.math.abs(it.at - tick)
    }?.takeIf { tick >= it.at - 600_000L && tick < it.at + 600_000L } else null
    Sky(next.p, dim = 0.12f) {
        Column(Modifier.fillMaxSize().padding(bottom = 18.dp), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
            // the date steps aside for «وقت نهي» (four lines don't fit a round face)
            if (nahy == null) T(dateLabel(), 14.sp, color = SK.text2)
            Spacer(Modifier.height(2.dp))
            T(next.label, 20.sp, color = SK.candle)
            Row(verticalAlignment = Alignment.CenterVertically) {
                T(clock(next.at), 54.sp, weight = FontWeight.ExtraLight, lineHeight = 56.sp)
                Spacer(Modifier.width(5.dp))
                T(ampm(next.at), 15.sp, color = SK.text2)
            }
            Box(Modifier.glass(18.dp).padding(horizontal = 14.dp, vertical = 4.dp)) { T(
                prayerTimer?.let {
                    val seconds = kotlin.math.abs(it.at - tick) / 1000
                    val sign = if (it.at > tick) "−" else "+"
                    "${it.label} $sign${seconds / 60}:${(seconds % 60).toString().padStart(2, '0')}"
                } ?: inLabel(next.at, tick), 15.sp
            ) }
            // «وقت نهي» while one of the three windows is on (the phone's chip on Today); a tap explains it
            if (nahy != null) {
                Spacer(Modifier.height(6.dp))
                Box(Modifier.glass(16.dp, lit = true).clickable(onClick = openNahy).padding(horizontal = 12.dp, vertical = 3.dp)) {
                    T("وقت نهي · يخلص بعد ${((nahy - tick) / 60_000).coerceAtLeast(1)} د", 13.sp, color = SK.candle)
                }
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
    val sunrise = Store.sunrise(ctx)
    val (next, _) = Store.next(ctx, tick)
    // open centred on the next prayer (item 0 is the title)
    val state = rememberScalingLazyListState(initialCenterItemIndex = (slots.indexOfFirst { it.p == next.p && it.at == next.at }.takeIf { it >= 0 } ?: 4).let { it + if (it >= 1) 2 else 1 })
    Sky(P.isha, dim = 0.3f) {
        ScalingLazyColumn(Modifier.fillMaxSize(), state = state, horizontalAlignment = Alignment.CenterHorizontally, contentPadding = PaddingValues(horizontal = 14.dp, vertical = 26.dp)) {
            // the day's count is the title: the one number this page is for
            item { T("صلّيت ${Store.prayedCount(ctx)} من 5", 16.sp, color = SK.candle) }
            for (s in slots) {
            item(key = "${s.p}$version") {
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
            // sunrise, under fajr: the end of its time (no mark: it's not a prayer)
            if (s.p == P.fajr) item(key = "sunrise") {
                Row(Modifier.fillMaxWidth().height(36.dp).padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                    T("الشروق", 15.sp, color = SK.text2)
                    Spacer(Modifier.weight(1f))
                    T(clock(sunrise), 15.sp, color = SK.text2)
                    Spacer(Modifier.width(36.dp))
                }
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
fun Tasbih(active: Boolean, pick: () -> Unit) {
    val ctx = LocalContext.current
    val haptic = LocalHapticFeedback.current
    // the after-prayer hundred (33 + 33 + 34), or one dhikr from the phone's list (its own round)
    val phrases = Store.tasbihPhrases(ctx)
    val chosen = Store.tasbihPick(ctx).takeIf { it in phrases.indices }?.let { phrases[it] }
    var n by remember { mutableIntStateOf(Store.tasbih(ctx)) }
    var total by remember { mutableIntStateOf(Store.tasbihTotal(ctx)) }
    var previous by remember { mutableStateOf<Int?>(null) }
    var acc by remember { mutableFloatStateOf(0f) }
    val focus = remember { FocusRequester() }
    LaunchedEffect(active) { if (active) runCatching { focus.requestFocus() } }

    val cycle = chosen == null
    val stage = if (cycle) when { n < 33 -> 0; n < 66 -> 1; else -> 2 } else 0
    val inStage = if (cycle) n - stage * 33 else n
    val goal = if (cycle) tasbihCycle[stage].second else chosen!!.second
    val words = if (cycle) tasbihCycle[stage].first else chosen!!.first
    fun add() {
        val round = if (cycle) 100 else goal
        val nx = (n + 1) % round
        val crossed = if (cycle) nx == 33 || nx == 66 || nx == 0 else nx == 0
        previous = null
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
            Column(Modifier.padding(horizontal = 30.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                // the words are the switch: a tap picks another dhikr
                T(words, if (words.length > 22) 17.sp else 23.sp, color = SK.lilacSoft, family = SK.dhikr, lineHeight = 28.sp,
                    modifier = Modifier.clickable(onClick = pick).padding(horizontal = 6.dp, vertical = 2.dp))
                T("$inStage", 68.sp, weight = FontWeight.ExtraLight, lineHeight = 70.sp)
                T("من $goal · المجموع $total", 14.sp, color = SK.text2)
                Spacer(Modifier.height(4.dp))
                T(if (previous == null) "إعادة العدّ" else "تراجع", 14.sp, color = SK.lilac,
                    modifier = Modifier.clickable {
                        val old = previous
                        previous = if (old == null) n else null
                        n = old ?: 0
                        Store.setTasbih(ctx, n, 0)
                    }.padding(8.dp))
            }
        }
    }
}

/** Pick the tasbih's dhikr: the after-prayer hundred, the phone's six, and the owner's own from the phone. */
@Composable
fun TasbihPicker(done: () -> Unit) {
    val ctx = LocalContext.current
    val phrases = Store.tasbihPhrases(ctx)
    val now = Store.tasbihPick(ctx)
    Sky(P.isha, dim = 0.5f) {
        ScalingLazyColumn(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, contentPadding = PaddingValues(horizontal = 14.dp, vertical = 26.dp)) {
            item { T("اختار الذكر", 16.sp, color = SK.candle) }
            item { PickRow("بعد الصلاة", "33 · 33 · 34", now !in phrases.indices) { Store.setTasbihPick(ctx, -1); done() } }
            for ((i, ph) in phrases.withIndex()) item {
                PickRow(ph.first, "× ${ph.second}", i == now, dhikr = true) { Store.setTasbihPick(ctx, i); done() }
            }
            if (phrases.size == TASBIH_FIXED.size) item {
                T("ذكر من عندك؟ اكتبه في تسبيح سكينة على الموبايل ويوصل هنا", 13.sp, color = SK.text2, lineHeight = 18.sp, modifier = Modifier.padding(top = 4.dp))
            }
        }
    }
}

@Composable
fun PickRow(title: String, sub: String, on: Boolean, dhikr: Boolean = false, tap: () -> Unit) = Row(
    Modifier.fillMaxWidth().heightIn(min = 50.dp).glass(25.dp, lit = on).clickable(onClick = tap).padding(horizontal = 16.dp, vertical = 6.dp),
    verticalAlignment = Alignment.CenterVertically,
) {
    T(title, if (dhikr) 17.sp else 16.sp, weight = if (dhikr) FontWeight.Normal else FontWeight.SemiBold, family = if (dhikr) SK.dhikr else SK.plex,
        align = androidx.compose.ui.text.style.TextAlign.Start, modifier = Modifier.weight(1f))
    if (sub.isNotEmpty()) { Spacer(Modifier.width(6.dp)); T(sub, 13.sp, color = SK.candle) }
}

// ---------------------------------------------------------------- 4 · adhkar (from the phone's sourced list)
data class Dhikr(val text: String, val count: Int, val source: String) {
    val key get() = "$source\n$text"
}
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
fun AdhkarList(openQuran: () -> Unit, openDua: (Int, Int) -> Unit, open: (Int) -> Unit) {
    val ctx = LocalContext.current
    val list = chapters(ctx)
    val hour = java.time.LocalTime.now().hour
    // the chapter whose time it is gets the candle: morning before noon, evening from asr on, sleep at night
    val now = when { hour in 4..11 -> 0; hour in 14..19 -> 1; else -> 2 }
    Sky(P.isha, dim = 0.3f) {
        ScalingLazyColumn(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, contentPadding = PaddingValues(horizontal = 14.dp, vertical = 26.dp)) {
            item { T("الأذكار والأدعية", 16.sp, color = SK.candle) }
            item { Toggle("القرآن", "اقرأ على الساعة", null, openQuran) }
            val favourites = Store.favouriteDuas(ctx)
            if (favourites.isNotEmpty()) item { T("مفضلة الأدعية", 14.sp, color = SK.candle) }
            for ((c, chapter) in list.withIndex()) for ((d, dua) in chapter.items.withIndex()) {
                if (dua.key in favourites) item {
                    Toggle(chapter.title, dua.text.take(34), null) { openDua(c, d) }
                }
            }
            for (i in (listOf(now) + list.indices).distinct().filter { it in list.indices }) item {
                val c = list[i]
                Row(
                    Modifier.fillMaxWidth().height(52.dp).glass(26.dp).clickable { open(i) }.padding(horizontal = 16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    T(c.title, 18.sp, weight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    if (i == now) T("وردك الآن", 13.sp, color = SK.candle)
                }
            }
        }
    }
}

@Composable
fun DhikrReader(index: Int, start: Int? = null, close: () -> Unit) {
    val ctx = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val c = chapters(ctx)[index]
    val (savedIndex, savedCount) = remember(index, start) { if (start == null) Store.dhikrProgress(ctx, index) else start to 0 }
    var i by remember(index) { mutableIntStateOf(savedIndex.coerceIn(0, c.items.lastIndex)) }
    var count by remember(index) { mutableIntStateOf(savedCount.coerceIn(0, (c.items[i].count - 1).coerceAtLeast(0))) }
    val d = c.items[i]
    var favourite by remember(d.key) { mutableStateOf(d.key in Store.favouriteDuas(ctx)) }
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
                            if (start != null) {
                                close()
                            } else if (i < c.items.lastIndex) {
                                i++
                                count = 0
                                Store.saveDhikrProgress(ctx, index, i, count)
                            } else {
                                Store.saveDhikrProgress(ctx, index, 0, 0)
                                when (c.title) {
                                    "أذكار الصباح" -> Store.finishDhikr(ctx, "morning")
                                    "أذكار المساء" -> Store.finishDhikr(ctx, "evening")
                                }
                                close()
                            }
                        } else {
                            if (start == null) Store.saveDhikrProgress(ctx, index, i, count)
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        }
                    }
                },
                state = state,
                horizontalAlignment = Alignment.CenterHorizontally,
                contentPadding = PaddingValues(horizontal = 24.dp, vertical = 28.dp),
            ) {
                item { T("${c.title} · ${i + 1} من ${c.items.size}", 14.sp, color = SK.candle) }
                item { T(d.text, 19.sp, family = SK.dhikr, lineHeight = 34.sp) }
                item { T(d.source, 13.sp, color = SK.text2) }
                item { Pill(if (favourite) "شيل من المفضلة" else "احفظ الدعاء", primary = false) {
                    favourite = Store.toggleFavouriteDua(ctx, d)
                } }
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
        val decl = Store.declination(ctx)
        val l = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {
                SensorManager.getRotationMatrixFromVector(m, e.values)
                SensorManager.getOrientation(m, o)
                // the sensor's north is magnetic: add the declination here, as the phone does
                heading = ((Math.toDegrees(o[0].toDouble()) + decl + 360) % 360).toFloat()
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
            T(if (heading == null) "${qibla.roundToInt()}°" else "${abs(diff).roundToInt()}°", 48.sp, weight = FontWeight.ExtraLight, lineHeight = 52.sp)
            T(
                when { heading == null -> "اتجاه القبلة من الشمال"; aligned -> "في اتجاه القبلة"; diff > 0 -> "لِف يمين"; else -> "لِف شمال" },
                16.sp, color = if (aligned) SK.candle else SK.pearl,
            )
            T(if (heading == null) Store.city(ctx) else "${qibla.roundToInt()}° · ${Store.distanceKm(ctx)} كم", 14.sp, color = SK.text2)
        }
    }
}
