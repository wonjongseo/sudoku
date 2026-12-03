package com.dailygrid.daily_sudoku

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.net.Uri
import android.widget.RemoteViews
import org.json.JSONObject
import org.json.JSONArray
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** Cached, non-authoritative widget data and bounded action queue. */
object NativeSurfaces {
    const val ACTION_ROUTE = "com.dailygrid.daily_sudoku.ROUTE"
    const val ACTION_ANSWER = "com.dailygrid.daily_sudoku.ANSWER"
    val routes = setOf("home", "daily", "resumeNormal", "records", "academy", "micro", "import")
    private fun prefs(context: Context) = context.getSharedPreferences("native_surfaces", Context.MODE_PRIVATE)
    fun today(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).apply {
        timeZone = TimeZone.getTimeZone("UTC")
    }.format(Date())

    @Synchronized fun enqueue(context: Context, action: JSONObject) {
        val queue = JSONArray(prefs(context).getString("queue", "[]"))
        if (queue.length() >= 32) queue.remove(0)
        queue.put(action)
        prefs(context).edit().putString("queue", queue.toString()).commit()
    }

    @Synchronized fun take(context: Context): Map<String, Any>? {
        val queue = JSONArray(prefs(context).getString("queue", "[]"))
        val action = queue.optJSONObject(0) ?: return null
        queue.remove(0)
        prefs(context).edit().putString("queue", queue.toString()).commit()
        return action.keys().asSequence().associateWith { action.get(it) }
    }

    fun snapshot(context: Context): JSONObject =
        JSONObject(prefs(context).getString("snapshot", "{}"))

    /** Respect explicit in-app language, otherwise use the device locale. */
    fun localizedContext(context: Context): Context {
        val language = snapshot(context).optString("language", "system")
        val locale = when (language) {
            "en", "ko", "ja", "es", "fr", "de" -> Locale.forLanguageTag(language)
            "zh_CN" -> Locale.SIMPLIFIED_CHINESE
            "zh_TW" -> Locale.TRADITIONAL_CHINESE
            "pt_BR" -> Locale("pt", "BR")
            else -> return context
        }
        val config = Configuration(context.resources.configuration)
        config.setLocale(locale)
        return context.createConfigurationContext(config)
    }

    fun publish(context: Context, data: Map<*, *>) {
        val snapshot = JSONObject(data)
        val previous = NativeSurfaces.snapshot(context)
        if (previous.optString("day") == snapshot.optString("day") && previous.optBoolean("quizDone")) {
            snapshot.put("quizDone", true)
        }
        val edit = prefs(context).edit().putString("snapshot", snapshot.toString())
        if (snapshot.optBoolean("quizDone")) edit.putBoolean("solved:${snapshot.optString("day")}", true)
        edit.apply()
        if (previous.optString("language") != snapshot.optString("language")) {
            DailyReminder.refreshChannel(context)
        }
        SudokuWidget.refresh(context)
    }

    fun quiz(): Pair<String, Int> {
        // java.lang.Math.floorDiv/floorMod are API 24+. Keep minSdk 23 safe.
        val millis = System.currentTimeMillis()
        val seed = (millis / 86400000L - if (millis < 0 && millis % 86400000L != 0L) 1 else 0).toInt()
        val offset = ((seed % 4) + 4) % 4
        val board = IntArray(16) { i -> (i / 4 * 2 + i / 4 / 2 + i % 4 + offset) % 4 + 1 }
        val hole = ((seed % 16) + 16) % 16
        val answer = board[hole]
        board[hole] = 0
        return Pair(board.joinToString(""), answer)
    }

    fun solved(context: Context, day: String): Boolean = prefs(context).getBoolean("solved:$day", false)
    fun wrong(context: Context, day: String): Boolean = prefs(context).getBoolean("wrong:$day", false)

    @Synchronized fun answer(context: Context, day: String, answer: Int) {
        if (day != today() || solved(context, day)) return
        val correct = quiz().second == answer
        prefs(context).edit().putBoolean("solved:$day", correct).putBoolean("wrong:$day", !correct).commit()
        if (correct) enqueue(context, JSONObject().put("route", "microAnswer").put("day", day).put("answer", answer))
        SudokuWidget.refresh(context)
    }

    fun routeIntent(context: Context, route: String): Intent =
        Intent(context, MainActivity::class.java).apply {
            action = ACTION_ROUTE
            data = Uri.parse("daily-sudoku://route/$route")
            putExtra("route", route)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
}

class SudokuWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { update(context, manager, it) }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == Intent.ACTION_LOCALE_CHANGED) {
            refresh(context)
            DailyReminder.refreshChannel(context)
        }
        if (intent.action == NativeSurfaces.ACTION_ANSWER) {
            NativeSurfaces.answer(context, intent.getStringExtra("day") ?: "", intent.getIntExtra("answer", -1))
        }
    }

    companion object {
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            manager.getAppWidgetIds(android.content.ComponentName(context, SudokuWidget::class.java))
                .forEach { update(context, manager, it) }
        }

        private fun update(context: Context, manager: AppWidgetManager, id: Int) {
            val snapshot = NativeSurfaces.snapshot(context)
            val valid = snapshot.optString("day") == NativeSurfaces.today()
            val views = RemoteViews(context.packageName, R.layout.sudoku_widget)
            val done = NativeSurfaces.solved(context, NativeSurfaces.today()) || (valid && snapshot.optBoolean("quizDone"))
            val localized = NativeSurfaces.localizedContext(context)
            val status = if (!valid) R.string.native_open_today else when (snapshot.optString("dailyStatus")) {
                "completed" -> R.string.native_daily_complete
                "playing" -> R.string.native_daily_playing
                "failed" -> R.string.native_daily_retry
                else -> R.string.native_today
            }
            views.setTextViewText(R.id.widget_title, localized.getString(R.string.native_app_name))
            views.setTextViewText(R.id.widget_daily, localized.getString(R.string.native_daily))
            views.setTextViewText(R.id.widget_resume, localized.getString(R.string.native_resume))
            views.setTextViewText(R.id.widget_status, localized.getString(status))
            val week = snapshot.optJSONArray("weekCompleted")
            val marks = if (week != null && week.length() == 7)
                (0 until 7).joinToString(" ") { if (week.optBoolean(it)) "●" else "○" } else ""
            val total = snapshot.optInt("normalTotal")
            val progress = if (total > 0 && snapshot.optBoolean("normal"))
                " · ${snapshot.optInt("normalCorrect").coerceIn(0, total)}/$total" else ""
            views.setTextViewText(R.id.widget_streak, if (valid)
                "${localized.getString(R.string.native_streak)}: ${snapshot.optInt("streak")}$progress\n$marks" else "")
            val routes = mapOf(R.id.widget_daily to "daily", R.id.widget_resume to "resumeNormal", R.id.widget_quiz to "micro")
            for ((view, route) in routes) {
                val pending = PendingIntent.getActivity(context, 0, NativeSurfaces.routeIntent(context, route),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                views.setOnClickPendingIntent(view, pending)
            }
            val grid = NativeSurfaces.quiz().first
            val showQuiz = grid.matches(Regex("[0-4]{16}"))
            views.setTextViewText(R.id.widget_quiz, when {
                done -> localized.getString(R.string.native_mini_complete)
                showQuiz -> grid.chunked(4).joinToString("\n") { row -> row.map { if (it == '0') '?' else it }.joinToString(" ") }
                else -> localized.getString(R.string.native_mini)
            })
            val buttons = intArrayOf(R.id.widget_1, R.id.widget_2, R.id.widget_3, R.id.widget_4)
            views.setViewVisibility(R.id.widget_answers, if (showQuiz && !done) android.view.View.VISIBLE else android.view.View.GONE)
            views.setTextViewText(R.id.widget_feedback, if (NativeSurfaces.wrong(context, NativeSurfaces.today()) && !done) localized.getString(R.string.native_retry) else "")
            for ((index, view) in buttons.withIndex()) {
                val intent = Intent(context, SudokuWidget::class.java).apply {
                    action = NativeSurfaces.ACTION_ANSWER
                    data = Uri.parse("daily-sudoku://answer/$id/${index + 1}")
                    putExtra("day", NativeSurfaces.today())
                    putExtra("answer", index + 1)
                }
                views.setOnClickPendingIntent(view, PendingIntent.getBroadcast(context, 0, intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            }
            manager.updateAppWidget(id, views)
        }
    }
}
