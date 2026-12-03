package com.dailygrid.daily_sudoku

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Color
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

    private fun score(grid: String?): Int {
        if (grid == null || !grid.startsWith("GRID1:") || grid.length != 87) return -1
        val values = grid.substring(6).map { it.digitToInt() }
        var conflicts = 0
        for (i in values.indices) if (values[i] > 0) for (j in 0 until i) {
            if (values[i] == values[j] && (i/9 == j/9 || i%9 == j%9 ||
                    (i/27 == j/27 && i%9/3 == j%9/3))) conflicts++
        }
        return values.count { it > 0 } - 5 * conflicts
    }

    // Locate the largest connected dark component (the connected grid lines)
    // in a bounded thumbnail. Use its four extrema as a candidate quadrilateral.
    // Failed geometry falls back to the original image; the user always reviews.
    private fun rectify(bitmap: Bitmap): Bitmap? {
        val scale = minOf(1.0, 420.0 / maxOf(bitmap.width, bitmap.height))
        val w = maxOf(1, (bitmap.width * scale).roundToInt())
        val h = maxOf(1, (bitmap.height * scale).roundToInt())
        if (w < 80 || h < 80) return null
        val thumb = Bitmap.createScaledBitmap(bitmap, w, h, true)
        val pixels = IntArray(w*h)
        thumb.getPixels(pixels,0,w,0,0,w,h)
        if (thumb !== bitmap) thumb.recycle()
        val dark = BooleanArray(pixels.size) { i ->
            val p = pixels[i]
            (((p shr 16) and 255)*299+((p shr 8) and 255)*587+(p and 255)*114)/1000 < 125
        }
        val queue = IntArray(pixels.size)
        var biggest = 0
        var corners: IntArray? = null
        for (start in dark.indices) {
            if (!dark[start]) continue
            var head=0; var tail=1
            queue[0]=start;dark[start]=false
            var tl=start;var tr=start;var br=start;var bl=start
            fun sum(i:Int)=i%w+i/w
            fun diff(i:Int)=i%w-i/w
            fun visit(i:Int) {
                if (i>=0 && i<dark.size && dark[i]) { dark[i]=false;queue[tail++]=i }
            }
            while(head<tail){
                val i=queue[head++];val x=i%w;val y=i/w
                if(sum(i)<sum(tl))tl=i
                if(diff(i)>diff(tr))tr=i
                if(sum(i)>sum(br))br=i
                if(diff(i)<diff(bl))bl=i
                if(x>0)visit(i-1)
                if(x<w-1)visit(i+1)
                if(y>0)visit(i-w)
                if(y<h-1)visit(i+w)
            }
            val set=intArrayOf(tl,tr,br,bl)
            val xs=set.map{it%w};val ys=set.map{it/w}
            if(tail>biggest && set.toSet().size==4 &&
                xs.maxOrNull()!!-xs.minOrNull()!!>=w*.35 &&
                ys.maxOrNull()!!-ys.minOrNull()!!>=h*.35){
                biggest=tail;corners=set
            }
        }
        val c=corners ?: return null
        if(biggest < w*h*.015)return null
        fun distance(a:Int,b:Int)=kotlin.math.hypot((a%w-b%w).toDouble(),(a/w-b/w).toDouble())
        val lengths=(0..3).map{distance(c[it],c[(it+1)%4])}
        if(lengths.minOrNull()!!<45 || lengths.maxOrNull()!!/lengths.minOrNull()!!>2.2)return null
        val src=FloatArray(8)
        for(i in 0..3){src[2*i]=(c[i]%w*bitmap.width.toDouble()/w).toFloat();src[2*i+1]=(c[i]/w*bitmap.height.toDouble()/h).toFloat()}
        val dst=floatArrayOf(12f,12f,888f,12f,888f,888f,12f,888f)
        val matrix=Matrix()
        if(!matrix.setPolyToPoly(src,0,dst,0,4))return null
        val corrected=Bitmap.createBitmap(900,900,Bitmap.Config.ARGB_8888)
        val canvas=Canvas(corrected);canvas.drawColor(Color.WHITE)
        canvas.drawBitmap(bitmap,matrix,Paint(Paint.FILTER_BITMAP_FLAG))
        return corrected
    }

    private fun recognizeGrid(bitmap: Bitmap, complete: (String?) -> Unit) {
        val recognizer=TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        var best: String?=null
        var bestScore=-1
        var fallback: String?=null
        var base: Bitmap?=null
        fun finish(){
            recognizer.close()
            base?.let{if(it!==bitmap&&!it.isRecycled)it.recycle()}
            if(!bitmap.isRecycled)bitmap.recycle()
            complete(if(bestScore>=8)best else fallback)
        }
        fun run(candidate: Bitmap, attempt: Int) {
            try {
                recognizer.process(InputImage.fromBitmap(candidate,0)).addOnCompleteListener { task ->
                    Thread {
                        try {
                            if(task.isSuccessful){
                                val recognized=task.result
                                if(attempt==0)fallback=recognized.text.takeIf{it.length in 1..4096}
                                val grid=gridCandidate(candidate,recognized)
                                val rank=score(grid)
                                if(rank>bestScore){best=grid;bestScore=rank}
                            }
                            if(candidate!==bitmap&&candidate!==base&&!candidate.isRecycled)candidate.recycle()
                            if(bestScore>=25||attempt>=4){finish();return@Thread}
                            if(attempt==0){
                                base=rectify(bitmap)?:bitmap
                                if(base!==bitmap){run(base!!,1);return@Thread}
                            }
                            val next=if(attempt==0)2 else attempt+1
                            val rotation=Matrix().apply{postRotate((next-1)*90f)}
                            val b=base?:bitmap
                            val rotated=Bitmap.createBitmap(b,0,0,b.width,b.height,rotation,true)
                            run(rotated,next)
                        }catch(_:Exception){
                            if(candidate!==bitmap&&candidate!==base&&!candidate.isRecycled)candidate.recycle()
                            finish()
                        }
                    }.start()
                }
            }catch(_:Exception){finish()}
        }
        run(bitmap,0)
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
                        recognizeGrid(bitmap, complete)
                    }
                }
            } catch (_: Exception) { complete(null) }
        }.start()
    }
}
