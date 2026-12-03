package com.dailygrid.daily_sudoku

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.Bitmap
import com.google.mlkit.vision.text.Text
import kotlin.math.abs
import kotlin.math.roundToInt
import android.net.Uri
import com.google.mlkit.vision.barcode.BarcodeScannerOptions
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.io.ByteArrayOutputStream

object SharedImage {
    // Detect ten approximately equally spaced dark lines on each axis.
    // Reject ambiguous geometry; never infer missing digits from the solution.
    private fun lines(counts: IntArray, across: Int): IntArray? {
        val peaks = mutableListOf<Int>()
        var i = 0
        while (i < counts.size) {
            if (counts[i] < across * .36) { i++; continue }
            val start = i
            while (i < counts.size && counts[i] >= across * .36) i++
            peaks.add((start + i - 1) / 2)
        }
        if (peaks.size !in 10..80) return null
        var best: IntArray? = null
        var bestError = Double.MAX_VALUE
        for (a in 0 until peaks.size - 9) for (b in a + 9 until peaks.size) {
            val spacing = (peaks[b] - peaks[a]) / 9.0
            if (spacing < 12 || spacing * 9 < counts.size * .35) continue
            val candidate = IntArray(10)
            var error = 0.0
            var valid = true
            for (n in 0..9) {
                val target = peaks[a] + n * spacing
                val closest = peaks.minByOrNull { abs(it - target) }!!
                val delta = abs(closest - target) / spacing
                if (delta > .13 || (n > 0 && closest <= candidate[n - 1])) { valid = false; break }
                candidate[n] = closest
                error += delta
            }
            if (valid && error < bestError) { best = candidate; bestError = error }
        }
        return best
    }

    private fun gridCandidate(bitmap: Bitmap, recognized: Text): String? {
        val w = bitmap.width; val h = bitmap.height
        val row = IntArray(h); val col = IntArray(w); val pixels = IntArray(w)
        for (y in 0 until h) {
            bitmap.getPixels(pixels, 0, w, 0, y, w, 1)
            for (x in 0 until w) {
                val p = pixels[x]
                val gray = (((p shr 16) and 255) * 299 + ((p shr 8) and 255) * 587 + (p and 255) * 114) / 1000
                if (gray < 115) { row[y]++; col[x]++ }
            }
        }
        val ys = lines(row, w) ?: return null
        val xs = lines(col, h) ?: return null
        val dx = (xs[9] - xs[0]) / 9.0
        val dy = (ys[9] - ys[0]) / 9.0
        if (dx / dy !in .75..1.33) return null
        val cells = IntArray(81)
        val conflict = BooleanArray(81)
        for (block in recognized.textBlocks) for (line in block.lines) for (element in line.elements) {
            val value = element.text
            val box = element.boundingBox ?: continue
            if (value.length !in 1..9 || value.any { it !in '1'..'9' } ||
                box.height() !in (dy * .28).roundToInt()..(dy * .90).roundToInt() ||
                box.width() / value.length > dx * .90) continue
            for ((index, digit) in value.withIndex()) {
                val x = box.left + box.width() * (index + .5) / value.length
                val y = box.exactCenterY()
                val c = (0..8).firstOrNull { x > xs[it] && x < xs[it+1] } ?: continue
                val r = (0..8).firstOrNull { y > ys[it] && y < ys[it+1] } ?: continue
                val target = r * 9 + c
                val n = digit - '0'
                if (cells[target] != 0 && cells[target] != n) conflict[target] = true
                cells[target] = n
            }
        }
        for (j in cells.indices) if (conflict[j]) cells[j] = 0
        return "GRID1:" + cells.joinToString("")
    }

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
                            Thread {
                                try {
                                    val candidate = if (text.isSuccessful) {
                                        gridCandidate(bitmap, text.result) ?: text.result.text.takeIf { it.length in 1..4096 }
                                    } else null
                                    complete(candidate)
                                } catch (_: Exception) { complete(null) }
                                finally { recognizer.close(); bitmap.recycle() }
                            }.start()
                        }
                    }
                }
            } catch (_: Exception) { complete(null) }
        }.start()
    }
}
