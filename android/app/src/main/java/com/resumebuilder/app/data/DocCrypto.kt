package com.resumebuilder.app.data

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyStore
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Encrypts what is stored on the phone (names, contact details, photos, everything in a document) with
 * AES-256-GCM. The key lives in the Android Keystore and never leaves it. Anything saved before this was
 * added is read as is, then encrypted the next time it is saved.
 */
class DocCrypto(private val keyProvider: () -> SecretKey? = { keystoreKey() }) {
    private val key: SecretKey? by lazy { runCatching(keyProvider).getOrNull() }
    val available: Boolean get() = key != null

    fun encryptText(plain: String): String {
        val k = key ?: return plain
        return TEXT_PREFIX + java.util.Base64.getEncoder().encodeToString(seal(k, plain.toByteArray(Charsets.UTF_8)))
    }

    fun decryptText(stored: String): String {
        if (!stored.startsWith(TEXT_PREFIX)) return stored
        val k = key ?: throw IllegalStateException("Storage key unavailable")
        return String(open(k, java.util.Base64.getDecoder().decode(stored.removePrefix(TEXT_PREFIX))), Charsets.UTF_8)
    }

    fun encryptBytes(plain: ByteArray?): ByteArray? {
        val k = key ?: return plain
        if (plain == null) return null
        return BYTES_MAGIC + seal(k, plain)
    }

    fun decryptBytes(stored: ByteArray?): ByteArray? {
        if (stored == null) return null
        if (stored.size < BYTES_MAGIC.size || !stored.copyOfRange(0, BYTES_MAGIC.size).contentEquals(BYTES_MAGIC)) return stored
        val k = key ?: throw IllegalStateException("Storage key unavailable")
        return open(k, stored.copyOfRange(BYTES_MAGIC.size, stored.size))
    }

    fun isEncrypted(row: DocRow): Boolean =
        row.json.startsWith(TEXT_PREFIX) && (row.photo == null || (row.photo.size >= BYTES_MAGIC.size && row.photo.copyOfRange(0, BYTES_MAGIC.size).contentEquals(BYTES_MAGIC)))

    private fun seal(k: SecretKey, data: ByteArray): ByteArray {
        val c = Cipher.getInstance(TRANSFORM)
        c.init(Cipher.ENCRYPT_MODE, k)
        return c.iv + c.doFinal(data)
    }

    private fun open(k: SecretKey, blob: ByteArray): ByteArray {
        val c = Cipher.getInstance(TRANSFORM)
        c.init(Cipher.DECRYPT_MODE, k, GCMParameterSpec(128, blob, 0, IV_SIZE))
        return c.doFinal(blob, IV_SIZE, blob.size - IV_SIZE)
    }

    companion object {
        private const val ALIAS = "resume_builder_doc_key"
        private const val TRANSFORM = "AES/GCM/NoPadding"
        private const val IV_SIZE = 12
        const val TEXT_PREFIX = "enc1:"
        private val BYTES_MAGIC = byteArrayOf(0x45, 0x4E, 0x43, 0x31)   // "ENC1"

        private fun keystoreKey(): SecretKey {
            val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            (ks.getKey(ALIAS, null) as? SecretKey)?.let { return it }
            val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
            gen.init(KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build())
            return gen.generateKey()
        }
    }
}

/** The document table with encryption applied on the way in and out. Same calls as [DocDao]. */
class DocStore(private val raw: DocDao, private val crypto: DocCrypto) {
    private fun enc(r: DocRow) = DocRow(r.collection, r.id, r.updatedAt, crypto.encryptText(r.json), crypto.encryptBytes(r.photo))
    private fun dec(r: DocRow) = DocRow(r.collection, r.id, r.updatedAt, crypto.decryptText(r.json), crypto.decryptBytes(r.photo))
    /** A row that can't be decrypted (for example the key was lost) is skipped rather than crashing the app. */
    private fun List<DocRow>.decAll() = mapNotNull { runCatching { dec(it) }.getOrNull() }

    fun observe(c: String) = raw.observe(c).map { it.decAll() }
    suspend fun all(c: String) = raw.all(c).decAll()
    suspend fun get(c: String, id: String) = raw.get(c, id)?.let { runCatching { dec(it) }.getOrNull() }
    fun observeOne(c: String, id: String) = raw.observeOne(c, id).map { r -> r?.let { runCatching { dec(it) }.getOrNull() } }
    private val writes = Mutex()
    suspend fun put(row: DocRow) = writes.withLock { raw.put(enc(row)) }
    suspend fun putAll(rows: List<DocRow>) = writes.withLock { raw.putAll(rows.map(::enc)) }
    suspend fun delete(c: String, id: String) = writes.withLock { raw.delete(c, id) }
    suspend fun clear() = writes.withLock { raw.clear() }
    suspend fun count(c: String) = raw.count(c)

    /** Encrypts anything saved in plain text by an earlier version. Safe to run on every launch. */
    suspend fun upgradePlainRows() {
        if (!crypto.available) return
        Collection.entries.forEach { c ->
            val ids = raw.all(c.raw).filter { !crypto.isEncrypted(it) }.map { it.id }
            ids.forEach { id ->
                // Re-read under the write lock so a save that just happened is never overwritten.
                writes.withLock { raw.get(c.raw, id)?.takeIf { !crypto.isEncrypted(it) }?.let { raw.put(enc(it)) } }
            }
        }
    }
}
