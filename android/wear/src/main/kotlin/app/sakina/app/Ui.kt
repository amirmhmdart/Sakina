package app.sakina.app

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** Sakina's tokens, as on the phone (lib/theme.dart). */
object SK {
    val bg = Color(0xFF120A1C)
    val pearl = Color(0xFFF5F1FA)
    val ink = Color(0xFF1A0F2A)
    val lilac = Color(0xFFC9B6FF)
    val lilacSoft = Color(0xFFE2D6FF)
    val candle = Color(0xFFFFC48A)
    // brighter than the phone's: a watch is read at a glance, outdoors, at arm's length
    val text2 = Color(0xE6F5F1FA)
    val text3 = Color(0xC4F5F1FA)

    val plex = FontFamily(
        Font(R.font.plex_extralight, FontWeight.ExtraLight),
        Font(R.font.plex_light, FontWeight.Light),
        Font(R.font.plex_regular, FontWeight.Normal),
        Font(R.font.plex_semibold, FontWeight.SemiBold),
    )
    val dhikr = FontFamily(Font(R.font.uthman))
}

@Composable
fun T(
    text: String,
    size: TextUnit,
    modifier: Modifier = Modifier,
    color: Color = SK.pearl,
    weight: FontWeight = FontWeight.Normal,
    family: FontFamily = SK.plex,
    align: TextAlign = TextAlign.Center,
    lineHeight: TextUnit = TextUnit.Unspecified,
) = BasicText(
    text,
    modifier,
    style = TextStyle(color = color, fontSize = size, fontWeight = weight, fontFamily = family, textAlign = align, lineHeight = lineHeight, textDirection = TextDirection.Rtl),
)

/** The painted sky: the orb rising behind the dome hill, per prayer (cropped from the phone's paintings). */
@Composable
fun Sky(p: P?, dim: Float = 0.2f, content: @Composable BoxScope.() -> Unit) = Box(Modifier.fillMaxSize().background(SK.bg)) {
    if (p != null) {
        // the same sky as the phone: a family the owner fixed there, or the painting of this prayer
        val fam = Store.family(androidx.compose.ui.platform.LocalContext.current)
        val res = if (fam in 0..3) listOf(R.drawable.sky_fajr, R.drawable.sky_dhuhr, R.drawable.sky_maghrib, R.drawable.sky_isha)[fam] else when (p) {
            P.fajr -> R.drawable.sky_fajr
            P.dhuhr -> R.drawable.sky_dhuhr
            P.asr -> R.drawable.sky_asr
            P.maghrib -> R.drawable.sky_maghrib
            P.isha -> R.drawable.sky_isha
        }
        Image(painterResource(res), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        Box(Modifier.fillMaxSize().background(SK.bg.copy(alpha = dim)))
        Box(Modifier.fillMaxSize().background(androidx.compose.ui.graphics.Brush.verticalGradient(0f to SK.bg.copy(alpha = 0.55f), 0.6f to SK.bg.copy(alpha = 0.25f), 0.8f to Color.Transparent, 1f to SK.bg.copy(alpha = 0.35f))))
    }
    content()
}

/** The phone's Glass at watch scale: a soft top-lit tint and a hairline edge (lilac when it's "now"). */
fun Modifier.glass(radius: Dp = 22.dp, lit: Boolean = false): Modifier {
    val shape = RoundedCornerShape(radius)
    val brush = androidx.compose.ui.graphics.Brush.verticalGradient(
        if (lit) listOf(SK.lilac.copy(alpha = 0.30f), SK.lilac.copy(alpha = 0.13f)) else listOf(Color.White.copy(alpha = 0.13f), Color.White.copy(alpha = 0.05f))
    )
    return this.background(brush, shape).border(1.dp, if (lit) SK.lilac.copy(alpha = 0.5f) else Color.White.copy(alpha = 0.15f), shape)
}

/** Pill button: candle when primary, glass otherwise. */
@Composable
fun Pill(label: String, primary: Boolean = false, width: Dp = 136.dp, onClick: () -> Unit) = Box(
    Modifier
        .widthIn(min = width)
        .height(44.dp)
        .then(if (primary) Modifier.background(SK.candle, RoundedCornerShape(22.dp)) else Modifier.glass(22.dp))
        .clickable(onClick = onClick)
        .padding(horizontal = 16.dp),
    contentAlignment = Alignment.Center,
) { T(label, 17.sp, color = if (primary) SK.ink else SK.pearl, weight = FontWeight.SemiBold) }
