package com.dailygrid.daily_sudoku

import android.content.Intent
import android.net.Uri
import android.widget.Toast
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

class MainActivity : FlutterActivity() {
    private var surfaceChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        surfaceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "daily_sudoku/surface")
        surfaceChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "publish" -> {
                    val data = call.arguments as? Map<*, *>
                    if (data == null) result.error("invalid", "Invalid snapshot", null)
                    else { NativeSurfaces.publish(this, data); result.success(null) }
                }
                "takeAction" -> result.success(NativeSurfaces.take(this))
                else -> result.notImplemented()
            }
        }
        acceptIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        acceptIntent(intent)
    }

    private fun acceptIntent(intent: Intent?) {
        if (intent == null) return
        if (intent.action == Intent.ACTION_SEND && intent.type?.startsWith("image/") == true) {
            @Suppress("DEPRECATION")
            val uri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            setIntent(Intent(this, MainActivity::class.java))
            if (uri != null) SharedImage.recognize(applicationContext, uri) { candidate ->
                runOnUiThread {
                    if (candidate != null) {
                        NativeSurfaces.enqueue(applicationContext, JSONObject().put("route", "import").put("payload", candidate))
                        surfaceChannel?.invokeMethod("actionsReady", null)
                    } else {
                        Toast.makeText(applicationContext, "No readable Sudoku found. Try a clear QR image.", Toast.LENGTH_LONG).show()
                    }
                }
            }
            return
        }
        val action = when (intent.action) {
            NativeSurfaces.ACTION_ROUTE -> {
                val route = intent.getStringExtra("route") ?: intent.data?.lastPathSegment
                if (route != null && route in NativeSurfaces.routes) JSONObject().put("route", route) else null
            }
            Intent.ACTION_SEND -> {
                val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
                if (intent.type == "text/plain" && text != null && text.length <= 4096) {
                    JSONObject().put("route", "import").put("payload", text)
                } else null
            }
            else -> null
        }
        if (action != null) {
            NativeSurfaces.enqueue(this, action)
            // Prevent the current Activity instance from consuming the same launch twice.
            setIntent(Intent(this, MainActivity::class.java))
            surfaceChannel?.invokeMethod("actionsReady", null)
        }
    }
}
