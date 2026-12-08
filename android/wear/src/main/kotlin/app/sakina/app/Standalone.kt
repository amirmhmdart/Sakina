package app.sakina.app

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withTimeoutOrNull

/*
 * Sakina on the watch alone (no Sakina on the phone, or an iPhone): it asks where you are once,
 * from the watch's location (or the phone's, through the watch) or a city you pick, and does the rest
 * itself: times, adhan, sunrise, reminders. When the phone app is there, its place and settings win.
 */

object Where {
    fun allowed(ctx: Context) = ctx.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED

    /** One location fix (a couple of km is plenty for prayer times); saves it and arms the adhan. */
    @SuppressLint("MissingPermission")
    suspend fun locate(ctx: Context): Boolean {
        if (!allowed(ctx)) return false
        val client = LocationServices.getFusedLocationProviderClient(ctx)
        val loc = withTimeoutOrNull(25_000) {
            runCatching { client.getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, null).await() }.getOrNull()
                ?: runCatching { client.lastLocation.await() }.getOrNull()
        } ?: return false
        val near = nearestCity(loc.latitude, loc.longitude)
        val close = Math.abs(near.lat - loc.latitude) < 0.35 && Math.abs(near.lng - loc.longitude) < 0.35
        Store.setOwnPlace(ctx, loc.latitude, loc.longitude, if (close) near.name else "مكانك")
        PhoneLink.refresh(ctx)
        return true
    }
}

/** First run without the phone app: where are you? */
@Composable
fun Welcome(pickCity: () -> Unit, done: () -> Unit) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    fun go() {
        busy = true; failed = false
        scope.launch {
            val ok = Where.locate(ctx)
            busy = false
            if (ok) done() else failed = true
        }
    }
    // the phone app's settings may land any second (first open with Sakina on the phone): leave as soon as they do
    androidx.compose.runtime.LaunchedEffect(Unit) {
        while (!Store.hasPlace(ctx)) kotlinx.coroutines.delay(1_500)
        done()
    }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted -> if (granted) go() else failed = true }
    Sky(P.fajr, dim = 0.45f) {
        ScalingLazyColumn(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, contentPadding = PaddingValues(horizontal = 16.dp, vertical = 28.dp)) {
            item {
                Image(painterResource(R.drawable.logo), null, Modifier.width(74.dp), colorFilter = ColorFilter.tint(SK.pearl))
            }
            item { T("مواقيت الصلاة لمكانك", 16.sp, weight = FontWeight.SemiBold, modifier = Modifier.padding(top = 6.dp)) }
            item {
                T(
                    when {
                        busy -> "بندوّر على مكانك…"
                        failed -> "معرفناش نحدد مكانك، اختار مدينتك"
                        else -> "سكينة بتحسب المواقيت على الساعة نفسها، من غير إنترنت"
                    },
                    13.sp, color = if (failed) SK.candle else SK.text2, lineHeight = 18.sp, modifier = Modifier.padding(vertical = 6.dp),
                )
            }
            item {
                Pill(if (busy) "…" else "استخدم مكاني", primary = true, width = 150.dp) {
                    if (busy) return@Pill
                    if (Where.allowed(ctx)) go() else ask.launch(Manifest.permission.ACCESS_COARSE_LOCATION)
                }
            }
            item { Spacer(Modifier.height(6.dp)) }
            item { Pill("اختار مدينة", width = 150.dp) { pickCity() } }
            item { T("ولو سكينة على موبايلك، الساعة هتاخد مكانه وإعداداته لوحدها", 12.sp, color = SK.text3, lineHeight = 17.sp, modifier = Modifier.padding(top = 8.dp)) }
        }
    }
}

/** The phone's cities, each with its own method. */
@Composable
fun CityPicker(done: () -> Unit) {
    val ctx = LocalContext.current
    val now = Store.city(ctx)
    Sky(P.isha, dim = 0.5f) {
        ScalingLazyColumn(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, contentPadding = PaddingValues(horizontal = 14.dp, vertical = 26.dp)) {
            item { T("اختار مدينتك", 16.sp, color = SK.candle) }
            for (c in CITIES) item {
                PickRow(c.name, "", Store.hasOwnPlace(ctx) && c.name == now) {
                    Store.setOwnPlace(ctx, c.lat, c.lng, c.name, c.method)
                    PhoneLink.refresh(ctx)
                    done()
                }
            }
        }
    }
}

/** أوقات النهي: the hadith, today's three windows, and the note (the phone's sheet on Today). */
@Composable
fun NahyPage() {
    val ctx = LocalContext.current
    val now = System.currentTimeMillis()
    Sky(P.isha, dim = 0.55f) {
        ScalingLazyColumn(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, contentPadding = PaddingValues(horizontal = 22.dp, vertical = 28.dp)) {
            item { T("أوقات النهي", 18.sp, color = SK.candle) }
            for ((name, from, to) in Store.nahyWindows(ctx)) item {
                val on = now in from until to
                Row(Modifier.fillMaxWidth().padding(vertical = 2.dp).glass(20.dp, lit = on).padding(horizontal = 14.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    T(name, 15.sp, weight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    T("${clock(from)} ← ${clock(to)}", 14.sp, color = if (on) SK.candle else SK.text2)
                }
            }
            item {
                T(
                    "«ثلاث ساعات كان رسول الله ﷺ ينهانا أن نصلي فيهن، أو أن نقبر فيهن موتانا: حين تطلع الشمس بازغة حتى ترتفع، وحين يقوم قائم الظهيرة حتى تميل الشمس، وحين تضيّف الشمس للغروب حتى تغرب»",
                    15.sp, family = SK.dhikr, lineHeight = 26.sp, modifier = Modifier.padding(top = 8.dp),
                )
            }
            item { T("عن عقبة بن عامر · صحيح مسلم", 12.sp, color = SK.candle) }
            item {
                T(
                    "وكمان بعد صلاة الفجر لحد الشروق، وبعد صلاة العصر لحد المغرب (متفق عليه). المدد تقريبية، والنهي عن النافلة المطلقة؛ وقضاء الفائتة جائز فيها عند الجمهور.",
                    12.sp, color = SK.text2, lineHeight = 18.sp, modifier = Modifier.padding(top = 6.dp),
                )
            }
        }
    }
}
