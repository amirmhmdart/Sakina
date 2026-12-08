package app.sakina.app

import android.content.Context
import android.content.Intent
import com.google.android.gms.wearable.CapabilityClient
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService

/** Phone ⇄ watch over the Wearable Data Layer. State goes out as one data item; «صلّيت» comes back as a message. */
object WearSync {
    const val STATE = "/sakina/state"
    const val PRAYED = "/sakina/prayed"
    const val HELLO = "/sakina/hello"
    const val ADHAN = "/sakina/adhan"

    /** Whether Sakina's watch app was reachable last time we looked (cached: the adhan can't wait for a lookup). */
    fun watchApp(ctx: Context) = ctx.getSharedPreferences(Adhan.PREFS, Context.MODE_PRIVATE).getBoolean("watch_app", false)

    private fun checkWatch(ctx: Context) {
        try {
            Wearable.getCapabilityClient(ctx).getCapability("sakina_watch", CapabilityClient.FILTER_REACHABLE).addOnSuccessListener { info ->
                ctx.getSharedPreferences(Adhan.PREFS, Context.MODE_PRIVATE).edit().putBoolean("watch_app", info.nodes.isNotEmpty()).apply()
            }
        } catch (_: Exception) {}
    }

    /** The adhan is ringing on the phone: Sakina on the watch shows its own alert. */
    fun adhanNow(ctx: Context, prayer: String) {
        try {
            Wearable.getCapabilityClient(ctx).getCapability("sakina_watch", CapabilityClient.FILTER_REACHABLE).addOnSuccessListener { info ->
                if (info.nodes.isNotEmpty()) {
                    for (n in info.nodes) Wearable.getMessageClient(ctx).sendMessage(n.id, ADHAN, prayer.toByteArray())
                } else {
                    // watch builds up to 1.0.3 lost their capability tag: try every connected watch
                    // (only Sakina, same id and key, can receive the message)
                    Wearable.getNodeClient(ctx).connectedNodes.addOnSuccessListener { nodes ->
                        for (n in nodes) Wearable.getMessageClient(ctx).sendMessage(n.id, ADHAN, prayer.toByteArray())
                    }
                }
            }
        } catch (_: Exception) {}
    }

    /** «جرّب تنبيهات الساعة»: the watch shows one of its alerts now (adhan, pre, iqama, morning). */
    fun test(ctx: Context, kind: String) {
        try {
            Wearable.getNodeClient(ctx).connectedNodes.addOnSuccessListener { nodes ->
                for (n in nodes) Wearable.getMessageClient(ctx).sendMessage(n.id, "/sakina/test", kind.toByteArray())
            }
        } catch (_: Exception) {}
    }

    fun send(ctx: Context, json: String) {
        checkWatch(ctx)
        ctx.getSharedPreferences(Adhan.PREFS, Context.MODE_PRIVATE).edit().putString("wear_state", json).apply()
        try {
            val req = PutDataMapRequest.create(STATE).apply {
                dataMap.putString("json", json)
                dataMap.putLong("at", System.currentTimeMillis())
            }.asPutDataRequest().setUrgent()
            Wearable.getDataClient(ctx).putDataItem(req)
        } catch (_: Exception) {
            // no Play services / no watch: nothing to do
        }
    }
}

class WearListener : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        for (event in events) {
            if (event.type != DataEvent.TYPE_CHANGED || event.dataItem.uri.path?.startsWith("/sakina/watch-progress/") != true) continue
            val data = DataMapItem.fromDataItem(event.dataItem).dataMap
            val action = data.getString("action") ?: continue
            val value = data.getString("value") ?: continue
            val day = data.getString("day") ?: continue
            val at = data.getLong("at", 0)
            when (action) {
                "prayed", "read_morning", "read_evening" -> Adhan.inbox(this, action, "$day:$value", at)
                "quran_position" -> Adhan.inbox(this, action, value, at)
            }
        }
    }

    override fun onMessageReceived(e: MessageEvent) {
        when (e.path) {
            WearSync.PRAYED -> Adhan.inbox(this, "prayed", String(e.data))
            // «إيقاف» on the watch: the phone's adhan stops too (not the Fajr challenge, which wants the sum)
            "/sakina/stop" -> {
                val prayer = String(e.data)
                if (!AdhanService.challengeOn && (prayer.isEmpty() || prayer == AdhanService.lastPrayer)) {
                    stopService(Intent(this, AdhanService::class.java))
                }
            }
            WearSync.HELLO -> getSharedPreferences(Adhan.PREFS, MODE_PRIVATE).getString("wear_state", null)?.let { WearSync.send(this, it) }
        }
    }
}
