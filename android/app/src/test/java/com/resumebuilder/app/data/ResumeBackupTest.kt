package com.resumebuilder.app.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import kotlin.test.Test

class ResumeBackupTest {
    @Test fun roundTripGivesNewIds() {
        val a = Resume(title = "One"); val b = Resume(title = "Two")
        val back = ResumeBackup.decode(ResumeBackup.encode(listOf(a, b)))
        assertEquals(listOf("One", "Two"), back.map { it.title })
        assertNotEquals(a.id, back[0].id)
    }

    @Test fun rejectsGarbage() {
        try { ResumeBackup.decode("hello"); fail() } catch (e: BackupException) { assertTrue(e.message!!.isNotEmpty()) }
    }

    @Test fun rejectsNewerFormat() {
        val text = ResumeBackup.encode(listOf(Resume())).replace("\"schemaVersion\": 1", "\"schemaVersion\": 99")
        try { ResumeBackup.decode(text); fail() } catch (e: BackupException) { assertTrue(e.message!!.contains("newer")) }
    }

    @Test fun rejectsEmptyBackup() {
        try { ResumeBackup.decode("{\"schemaVersion\":1,\"resumes\":[]}"); fail() } catch (e: BackupException) { }
    }
}
