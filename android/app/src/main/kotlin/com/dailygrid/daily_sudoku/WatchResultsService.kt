package com.dailygrid.daily_sudoku

import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.WearableListenerService
import org.json.JSONObject

/** Only the paired same-package/same-signature Data Layer can deliver results. */
class WatchResultsService : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        for (event in events) {
            if (event.type != DataEvent.TYPE_CHANGED) continue
            val path = event.dataItem.uri.path ?: continue
            if (!path.startsWith("/sudoku/micro/")) continue
            val data = DataMapItem.fromDataItem(event.dataItem).dataMap
            val date = data.getString("day") ?: continue
            val answer = data.getInt("answer")
            if (!date.matches(Regex("[0-9]{4}-[0-9]{2}-[0-9]{2}")) || path != "/sudoku/micro/$date" || answer !in 1..4) continue
            NativeSurfaces.enqueue(this, JSONObject().put("route", "microAnswer").put("day", date).put("answer", answer))
        }
    }
}
