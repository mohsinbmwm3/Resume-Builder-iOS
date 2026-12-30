package com.resumebuilder.app.sync

import kotlinx.serialization.Serializable
import java.security.MessageDigest
import kotlin.math.max

/**
 * The decisions behind sync, kept free of storage and networking so they can be unit tested. This is the
 * same logic as the iPhone app, so both platforms agree.
 *
 * Every document has a timestamp in milliseconds and the newest write wins. The device keeps a "ledger" of
 * what it last sent or received (a hash of the content and the timestamp), which tells it what changed
 * here since, and what was deleted.
 */
@Serializable
data class LedgerEntry(val hash: String, val stamp: Long)

/** A document as it exists on this device right now. */
class LocalDoc(
    val collection: String,
    /** Lower-case UUID. */
    val id: String,
    /** The document's own updatedAt, in milliseconds. */
    val stamp: Long,
    val hash: String,
    val data: String,
    /** True for an empty stand-in, such as a blank career profile. Only uploaded if the server already has it. */
    val placeholder: Boolean
) {
    val key get() = SyncLogic.key(collection, id)

    /** A placeholder that was never synced counts as oldest, so it can never overwrite real data from another device. */
    fun comparisonStamp(entry: LedgerEntry?) = if (placeholder && entry == null) 0L else stamp
}

class OutgoingChange(val collection: String, val id: String, val stamp: Long, val deleted: Boolean, val data: String?)
class IncomingChange(val collection: String, val id: String, val stamp: Long, val deleted: Boolean, val data: String?) {
    val key get() = SyncLogic.key(collection, id)
}

enum class IncomingAction {
    Apply, Delete, Ignore,
    /** The server says deleted, but this device has edits it hasn't sent. The edits win and are sent next. */
    KeepLocal
}

object SyncLogic {
    fun key(collection: String, id: String) = "$collection/${id.lowercase()}"

    fun hash(text: String): String =
        MessageDigest.getInstance("SHA-256").digest(text.toByteArray()).joinToString("") { "%02x".format(it) }

    /** What to send: changed documents, and tombstones for documents that were deleted here. */
    fun plan(local: List<LocalDoc>, ledger: Map<String, LedgerEntry>, now: Long): List<OutgoingChange> {
        val out = mutableListOf<OutgoingChange>()
        val present = HashSet<String>()
        for (doc in local) {
            present += doc.key
            val entry = ledger[doc.key]
            if (doc.placeholder && entry == null) continue
            if (entry?.hash == doc.hash) continue
            var stamp = doc.stamp
            if (entry != null) {
                // Changed since the last sync. If the edit didn't move the document's own timestamp, treat "now" as the edit time.
                stamp = if (doc.stamp > entry.stamp) doc.stamp else max(now, entry.stamp + 1)
            }
            out += OutgoingChange(doc.collection, doc.id, stamp, false, doc.data)
        }
        for ((key, entry) in ledger) {
            if (key in present) continue
            val parts = key.split("/", limit = 2)
            if (parts.size != 2) continue
            out += OutgoingChange(parts[0], parts[1], max(now, entry.stamp + 1), true, null)
        }
        return out.sortedBy { it.collection + it.id }
    }

    /** What to do with a change from the server, given what this device has. */
    fun action(remote: IncomingChange, local: Pair<Long, String>?, entry: LedgerEntry?): IncomingAction {
        if (remote.deleted) {
            if (local == null) return IncomingAction.Ignore
            // A deletion is stamped when it reached the server, not when the person pressed delete, so it can't be
            // compared fairly with an edit. Losing typed text is worse than a document coming back, so unsent edits win.
            val hasUnsentEdits = entry?.let { it.hash != local.second } ?: true
            return if (hasUnsentEdits) IncomingAction.KeepLocal else IncomingAction.Delete
        }
        if (local == null) {
            // We deleted it here and haven't told the server yet. Our deletion goes out next.
            return if (entry == null) IncomingAction.Apply else IncomingAction.Ignore
        }
        // Our own change coming back.
        if (entry != null && entry.stamp >= remote.stamp && entry.hash == local.second) return IncomingAction.Ignore
        return if (remote.stamp > local.first) IncomingAction.Apply else IncomingAction.Ignore
    }
}
