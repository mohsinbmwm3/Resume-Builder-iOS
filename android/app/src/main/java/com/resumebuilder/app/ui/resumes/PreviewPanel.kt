package com.resumebuilder.app.ui.resumes

import android.graphics.Bitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.render.PdfExport
import com.resumebuilder.app.render.ResumeDocument
import com.resumebuilder.app.render.ResumeRenderer
import com.resumebuilder.app.render.ResumeStyle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** The pages exactly as they export, redrawn shortly after each change. */
@Composable
fun PreviewPanel(resume: Resume) {
    val style = remember(resume.theme) { ResumeStyle.from(resume.theme) }
    BoxWithConstraints(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.surfaceVariant)) {
        val density = LocalDensity.current
        val widthPx = with(density) { (maxWidth - 24.dp).toPx() }.toInt().coerceAtLeast(200)
        var pages by remember { mutableStateOf<List<Bitmap>?>(null) }
        val signature = remember(resume.sections, resume.person, resume.photo, resume.theme, resume.blocks, resume.layoutMode) {
            listOf(resume.sections, resume.person, resume.photo?.contentHashCode(), resume.theme, resume.blocks, resume.layoutMode).hashCode()
        }
        LaunchedEffect(signature, widthPx) {
            delay(150)
            pages = withContext(Dispatchers.Default) {
                if (resume.isFreeform) listOf(PdfExport.renderFreeformBitmap(resume.blocks, style, widthPx))
                else ResumeRenderer.pages(ResumeDocument(resume), style, widthPx)
            }
        }
        val list = pages
        if (list == null) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
        } else {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                itemsIndexed(list) { i, bmp ->
                    Box(Modifier.fillMaxWidth().background(Color.White)) {
                        Image(bmp.asImageBitmap(), "Page ${i + 1} of ${list.size}", Modifier.fillMaxWidth(), contentScale = ContentScale.FillWidth)
                    }
                }
                item { Text("${list.size} ${if (list.size == 1) "page" else "pages"}", Modifier.padding(8.dp), style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant) }
            }
        }
    }
}
