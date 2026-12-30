package com.resumebuilder.app.scan

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.net.Uri
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import com.resumebuilder.app.render.Colors
import com.resumebuilder.app.render.ResumeTemplate
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/** What the page looked like. */
class ScanLayout(
    var isTwoColumn: Boolean = false, var hasColor: Boolean = false, var hasColoredHeader: Boolean = false, var accentHex: String? = null
) {
    /** The closest of the app's templates. */
    val template: ResumeTemplate
        get() = when {
            hasColor && hasColoredHeader && isTwoColumn -> ResumeTemplate.Profile
            hasColor && hasColoredHeader -> ResumeTemplate.Banner
            hasColor && isTwoColumn -> ResumeTemplate.Sidebar
            hasColor -> ResumeTemplate.Modern
            isTwoColumn -> ResumeTemplate.Elegant
            else -> ResumeTemplate.Classic
        }
}

/** One recognized line. The box is in page fractions: 0..1 from the top-left. */
class OcrLine(val text: String, val page: Int, val left: Float, val top: Float, val right: Float, val bottom: Float) {
    val midX get() = (left + right) / 2
    val midY get() = (top + bottom) / 2
}

class ScanException(message: String) : Exception(message)

/** On-device text recognition (Google ML Kit) and layout detection. Nothing is uploaded. */
object ResumeScanner {
    /** Reads every page. Throws [ScanException] when no text is found. */
    suspend fun recognize(context: Context, uris: List<Uri>): Pair<List<OcrLine>, List<Bitmap>> {
        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        val lines = mutableListOf<OcrLine>()
        val images = mutableListOf<Bitmap>()
        try {
            uris.forEachIndexed { page, uri ->
                val bmp = loadBitmap(context, uri) ?: return@forEachIndexed
                images += bmp
                val text = suspendCancellableCoroutine { cont ->
                    recognizer.process(InputImage.fromBitmap(bmp, 0))
                        .addOnSuccessListener { cont.resume(it) }
                        .addOnFailureListener { cont.resumeWithException(it) }
                }
                val w = bmp.width.toFloat(); val h = bmp.height.toFloat()
                for (block in text.textBlocks) for (line in block.lines) {
                    val b = line.boundingBox ?: continue
                    lines += OcrLine(line.text, page, b.left / w, b.top / h, b.right / w, b.bottom / h)
                }
            }
        } finally { recognizer.close() }
        if (lines.none { it.text.isNotBlank() }) throw ScanException("I couldn't find any text. Try a flatter, brighter photo.")
        return lines to images
    }

    private fun loadBitmap(context: Context, uri: Uri): Bitmap? {
        val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, opts) }
        var sample = 1
        while (maxOf(opts.outWidth, opts.outHeight) / (sample * 2) >= 2400) sample *= 2
        return context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample }) }
    }

    /** Lines in the order a person would read them. Two-column pages read the left column first, then the right. */
    fun readingOrder(lines: List<OcrLine>, layout: ScanLayout): List<String> {
        val out = mutableListOf<String>()
        for (page in lines.map { it.page }.toSortedSet()) {
            val pageLines = lines.filter { it.page == page }
            if (layout.isTwoColumn) {
                val split = columnSplit(pageLines)
                for (group in listOf(pageLines.filter { it.midX < split }, pageLines.filter { it.midX >= split })) {
                    out += group.sortedBy { it.midY }.map { it.text }
                }
            } else out += pageLines.sortedBy { it.midY }.map { it.text }
        }
        return out
    }

    /** X position that best separates a left column from a right column. */
    private fun columnSplit(lines: List<OcrLine>): Float {
        val starts = lines.map { it.left }.sorted()
        if (starts.size <= 3) return 0.4f
        var bestGap = 0f; var bestAt = 0.4f
        for (i in 1 until starts.size) {
            if (starts[i] > 0.15f && starts[i - 1] < 0.7f) {
                val gap = starts[i] - starts[i - 1]
                if (gap > bestGap) { bestGap = gap; bestAt = (starts[i] + starts[i - 1]) / 2 }
            }
        }
        return bestAt
    }

    fun analyzeLayout(lines: List<OcrLine>, images: List<Bitmap>): ScanLayout {
        val layout = ScanLayout()
        val first = lines.filter { it.page == 0 }
        if (first.size >= 10) {
            val wide = first.count { it.left < 0.3f && it.right > 0.65f }
            val narrowLeft = first.count { it.right < 0.45f }
            val right = first.count { it.left > 0.3f }
            val n = first.size.toDouble()
            // Most lines sit in one of two bands and few span the full width.
            layout.isTwoColumn = narrowLeft / n > 0.2 && right / n > 0.3 && wide / n < 0.25
        }
        images.firstOrNull()?.let { img ->
            dominantColor(img)?.let { c ->
                layout.hasColor = c.share > 0.02
                layout.hasColoredHeader = c.headerShare > 0.4
                layout.accentHex = if (layout.hasColor) c.hex else null
            }
        }
        return layout
    }

    private class ColorInfo(val hex: String, val share: Double, val headerShare: Double)

    /** Samples a tiny copy of the page: the most common strongly colored hue, and how much of the top fifth is colored (a header band). */
    private fun dominantColor(image: Bitmap): ColorInfo? {
        val w = 64; val h = 64
        val small = Bitmap.createScaledBitmap(image, w, h, true)
        val buckets = IntArray(12)
        val sums = Array(12) { DoubleArray(3) }
        var colored = 0; var headerColored = 0
        val headerRows = h / 5
        val hsv = FloatArray(3)
        for (y in 0 until h) for (x in 0 until w) {
            val px = small.getPixel(x, y)
            Color.colorToHSV(px, hsv)
            val sat = hsv[1]; val bri = hsv[2]
            if (sat > 0.35f && bri > 0.2f && bri < 0.95f) {
                colored++
                val bucket = minOf(11, (hsv[0] / 360f * 12).toInt())
                buckets[bucket]++
                sums[bucket][0] += Color.red(px) / 255.0; sums[bucket][1] += Color.green(px) / 255.0; sums[bucket][2] += Color.blue(px) / 255.0
                if (y < headerRows) headerColored++
            }
        }
        val top = buckets.indices.maxByOrNull { buckets[it] } ?: return null
        if (colored == 0 || buckets[top] == 0) return ColorInfo("#4F46E5", 0.0, 0.0)
        val n = buckets[top].toDouble()
        val c = Color.rgb((sums[top][0] / n * 255).toInt(), (sums[top][1] / n * 255).toInt(), (sums[top][2] / n * 255).toInt())
        return ColorInfo(Colors.hex(c), colored.toDouble() / (w * h), headerColored.toDouble() / (w * headerRows))
    }
}
