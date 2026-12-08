package app.sakina.app

import android.content.ComponentName
import android.content.Context
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withTimeoutOrNull

/**
 * The phone ⇄ watch link (Wearable Data Layer; it only connects apps with the same id and signing key).
 * In: the phone's settings + today's marks (data item /sakina/state), "adhan now" (message /sakina/adhan).
 * Out: «صلّيت» (/sakina/prayed), "send me your state" (/sakina/hello).
 */
class PhoneLink : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        for (e in events) {
            if (e.type == DataEvent.TYPE_CHANGED && e.dataItem.uri.path == STATE) {
                val json = DataMapItem.fromDataItem(e.dataItem).dataMap.getString("json") ?: continue
                Store.saveState(this, json)
                refresh(this)
            }
        }
    }

    override fun onMessageReceived(e: MessageEvent) {
        if (e.path == ADHAN) {
            // the phone's adhan is ringing: the watch shows its own alert (the phone keeps its notification on the phone)
            val p = runCatching { P.valueOf(String(e.data)) }.getOrNull() ?: return
            AdhanAlarm.alert(this, p)
        } else if (e.path == TEST) {
            // «جرّب تنبيهات الساعة» on the phone
            AdhanAlarm.test(this, String(e.data))
        }
    }

    companion object {
        const val STATE = "/sakina/state"
        const val PRAYED = "/sakina/prayed"
        const val HELLO = "/sakina/hello"
        const val ADHAN = "/sakina/adhan"
        const val TEST = "/sakina/test"
        private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

        /** Tiles, complications and the watch's own adhan alarm follow the latest state. */
        fun refresh(ctx: Context) {
            runCatching { TileService.getUpdater(ctx).requestUpdate(NextPrayerTile::class.java) }
            runCatching { ComplicationDataSourceUpdateRequester.create(ctx, ComponentName(ctx, NextPrayerComplication::class.java)).requestUpdateAll() }
            AdhanAlarm.arm(ctx)
        }

        /** Data items survive a disconnected phone. Keep one latest item per prayer or activity. */
        fun sendProgress(ctx: Context, action: String, value: String) {
            val key = if (action == "prayed") "$action/$value" else action
            val now = System.currentTimeMillis()
            val request = PutDataMapRequest.create("/sakina/watch-progress/$key").apply {
                dataMap.putString("action", action)
                dataMap.putString("value", value)
                dataMap.putString("day", Store.today())
                dataMap.putLong("at", now)
            }.asPutDataRequest().setUrgent()
            runCatching { Wearable.getDataClient(ctx).putDataItem(request) }
            if (action == "prayed" && Store.hasPhoneState(ctx) && Store.state(ctx).optInt("progressProtocol") == 0) {
                send(ctx, PRAYED, value)
            }
        }

        /** Stopping is immediate and expires with this adhan, so it uses a message. */
        fun stopPhoneAdhan(ctx: Context, prayer: String) = send(ctx, "/sakina/stop", prayer)

        /** Asks the phone to resend its state, and reads the last one the Data Layer kept. */
        fun hello(ctx: Context) {
            scope.launch {
                runCatching {
                    val items = Wearable.getDataClient(ctx).dataItems.await()
                    for (i in items) if (i.uri.path == STATE) DataMapItem.fromDataItem(i).dataMap.getString("json")?.let { Store.saveState(ctx, it) }
                    items.release()
                    refresh(ctx)
                }
                send(ctx, HELLO, "")
            }
        }

        /** True when the phone is reachable right now (Bluetooth or Wi-Fi). */
        suspend fun phoneConnected(ctx: Context): Boolean = withTimeoutOrNull(4000) {
            runCatching { Wearable.getNodeClient(ctx).connectedNodes.await().isNotEmpty() }.getOrDefault(false)
        } ?: false

        private fun send(ctx: Context, path: String, body: String) {
            scope.launch {
                runCatching {
                    for (n in Wearable.getNodeClient(ctx).connectedNodes.await()) Wearable.getMessageClient(ctx).sendMessage(n.id, path, body.toByteArray()).await()
                }
            }
        }
    }
}
