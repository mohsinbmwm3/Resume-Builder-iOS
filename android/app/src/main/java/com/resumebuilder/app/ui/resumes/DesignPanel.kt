@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)

package com.resumebuilder.app.ui.resumes

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.Palette
import androidx.compose.material.icons.filled.RestartAlt
import androidx.compose.material.icons.filled.TextFormat
import androidx.compose.material.icons.filled.Dashboard
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.data.Theme
import com.resumebuilder.app.render.Colors
import com.resumebuilder.app.render.PageFormat
import com.resumebuilder.app.render.ResumeDocument
import com.resumebuilder.app.render.ResumeStyle
import com.resumebuilder.app.render.ResumeTemplate
import com.resumebuilder.app.starters.SampleResume
import com.resumebuilder.app.ui.components.CardSection
import com.resumebuilder.app.ui.components.PageThumbnail
import com.resumebuilder.app.ui.components.SliderRow
import com.resumebuilder.app.ui.components.SoftButton

private val swatches = listOf("#4F46E5", "#0A84FF", "#0EA5A4", "#16A34A", "#F59E0B", "#EF4444", "#DB2777", "#374151")
private val sampleDocument by lazy { ResumeDocument(SampleResume.make()) }

/** Template gallery, color, typography and paper controls. Color controls only show for templates that support color. */
@Composable
fun DesignPanel(resume: Resume, onChange: ((Resume) -> Resume) -> Unit) {
    val theme = resume.theme
    val template = ResumeTemplate.from(theme.template)
    fun set(f: (Theme) -> Theme) = onChange { it.copy(theme = f(it.theme)) }
    // A blank resume would make every tile look empty, so preview with sample content.
    val own = remember(resume.sections, resume.person, resume.photo) { ResumeDocument(resume) }
    val doc = if (own.blocks.isEmpty()) sampleDocument else own

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        CardSection("Template", Icons.Default.Dashboard) {
            TemplateRow("Color", ResumeTemplate.colorTemplates, doc, ResumeStyle.from(theme), template) { t -> set { it.copy(template = t.raw) } }
            TemplateRow("Black and white", ResumeTemplate.simpleTemplates, doc, ResumeStyle.from(theme), template) { t -> set { it.copy(template = t.raw) } }
        }

        if (template.supportsColor) {
            CardSection("Accent color", Icons.Default.Palette) {
                Row(Modifier.horizontalScroll(rememberScrollState()).padding(4.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    swatches.forEach { hex ->
                        val selected = theme.accentHex.equals(hex, ignoreCase = true)
                        Box(Modifier.size(34.dp).clip(CircleShape).background(Color(Colors.parse(hex)))
                            .border(if (selected) BorderStroke(2.dp, MaterialTheme.colorScheme.onSurface) else BorderStroke(0.dp, Color.Transparent), CircleShape)
                            .clickable { set { it.copy(accentHex = hex) } })
                    }
                }
                CustomColor(theme.accentHex) { hex -> set { it.copy(accentHex = hex) } }
                if (template.usesFill) {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                        Column(Modifier.weight(1f)) {
                            Text("Gradient background")
                            Text("Fades your color into a darker shade behind the header or sidebar.",
                                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        Switch(theme.useGradient, { v -> set { it.copy(useGradient = v) } })
                    }
                }
            }
        } else {
            CardSection("Color", Icons.Default.Palette) {
                Text("${template.displayName} is black and white, so it prints cleanly and works with every applicant tracking system. Choose a template from the Color group to pick an accent color.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }

        CardSection("Typography and spacing", Icons.Default.TextFormat) {
            SliderRow("Text size", "%.1f pt".format(theme.bodySize), theme.bodySize, 9.0..13.0, 0.5) { v -> set { it.copy(bodySize = v) } }
            SliderRow("Margins", "${theme.marginPt.toInt()} pt", theme.marginPt, 24.0..72.0, 4.0) { v -> set { it.copy(marginPt = v) } }
            SliderRow("Spacing", "%.1f×".format(theme.spacingScale), theme.spacingScale, 0.6..1.6, 0.1) { v -> set { it.copy(spacingScale = v) } }
        }

        CardSection("Paper size", Icons.Default.Description) {
            androidx.compose.material3.SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
                PageFormat.entries.forEachIndexed { i, f ->
                    SegmentedButton(theme.pageFormat == f.raw, { set { it.copy(pageFormat = f.raw) } },
                        androidx.compose.material3.SegmentedButtonDefaults.itemShape(i, PageFormat.entries.size)) { Text(f.displayName) }
                }
            }
        }

        SoftButton("Reset design", {
            set { Theme() }
        }, Modifier.fillMaxWidth(), icon = Icons.Default.RestartAlt)
    }
}

@Composable
private fun CustomColor(current: String, onPick: (String) -> Unit) {
    var text by androidx.compose.runtime.remember(current) { androidx.compose.runtime.mutableStateOf(current) }
    com.resumebuilder.app.ui.components.Field(text, { v ->
        text = v
        val t = v.trim()
        if (Regex("^#[0-9A-Fa-f]{6}$").matches(t)) onPick(t.uppercase())
    }, "Custom color (hex, like #0E7490)", capitalization = androidx.compose.ui.text.input.KeyboardCapitalization.Characters)
}

@Composable
internal fun TemplateRow(title: String, templates: List<ResumeTemplate>, doc: ResumeDocument, base: ResumeStyle,
                        selected: ResumeTemplate, onSelect: (ResumeTemplate) -> Unit) {
    Text(title, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        templates.chunked(3).forEach { rowItems ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                rowItems.forEach { t ->
                    val isSel = t == selected
                    Column(Modifier.weight(1f).clickable { onSelect(t) }, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Box(Modifier.clip(RoundedCornerShape(8.dp))
                            .border(BorderStroke(if (isSel) 2.dp else 0.5.dp, if (isSel) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline), RoundedCornerShape(8.dp))) {
                            PageThumbnail(doc, base.copy(template = t), Modifier.fillMaxWidth())
                        }
                        Text(t.displayName, style = MaterialTheme.typography.labelMedium, textAlign = TextAlign.Center,
                            color = if (isSel) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                repeat(3 - rowItems.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}
