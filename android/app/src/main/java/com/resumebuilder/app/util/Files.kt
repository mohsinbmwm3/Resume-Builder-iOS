package com.resumebuilder.app.util

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import java.io.File

/** Temporary files that are shared out of the app. Old ones are removed on launch. */
object ExportFiles {
    private fun dir(context: Context) = File(context.cacheDir, "shared").apply { mkdirs() }

    fun purgeOld(context: Context) {
        val cutoff = System.currentTimeMillis() - 24L * 3600 * 1000
        dir(context).listFiles()?.filter { it.lastModified() < cutoff }?.forEach { it.delete() }
    }

    fun safeName(name: String): String =
        name.replace(Regex("[^A-Za-z0-9 ._-]"), "").trim().ifEmpty { "Resume" }

    fun write(context: Context, name: String, ext: String, bytes: ByteArray): Uri {
        val f = File(dir(context), "${safeName(name)}.$ext")
        f.writeBytes(bytes)
        return FileProvider.getUriForFile(context, "${context.packageName}.files", f)
    }

    fun share(context: Context, uri: Uri, mime: String, title: String = "Share") {
        val send = Intent(Intent.ACTION_SEND).apply {
            type = mime
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(Intent.createChooser(send, title).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}
