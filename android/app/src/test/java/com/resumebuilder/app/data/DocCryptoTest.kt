package com.resumebuilder.app.data

import javax.crypto.KeyGenerator
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class DocCryptoTest {
    private val crypto = DocCrypto { KeyGenerator.getInstance("AES").apply { init(256) }.generateKey() }

    @Test fun textRoundTripsAndIsNotReadable() {
        val enc = crypto.encryptText("""{"fullName":"Sarah Miller","email":"sarah@example.com"}""")
        assertTrue(enc.startsWith("enc1:"))
        assertFalse(enc.contains("Sarah"))
        assertEquals("""{"fullName":"Sarah Miller","email":"sarah@example.com"}""", crypto.decryptText(enc))
    }

    @Test fun bytesRoundTrip() {
        val photo = ByteArray(1000) { it.toByte() }
        val enc = crypto.encryptBytes(photo)!!
        assertFalse(enc.contentEquals(photo))
        assertTrue(photo.contentEquals(crypto.decryptBytes(enc)!!))
    }

    @Test fun legacyPlainValuesStillRead() {
        assertEquals("{\"a\":1}", crypto.decryptText("{\"a\":1}"))
        val raw = byteArrayOf(1, 2, 3)
        assertTrue(raw.contentEquals(crypto.decryptBytes(raw)!!))
        assertEquals(null, crypto.decryptBytes(null))
    }

    @Test fun twoEncryptionsDiffer() {
        assertFalse(crypto.encryptText("same") == crypto.encryptText("same"))
    }
}
