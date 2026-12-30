package com.resumebuilder.app.ui.resumes

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.render.ResumeDateFormatter
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset

/** A button that shows a month and year and lets you change them. */
@Composable
fun MonthYearButton(label: String, value: Instant?, onChange: (Instant) -> Unit, modifier: Modifier = Modifier) {
    var open by remember { mutableStateOf(false) }
    OutlinedButton({ open = true }, modifier) {
        Text("$label: ${value?.let { ResumeDateFormatter.month(it) } ?: "Choose"}")
    }
    if (open) {
        val base = (value ?: Instant.now()).atZone(ZoneId.systemDefault()).toLocalDate()
        MonthYearDialog(base.monthValue, base.year, { open = false }) { m, y ->
            open = false
            onChange(LocalDate.of(y, m, 1).atStartOfDay(ZoneId.systemDefault()).toInstant())
        }
    }
}

private val months = listOf("January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December")

@Composable
private fun MonthYearDialog(month: Int, year: Int, onDismiss: () -> Unit, onPick: (Int, Int) -> Unit) {
    var m by remember { mutableIntStateOf(month) }
    var y by remember { mutableIntStateOf(year) }
    var monthMenu by remember { mutableStateOf(false) }
    var yearMenu by remember { mutableStateOf(false) }
    val thisYear = LocalDate.now(ZoneOffset.UTC).year
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Choose month and year") },
        text = {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                androidx.compose.foundation.layout.Box {
                    OutlinedButton({ monthMenu = true }) { Text(months[m - 1]) }
                    DropdownMenu(monthMenu, { monthMenu = false }) {
                        months.forEachIndexed { i, name -> DropdownMenuItem({ Text(name) }, { m = i + 1; monthMenu = false }) }
                    }
                }
                androidx.compose.foundation.layout.Box {
                    OutlinedButton({ yearMenu = true }) { Text(y.toString()) }
                    DropdownMenu(yearMenu, { yearMenu = false }, modifier = Modifier.heightIn(max = 320.dp)) {
                        for (yr in (thisYear + 6) downTo 1960) DropdownMenuItem({ Text(yr.toString()) }, { y = yr; yearMenu = false })
                    }
                }
            }
        },
        confirmButton = { TextButton({ onPick(m, y) }) { Text("Done") } },
        dismissButton = { TextButton(onDismiss) { Text("Cancel") } }
    )
}
