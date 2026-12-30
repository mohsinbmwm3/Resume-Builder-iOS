package com.resumebuilder.app.sync

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import kotlin.test.Test

class SyncLogicTest {
    private fun doc(id: String, stamp: Long, data: String, placeholder: Boolean = false) =
        LocalDoc("resume", id, stamp, SyncLogic.hash(data), data, placeholder)

    private fun entryFor(d: LocalDoc) = LedgerEntry(d.hash, d.stamp)

    @Test fun newDocumentIsSentWithItsOwnStamp() {
        val plan = SyncLogic.plan(listOf(doc("a", 100, "x")), emptyMap(), now = 500)
        assertEquals(1, plan.size)
        assertEquals(100L, plan[0].stamp)
        assertEquals(false, plan[0].deleted)
    }

    @Test fun unchangedDocumentIsNotSent() {
        val d = doc("a", 100, "x")
        assertTrue(SyncLogic.plan(listOf(d), mapOf(d.key to entryFor(d)), 500).isEmpty())
    }

    @Test fun editWithoutNewerStampUsesNow() {
        val old = doc("a", 100, "x")
        val edited = doc("a", 100, "y")
        val plan = SyncLogic.plan(listOf(edited), mapOf(old.key to entryFor(old)), now = 900)
        assertEquals(900L, plan.single().stamp)
    }

    @Test fun deletedDocumentSendsTombstone() {
        val old = doc("a", 100, "x")
        val plan = SyncLogic.plan(emptyList(), mapOf(old.key to entryFor(old)), now = 900)
        assertTrue(plan.single().deleted)
        assertEquals("a", plan.single().id)
        assertEquals(900L, plan.single().stamp)
    }

    @Test fun placeholderIsNeverSentUnlessSyncedBefore() {
        val p = doc("a", 100, "x", placeholder = true)
        assertTrue(SyncLogic.plan(listOf(p), emptyMap(), 500).isEmpty())
        assertEquals(0L, p.comparisonStamp(null))
        assertEquals(100L, p.comparisonStamp(LedgerEntry("h", 1)))
    }

    private fun incoming(stamp: Long, deleted: Boolean = false) = IncomingChange("resume", "a", stamp, deleted, if (deleted) null else "{}")

    @Test fun newerRemoteIsApplied() {
        assertEquals(IncomingAction.Apply, SyncLogic.action(incoming(200), 100L to "h1", LedgerEntry("h1", 100)))
    }

    @Test fun olderRemoteIsIgnored() {
        assertEquals(IncomingAction.Ignore, SyncLogic.action(incoming(50), 100L to "h2", LedgerEntry("h1", 40)))
    }

    @Test fun ownChangeComingBackIsIgnored() {
        assertEquals(IncomingAction.Ignore, SyncLogic.action(incoming(100), 100L to "h1", LedgerEntry("h1", 100)))
    }

    @Test fun remoteDeleteRemovesUntouchedDocument() {
        assertEquals(IncomingAction.Delete, SyncLogic.action(incoming(300, true), 100L to "h1", LedgerEntry("h1", 100)))
    }

    @Test fun remoteDeleteDoesNotBeatUnsentEdits() {
        assertEquals(IncomingAction.KeepLocal, SyncLogic.action(incoming(300, true), 100L to "h2", LedgerEntry("h1", 100)))
        assertEquals(IncomingAction.KeepLocal, SyncLogic.action(incoming(300, true), 100L to "h2", null))
    }

    @Test fun remoteDeleteOfMissingDocumentIsIgnored() {
        assertEquals(IncomingAction.Ignore, SyncLogic.action(incoming(300, true), null, null))
    }

    @Test fun localDeleteIsNotUndoneByStaleRemote() {
        assertEquals(IncomingAction.Ignore, SyncLogic.action(incoming(200), null, LedgerEntry("h1", 100)))
        assertEquals(IncomingAction.Apply, SyncLogic.action(incoming(200), null, null))
    }

    @Test fun hashIsStableSha256() {
        assertEquals("2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824", SyncLogic.hash("hello"))
        assertEquals("resume/abc", SyncLogic.key("resume", "ABC"))
    }
}
