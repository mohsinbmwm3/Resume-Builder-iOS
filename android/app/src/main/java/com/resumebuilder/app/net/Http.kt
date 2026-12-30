package com.resumebuilder.app.net

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import okhttp3.Call
import okhttp3.Callback
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

class HttpResult(val status: Int, val body: String)

/** One shared client. Calls suspend and cancel with the coroutine. */
object Http {
    val client: OkHttpClient = OkHttpClient.Builder()
        .callTimeout(40, TimeUnit.SECONDS)
        .connectTimeout(15, TimeUnit.SECONDS)
        .build()

    private val jsonType = "application/json; charset=utf-8".toMediaType()

    private suspend fun Call.await(): Response = suspendCancellableCoroutine { cont ->
        enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) { if (!cont.isCancelled) cont.resumeWithException(e) }
            override fun onResponse(call: Call, response: Response) { cont.resume(response) }
        })
        cont.invokeOnCancellation { runCatching { cancel() } }
    }

    /** Sends JSON (POST when [json] is given, otherwise GET). Throws [IOException] if the server can't be reached. */
    suspend fun send(url: String, json: String? = null, token: String? = null, method: String? = null, headers: Map<String, String> = emptyMap()): HttpResult {
        val b = Request.Builder().url(url)
        if (token != null) b.header("Authorization", "Bearer $token")
        headers.forEach { (k, v) -> b.header(k, v) }
        val verb = method ?: if (json == null) "GET" else "POST"
        b.method(verb, if (verb == "GET") null else (json ?: "").toRequestBody(jsonType))
        if (verb != "GET") b.header("Content-Type", "application/json")
        val request = b.build()
        // Reading the body is blocking, so always do it off the main thread, whoever called.
        return withContext(Dispatchers.IO) {
            client.newCall(request).await().use { r -> HttpResult(r.code, r.body?.string().orEmpty()) }
        }
    }
}
