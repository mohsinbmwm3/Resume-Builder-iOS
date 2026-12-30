package com.resumebuilder.app.ui.components

import androidx.compose.foundation.layout.Column
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

private fun fmt(i: Instant, withTime: Boolean): String =
    DateTimeFormatter.ofLocalizedDateTime(if (withTime) FormatStyle.MEDIUM else FormatStyle.MEDIUM, if (withTime) FormatStyle.SHORT else FormatStyle.MEDIUM)
        .let { f -> if (withTime) f.format(i.atZone(ZoneId.systemDefault())) else DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).format(i.atZone(ZoneId.systemDefault())) }

fun formatDate(i: Instant) = fmt(i, false)
fun formatDateTime(i: Instant) = fmt(i, true)

/** A button showing a date (and optionally a time) that opens pickers. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DateTimeButton(label: String, value: Instant?, withTime: Boolean, onChange: (Instant) -> Unit, modifier: Modifier = Modifier) {
    var step by remember { mutableStateOf(0) }       // 0 closed, 1 date, 2 time
    var pickedDate by remember { mutableStateOf<java.time.LocalDate?>(null) }
    OutlinedButton({ step = 1 }, modifier) {
        Text("$label: ${value?.let { if (withTime) formatDateTime(it) else formatDate(it) } ?: "Choose"}")
    }
    if (step == 1) {
        val initial = (value ?: Instant.now()).atZone(ZoneOffset.UTC).toLocalDate().atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
        val state = rememberDatePickerState(initialSelectedDateMillis = initial)
        DatePickerDialog(
            onDismissRequest = { step = 0 },
            confirmButton = {
                TextButton({
                    val ms = state.selectedDateMillis
                    if (ms == null) { step = 0; return@TextButton }
                    val d = Instant.ofEpochMilli(ms).atZone(ZoneOffset.UTC).toLocalDate()
                    if (withTime) { pickedDate = d; step = 2 }
                    else { step = 0; onChange(d.atStartOfDay(ZoneId.systemDefault()).toInstant()) }
                }) { Text(if (withTime) "Next" else "Done") }
            },
            dismissButton = { TextButton({ step = 0 }) { Text("Cancel") } }
        ) { DatePicker(state) }
    }
    if (step == 2) {
        val local = (value ?: Instant.now()).atZone(ZoneId.systemDefault())
        val tp = rememberTimePickerState(local.hour, local.minute, false)
        AlertDialog(
            onDismissRequest = { step = 0 },
            title = { Text("Choose a time") },
            text = { Column { TimePicker(tp) } },
            confirmButton = {
                TextButton({
                    val d = pickedDate ?: java.time.LocalDate.now()
                    step = 0
                    onChange(LocalDateTime.of(d, java.time.LocalTime.of(tp.hour, tp.minute)).atZone(ZoneId.systemDefault()).toInstant())
                }) { Text("Done") }
            },
            dismissButton = { TextButton({ step = 0 }) { Text("Cancel") } }
        )
    }
}
