package com.resumebuilder.app.ui.resumes

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.FlipToBack
import androidx.compose.material.icons.filled.FlipToFront
import androidx.compose.material.icons.filled.FormatAlignCenter
import androidx.compose.material.icons.filled.FormatAlignLeft
import androidx.compose.material.icons.filled.FormatAlignRight
import androidx.compose.material.icons.filled.FormatBold
import androidx.compose.material.icons.filled.FormatItalic
import androidx.compose.material.icons.filled.Image
import androidx.compose.material.icons.filled.TextFields
import androidx.compose.material.icons.filled.AutoFixHigh
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.FilledIconToggleButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.data.Block
import com.resumebuilder.app.data.BlockKind
import com.resumebuilder.app.data.Frame
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.data.newId
import com.resumebuilder.app.render.Colors
import com.resumebuilder.app.render.FreeformText
import com.resumebuilder.app.render.PdfExport
import com.resumebuilder.app.render.ResumeDocument
import com.resumebuilder.app.render.ResumeStyle
import com.resumebuilder.app.ui.components.Field
import com.resumebuilder.app.ui.components.SliderRow
import com.resumebuilder.app.ui.components.SoftButton
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Free-form editor. Blocks live in page points (the same space the PDF uses) and the page is scaled
 * to fit the screen, so what you lay out is what exports.
 */
@Composable
fun FreeformEditor(resume: Resume, onChange: ((Resume) -> Resume) -> Unit) {
    val style = remember(resume.theme) { ResumeStyle.from(resume.theme) }
    val pageW = style.pageWidth.toDouble()
    val pageH = style.pageHeight.toDouble()
    var selectedId by remember { mutableStateOf<java.util.UUID?>(null) }
    var confirmClear by remember { mutableStateOf(false) }
    val context = LocalContext.current
    fun topZ() = (resume.blocks.maxOfOrNull { it.z } ?: 0.0) + 1

    fun mutate(id: java.util.UUID, f: (Block) -> Block) =
        onChange { r -> r.copy(blocks = r.blocks.map { if (it.id == id) f(it) else it }) }

    fun clamped(f: Frame): Frame {
        val w = min(max(f.w, 20.0), pageW)
        val h = min(max(f.h, 12.0), pageH)
        return Frame(min(max(f.x, 0.0), pageW - w), min(max(f.y, 0.0), pageH - h), w, h)
    }

    val pickImage = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        val raw = runCatching { context.contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull() ?: return@rememberLauncherForActivityResult
        val data = FreeformText.prepareImage(raw) ?: return@rememberLauncherForActivityResult
        val bmp = BitmapFactory.decodeByteArray(data, 0, data.size) ?: return@rememberLauncherForActivityResult
        val w = 140.0
        val block = Block(kind = BlockKind.image, imageData = data, z = topZ(),
            frame = clamped(Frame(48.0, 48.0, w, w * bmp.height / bmp.width)))
        onChange { it.copy(blocks = it.blocks + block) }
        selectedId = block.id
    }

    val selected = resume.blocks.firstOrNull { it.id == selectedId }

    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            SoftButton("Text", {
                val offset = (resume.blocks.size % 10) * 20.0
                var b = Block(kind = BlockKind.text, text = "New text", frame = Frame(48 + offset, 48 + offset, 240.0, 20.0), z = topZ())
                b = b.copy(frame = b.frame.copy(h = FreeformText.height(b, 240f).toDouble()))
                onChange { it.copy(blocks = it.blocks + b) }
                selectedId = b.id
            }, icon = Icons.Default.TextFields)
            SoftButton("Image", { pickImage.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }, icon = Icons.Default.Image)
            SoftButton("From my resume", {
                val doc = ResumeDocument(resume)
                if (!(doc.name.isEmpty() && doc.blocks.isEmpty())) {
                    var result = emptyList<Block>()
                    for (factor in listOf(1.0, 0.92, 0.85, 0.78)) {
                        val attempt = FreeformLayout.blocks(doc, pageW, pageH, factor)
                        result = attempt.first
                        if (attempt.second) break
                    }
                    onChange { it.copy(blocks = result) }
                    selectedId = null
                }
            }, icon = Icons.Default.AutoFixHigh)
            if (resume.blocks.isNotEmpty()) SoftButton("Clear", { confirmClear = true }, icon = Icons.Default.Delete)
        }

        Box(Modifier.weight(1f).fillMaxWidth().padding(horizontal = 12.dp), contentAlignment = Alignment.TopCenter) {
            BoxWithConstraints(Modifier.fillMaxWidth().aspectRatio((pageW / pageH).toFloat())) {
                val density = LocalDensity.current
                val scale = with(density) { maxWidth.toPx() } / pageW.toFloat()   // px per page point
                val bgBitmap = remember(resume.blocks, style, scale) { renderBlocks(resume.blocks, style, (pageW * scale).roundToInt()) }
                Box(Modifier.fillMaxSize().background(Color.White).pointerInput(Unit) {
                    detectDragGestures(onDragStart = { pos ->
                        val x = pos.x / scale; val y = pos.y / scale
                        selectedId = resume.blocks.sortedByDescending { it.z }
                            .firstOrNull { x >= it.frame.x && x <= it.frame.right && y >= it.frame.y && y <= it.frame.bottom }?.id
                    }, onDrag = { change, drag ->
                        change.consume()
                        val id = selectedId ?: return@detectDragGestures
                        mutate(id) { b -> b.copy(frame = clamped(b.frame.copy(x = b.frame.x + drag.x / scale, y = b.frame.y + drag.y / scale))) }
                    })
                }) {
                    androidx.compose.foundation.Image(bgBitmap.asImageBitmap(), null, Modifier.fillMaxSize())
                    if (selected != null) {
                        val f = selected.frame
                        Box(Modifier
                            .offset { IntOffset((f.x * scale).roundToInt(), (f.y * scale).roundToInt()) }
                            .size(with(density) { (f.w * scale).toFloat().toDp() }, with(density) { (f.h * scale).toFloat().toDp() })
                            .border(BorderStroke(1.5.dp, MaterialTheme.colorScheme.primary)))
                        // Resize handle at the bottom-right corner.
                        Box(Modifier
                            .offset { IntOffset(((f.right) * scale - 14).roundToInt(), ((f.bottom) * scale - 14).roundToInt()) }
                            .size(28.dp)
                            .pointerInput(selected.id) {
                                detectDragGestures { change, drag ->
                                    change.consume()
                                    mutate(selected.id) { b ->
                                        val nf = clamped(b.frame.copy(w = b.frame.w + drag.x / scale, h = b.frame.h + drag.y / scale))
                                        b.copy(frame = if (b.kind == BlockKind.text) nf.copy(h = FreeformText.height(b.copy(frame = nf), nf.w.toFloat()).toDouble()) else nf)
                                    }
                                }
                            }, contentAlignment = Alignment.Center) {
                            Box(Modifier.size(12.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primary))
                        }
                    }
                }
            }
        }

        if (selected != null) {
            Inspector(selected,
                onChange = { f -> mutate(selected.id, f) },
                onForward = { mutate(selected.id) { it.copy(z = topZ()) } },
                onBackward = { mutate(selected.id) { it.copy(z = (resume.blocks.minOfOrNull { b -> b.z } ?: 0.0) - 1) } },
                onDuplicate = {
                    val copy = selected.copy(id = newId(), z = topZ(), frame = clamped(selected.frame.copy(x = selected.frame.x + 16, y = selected.frame.y + 16)))
                    onChange { it.copy(blocks = it.blocks + copy) }
                    selectedId = copy.id
                },
                onDelete = { onChange { r -> r.copy(blocks = r.blocks.filter { it.id != selected.id }) }; selectedId = null },
                onReplaceImage = { pickImage.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) })
        }
    }

    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text("Clear the canvas?") },
            text = { Text("All text and images on the canvas will be removed.") },
            confirmButton = { TextButton({ confirmClear = false; onChange { it.copy(blocks = emptyList()) }; selectedId = null }) { Text("Clear everything") } },
            dismissButton = { TextButton({ confirmClear = false }) { Text("Cancel") } }
        )
    }
}

private fun renderBlocks(blocks: List<Block>, style: ResumeStyle, widthPx: Int): Bitmap =
    PdfExport.renderFreeformBitmap(blocks, style, max(widthPx, 1))

@Composable
private fun Inspector(
    block: Block, onChange: ((Block) -> Block) -> Unit, onForward: () -> Unit, onBackward: () -> Unit,
    onDuplicate: () -> Unit, onDelete: () -> Unit, onReplaceImage: () -> Unit
) {
    val swatches = listOf("#000000", "#444444", "#4F46E5", "#0A84FF", "#0EA5A4", "#16A34A", "#F59E0B", "#EF4444", "#DB2777")
    Column(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.surface).verticalScroll(rememberScrollState()).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (block.kind == BlockKind.text) {
            Field(block.text, { v ->
                onChange { b ->
                    val nb = b.copy(text = v)
                    nb.copy(frame = nb.frame.copy(h = FreeformText.height(nb, nb.frame.w.toFloat()).toDouble()))
                }
            }, "Text", singleLine = false, minLines = 2)
            SliderRow("Size", "${block.fontSize.toInt()} pt", block.fontSize, 6.0..72.0, 1.0) { v ->
                onChange { b ->
                    val nb = b.copy(fontSize = v)
                    nb.copy(frame = nb.frame.copy(h = FreeformText.height(nb, nb.frame.w.toFloat()).toDouble()))
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                Toggle(Icons.Default.FormatBold, "Bold", block.isBold) { on -> onChange { it.copy(isBold = on) } }
                Toggle(Icons.Default.FormatItalic, "Italic", block.isItalic) { on -> onChange { it.copy(isItalic = on) } }
                Toggle(Icons.Default.FormatAlignLeft, "Align left", block.alignment == 0) { onChange { it.copy(alignment = 0) } }
                Toggle(Icons.Default.FormatAlignCenter, "Align center", block.alignment == 1) { onChange { it.copy(alignment = 1) } }
                Toggle(Icons.Default.FormatAlignRight, "Align right", block.alignment == 2) { onChange { it.copy(alignment = 2) } }
            }
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                swatches.forEach { hex ->
                    Box(Modifier.size(30.dp).clip(CircleShape).background(Color(Colors.parse(hex)))
                        .border(if (block.colorHex.equals(hex, true)) BorderStroke(2.dp, MaterialTheme.colorScheme.onSurface) else BorderStroke(0.dp, Color.Transparent), CircleShape)
                        .clickable { onChange { it.copy(colorHex = hex) } })
                }
            }
        } else {
            SoftButton("Replace photo", onReplaceImage, icon = Icons.Default.Image)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            IconButton(onForward) { Icon(Icons.Default.FlipToFront, "Bring to front") }
            IconButton(onBackward) { Icon(Icons.Default.FlipToBack, "Send to back") }
            IconButton(onDuplicate) { Icon(Icons.Default.ContentCopy, "Duplicate") }
            IconButton(onDelete) { Icon(Icons.Default.Delete, "Delete", tint = MaterialTheme.colorScheme.error) }
        }
    }
}

@Composable
private fun Toggle(icon: androidx.compose.ui.graphics.vector.ImageVector, label: String, on: Boolean, onToggle: (Boolean) -> Unit) {
    FilledIconToggleButton(on, onToggle) { Icon(icon, label) }
}

/** Builds free-form blocks from the structured content, the same way the iPhone app does. */
object FreeformLayout {
    fun blocks(doc: ResumeDocument, pageW: Double, pageH: Double, factor: Double): Pair<List<Block>, Boolean> {
        val margin = 40.0
        val width = pageW - margin * 2
        var y = margin
        var z = 0.0
        val out = mutableListOf<Block>()
        var fits = true

        fun add(text: String, size: Double, bold: Boolean = false, italic: Boolean = false, align: Int = 0,
                color: String = "#000000", x: Double? = null, w: Double? = null, advance: Boolean = true, gap: Double = 2.0) {
            var b = Block(kind = BlockKind.text, text = text, fontSize = Math.round(size * factor).toDouble(),
                isBold = bold, isItalic = italic, alignment = align, colorHex = color)
            val bw = w ?: width
            b = b.copy(frame = Frame(x ?: margin, y, bw, 0.0))
            b = b.copy(frame = b.frame.copy(h = FreeformText.height(b, bw.toFloat()).toDouble()))
            z += 1
            b = b.copy(z = z)
            if (y + b.frame.h > pageH - margin) fits = false
            out += b
            if (advance) y += b.frame.h + gap
        }

        if (doc.name.isNotEmpty()) add(doc.name, 24.0, bold = true)
        if (doc.headline.isNotEmpty()) add(doc.headline, 13.0, color = "#444444")
        if (doc.contactLine.isNotEmpty()) add(doc.contactParts.joinToString("  |  "), 10.0, color = "#555555")
        if (doc.links.isNotEmpty()) add(doc.links.joinToString("  |  ") { it.label }, 10.0, color = "#555555")
        y += 8

        for (block in doc.blocks) {
            add(block.title.uppercase(), 11.0, bold = true, gap = 4.0)
            for (node in block.nodes) {
                when (node) {
                    is ResumeDocument.Node.Paragraph -> add(node.text, 10.5, gap = 4.0)
                    is ResumeDocument.Node.Entry -> {
                        val datesWidth = if (node.dates == null) 0.0 else 130.0
                        val startY = y
                        add(node.title, 11.0, bold = true, w = width - datesWidth - 8, advance = false)
                        val titleHeight = out.last().frame.h
                        if (node.dates != null) {
                            y = startY
                            add(node.dates, 10.0, align = 2, color = "#555555", x = margin + width - datesWidth, w = datesWidth, advance = false)
                        }
                        y = startY + titleHeight + 1
                        node.subtitle?.let { add(it, 10.5, italic = true, color = "#333333") }
                    }
                    is ResumeDocument.Node.Bullet -> add("•  " + node.text, 10.5, x = margin + 8, w = width - 8, gap = 2.0)
                }
            }
            y += 8
        }
        return out to fits
    }
}

