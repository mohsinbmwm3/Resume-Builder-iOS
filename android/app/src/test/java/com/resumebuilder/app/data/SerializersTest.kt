package com.resumebuilder.app.data

import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import java.time.Instant
import java.util.UUID
import kotlin.test.Test

@Serializable
private data class Probe(
    @Serializable(with = UuidSerializer::class) val id: UUID,
    @Serializable(with = InstantSerializer::class) val at: Instant,
    @Serializable(with = FrameSerializer::class) val frame: Frame,
    val note: String? = null
)

class SerializersTest {
    private val id = UUID.fromString("3f2b8c1e-0a4d-4f7e-9b2a-1c5d6e7f8a9b")

    @Test fun uuidIsWrittenUpperCaseAndReadInAnyCase() {
        val text = DocJson.encode(Probe(id, Instant.parse("2026-12-30T14:52:27Z"), Frame(1.0, 2.0, 3.0, 4.0)))
        assertTrue(text.contains("3F2B8C1E-0A4D-4F7E-9B2A-1C5D6E7F8A9B"))
        val lower = text.replace("3F2B8C1E-0A4D-4F7E-9B2A-1C5D6E7F8A9B", "3f2b8c1e-0a4d-4f7e-9b2a-1c5d6e7f8a9b")
        assertEquals(id, DocJson.decode<Probe>(lower).id)
    }

    @Test fun datesUseSecondPrecisionAndAcceptFractions() {
        val text = DocJson.encode(Probe(id, Instant.parse("2026-12-30T14:52:27.987Z"), Frame(0.0, 0.0, 1.0, 1.0)))
        assertTrue(text.contains("\"2026-12-30T14:52:27Z\""))
        val back = DocJson.decode<Probe>(text.replace("14:52:27Z", "14:52:27.500Z"))
        assertEquals(Instant.parse("2026-12-30T14:52:27.500Z"), back.at)
    }

    @Test fun frameIsOriginThenSizeLikeCGRect() {
        val text = DocJson.encode(Probe(id, Instant.EPOCH, Frame(10.0, 20.0, 30.0, 40.0)))
        assertTrue(text.contains("\"frame\":[[10.0,20.0],[30.0,40.0]]"))
        assertEquals(Frame(10.0, 20.0, 30.0, 40.0), DocJson.decode<Probe>(text).frame)
    }

    @Test fun nullsAreLeftOutAndUnknownKeysIgnored() {
        val text = DocJson.encode(Probe(id, Instant.EPOCH, Frame(0.0, 0.0, 0.0, 0.0)))
        assertTrue(!text.contains("note"))
        val withExtra = text.dropLast(1) + ",\"somethingNew\":1}"
        assertEquals(null, DocJson.decode<Probe>(withExtra).note)
    }

    @Test fun canonicalJsonIgnoresKeyOrder() {
        assertEquals(DocJson.canonical("{\"b\":1,\"a\":{\"d\":2,\"c\":3}}"), DocJson.canonical("{\"a\":{\"c\":3,\"d\":2},\"b\":1}"))
    }

    @Test fun resumeRoundTripsThroughJson() {
        val r = Resume(title = "Nurse", photo = byteArrayOf(1, 2, 3))
        val back = DocJson.decode<Resume>(DocJson.encode(r))
        assertEquals(r.id, back.id)
        assertEquals("Nurse", back.title)
        assertTrue(back.photo!!.contentEquals(byteArrayOf(1, 2, 3)))
    }
}
