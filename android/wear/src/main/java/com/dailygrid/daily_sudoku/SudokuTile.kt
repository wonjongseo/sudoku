package com.dailygrid.daily_sudoku

import androidx.wear.tiles.TileService
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.DimensionBuilders.sp
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ModifiersBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import com.google.common.util.concurrent.Futures
import java.time.LocalDate
import java.time.ZoneOffset

class SudokuTile : TileService() {
    override fun onTileRequest(requestParams: RequestBuilders.TileRequest) =
        Futures.immediateFuture(buildTile())

    private fun buildTile(): TileBuilders.Tile {
        val today = LocalDate.now(ZoneOffset.UTC).toString()
        val solved = getSharedPreferences("watch_micro", MODE_PRIVATE).getBoolean("solved:$today", false)
        val click = ModifiersBuilders.Clickable.Builder().setId("daily")
            .setOnClick(ActionBuilders.LaunchAction.Builder()
                .setAndroidActivity(ActionBuilders.AndroidActivity.Builder()
                    .setPackageName(packageName).setClassName(WatchActivity::class.java.name).build())
                .build()).build()
        val content = LayoutElementBuilders.Box.Builder()
            .setWidth(expand()).setHeight(expand())
            .setModifiers(ModifiersBuilders.Modifiers.Builder().setClickable(click).build())
            .addContent(LayoutElementBuilders.Column.Builder()
                .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
                .addContent(LayoutElementBuilders.Text.Builder()
                    .setText(getString(R.string.native_watch_title))
                    .setFontStyle(LayoutElementBuilders.FontStyle.Builder().setSize(sp(18f)).setColor(argb(0xffffffff.toInt())).build()).build())
                .addContent(LayoutElementBuilders.Text.Builder()
                    .setText(if (solved) getString(R.string.native_watch_done) else today)
                    .setFontStyle(LayoutElementBuilders.FontStyle.Builder().setSize(sp(14f)).setColor(argb(0xff9fe1cd.toInt())).build()).build())
                .build()).build()
        return TileBuilders.Tile.Builder().setResourcesVersion("1")
            .setFreshnessIntervalMillis(900000)
            .setTileTimeline(TimelineBuilders.Timeline.fromLayoutElement(content)).build()
    }
    override fun onTileResourcesRequest(requestParams: RequestBuilders.ResourcesRequest) =
        Futures.immediateFuture(ResourceBuilders.Resources.Builder().setVersion("1").build())
}
