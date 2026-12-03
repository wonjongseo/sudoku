package com.dailygrid.daily_sudoku

import android.app.PendingIntent
import android.os.Build
import android.service.quicksettings.TileService

/** User-added shortcut to today's puzzle; no foreground service or polling. */
@android.annotation.TargetApi(24)
class DailyQuickTile : TileService() {
    override fun onClick() {
        super.onClick()
        val intent = NativeSurfaces.routeIntent(this, "daily")
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(PendingIntent.getActivity(this, 843, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }
}
