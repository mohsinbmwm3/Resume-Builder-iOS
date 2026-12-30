package com.resumebuilder.app.data

import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.double
import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.Base64
import java.util.UUID

/**
 * Everything here exists so the JSON written on Android is read by the iPhone app (Swift Codable)
 * and the other way round:
 * - dates are ISO 8601 at second precision ("2026-12-30T14:52:27Z"); reading accepts fractions too
 * - ids are upper-case UUID strings; reading accepts any case
 * - binary data is standard base64
 * - rectangles are [[x, y], [width, height]]
 */
object InstantSerializer : KSerializer<Instant> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("Instant", PrimitiveKind.STRING)
    override fun serialize(encoder: Encoder, value: Instant) =
        encoder.encodeString(value.truncatedTo(ChronoUnit.SECONDS).toString())
    override fun deserialize(decoder: Decoder): Instant = Instant.parse(decoder.decodeString())
}

object UuidSerializer : KSerializer<UUID> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("UUID", PrimitiveKind.STRING)
    override fun serialize(encoder: Encoder, value: UUID) = encoder.encodeString(value.toString().uppercase())
    override fun deserialize(decoder: Decoder): UUID = UUID.fromString(decoder.decodeString())
}

object Base64Serializer : KSerializer<ByteArray> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("Base64", PrimitiveKind.STRING)
    override fun serialize(encoder: Encoder, value: ByteArray) =
        encoder.encodeString(Base64.getEncoder().encodeToString(value))
    override fun deserialize(decoder: Decoder): ByteArray =
        Base64.getMimeDecoder().decode(decoder.decodeString())
}

/** A rectangle in points, like CGRect. */
data class Frame(val x: Double, val y: Double, val w: Double, val h: Double) {
    val right get() = x + w
    val bottom get() = y + h
}

object FrameSerializer : KSerializer<Frame> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("Frame", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: Frame) {
        val enc = encoder as? JsonEncoder ?: error("Frame is JSON only")
        enc.encodeJsonElement(
            JsonArray(
                listOf(
                    JsonArray(listOf(JsonPrimitive(value.x), JsonPrimitive(value.y))),
                    JsonArray(listOf(JsonPrimitive(value.w), JsonPrimitive(value.h)))
                )
            )
        )
    }

    override fun deserialize(decoder: Decoder): Frame {
        val dec = decoder as? JsonDecoder ?: error("Frame is JSON only")
        val root = dec.decodeJsonElement() as JsonArray
        val origin = root[0] as JsonArray
        val size = root[1] as JsonArray
        return Frame(
            (origin[0] as JsonPrimitive).double, (origin[1] as JsonPrimitive).double,
            (size[0] as JsonPrimitive).double, (size[1] as JsonPrimitive).double
        )
    }
}

object DocJson {
    val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
        explicitNulls = false   // Swift leaves nil values out
        isLenient = false
        coerceInputValues = true
    }

    inline fun <reified T> encode(value: T): String = json.encodeToString(kotlinx.serialization.serializer<T>(), value)
    inline fun <reified T> decode(text: String): T = json.decodeFromString(kotlinx.serialization.serializer<T>(), text)

    /** The same content always gives the same text: keys sorted at every level. Used for change detection. */
    fun canonical(text: String): String = sort(json.parseToJsonElement(text)).toString()

    private fun sort(e: JsonElement): JsonElement = when (e) {
        is JsonObject -> JsonObject(e.entries.sortedBy { it.key }.associate { it.key to sort(it.value) })
        is JsonArray -> JsonArray(e.map(::sort))
        else -> e
    }

    @Suppress("unused")
    private val listOfStrings = ListSerializer(kotlinx.serialization.serializer<String>())
}
