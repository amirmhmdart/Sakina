package app.sakina.app

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import org.json.JSONArray

internal data class QuranPosition(val surah: Int, val ayah: Int, val at: Long) {
    override fun toString() = "$surah:$ayah:$at"

    companion object {
        fun parse(value: String): QuranPosition? {
            val parts = value.split(':')
            if (parts.size != 3) return null
            val surah = parts[0].toIntOrNull()?.takeIf { it in 1..114 } ?: return null
            val ayah = parts[1].toIntOrNull()?.takeIf { it > 0 } ?: return null
            val at = parts[2].toLongOrNull()?.takeIf { it > 0 } ?: return null
            return QuranPosition(surah, ayah, at)
        }
    }
}

private data class WristSurah(val name: String, val ayat: List<String>)

private object WristQuran {
    @Volatile private var cached: List<WristSurah>? = null

    @Synchronized fun load(ctx: Context): List<WristSurah> = cached ?: run {
        val source = JSONArray(ctx.assets.open("quran.json").bufferedReader().use { it.readText() })
        List(source.length()) { index ->
            val surah = source.getJSONObject(index)
            val ayat = surah.getJSONArray("v")
            WristSurah(surah.getString("name"), List(ayat.length()) { ayat.getString(it) })
        }.also { cached = it }
    }
}

@Composable
internal fun WristQuranLibrary(close: () -> Unit) {
    val ctx = LocalContext.current
    val surahs = remember(ctx) { WristQuran.load(ctx) }
    var selected by remember { mutableStateOf<QuranPosition?>(null) }
    BackHandler { if (selected != null) selected = null else close() }
    val position = selected
    if (position != null) {
        WristQuranReader(position, keepBookmark = true) { selected = null }
        return
    }
    Sky(P.isha, dim = 0.55f) {
        ScalingLazyColumn(
            Modifier.fillMaxSize(),
            horizontalAlignment = Alignment.CenterHorizontally,
            contentPadding = PaddingValues(horizontal = 20.dp, vertical = 28.dp),
        ) {
            item { T("القرآن", 19.sp, color = SK.candle) }
            val saved = Store.quranPosition(ctx)
            if (saved != null) item {
                Toggle("كمّل القراءة", "سورة ${surahs[saved.surah - 1].name} · آية ${saved.ayah}", null) { selected = saved }
            }
            for ((i, surah) in surahs.withIndex()) item(key = i) {
                Toggle(surah.name, "${surah.ayat.size} آية", null) {
                    selected = QuranPosition(i + 1, 1, 0)
                }
            }
        }
    }
}

@Composable
internal fun WristQuranReader(start: QuranPosition, keepBookmark: Boolean, close: () -> Unit) {
    val ctx = LocalContext.current
    val surahs = remember(ctx) { WristQuran.load(ctx) }
    var s by remember(start) { mutableIntStateOf(start.surah.coerceIn(1, surahs.size)) }
    var a by remember(start) { mutableIntStateOf(start.ayah.coerceIn(1, surahs[s - 1].ayat.size)) }
    val surah = surahs[s - 1]
    fun move(surah: Int, ayah: Int) {
        s = surah
        a = ayah
        if (keepBookmark) Store.saveQuranPosition(ctx, QuranPosition(s, a, System.currentTimeMillis()))
    }
    androidx.compose.runtime.key(s, a) {
        Sky(P.isha, dim = 0.6f) {
            ScalingLazyColumn(
                Modifier.fillMaxSize(),
                horizontalAlignment = Alignment.CenterHorizontally,
                contentPadding = PaddingValues(horizontal = 22.dp, vertical = 28.dp),
                verticalArrangement = Arrangement.spacedBy(7.dp),
            ) {
                item { T("سورة ${surah.name} · $a", 14.sp, color = SK.candle) }
                if (a == 1 && s != 1 && s != 9) item {
                    T(surahs.first().ayat.first(), 18.sp, family = SK.dhikr, lineHeight = 28.sp)
                }
                item {
                    T(surah.ayat[a - 1], 21.sp, family = SK.dhikr, lineHeight = 36.sp,
                        weight = FontWeight.Medium, modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp))
                }
                item {
                    val nextSurah = a == surah.ayat.size
                    val end = nextSurah && (!keepBookmark || s == surahs.size)
                    Pill(if (end) "تمت القراءة" else if (nextSurah) "السورة التالية" else "الآية التالية", primary = true) {
                        when {
                            end -> close()
                            nextSurah -> move(s + 1, 1)
                            else -> move(s, a + 1)
                        }
                    }
                }
                if (a > 1) item { Pill("الآية السابقة") { move(s, a - 1) } }
            }
        }
    }
}
