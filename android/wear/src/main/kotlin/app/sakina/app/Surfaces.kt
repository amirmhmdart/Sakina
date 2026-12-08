package app.sakina.app

import android.app.PendingIntent
import android.content.Intent
import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.DimensionBuilders.sp
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ModifiersBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.RangedValueComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingComplicationDataSourceService
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture

/** Tile: swipe from the watch face to see the next prayer, the countdown, and the one after. */
class NextPrayerTile : TileService() {
    override fun onTileRequest(req: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> {
        val now = System.currentTimeMillis()
        val (next, after) = Store.next(this, now)
        val mins = ((next.at - now) / 60_000).coerceAtLeast(0)
        // just called and not marked yet (up to 3 h, while the next is over 15 min away): «أذّن من …»,
        // for catching the jamaa, like the phone's widgets
        val pending = Store.today(this).lastOrNull { it.at <= now }?.takeIf {
            now - it.at <= 3 * 3_600_000L && next.at - now > 15 * 60_000L && !Store.prayed(this, it.p)
        }
        fun text(t: String, size: Float, color: Long, weight: Int = LayoutElementBuilders.FONT_WEIGHT_NORMAL) =
            LayoutElementBuilders.Text.Builder().setText(t).setFontStyle(
                LayoutElementBuilders.FontStyle.Builder().setSize(sp(size)).setColor(argb(color.toInt())).setWeight(weight).build()
            ).build()
        fun gap(h: Float) = LayoutElementBuilders.Spacer.Builder().setHeight(dp(h)).build()
        val open = ModifiersBuilders.Clickable.Builder().setId("open").setOnClick(
            ActionBuilders.LaunchAction.Builder().setAndroidActivity(
                ActionBuilders.AndroidActivity.Builder().setPackageName(packageName).setClassName(MainActivity::class.java.name).build()
            ).build()
        ).build()
        if (!Store.hasPlace(this)) {
            // first run without the phone app: one tap to set the place
            val hint = LayoutElementBuilders.Column.Builder()
                .addContent(text("سكينة", 13f, 0xFFC9B6FF)).addContent(gap(6f))
                .addContent(text("اختار مكانك", 21f, 0xFFF5F1FA, LayoutElementBuilders.FONT_WEIGHT_MEDIUM))
                .addContent(text("عشان المواقيت والأذان", 15f, 0xB8F5F1FA)).build()
            val box = LayoutElementBuilders.Box.Builder().setWidth(expand()).setHeight(expand())
                .setModifiers(ModifiersBuilders.Modifiers.Builder().setClickable(open).build()).addContent(hint).build()
            return Futures.immediateFuture(TileBuilders.Tile.Builder().setResourcesVersion("1").setTileTimeline(TimelineBuilders.Timeline.fromLayoutElement(box)).build())
        }
        val col = LayoutElementBuilders.Column.Builder()
            .addContent(text("سكينة", 13f, 0xFFC9B6FF))
            .addContent(gap(4f))
            .apply {
                if (pending != null) {
                    val since = ((now - pending.at) / 60_000).coerceAtLeast(0)
                    addContent(text("حان وقت ${pending.label}", 21f, 0xFFF5F1FA, LayoutElementBuilders.FONT_WEIGHT_MEDIUM))
                    addContent(text(if (since < 60) "أذّن من $since د" else "أذّن من ${since / 60}:${(since % 60).toString().padStart(2, '0')}", 26f, 0xFFFFC48A))
                    addContent(text("${next.label} ${clock(next.at)} ${ampm(next.at)}", 15f, 0xB8F5F1FA))
                } else {
                    addContent(text("${next.label} ${clock(next.at)} ${ampm(next.at)}", 21f, 0xFFF5F1FA, LayoutElementBuilders.FONT_WEIGHT_MEDIUM))
                    addContent(text(if (mins < 60) "$mins د" else "${mins / 60}:${(mins % 60).toString().padStart(2, '0')}", 42f, 0xFFFFC48A))
                    addContent(text("${after.label} ${clock(after.at)} ${ampm(after.at)}", 15f, 0xB8F5F1FA))
                }
            }
            .addContent(gap(6f))
            .apply {
                // «وقت نهي» replaces the day's count while a window is on (the phone's chip)
                val nahy = Store.nahyNow(this@NextPrayerTile, now)
                if (nahy != null) addContent(text("وقت نهي · ${((nahy - now) / 60_000).coerceAtLeast(1)} د", 15f, 0xFFFFC48A))
                else addContent(text("صلّيت ${Store.prayedCount(this@NextPrayerTile)} من 5", 15f, 0xFFF5F1FA))
            }
            .build()
        val root = LayoutElementBuilders.Box.Builder().setWidth(expand()).setHeight(expand())
            .setModifiers(ModifiersBuilders.Modifiers.Builder().setClickable(open).setBackground(
                ModifiersBuilders.Background.Builder().setColor(argb(0xFF120A1C.toInt())).build()
            ).build())
            .addContent(col).build()
        return Futures.immediateFuture(
            TileBuilders.Tile.Builder().setResourcesVersion("1").setFreshnessIntervalMillis(60_000)
                .setTileTimeline(TimelineBuilders.Timeline.fromLayoutElement(root)).build()
        )
    }

    override fun onTileResourcesRequest(req: RequestBuilders.ResourcesRequest): ListenableFuture<ResourceBuilders.Resources> =
        Futures.immediateFuture(ResourceBuilders.Resources.Builder().setVersion("1").build())
}

/** Opens the watch's locally saved reading position. */
class WirdTile : TileService() {
    override fun onTileRequest(req: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> {
        val position = Store.quranPosition(this)
        val activity = ActionBuilders.AndroidActivity.Builder()
            .setPackageName(packageName)
            .setClassName(MainActivity::class.java.name)
            .addKeyToExtraMapping("section", ActionBuilders.AndroidStringExtra.Builder().setValue("wird").build())
            .build()
        val click = ModifiersBuilders.Clickable.Builder().setId("continue_wird")
            .setOnClick(ActionBuilders.LaunchAction.Builder().setAndroidActivity(activity).build()).build()
        val mods = ModifiersBuilders.Modifiers.Builder().setClickable(click).setBackground(
            ModifiersBuilders.Background.Builder().setColor(argb(0xFF120A1C.toInt())).build()
        ).build()
        val text = LayoutElementBuilders.Text.Builder().setText(if (position == null) "ابدأ القراءة" else "كمّل وردك")
            .setFontStyle(LayoutElementBuilders.FontStyle.Builder().setSize(sp(24f)).setColor(argb(0xFFFFC48A.toInt())).build()).build()
        val layout = LayoutElementBuilders.Box.Builder().setWidth(expand()).setHeight(expand())
            .setModifiers(mods).addContent(text).build()
        return Futures.immediateFuture(TileBuilders.Tile.Builder().setResourcesVersion("1")
            .setTileTimeline(TimelineBuilders.Timeline.fromLayoutElement(layout)).build())
    }

    override fun onTileResourcesRequest(req: RequestBuilders.ResourcesRequest): ListenableFuture<ResourceBuilders.Resources> =
        Futures.immediateFuture(ResourceBuilders.Resources.Builder().setVersion("1").build())
}

/** Complication: the next prayer in a slot of any watch face (text, or a ring that fills up to it). */
class NextPrayerComplication : SuspendingComplicationDataSourceService() {
    private fun tap() = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
    private fun t(s: String) = PlainComplicationText.Builder(s).build()

    private fun build(type: ComplicationType, name: String, time: String, progress: Float): ComplicationData? = when (type) {
        ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(t(time), t("$name $time")).setTitle(t(name)).setTapAction(tap()).build()
        ComplicationType.LONG_TEXT -> LongTextComplicationData.Builder(t("$name $time"), t("$name $time")).setTitle(t("الصلاة القادمة")).setTapAction(tap()).build()
        ComplicationType.RANGED_VALUE -> RangedValueComplicationData.Builder(progress, 0f, 1f, t("$name $time")).setText(t(time)).setTitle(t(name)).setTapAction(tap()).build()
        else -> null
    }

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationData? {
        if (!Store.hasPlace(this)) return build(request.complicationType, "سكينة", "—", 0f)
        val now = System.currentTimeMillis()
        val (next, _) = Store.next(this, now)
        // progress from the previous prayer to the next one
        val prev = (Store.today(this) + Store.times(this, java.time.LocalDate.now().minusDays(1))).filter { it.at <= now }.maxByOrNull { it.at }?.at ?: (now - 3_600_000)
        val progress = ((now - prev).toFloat() / (next.at - prev).coerceAtLeast(1)).coerceIn(0f, 1f)
        return build(request.complicationType, next.label, clock(next.at), progress)
    }

    override fun getPreviewData(type: ComplicationType): ComplicationData? = build(type, "المغرب", "5:02", 0.6f)
}
