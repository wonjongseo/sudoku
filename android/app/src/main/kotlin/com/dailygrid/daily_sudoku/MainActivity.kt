package com.dailygrid.daily_sudoku

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.net.Uri
import android.widget.Toast
import android.media.AudioManager
import android.media.ToneGenerator
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

class MainActivity : FlutterActivity() {
    private var surfaceChannel: MethodChannel? = null
    private var reminderRequest: Pair<Int, MethodChannel.Result>? = null
    private var backupRequest: MethodChannel.Result? = null
    private var tones: ToneGenerator? = null
    private var nearby: NearbyRooms? = null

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
                "raceAdvertise" -> {
                    val port = call.arguments as? Int
                    if (port == null || port !in 1..65535) result.success(false)
                    else {
                        val rooms = nearby ?: NearbyRooms(this).also { nearby=it }
                        result.success(rooms.advertise(port))
                    }
                }
                "raceStopAdvertise" -> { nearby?.stopAdvertising(); result.success(null) }
                "raceDiscover" -> {
                    val rooms = nearby ?: NearbyRooms(this).also { nearby=it }
                    rooms.discover(result)
                }
                "raceCrypt" -> {
                    val args = call.arguments as? Map<*, *>
                    val key = args?.get("key") as? ByteArray
                    val nonce = args?.get("nonce") as? ByteArray
                    val data = args?.get("data") as? ByteArray
                    val seal = args?.get("seal") as? Boolean
                    if (key?.size != 32 || nonce?.size != 12 || data == null || data.size > 2064 || seal == null || (!seal && data.size < 16)) {
                        result.error("crypto", "Invalid frame", null)
                    } else try {
                        val cipher = javax.crypto.Cipher.getInstance("AES/GCM/NoPadding")
                        cipher.init(if (seal) javax.crypto.Cipher.ENCRYPT_MODE else javax.crypto.Cipher.DECRYPT_MODE,
                            javax.crypto.spec.SecretKeySpec(key, "AES"), javax.crypto.spec.GCMParameterSpec(128, nonce))
                        result.success(cipher.doFinal(data))
                    } catch (_: Exception) {
                        result.error("crypto", "Frame authentication failed", null)
                    }
                }
                "gameSound" -> {
                    val sound = when (call.arguments as? String) {
                        "note" -> Pair(ToneGenerator.TONE_PROP_BEEP, 55)
                        "correct" -> Pair(ToneGenerator.TONE_PROP_ACK, 100)
                        "wrong" -> Pair(ToneGenerator.TONE_PROP_NACK, 130)
                        "win" -> Pair(ToneGenerator.TONE_PROP_BEEP2, 300)
                        "lose" -> Pair(ToneGenerator.TONE_SUP_ERROR, 280)
                        else -> null
                    }
                    if (sound == null) result.success(false) else {
                        try {
                            val audio = tones ?: ToneGenerator(AudioManager.STREAM_MUSIC, 25).also { tones = it }
                            result.success(audio.startTone(sound.first, sound.second))
                        } catch (_: Exception) { result.success(false) }
                    }
                }
                "openSupportEmail" -> {
                    val raw = call.arguments as? String
                    val uri = raw?.let { Uri.parse(it) }
                    if (uri == null || uri.scheme != "mailto" ||
                        uri.schemeSpecificPart.substringBefore('?') != "visionwill3322@gmail.com") {
                        result.success(false)
                    } else {
                        try {
                            startActivity(Intent(Intent.ACTION_SENDTO, uri))
                            result.success(true)
                        } catch (_: android.content.ActivityNotFoundException) {
                            result.success(false)
                        } catch (_: SecurityException) {
                            result.success(false)
                        }
                    }
                }
                "pickBackup" -> {
                    if (backupRequest != null) result.error("busy", "Picker busy", null)
                    else {
                        backupRequest = result
                        try {
                            startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                                putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain", "application/octet-stream"))
                            }, 319)
                        } catch (_: Exception) {
                            backupRequest = null
                            result.error("picker", "Cannot open picker", null)
                        }
                    }
                }
                "takeAction" -> result.success(NativeSurfaces.take(this))
                "setReminder" -> {
                    val minutes = call.arguments as? Int
                    if (minutes == null) result.success(DailyReminder.configure(this, null))
                    else if (minutes !in 0..1439 || reminderRequest != null) result.success(false)
                    else if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                        reminderRequest = Pair(minutes, result)
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 318)
                    } else result.success(DailyReminder.configure(this, minutes))
                }
                else -> result.notImplemented()
            }
        }
        acceptIntent(intent)
        DailyReminder.reschedule(this)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 318) {
            val request = reminderRequest ?: return
            reminderRequest = null
            val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
            request.second.success(granted && DailyReminder.configure(this, request.first))
        }
    }

    @Deprecated("Activity result is routed by FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 319) return
        val request = backupRequest ?: return
        backupRequest = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) { request.success(null); return }
        Thread {
            try {
                val bytes = contentResolver.openInputStream(uri)?.use { input ->
                    val output = java.io.ByteArrayOutputStream()
                    val chunk = ByteArray(8192)
                    while (true) {
                        val n = input.read(chunk)
                        if (n < 0) break
                        if (output.size() + n > 16 * 1024 * 1024) throw java.io.IOException("Backup too large")
                        output.write(chunk, 0, n)
                    }
                    output.toByteArray()
                } ?: throw java.io.IOException("Cannot read backup")
                runOnUiThread { request.success(bytes) }
            } catch (_: Exception) {
                runOnUiThread { request.error("backup", "Cannot read backup", null) }
            }
        }.start()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        surfaceChannel?.setMethodCallHandler(null)
        surfaceChannel = null
        reminderRequest?.second?.success(false)
        reminderRequest = null
        backupRequest?.success(null)
        backupRequest = null
        nearby?.close()
        nearby = null
        tones?.release()
        tones = null
        super.cleanUpFlutterEngine(flutterEngine)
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
                        Toast.makeText(applicationContext, NativeSurfaces.localizedContext(applicationContext).getString(R.string.native_recognition_error), Toast.LENGTH_LONG).show()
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
