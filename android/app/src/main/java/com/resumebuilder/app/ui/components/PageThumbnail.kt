package com.resumebuilder.app.ui.components

import android.graphics.Bitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.render.ResumeDocument
import com.resumebuilder.app.render.ResumeRenderer
import com.resumebuilder.app.render.ResumeStyle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** A small picture of page 1, drawn by the real renderer so every template looks exactly right. Cached; drawn off the main thread. */
@Composable
fun PageThumbnail(document: ResumeDocument, style: ResumeStyle, modifier: Modifier = Modifier) {
    val key = ResumeRenderer.key(document, style)
    var bitmap by remember(key) { mutableStateOf<Bitmap?>(ResumeRenderer.cached(key)) }
    LaunchedEffect(key) {
        if (bitmap == null) bitmap = withContext(Dispatchers.Default) { ResumeRenderer.thumbnail(document, style, key) }
    }
    PaperFrame(style.pageWidth / style.pageHeight, bitmap, modifier)
}

/** Thumbnail for a free-form resume. */
@Composable
fun FreeformThumbnail(resume: Resume, modifier: Modifier = Modifier) {
    val key = ResumeRenderer.freeformKey(resume)
    val style = ResumeStyle.from(resume.theme)
    var bitmap by remember(key) { mutableStateOf<Bitmap?>(ResumeRenderer.cached(key)) }
    LaunchedEffect(key) {
        if (bitmap == null) bitmap = withContext(Dispatchers.Default) { ResumeRenderer.freeformThumbnail(resume) }
    }
    PaperFrame(style.pageWidth / style.pageHeight, bitmap, modifier)
}

@Composable
private fun PaperFrame(aspect: Float, bitmap: Bitmap?, modifier: Modifier) {
    val shape = RoundedCornerShape(6.dp)
    Box(
        modifier
            .aspectRatio(aspect)
            .clip(shape)
            .background(Color.White)
            .border(0.5.dp, Color.Black.copy(alpha = 0.12f), shape)
    ) {
        if (bitmap != null) {
            Image(bitmap.asImageBitmap(), contentDescription = null, contentScale = ContentScale.Fit, modifier = Modifier.matchParentSize())
        }
    }
}
