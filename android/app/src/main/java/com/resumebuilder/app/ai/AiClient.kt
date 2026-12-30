package com.resumebuilder.app.ai

import com.resumebuilder.app.BuildConfig
import com.resumebuilder.app.data.Prefs
import com.resumebuilder.app.data.SecureStore
import com.resumebuilder.app.net.Http
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import java.io.IOException
import java.time.Instant
import java.util.UUID

class AiException(message: String) : Exception(message)

/** What the free hosted AI reports about today's use. The server enforces the limit, so its numbers win. */
data class ServerUsage(val used: Int, val limit: Int, val resetsAt: Instant) {
    val remaining get() = maxOf(limit - used, 0)
    val fractionUsed get() = if (limit > 0) minOf(used.toDouble() / limit, 1.0) else 0.0
    val isExhausted get() = limit > 0 && used >= limit
    /** True when a quarter or less of today's free AI is left. */
    val isLow get() = limit > 0 && !isExhausted && remaining * 4 <= limit

    companion object {
        fun parse(obj: JsonObject?): ServerUsage? {
            obj ?: return null
            val used = obj["used"]?.jsonPrimitive?.intOrNull ?: return null
            val limit = obj["limit"]?.jsonPrimitive?.intOrNull ?: return null
            val reset = obj["resetsAt"]?.jsonPrimitive?.contentOrNull ?: return null
            return ServerUsage(used, limit, runCatching { Instant.parse(reset) }.getOrNull() ?: return null)
        }

        /** A new day with nothing used yet, until the server says otherwise. The server resets at UTC midnight. */
        fun fresh(limit: Int): ServerUsage {
            val nextMidnight = (Instant.now().epochSecond / 86_400 + 1) * 86_400
            return ServerUsage(0, limit, Instant.ofEpochSecond(nextMidnight))
        }
    }
}

/** Providers that speak the OpenAI chat format, for people who bring their own free key. */
enum class CloudProvider(val raw: String, val title: String, val endpoint: String, val defaultModel: String, val keyPage: String) {
    Hosted("hosted", "Resume Builder free AI", "", "", ""),
    Gemini("gemini", "Google Gemini", "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions", "gemini-3.5-flash-lite", "https://aistudio.google.com/apikey"),
    Groq("groq", "Groq", "https://api.groq.com/openai/v1/chat/completions", "llama-3.3-70b-versatile", "https://console.groq.com/keys"),
    OpenRouter("openrouter", "OpenRouter", "https://openrouter.ai/api/v1/chat/completions", "meta-llama/llama-3.3-70b-instruct:free", "https://openrouter.ai/keys");

    val usesKey get() = this != Hosted

    companion object { fun from(raw: String?) = entries.firstOrNull { it.raw == raw } }
}

/** The named jobs the assistant can do. The hosted server holds the prompts; for a personal key the same prompts are built here. */
enum class AiTask(val raw: String, val needs: String, val lines: Boolean = false, val bullets: Boolean = false, val needsJob: Boolean = false) {
    Improve("improve", "text"), Shorter("shorter", "text"), Impact("impact", "text"), FixGrammar("fix_grammar", "text"),
    Expand("expand", "text"), Headline("headline", "context"), Summary("summary", "context"),
    BulletsFromSpeech("bullets_from_speech", "text", lines = true, bullets = true),
    JournalEntry("journal_entry", "text", lines = true, bullets = true),
    TailorBullet("tailor_bullet", "text", needsJob = true),
    JobKeywords("job_keywords", "jobDescription", lines = true),
    CoverLetter("cover_letter", "jobDescription")
}

class AiInput(val text: String = "", val context: String = "", val jobDescription: String = "", val tone: String = "")
class AiResult(val text: String, val lines: List<String>)

/** Everything the app does with AI goes through here. */
class AiClient(
    private val prefs: Prefs,
    private val secure: SecureStore,
    /** The signed-in account's token, if any. Signed-in users get a larger daily allowance. */
    private val accountToken: suspend () -> String?
) {
    private val _usage = MutableStateFlow<ServerUsage?>(loadUsage())
    /** The last numbers the server gave us. Dropped once its reset time has passed. */
    val usage: StateFlow<ServerUsage?> = _usage

    // MARK: Settings

    var proxyOverride: String
        get() = prefs.getString("ai.proxyURL")
        set(v) = prefs.putString("ai.proxyURL", v.trim())

    val baseUrl: String?
        get() {
            val raw = (proxyOverride.ifEmpty { BuildConfig.AI_PROXY_URL }).trim().trimEnd('/')
            return raw.takeIf { it.startsWith("https://") }
        }
    val isHostedConfigured get() = baseUrl != null

    var provider: CloudProvider
        get() = CloudProvider.from(prefs.getString("ai.provider"))?.takeIf { it != CloudProvider.Hosted || isHostedConfigured }
            ?: if (isHostedConfigured) CloudProvider.Hosted else CloudProvider.Gemini
        set(v) = prefs.putString("ai.provider", v.raw)

    fun model(p: CloudProvider): String = prefs.getString("ai.model.${p.raw}").ifEmpty { p.defaultModel }
    fun setModel(p: CloudProvider, model: String) {
        val t = model.trim()
        prefs.putString("ai.model.${p.raw}", if (t == p.defaultModel) "" else t)
    }

    fun key(p: CloudProvider): String = secure.read("key.${p.raw}") ?: ""
    fun setKey(p: CloudProvider, key: String) = secure.write("key.${p.raw}", key.trim())

    /** True when the chosen provider can answer. */
    val isConfigured: Boolean get() = provider.let { if (it.usesKey) key(it).isNotEmpty() else isHostedConfigured }

    // MARK: Usage

    val todayCount get() = rolled { prefs.getInt("ai.usage.today") }
    val lifetime get() = prefs.getInt("ai.usage.lifetime")

    private fun <T> rolled(read: () -> T): T {
        val today = java.time.LocalDate.now().toString()
        if (prefs.getString("ai.usage.day") != today) { prefs.putString("ai.usage.day", today); prefs.putInt("ai.usage.today", 0) }
        return read()
    }

    private fun recordUse() {
        rolled { }
        prefs.putInt("ai.usage.today", prefs.getInt("ai.usage.today") + 1)
        prefs.putInt("ai.usage.lifetime", prefs.getInt("ai.usage.lifetime") + 1)
    }

    private fun loadUsage(): ServerUsage? {
        val text = prefs.getString("ai.usage.server")
        if (text.isEmpty()) return null
        val u = runCatching { ServerUsage.parse(Json.parseToJsonElement(text).jsonObject) }.getOrNull() ?: return null
        return if (!u.resetsAt.isAfter(Instant.now())) ServerUsage.fresh(u.limit) else u
    }

    private fun recordServer(u: ServerUsage) {
        _usage.value = u
        prefs.putString("ai.usage.server", buildJsonObject {
            put("used", u.used); put("limit", u.limit); put("resetsAt", u.resetsAt.toString())
        }.toString())
    }

    // MARK: Hosted

    private val deviceToken = "hosted.token"

    private suspend fun register(): String {
        val base = baseUrl ?: throw AiException("Add a free API key in AI settings to use cloud AI.")
        var id = secure.read("hosted.deviceId")
        if (id == null) { id = UUID.randomUUID().toString(); secure.write("hosted.deviceId", id) }
        val r = try { Http.send("$base/v1/register", buildJsonObject { put("deviceId", id) }.toString()) }
        catch (e: IOException) { throw AiException("Couldn't reach the AI service. ${e.message.orEmpty()}") }
        val token = runCatching { Json.parseToJsonElement(r.body).jsonObject["token"]?.jsonPrimitive?.contentOrNull }.getOrNull()
        if (r.status != 200 || token == null) {
            if (r.status == 429) throw AiException("You've hit the free limit for now. Wait a minute and try again.")
            throw AiException("The AI service returned an error (${r.status}). ${errorMessage(r.body)}")
        }
        secure.write(deviceToken, token)
        return token
    }

    private suspend fun hostedToken(): String = accountToken() ?: secure.read(deviceToken) ?: register()

    private suspend fun hostedCall(path: String, body: String?): HttpResultLite {
        val base = baseUrl ?: throw AiException("Add a free API key in AI settings to use cloud AI.")
        suspend fun once(token: String) = try { Http.send("$base/$path", body, token) }
        catch (e: IOException) { throw AiException("Couldn't reach the AI service. ${e.message.orEmpty()}") }
        var r = once(hostedToken())
        if (r.status == 401) r = once(register())   // token expired or the server secret changed: register again once
        val obj = runCatching { Json.parseToJsonElement(r.body).jsonObject }.getOrNull()
        ServerUsage.parse(obj?.get("usage") as? JsonObject)?.let(::recordServer)
        return HttpResultLite(r.status, r.body, obj)
    }

    private class HttpResultLite(val status: Int, val body: String, val json: JsonObject?)

    /** Asks the server how much free AI is left today. Doesn't use any of it. */
    suspend fun refreshUsage(): ServerUsage? {
        if (!isHostedConfigured) return null
        return runCatching { hostedCall("v1/usage", null); _usage.value }.getOrNull()
    }

    // MARK: Running a task

    suspend fun run(task: AiTask, input: AiInput): AiResult {
        val needed = when (task.needs) { "text" -> input.text; "context" -> input.context; else -> input.jobDescription }
        if (needed.isBlank()) throw AiException("There's nothing to work from yet.")
        if (task.needsJob && input.jobDescription.isBlank()) throw AiException("Add a job description first.")
        val p = provider
        val result = if (p == CloudProvider.Hosted) runHosted(task, input) else runPersonal(p, task, input)
        recordUse()
        return result
    }

    private suspend fun runHosted(task: AiTask, input: AiInput): AiResult {
        val body = buildJsonObject {
            put("task", task.raw)
            if (input.text.isNotBlank()) put("text", input.text)
            if (input.context.isNotBlank()) put("context", input.context)
            if (input.jobDescription.isNotBlank()) put("jobDescription", input.jobDescription)
            if (input.tone.isNotBlank()) put("tone", input.tone)
        }.toString()
        val r = hostedCall("v1/ai/run", body)
        return when (r.status) {
            200 -> {
                val text = r.json?.get("text")?.jsonPrimitive?.contentOrNull.orEmpty()
                val lines = (r.json?.get("lines") as? JsonArray)?.mapNotNull { it.jsonPrimitive.contentOrNull }.orEmpty()
                if (text.isBlank() && lines.isEmpty()) throw AiException("The AI service sent back an empty answer. Try again.")
                AiResult(text, lines.ifEmpty { if (task.lines) AiText.toLines(text, task.bullets) else emptyList() })
            }
            429 -> throw AiException(errorMessage(r.body).ifEmpty { "Limit reached. Try again later." })
            else -> throw AiException("The AI service returned an error (${r.status}). ${errorMessage(r.body)}")
        }
    }

    private suspend fun runPersonal(p: CloudProvider, task: AiTask, input: AiInput): AiResult {
        val apiKey = key(p)
        if (apiKey.isEmpty()) throw AiException("Add a free API key in AI settings to use cloud AI.")
        val (instructions, prompt) = AiPrompts.build(task, input)
        val body = buildJsonObject {
            put("model", model(p))
            put("messages", buildJsonArray {
                add(buildJsonObject { put("role", "system"); put("content", instructions) })
                add(buildJsonObject { put("role", "user"); put("content", prompt) })
            })
            put("temperature", 0.4)
            put("max_tokens", 700)
        }.toString()
        val r = try { Http.send(p.endpoint, body, apiKey) } catch (e: IOException) { throw AiException("Couldn't reach the AI service. ${e.message.orEmpty()}") }
        if (r.status !in 200..299) when (r.status) {
            401, 403 -> throw AiException("The provider rejected your API key. Check it in AI settings.")
            429 -> throw AiException("You've hit the free limit for now. Wait a minute and try again.")
            else -> throw AiException("The AI service returned an error (${r.status}). ${errorMessage(r.body)}")
        }
        val content = runCatching {
            Json.parseToJsonElement(r.body).jsonObject["choices"]!!.jsonArray[0].jsonObject["message"]!!.jsonObject["content"]!!.jsonPrimitive.content
        }.getOrNull()
        if (content.isNullOrBlank()) throw AiException("The AI service sent back an empty answer. Try again.")
        val text = AiText.plain(content)
        return AiResult(text, if (task.lines) AiText.toLines(text, task.bullets) else emptyList())
    }

    private fun errorMessage(body: String): String {
        val obj = runCatching { Json.parseToJsonElement(body).jsonObject }.getOrNull() ?: return ""
        val err = obj["error"]
        return when (err) {
            is JsonObject -> err["message"]?.jsonPrimitive?.contentOrNull.orEmpty()
            is JsonPrimitive -> err.contentOrNull.orEmpty()
            else -> ""
        }.take(200)
    }

    /** A connection check for the settings screen. */
    suspend fun test(): String = try {
        val r = run(AiTask.Improve, AiInput(text = "i has led a team of 5 engineer"))
        "Working. Sample answer: ${r.text.take(120)}"
    } catch (e: AiException) { e.message ?: "Something went wrong." }
}

/** Text clean-up for model answers. */
object AiText {
    /** Removes markdown the model may add even when told not to. */
    fun plain(text: String): String = text
        .replace(Regex("\\*\\*(.*?)\\*\\*"), "$1")
        .replace(Regex("(?m)^#+\\s*"), "")
        .trim().let { if (it.length > 1 && it.first() in "\"“" && it.last() in "\"”") it.substring(1, it.length - 1) else it }.trim()

    /** One clean item per line, without bullet symbols or numbering. */
    fun toLines(text: String, bullets: Boolean = false): List<String> =
        text.split(Regex("\\r?\\n"))
            .map { it.replace(Regex("^\\s*(?:[-*•·]|\\d+[.)])\\s+"), "").trim().trim('"', '“', '”').trim() }
            .filter { it.isNotEmpty() }.take(if (bullets) 6 else 30)
}

/** The same prompts the server uses, for people who bring their own key. */
object AiPrompts {
    private val rules = listOf(
        "You help people write resumes and job applications.",
        "Use only facts that appear in the text or context you are given.",
        "Never invent employers, job titles, dates, numbers, tools, degrees or results.",
        "If a detail is missing, leave it out instead of guessing.",
        "Write plain text only. No markdown, no quotation marks around the answer, no preamble."
    ).joinToString(" ")

    private const val bulletRules = "Write each bullet on its own line. Start with a strong past tense verb (present tense for a current role). Keep each bullet under 25 words. Do not number the lines or add bullet symbols."

    fun build(task: AiTask, i: AiInput): Pair<String, String> {
        val text = i.text.take(4000); val ctx = i.context.take(5000); val jd = i.jobDescription.take(6000)
        val tone = if (i.tone.isNotBlank()) " Tone: ${i.tone}." else ""
        val prompt = when (task) {
            AiTask.Improve -> "Improve the wording of this text. Keep the meaning and every fact.\n\nText:\n$text"
            AiTask.Shorter -> "Make this text shorter. Keep the most important facts.\n\nText:\n$text"
            AiTask.Impact -> "Rewrite this to show impact more clearly. Do not add numbers or results that are not already in the text.\n\nText:\n$text"
            AiTask.FixGrammar -> "Fix spelling and grammar only. Do not change the meaning or style.\n\nText:\n$text"
            AiTask.Expand -> "Expand this into a fuller version using only what it says and the context.\n\nText:\n$text"
            AiTask.Headline -> "Write a professional headline of at most 8 words for this person.\n\nContext:\n$ctx\n\nCurrent headline: ${text.ifEmpty { "none" }}"
            AiTask.Summary -> "Write a professional summary of 2 to 4 sentences for the top of a resume.$tone\n\nContext:\n$ctx" + if (text.isNotEmpty()) "\n\nCurrent summary:\n$text" else ""
            AiTask.BulletsFromSpeech -> "This is a spoken description of work. Turn it into resume bullets. $bulletRules\n\n" + (if (ctx.isNotEmpty()) "Context:\n$ctx\n\n" else "") + "Transcript:\n$text"
            AiTask.JournalEntry -> "Turn this note about something the person achieved into one resume bullet, or two if it clearly has two separate results. $bulletRules\n\n" + (if (ctx.isNotEmpty()) "Context:\n$ctx\n\n" else "") + "Note:\n$text"
            AiTask.TailorBullet -> "Rewrite this bullet so it uses wording from the job description, but only where it is true to the bullet. Do not add skills, tools or results the bullet does not mention. If nothing fits, return the bullet unchanged.\n\nBullet:\n$text\n\nJob description:\n$jd"
            AiTask.JobKeywords -> "List the 15 most important skills, tools and requirements in this job description. One per line, 1 to 3 words each, no numbering.\n\nJob description:\n$jd"
            AiTask.CoverLetter -> "Write a cover letter of 3 short paragraphs for this job, using only the candidate details below. Do not invent experience. End with a short sign-off using the candidate's name if given.$tone\n\nCandidate details:\n$ctx\n\nJob description:\n$jd"
        }
        return rules to prompt
    }
}

