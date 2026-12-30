@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)

package com.resumebuilder.app.ui.components

import androidx.compose.foundation.background
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.automirrored.filled.ViewList
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Crop
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.StarBorder
import androidx.compose.material.icons.filled.Feedback
import androidx.compose.material.icons.filled.WavingHand
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.AccountCircle
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.IosShare
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.graphics.vector.ImageVector
import com.resumebuilder.app.ui.theme.Brand

@Composable
fun CardSection(title: String, icon: ImageVector? = null, modifier: Modifier = Modifier, outside: Boolean = false, content: @Composable ColumnScope.() -> Unit) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (outside) {
            Text(title, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(start = 16.dp))
        }
        Card(
            Modifier.fillMaxWidth(),
            shape = MaterialTheme.shapes.medium,
            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
            elevation = CardDefaults.cardElevation(0.dp)
        ) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                if (!outside) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        if (icon != null) Icon(icon, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(22.dp))
                        Text(title, style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold))
                    }
                }
                content()
            }
        }
    }
}

/** Gives a button the iPhone's quick press-down feel. */
@Composable
fun pressScaleSource(): Pair<androidx.compose.foundation.interaction.MutableInteractionSource, Modifier> {
    val source = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val scale by androidx.compose.animation.core.animateFloatAsState(
        if (pressed) 0.96f else 1f,
        androidx.compose.animation.core.spring(dampingRatio = 0.6f, stiffness = 600f), label = "press")
    return source to Modifier.graphicsLayer { scaleX = scale; scaleY = scale }
}

/** The iPhone app's field: a small caption above a soft filled box, no outline. */
@Composable
fun Field(
    value: String, onChange: (String) -> Unit, label: String, modifier: Modifier = Modifier.fillMaxWidth(),
    error: String? = null, singleLine: Boolean = true, minLines: Int = 1,
    keyboardType: KeyboardType = KeyboardType.Text,
    capitalization: KeyboardCapitalization = if (keyboardType == KeyboardType.Text) KeyboardCapitalization.Sentences else KeyboardCapitalization.None,
    placeholder: String? = null, trailing: @Composable (() -> Unit)? = null
) {
    val fill = if (androidx.compose.foundation.isSystemInDarkTheme() || MaterialTheme.colorScheme.background == androidx.compose.ui.graphics.Color.Black)
        androidx.compose.ui.graphics.Color(0x3D767680) else androidx.compose.ui.graphics.Color(0x1F767680)
    Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(label, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Medium), color = MaterialTheme.colorScheme.onSurfaceVariant)
        androidx.compose.material3.TextField(
            value = value, onValueChange = onChange, modifier = Modifier.fillMaxWidth(),
            placeholder = { Text(placeholder ?: label) },
            singleLine = singleLine, minLines = if (singleLine) 1 else minLines,
            isError = error != null,
            trailingIcon = trailing,
            keyboardOptions = KeyboardOptions(keyboardType = keyboardType, capitalization = capitalization),
            shape = MaterialTheme.shapes.small,
            colors = androidx.compose.material3.TextFieldDefaults.colors(
                focusedContainerColor = fill, unfocusedContainerColor = fill, errorContainerColor = fill, disabledContainerColor = fill,
                focusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent,
                unfocusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent,
                disabledIndicatorColor = androidx.compose.ui.graphics.Color.Transparent,
                errorIndicatorColor = androidx.compose.ui.graphics.Color.Transparent
            )
        )
        if (error != null) Text(error, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.error)
    }
}

@Composable
fun SliderRow(title: String, valueText: String, value: Double, range: ClosedFloatingPointRange<Double>, step: Double, onChange: (Double) -> Unit) {
    Column {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(title, style = MaterialTheme.typography.bodyMedium)
            Text(valueText, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        val steps = (((range.endInclusive - range.start) / step).toInt() - 1).coerceAtLeast(0)
        Slider(
            value = value.toFloat(),
            onValueChange = { v ->
                val snapped = Math.round((v - range.start.toFloat()) / step.toFloat()) * step + range.start
                onChange(snapped.coerceIn(range.start, range.endInclusive))
            },
            valueRange = range.start.toFloat()..range.endInclusive.toFloat(), steps = 0,
            thumb = {
                Box(Modifier.size(28.dp).shadow(4.dp, androidx.compose.foundation.shape.CircleShape)
                    .background(androidx.compose.ui.graphics.Color.White, androidx.compose.foundation.shape.CircleShape))
            },
            track = { state -> androidx.compose.material3.SliderDefaults.Track(state, thumbTrackGapSize = 0.dp) },
            colors = androidx.compose.material3.SliderDefaults.colors(inactiveTrackColor = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.14f))
        )
    }
}

@Composable
fun PrimaryButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, icon: ImageVector? = null) {
    val (src, press) = pressScaleSource()
    Button(onClick, modifier.fillMaxWidth().then(press).heightIn(min = 50.dp), enabled = enabled, interactionSource = src, shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
        colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.primary, contentColor = MaterialTheme.colorScheme.onPrimary,
            disabledContainerColor = MaterialTheme.colorScheme.primary.copy(alpha = 0.35f), disabledContentColor = MaterialTheme.colorScheme.onPrimary.copy(alpha = 0.8f)),
        elevation = null) {
        if (icon != null) { Icon(icon, null, Modifier.size(18.dp)); androidx.compose.foundation.layout.Spacer(Modifier.size(8.dp)) }
        Text(text, style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold))
    }
}

/** Accent text on a pale accent fill, like the iPhone app's soft button. */
@Composable
fun SoftButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, icon: ImageVector? = null) {
    val accent = MaterialTheme.colorScheme.primary
    val (src, press) = pressScaleSource()
    Button(onClick, modifier.then(press).heightIn(min = 42.dp), enabled = enabled, interactionSource = src, shape = androidx.compose.foundation.shape.RoundedCornerShape(12.dp),
        colors = ButtonDefaults.buttonColors(containerColor = accent.copy(alpha = 0.12f), contentColor = accent,
            disabledContainerColor = accent.copy(alpha = 0.06f), disabledContentColor = accent.copy(alpha = 0.4f)),
        elevation = null, contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 14.dp, vertical = 10.dp)) {
        if (icon != null) { Icon(icon, null, Modifier.size(18.dp)); androidx.compose.foundation.layout.Spacer(Modifier.size(6.dp)) }
        Text(text, style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold))
    }
}

@Composable
fun EmptyState(icon: ImageVector, title: String, message: String, modifier: Modifier = Modifier, action: (@Composable () -> Unit)? = null) {
    Box(modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Icon(icon, null, Modifier.size(48.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(title, style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center)
            Text(message, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
            action?.invoke()
        }
    }
}

private fun menuIcon(label: String): ImageVector? {
    val l = label.lowercase()
    return when {
        "back up" in l -> Icons.Default.IosShare
        "restore" in l -> Icons.Default.Download
        "account" in l -> Icons.Default.AccountCircle
        "ai settings" in l || "assistant" in l -> Icons.Default.AutoAwesome
        "settings" in l || "storage" in l -> Icons.Default.Settings
        "tour" in l -> Icons.Default.WavingHand
        "feedback" in l -> Icons.Default.Feedback
        "rate" in l -> Icons.Default.StarBorder
        "rename" in l -> Icons.Default.Edit
        "ats" in l -> Icons.Default.Verified
        "free-form" in l -> Icons.Default.Crop
        "structured" in l -> Icons.AutoMirrored.Filled.ViewList
        "import" in l -> Icons.Default.Download
        "clear" in l || "delete" in l -> Icons.Default.Delete
        else -> null
    }
}

/** A "more" button with a dropdown. Items are (label, action) pairs; a null label is a divider. */
@Composable
fun OverflowMenu(items: List<Pair<String, () -> Unit>?>, contentDescription: String = "More") {
    var open by remember { mutableStateOf(false) }
    Box {
        IconButton({ open = true }) { Icon(Icons.Default.MoreVert, contentDescription) }
        DropdownMenu(open, { open = false }, shape = androidx.compose.foundation.shape.RoundedCornerShape(22.dp),
            containerColor = MaterialTheme.colorScheme.surface, tonalElevation = 0.dp, shadowElevation = 12.dp,
            offset = androidx.compose.ui.unit.DpOffset(0.dp, 4.dp)) {
            items.forEach { entry ->
                if (entry == null) androidx.compose.material3.HorizontalDivider(Modifier.padding(vertical = 4.dp, horizontal = 12.dp), thickness = 0.5.dp)
                else DropdownMenuItem(
                    text = { Text(entry.first, style = MaterialTheme.typography.bodyLarge) },
                    leadingIcon = menuIcon(entry.first)?.let { ic -> { Icon(ic, null, tint = MaterialTheme.colorScheme.primary) } },
                    onClick = { open = false; entry.second() })
            }
        }
    }
}

/** A round surface button, like the iPhone's back button. */
@Composable
fun CircleButton(onClick: () -> Unit, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    androidx.compose.material3.Surface(onClick = onClick, modifier = modifier.size(44.dp), shape = androidx.compose.foundation.shape.CircleShape,
        color = MaterialTheme.colorScheme.surface, shadowElevation = 2.dp) {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { content() }
    }
}

/** Top-right actions in a floating capsule, tinted with the accent like the iPhone's toolbar. */
@Composable
private fun ActionCapsule(actions: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit) {
    androidx.compose.material3.Surface(shape = androidx.compose.foundation.shape.RoundedCornerShape(24.dp),
        color = MaterialTheme.colorScheme.surface, shadowElevation = 2.dp) {
        androidx.compose.runtime.CompositionLocalProvider(androidx.compose.material3.LocalContentColor provides MaterialTheme.colorScheme.primary) {
            Row(verticalAlignment = Alignment.CenterVertically, content = actions)
        }
    }
}

/** Top bar. [large] gives the big bold title used on the four main tabs, like the iPhone app. */
@Composable
fun ScreenBar(title: String, onBack: (() -> Unit)? = null, large: Boolean = false, actions: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit = {}) {
    if (large) {
        Column(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.background).statusBarsPadding()) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) {
                ActionCapsule(actions)
            }
            Text(title, Modifier.padding(start = 20.dp, bottom = 8.dp), style = MaterialTheme.typography.headlineLarge.copy(fontWeight = FontWeight.Bold))
        }
        return
    }
    Row(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.background).statusBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        if (onBack != null) CircleButton(onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back") }
        Text(title, Modifier.weight(1f), maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
            style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.SemiBold))
        ActionCapsule(actions)
    }
}

data class TabSpec(val label: String, val icon: ImageVector)

/** The floating rounded tab bar from the iPhone app. */
@Composable
fun FloatingTabBar(tabs: List<TabSpec>, selected: Int, onSelect: (Int) -> Unit) {
    val haptic = androidx.compose.ui.platform.LocalHapticFeedback.current
    androidx.compose.material3.Surface(
        Modifier.navigationBarsPadding().padding(horizontal = 14.dp, vertical = 8.dp).fillMaxWidth(),
        shape = androidx.compose.foundation.shape.RoundedCornerShape(32.dp), color = MaterialTheme.colorScheme.surface, shadowElevation = 8.dp
    ) {
        Row(Modifier.padding(6.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
            tabs.forEachIndexed { i, t ->
                val sel = i == selected
                val tint = if (sel) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface
                Column(
                    Modifier.weight(1f).clip(androidx.compose.foundation.shape.RoundedCornerShape(26.dp))
                        .background(if (sel) MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f) else androidx.compose.ui.graphics.Color.Transparent)
                        .clickable { if (!sel) haptic.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.TextHandleMove); onSelect(i) }.padding(vertical = 8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Icon(t.icon, null, tint = tint, modifier = Modifier.size(26.dp))
                    Text(t.label, color = tint, maxLines = 1, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Medium))
                }
            }
        }
    }
}

/** Content, Design and Preview: a floating bar where the chosen tab is a filled accent pill. */
@Composable
fun PillTabs(tabs: List<TabSpec>, selected: Int, onSelect: (Int) -> Unit) {
    androidx.compose.material3.Surface(
        Modifier.navigationBarsPadding().padding(horizontal = 14.dp, vertical = 8.dp).fillMaxWidth(),
        shape = androidx.compose.foundation.shape.RoundedCornerShape(30.dp), color = MaterialTheme.colorScheme.surface, shadowElevation = 6.dp
    ) {
        Row(Modifier.padding(5.dp)) {
            tabs.forEachIndexed { i, t ->
                val sel = i == selected
                val tint = if (sel) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface
                Row(
                    Modifier.weight(1f).clip(androidx.compose.foundation.shape.RoundedCornerShape(26.dp))
                        .background(if (sel) MaterialTheme.colorScheme.primary else androidx.compose.ui.graphics.Color.Transparent)
                        .clickable { onSelect(i) }.padding(vertical = 12.dp),
                    horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(t.icon, null, tint = tint, modifier = Modifier.size(20.dp))
                    androidx.compose.foundation.layout.Spacer(Modifier.size(6.dp))
                    Text(t.label, color = tint, maxLines = 1, style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold))
                }
            }
        }
    }
}

/** Search box: a soft filled capsule with a magnifier, shown under the title. */
@Composable
fun SearchField(value: String, onChange: (String) -> Unit, placeholder: String, modifier: Modifier = Modifier) {
    val fill = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f)
    androidx.compose.material3.TextField(
        value = value, onValueChange = onChange, modifier = modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
        singleLine = true, placeholder = { Text(placeholder) },
        leadingIcon = { Icon(Icons.Default.Search, null) },
        shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
        colors = androidx.compose.material3.TextFieldDefaults.colors(
            focusedContainerColor = fill, unfocusedContainerColor = fill,
            focusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent, unfocusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent)
    )
}

/** One card holding several rows with thin dividers, like an iOS grouped list. */
@Composable
fun <T> GroupedCard(items: List<T>, row: @Composable (T) -> Unit) {
    androidx.compose.material3.Surface(shape = MaterialTheme.shapes.medium, color = MaterialTheme.colorScheme.surface, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.animateContentSize()) {
            items.forEachIndexed { i, item ->
                if (i > 0) androidx.compose.material3.HorizontalDivider(Modifier.padding(start = 16.dp), thickness = 0.5.dp,
                    color = MaterialTheme.colorScheme.outline.copy(alpha = 0.4f))
                row(item)
            }
        }
    }
}

/** A row with a title, a grey subtitle and a chevron. Press and hold runs [onLongClick]. */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
fun GroupedRow(title: String, subtitle: String?, onClick: () -> Unit, onLongClick: (() -> Unit)? = null, trailing: (@Composable () -> Unit)? = null) {
    Row(Modifier.fillMaxWidth().androidx_combined(onClick, onLongClick).padding(16.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold), maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            if (!subtitle.isNullOrBlank()) Text(subtitle, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 2,
                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
        }
        trailing?.invoke()
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
private fun Modifier.androidx_combined(onClick: () -> Unit, onLongClick: (() -> Unit)?): Modifier =
    this.combinedClickable(onClick = onClick, onLongClick = onLongClick)

@Suppress("unused") private val keepBrand = Brand.Spacing

/** A dialog that really fills the screen, behind the status and navigation bars, like a full-screen cover on iPhone. */
@Composable
fun FullScreenDialog(onDismiss: () -> Unit, content: @Composable () -> Unit) {
    androidx.compose.ui.window.Dialog(
        onDismissRequest = onDismiss,
        properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        val window = (androidx.compose.ui.platform.LocalView.current.parent as? androidx.compose.ui.window.DialogWindowProvider)?.window
        androidx.compose.runtime.SideEffect {
            window?.let { w ->
                w.setLayout(android.view.ViewGroup.LayoutParams.MATCH_PARENT, android.view.ViewGroup.LayoutParams.MATCH_PARENT)
                w.setBackgroundDrawable(android.graphics.drawable.ColorDrawable(android.graphics.Color.TRANSPARENT))
                androidx.core.view.WindowCompat.setDecorFitsSystemWindows(w, false)
                w.statusBarColor = android.graphics.Color.TRANSPARENT
                w.navigationBarColor = android.graphics.Color.TRANSPARENT
            }
        }
        content()
    }
}
