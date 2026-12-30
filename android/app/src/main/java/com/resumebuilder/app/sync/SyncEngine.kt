package com.resumebuilder.app.sync

import com.resumebuilder.app.account.AccountException
import com.resumebuilder.app.account.AccountStore
import com.resumebuilder.app.data.Achievement
import com.resumebuilder.app.data.CareerItem
import com.resumebuilder.app.data.CareerProfile
import com.resumebuilder.app.data.CareerSkill
import com.resumebuilder.app.data.Collection
import com.resumebuilder.app.data.CoverLetter
import com.resumebuilder.app.data.DocJson
import com.resumebuilder.app.data.DocRow
import com.resumebuilder.app.data.JobApplication
import com.resumebuilder.app.data.Prefs
import com.resumebuilder.app.data.Repository
import com.resumebuilder.app.data.Resume
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put
import java.time.Instant
import java.util.UUID
import kotlin.math.max

/** What is remembered between syncs, per account. */
class SyncState(private val prefs: Prefs) {
    private fun k(name: String, user: String) = "sync.$name.$user"
    private val ledgerSerializer = MapSerializer(String.serializer(), LedgerEntry.serializer())

    fun ledger(user: String): Map<String, LedgerEntry> =
        runCatching { Json.decodeFromString(ledgerSerializer, prefs.getString(k("ledger", user))) }.getOrDefault(emptyMap())
    fun saveLedger(l: Map<String, LedgerEntry>, user: String) = prefs.putString(k("ledger", user), Json.encodeToString(ledgerSerializer, l))
    fun cursor(user: String): Long = prefs.getString(k("cursor", user)).toLongOrNull() ?: 0L
    fun setCursor(v: Long, user: String) = prefs.putString(k("cursor", user), v.toString())
    fun lastSync(user: String): Long = prefs.getLong(k("last", user))
    fun setLastSync(v: Long, user: String) = prefs.putLong(k("last", user), v)
    fun forget(user: String) = listOf("ledger", "cursor", "last").forEach { prefs.remove(k(it, user)) }
}

/**
 * Keeps this device and the server in step. Pull what changed, apply it (newest write wins), then push what
 * changed here. It only runs when the person asks (Sync now, or pull to refresh).
 */
class SyncEngine(private val repo: Repository, private val account: AccountStore, prefs: Prefs) {
    sealed class Status {
        data object Idle : Status()
        data object Syncing : Status()
        data class Failed(val message: String) : Status()
    }

    private val state = SyncState(prefs)
    private val lock = Mutex()
    private val _status = MutableStateFlow<Status>(Status.Idle)
    val status: StateFlow<Status> = _status
    private val _lastSync = MutableStateFlow(0L)
    val lastSync: StateFlow<Long> = _lastSync
    private val _note = MutableStateFlow<String?>(null)
    val note: StateFlow<String?> = _note
    /** How many documents differ from the server. */
    private val _pending = MutableStateFlow(0)
    val pending: StateFlow<Int> = _pending

    private class Run(var ledger: MutableMap<String, LedgerEntry>) {
        val applied = HashMap<String, Long>()
        val removed = HashSet<String>()
        var skipped = 0
    }

    /** Reads what is saved about the signed-in account: last sync time and the number of waiting changes. */
    suspend fun refreshStatus() {
        val user = account.user.value
        if (user == null) { _lastSync.value = 0; _pending.value = 0; return }
        _lastSync.value = state.lastSync(user.id)
        _pending.value = SyncLogic.plan(localDocs(), state.ledger(user.id), System.currentTimeMillis()).size
    }

    fun forget(userId: String) {
        state.forget(userId); _lastSync.value = 0; _pending.value = 0; _status.value = Status.Idle
    }

    suspend fun syncNow() {
        val user = account.user.value ?: return
        if (!lock.tryLock()) return
        try {
            _status.value = Status.Syncing
            _note.value = null
            try {
                run(user.id)
                val now = System.currentTimeMillis()
                state.setLastSync(now, user.id)
                _lastSync.value = now
                _status.value = Status.Idle
            } catch (e: CancellationException) {
                _status.value = Status.Idle
                throw e
            } catch (e: AccountException) {
                _status.value = Status.Failed(e.message ?: "Sync failed.")
            } catch (e: Exception) {
                _status.value = Status.Failed("Sync failed. ${e.message.orEmpty()}")
            }
        } finally { lock.unlock() }
        refreshStatus()
    }

    // MARK: The run

    private suspend fun run(userId: String) {
        val r = Run(state.ledger(userId).toMutableMap())
        normalizeProfile(userId)

        // 1. Pull. Start a few seconds early in case two writes landed out of order.
        val saved = state.cursor(userId)
        var next = max(saved - 5_000_000, 0)
        var newest = saved
        while (true) {
            val page = pullPage(next)
            for (c in page.changes) handle(c, r)
            next = page.cursor
            newest = max(newest, page.cursor)
            if (!page.hasMore) break
        }
        finish(r)
        state.saveLedger(r.ledger, userId)
        state.setCursor(newest, userId)

        // 2. Push what changed here.
        val docs = localDocs()
        val byKey = docs.associateBy { it.key }
        val plan = SyncLogic.plan(docs, r.ledger, System.currentTimeMillis())
        for (batch in plan.chunked(50)) push(batch, byKey, r)
        finish(r)
        state.saveLedger(r.ledger, userId)
        state.setCursor(newest, userId)
        if (r.skipped > 0) _note.value = if (r.skipped == 1) "1 item couldn't be synced." else "${r.skipped} items couldn't be synced."
    }

    /** Records what the device now holds for documents that were just applied or removed. */
    private suspend fun finish(r: Run) {
        for ((key, stamp) in r.applied) {
            val (c, id) = split(key) ?: continue
            val doc = docOf(c, id) ?: continue
            r.ledger[key] = LedgerEntry(doc.hash, stamp)
        }
        r.removed.forEach { r.ledger.remove(it) }
        r.applied.clear(); r.removed.clear()
    }

    private fun split(key: String): Pair<Collection, String>? {
        val parts = key.split("/", limit = 2)
        if (parts.size != 2) return null
        return (Collection.from(parts[0]) ?: return null) to parts[1]
    }

    /** There is one career profile per account, and its id is the account id, so every device agrees on it. */
    private suspend fun normalizeProfile(userId: String) {
        val rows = repo.rows(Collection.CareerProfile)
        if (rows.isEmpty()) return
        val profiles = rows.mapNotNull { runCatching { DocJson.decode<CareerProfile>(it.json) }.getOrNull() }
        if (profiles.isEmpty()) return
        val uid = runCatching { UUID.fromString(userId) }.getOrNull() ?: return
        val keeper = profiles.firstOrNull { it.id == uid }
            ?: profiles.filter { !isBlank(it) }.maxByOrNull { it.updatedAt }
            ?: profiles.first()
        profiles.filter { it.id != keeper.id }.forEach { repo.deleteRow(Collection.CareerProfile, it.id.toString()) }
        if (keeper.id != uid) {
            repo.deleteRow(Collection.CareerProfile, keeper.id.toString())
            repo.save(keeper.copy(id = uid))
        }
    }

    private fun isBlank(p: CareerProfile): Boolean {
        val x = p.person
        return listOf(x.fullName, x.headline, x.email, x.phone, x.location, p.summary).all { it.isBlank() } && x.links.isEmpty()
    }

    // MARK: Local documents

    private suspend fun localDocs(): List<LocalDoc> =
        Collection.entries.flatMap { c -> repo.rows(c).mapNotNull { docOf(c, it) } }

    private suspend fun docOf(c: Collection, id: String): LocalDoc? = repo.row(c, id)?.let { docOf(c, it) }

    private fun docOf(c: Collection, row: DocRow): LocalDoc? = runCatching {
        var placeholder = false
        val text: String = when (c) {
            Collection.Resume -> {
                val resume = Repository.resumeOf(row) ?: return null
                var t = DocJson.canonical(DocJson.encode(resume))
                if (t.toByteArray().size > MAX_DOCUMENT_BYTES) t = DocJson.canonical(DocJson.encode(resume.copy(photo = null)))
                t
            }
            Collection.CareerProfile -> { placeholder = isBlank(DocJson.decode<CareerProfile>(row.json)); DocJson.canonical(row.json) }
            // Half-typed, empty achievements aren't worth syncing.
            Collection.Achievement -> { placeholder = DocJson.decode<Achievement>(row.json).text.isBlank(); DocJson.canonical(row.json) }
            else -> DocJson.canonical(row.json)
        }
        LocalDoc(c.raw, row.id, row.updatedAt, SyncLogic.hash(text), text, placeholder)
    }.getOrNull()

    // MARK: Network

    private class Page(val changes: List<IncomingChange>, val cursor: Long, val hasMore: Boolean)

    private suspend fun pullPage(after: Long): Page {
        val r = account.authorized("GET", "v1/sync/pull?cursor=$after&limit=100")
        val json = runCatching { Json.parseToJsonElement(r.body).jsonObject }.getOrNull()
        if (r.status != 200 || json == null) throw AccountException(message(r.body, r.status))
        val changes = (json["changes"] as? JsonArray).orEmpty().mapNotNull { incoming(it as? JsonObject) }
        return Page(changes, json["cursor"]?.jsonPrimitive?.longOrNull ?: after, json["hasMore"]?.jsonPrimitive?.booleanOrNull ?: false)
    }

    private suspend fun push(batch: List<OutgoingChange>, byKey: Map<String, LocalDoc>, run: Run) {
        val body = buildJsonObject {
            put("changes", buildJsonArray {
                for (c in batch) add(buildJsonObject {
                    put("collection", c.collection); put("id", c.id); put("updatedAt", c.stamp)
                    if (c.deleted) put("deleted", true) else put("data", Json.parseToJsonElement(c.data!!))
                })
            })
        }.toString()
        val r = account.authorized("POST", "v1/sync/push", body)
        if (r.status == 400 && batch.size > 1) {
            // One bad document shouldn't block the rest. Send them one at a time.
            for (c in batch) push(listOf(c), byKey, run)
            return
        }
        if (r.status == 400) { run.skipped++; return }
        val json = runCatching { Json.parseToJsonElement(r.body).jsonObject }.getOrNull()
        if (r.status != 200 || json == null) throw AccountException(message(r.body, r.status))

        val sent = batch.associateBy { SyncLogic.key(it.collection, it.id) }
        for (item in (json["accepted"] as? JsonArray).orEmpty()) {
            val o = item as? JsonObject ?: continue
            val key = SyncLogic.key(o["collection"]?.jsonPrimitive?.contentOrNull ?: continue, o["id"]?.jsonPrimitive?.contentOrNull ?: continue)
            val change = sent[key] ?: continue
            if (change.deleted) run.ledger.remove(key)
            else byKey[key]?.let { run.ledger[key] = LedgerEntry(it.hash, change.stamp) }
        }
        // Conflicts hold a newer copy from another device. It wins.
        for (item in (json["conflicts"] as? JsonArray).orEmpty()) {
            val o = item as? JsonObject ?: continue
            if (o["error"] != null) { run.skipped++; continue }
            incoming(o)?.let { handle(it, run) }
        }
    }

    private fun incoming(o: JsonObject?): IncomingChange? {
        o ?: return null
        val c = o["collection"]?.jsonPrimitive?.contentOrNull ?: return null
        if (Collection.from(c) == null) return null
        val id = o["id"]?.jsonPrimitive?.contentOrNull ?: return null
        if (runCatching { UUID.fromString(id) }.isFailure) return null
        val stamp = o["updatedAt"]?.jsonPrimitive?.longOrNull ?: return null
        val deleted = o["deleted"]?.jsonPrimitive?.booleanOrNull ?: false
        val data = o["data"]?.takeIf { !deleted && it !is JsonNull }?.toString()
        if (!deleted && data == null) return null
        return IncomingChange(c, id.lowercase(), stamp, deleted, data)
    }

    private fun message(body: String, status: Int): String {
        val text = runCatching { Json.parseToJsonElement(body).jsonObject["error"]?.jsonPrimitive?.contentOrNull }.getOrNull()
        return if (!text.isNullOrEmpty()) text else "Sync failed ($status)."
    }

    // MARK: Applying remote changes

    private suspend fun handle(change: IncomingChange, run: Run) {
        val c = Collection.from(change.collection) ?: return
        val key = change.key
        val entry = run.ledger[key]
        val local = docOf(c, change.id)?.let { it.comparisonStamp(entry) to it.hash }
        when (SyncLogic.action(change, local, entry)) {
            IncomingAction.Ignore -> if (change.deleted && local == null) run.ledger.remove(key)
            IncomingAction.KeepLocal ->
                // Make the next push newer than the deletion, so the edited document comes back everywhere.
                run.ledger[key] = LedgerEntry(entry?.hash ?: "", max(entry?.stamp ?: 0, change.stamp))
            IncomingAction.Delete -> { repo.deleteRow(c, change.id); run.removed += key; run.applied.remove(key) }
            IncomingAction.Apply -> {
                val data = change.data ?: return
                try { apply(c, change.id, data, change.stamp); run.applied[key] = change.stamp; run.removed.remove(key) }
                catch (e: Exception) { run.skipped++ }
            }
        }
    }

    /** Validates the document by reading it as its own type, then stores it. A synced copy without a photo never removes the local one. */
    private suspend fun apply(c: Collection, id: String, data: String, stamp: Long) {
        val when_ = Instant.ofEpochMilli(stamp)
        when (c) {
            Collection.Resume -> {
                val remote = DocJson.decode<Resume>(data)
                val existing = repo.getResume(UUID.fromString(id))
                repo.save(remote.copy(id = UUID.fromString(id), updatedAt = when_, photo = remote.photo ?: existing?.photo))
            }
            Collection.CoverLetter -> repo.save(DocJson.decode<CoverLetter>(data).copy(id = UUID.fromString(id), updatedAt = when_))
            Collection.Application -> repo.save(DocJson.decode<JobApplication>(data).copy(id = UUID.fromString(id), updatedAt = when_))
            Collection.CareerProfile -> repo.save(DocJson.decode<CareerProfile>(data).copy(id = UUID.fromString(id), updatedAt = when_))
            Collection.CareerItem -> repo.save(DocJson.decode<CareerItem>(data).copy(id = UUID.fromString(id), updatedAt = when_))
            Collection.Achievement -> repo.save(DocJson.decode<Achievement>(data).copy(id = UUID.fromString(id), updatedAt = when_))
            Collection.CareerSkill -> repo.save(DocJson.decode<CareerSkill>(data).copy(id = UUID.fromString(id), updatedAt = when_))
        }
    }

    companion object {
        /** Documents larger than this are sent without the photo. The server limit is 300 KB. */
        const val MAX_DOCUMENT_BYTES = 280_000
    }

}
