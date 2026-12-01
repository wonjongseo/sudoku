package com.dailygrid.daily_sudoku

import android.content.Context
import android.graphics.BitmapFactory
import android.net.Uri
import com.google.mlkit.vision.barcode.BarcodeScannerOptions
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.io.ByteArrayOutputStream

object SharedImage {
    fun recognize(context: Context, uri: Uri, complete: (String?) -> Unit) {
        if (uri.scheme != "content") { complete(null); return }
        Thread {
            try {
                val bytes = context.contentResolver.openInputStream(uri)?.use { input ->
                    val buffer = ByteArray(8192)
                    val out = ByteArrayOutputStream()
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        if (out.size() + count > 20 * 1024 * 1024) throw IllegalArgumentException("Too large")
                        out.write(buffer, 0, count)
                    }
                    out.toByteArray()
                } ?: throw IllegalArgumentException("No image")
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                require(bounds.outWidth > 0 && bounds.outHeight > 0)
                val options = BitmapFactory.Options()
                while (maxOf(bounds.outWidth, bounds.outHeight) / options.inSampleSize.coerceAtLeast(1) > 2048) {
                    options.inSampleSize = options.inSampleSize.coerceAtLeast(1) * 2
                }
                val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
                    ?: throw IllegalArgumentException("Invalid image")
                val image = InputImage.fromBitmap(bitmap, 0)
                val scanner = BarcodeScanning.getClient(
                    BarcodeScannerOptions.Builder().setBarcodeFormats(Barcode.FORMAT_QR_CODE).build()
                )
                scanner.process(image).addOnCompleteListener { result ->
                    val code = if (result.isSuccessful) result.result
                        .mapNotNull { it.rawValue }.firstOrNull { it.startsWith("SDK1:") && it.length <= 4096 } else null
                    scanner.close()
                    if (code != null) {
                        bitmap.recycle()
                        complete(code)
                    } else {
                        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                        recognizer.process(image).addOnCompleteListener { text ->
                            val candidate = if (text.isSuccessful) text.result.text.takeIf { it.length in 1..4096 } else null
                            recognizer.close()
                            bitmap.recycle()
                            complete(candidate)
                        }
                    }
                }
            } catch (_: Exception) { complete(null) }
        }.start()
    }
}
