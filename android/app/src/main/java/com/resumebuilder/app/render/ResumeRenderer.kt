package com.resumebuilder.app.render

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.util.LruCache
import com.resumebuilder.app.data.Resume
import java.io.ByteArrayOutputStream
import kotlin.math.max
import kotlin.math.min

/** Turns a document into PDF bytes or a bitmap, with a small cache for thumbnails. Safe off the main thread. */
object ResumeRenderer {
    private val thumbnails = object : LruCache<String, Bitmap>(24 * 1024 * 1024) {
        override fun sizeOf(key: String, value: Bitmap) = value.byteCount
    }

    /** Same content and same style give the same key. */
    fun key(doc: ResumeDocument, style: ResumeStyle) = "${doc.fingerprint}|${style.signature}"

    fun freeformKey(r: Resume) = "ff|${r.blocks.hashCode()}|${r.theme.pageFormat}"

    fun clearThumbnails() = thumbnails.evictAll()
    fun cached(key: String): Bitmap? = thumbnails.get(key)

    /** Page 1 as an image, reusing a cached one when possible. */
    fun thumbnail(doc: ResumeDocument, style: ResumeStyle, key: String, widthPx: Int = 520): Bitmap {
        cached(key)?.let { return it }
        val layout = PdfExport.layout(doc, style)
        val bmp = PdfExport.renderBitmap(layout, style, 0, widthPx)
        thumbnails.put(key, bmp)
        return bmp
    }

    fun freeformThumbnail(resume: Resume, widthPx: Int = 520): Bitmap {
        val key = freeformKey(resume)
        cached(key)?.let { return it }
        val bmp = PdfExport.renderFreeformBitmap(resume.blocks, ResumeStyle.from(resume.theme), widthPx)
        thumbnails.put(key, bmp)
        return bmp
    }

    fun pages(doc: ResumeDocument, style: ResumeStyle, widthPx: Int): List<Bitmap> {
        val layout = PdfExport.layout(doc, style)
        return (0 until layout.pageCount).map { PdfExport.renderBitmap(layout, style, it, widthPx) }
    }
}

/** Prepares a profile photo for storage: center-crops to a square, downsizes and compresses. */
object PhotoImport {
    const val side = 600

    fun prepare(bytes: ByteArray): ByteArray? {
        val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)
        if (opts.outWidth <= 0 || opts.outHeight <= 0) return null
        // Decode at a sensible size first so a huge camera photo doesn't exhaust memory.
        var sample = 1
        while (min(opts.outWidth, opts.outHeight) / (sample * 2) >= side) sample *= 2
        val src = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: return null
        return prepare(src)
    }

    fun prepare(image: Bitmap): ByteArray? {
        val w = image.width; val h = image.height
        if (w <= 0 || h <= 0) return null
        val crop = min(w, h)
        val target = min(crop, side)
        val scale = target.toFloat() / crop
        val dw = w * scale; val dh = h * scale
        val out = Bitmap.createBitmap(target, target, Bitmap.Config.ARGB_8888)
        val c = Canvas(out)
        c.drawColor(Color.WHITE)
        c.drawBitmap(image, null, RectF((target - dw) / 2, (target - dh) / 2, (target + dw) / 2, (target + dh) / 2),
            Paint(Paint.FILTER_BITMAP_FLAG))
        val bytes = ByteArrayOutputStream()
        out.compress(Bitmap.CompressFormat.JPEG, 80, bytes)
        return bytes.toByteArray()
    }

    /** A neutral stand-in portrait for the sample resume and template previews. */
    fun placeholderPortrait(): ByteArray {
        val size = 400
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val bg = Paint().apply {
            shader = LinearGradient(0f, 0f, 0f, size.toFloat(), Color.rgb(199, 209, 230), Color.rgb(158, 173, 204), Shader.TileMode.CLAMP)
        }
        c.drawRect(0f, 0f, size.toFloat(), size.toFloat(), bg)
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(235, 255, 255, 255) }
        c.drawCircle(size / 2f, size * 0.38f, size * 0.17f, p)
        c.drawOval(RectF(size * 0.2f, size * 0.62f, size * 0.8f, size * 1.25f), p)
        val bytes = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.JPEG, 80, bytes)
        return bytes.toByteArray()
    }
}

@Suppress("unused") private fun unused(a: Int, b: Int) = max(a, b)
