package com.dailygrid.daily_sudoku

import android.app.Activity
import android.os.Bundle
import android.graphics.Color
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import java.time.LocalDate
import java.time.ZoneOffset

class WatchActivity : Activity() {
    private val prefs by lazy { getSharedPreferences("watch_micro", MODE_PRIVATE) }
    private var day = ""
    private var board = IntArray(16)
    private var answer = 0
    private var solved = false
    private var wrong = false
    private var flushing = false

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        refresh()
    }
    override fun onResume() {
        super.onResume()
        refresh()
        flush()
    }
    private fun refresh() {
        val date = LocalDate.now(ZoneOffset.UTC)
        if (day != date.toString()) {
            day = date.toString()
            val seed = date.toEpochDay().toInt()
            val offset = ((seed % 4) + 4) % 4
            board = IntArray(16) { i -> (i / 4 * 2 + i / 4 / 2 + i % 4 + offset) % 4 + 1 }
            val hole = ((seed % 16) + 16) % 16
            answer = board[hole]
            board[hole] = 0
            solved = prefs.getBoolean("solved:$day", false)
            wrong = false
        }
        render()
    }
    private fun choose(n: Int) {
        val today = LocalDate.now(ZoneOffset.UTC).toString()
        if (today != day) { refresh(); return }
        if (solved) return
        if (n != answer) {
            wrong = true
        } else {
            solved = true
            wrong = false
            prefs.edit().putBoolean("solved:$day", true).putInt("pending:$day", answer).apply()
            androidx.wear.tiles.TileService.getUpdater(this).requestUpdate(SudokuTile::class.java)
            flush()
        }
        render()
    }
    private fun flush() {
        if (flushing) return
        val item = prefs.all.entries.firstOrNull { it.key.startsWith("pending:") && it.value is Int } ?: return
        val date = item.key.removePrefix("pending:")
        val request = PutDataMapRequest.create("/sudoku/micro/$date").apply {
            dataMap.putString("day", date)
            dataMap.putInt("answer", item.value as Int)
        }.asPutDataRequest().setUrgent()
        flushing = true
        Wearable.getDataClient(this).putDataItem(request).addOnCompleteListener {
            flushing = false
            if (it.isSuccessful) {
                prefs.edit().remove(item.key).apply()
                flush()
            }
        }
    }
    private fun render() {
        val body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(18, 8, 18, 8)
        }
        fun label(value: String, size: Float): TextView = TextView(this).apply {
            text = value
            textSize = size
            gravity = Gravity.CENTER
        }
        body.addView(label(getString(R.string.native_watch_title), 16f))
        for (r in 0..3) {
            val row = LinearLayout(this).apply { gravity = Gravity.CENTER }
            for (c in 0..3) {
                val value = board[r * 4 + c]
                val text = label(if (value == 0) if (solved) "$answer" else "?" else "$value", 19f)
                if (value == 0) text.setTextColor(Color.CYAN)
                row.addView(text, LinearLayout.LayoutParams(0, -2, 1f))
            }
            body.addView(row)
        }
        val answers = LinearLayout(this).apply { gravity = Gravity.CENTER }
        for (n in 1..4) {
            val button = Button(this).apply {
                text = "$n"
                isEnabled = !solved
                setPadding(0, 0, 0, 0)
                setOnClickListener { choose(n) }
            }
            answers.addView(button, LinearLayout.LayoutParams(0, -2, 1f))
        }
        body.addView(answers)
        body.addView(label(if (solved) getString(R.string.native_watch_done) else if (wrong) getString(R.string.native_retry) else day, 12f))
        setContentView(ScrollView(this).apply { addView(body) })
    }
}
