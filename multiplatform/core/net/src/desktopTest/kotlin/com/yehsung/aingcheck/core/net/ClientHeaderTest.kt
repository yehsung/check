// 계약: server-contract.md §0-3 · §7-3 A · §13-1 #1b · §13-2 ◇34 · checkcore-group-layer.md §2-1 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.foundation.identity.ClientIdentity
import com.yehsung.aingcheck.core.foundation.identity.ClientPlatform
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.WireTextRules
import com.yehsung.aingcheck.core.wire.models.AppBootstrapRequest
import com.yehsung.aingcheck.core.wire.models.TodoSyncRequest
import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.respond
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.headersOf
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * 판 머리글 `x-aing-client: android/<versionCode>`(K4 `ClientIdentity` 한 곳). **`/rest/v1/` 요청(표 GET·POST·PATCH · RPC — 위젯 todo_sync ·
 * FCM 기기 등록 포함)에만** 싣고, Storage · GoTrue · 서명 URL 받기에는 싣지 않는다(사진 · 실시간 · 서명 URL 로 새지 않게 — 클라이언트 설정에 넣지 않은 까닭).
 * 켜는 날 문지기는 머리글 없는 비브라우저 요청을 **기본으로 막는다**(§7-3 A) — 한 경로라도 빠지면 그 기능이 그날 멈춘다.
 */
class ClientHeaderTest {
    private class Recorder {
        val seen = mutableListOf<Pair<String, String?>>()
        val engine = MockEngine { request ->
            synchronized(this@Recorder) { seen += "${request.method.value} ${request.url.encodedPath}" to request.headers[SupabaseWorkService.clientHeaderName] }
            val body = when {
                request.url.encodedPath == "/auth/v1/token" -> """{"access_token":"a","refresh_token":"r","user":{"id":"u"}}"""
                request.url.encodedPath.endsWith("/todo_sync") -> """{"items":[],"watermark_ms":0,"rejected":[]}"""
                request.url.encodedPath.startsWith("/rest/v1/rpc/") -> """{"status":"ok"}"""
                request.url.encodedPath.startsWith("/rest/v1/") -> "[]"
                else -> "{}"
            }
            respond(body, HttpStatusCode.OK, headersOf(HttpHeaders.ContentType, "application/json"))
        }
    }

    private object NoText : WireTextRules {
        override fun sanitized(raw: String): String = raw
        override fun hasVisibleContent(text: String): Boolean = text.isNotEmpty()
        override fun statusMessageSanitized(raw: String): String = raw
    }

    private val identity = ClientIdentity(ClientPlatform.ANDROID, 10, "1.0.0")

    private fun service(engine: MockEngine, header: String?) = SupabaseWorkService(
        "https://golden.invalid", "anon", HttpClient(engine) { SupabaseWorkService.clientConfig(this) },
        { SwiftDate(1_790_000_000.0) }, NoText, clientHeader = header, newUUIDString = { "ABCDEF12-0000-4000-8000-000000000000" },
    )

    @Test
    fun headerValueComesFromClientIdentity() {
        assertEquals("android/10", identity.headerValue)
        // 서버가 인정하는 모양(§13-2 ◇34) — 모르는 모양은 문지기가 막는다.
        assertTrue(Regex("^(macos|ios|android|windows)/[0-9]{1,9}$").matches(identity.headerValue))
        assertEquals("windows/3", ClientIdentity(ClientPlatform.WINDOWS, 3, "1.0.3").headerValue)
    }

    @Test
    fun restRequestsCarryTheHeaderAndOthersDoNot(): Unit = runBlocking {
        val rec = Recorder()
        val s = service(rec.engine, identity.headerValue)
        // /rest/v1 — RPC(anon · 인증) · 표 GET · POST · PATCH · 위젯 todo_sync(sendData) · 기기 등록 RPC.
        s.fetchClientRelease("android")
        s.fetchAppBootstrap("tok", AppBootstrapRequest("android", 10, "1.0.0"))
        s.fetchOwnMembership("tok", "u")
        s.send("/rest/v1/feedback", "POST", emptyList(), "{}".encodeToByteArray(), "tok", "return=minimal")
        s.todoSync("tok", TodoSyncRequest(emptyList(), null))
        s.send("/rest/v1/rpc/register_device_fcm", "POST", emptyList(), "{}".encodeToByteArray(), "tok", null)
        // 아바타 올리기 = Storage POST(머리글 없음) + profiles PATCH(머리글 있음).
        s.uploadAvatar("tok", "u", byteArrayOf(1, 2, 3))
        // GoTrue · Storage 지우기 · 서명 URL 받기.
        s.signIn("a@b.co", "pw")
        s.rawRequest("/storage/v1/object/avatars/u.jpg", "DELETE", emptyList(), null, "application/json", "tok", null, emptyMap())
        s.rawGetUnauthenticated("https://golden.invalid/storage/v1/object/sign/message-photos/a.jpg?token=x")

        val rest = rec.seen.filter { it.first.substringAfter(' ').startsWith("/rest/v1/") }
        val other = rec.seen - rest.toSet()
        assertTrue(rest.map { it.first }.containsAll(listOf(
            "POST /rest/v1/rpc/client_release", "POST /rest/v1/rpc/app_bootstrap", "GET /rest/v1/memberships", "POST /rest/v1/feedback",
            "POST /rest/v1/rpc/todo_sync", "POST /rest/v1/rpc/register_device_fcm", "PATCH /rest/v1/profiles",
        )), "재지 못한 길: ${rec.seen}")
        assertEquals(emptyList(), rest.filter { it.second != "android/10" }, "머리글 없는 /rest/v1 요청")
        assertTrue(other.map { it.first }.containsAll(listOf(
            "POST /storage/v1/object/avatars/u.jpg", "POST /auth/v1/token", "DELETE /storage/v1/object/avatars/u.jpg",
            "GET /storage/v1/object/sign/message-photos/a.jpg",
        )), "재지 못한 길: ${rec.seen}")
        assertEquals(emptyList(), other.filter { it.second != null }, "Storage · GoTrue · 서명 URL 로 샌 머리글")
    }

    /** 빌드를 모르는 조립(기본값 null — 데스크톱 · 시험 하네스)은 어디에도 싣지 않는다. 기준선: 같은 요청이 위에서는 실린다. */
    @Test
    fun noHeaderWithoutIdentity(): Unit = runBlocking {
        val rec = Recorder()
        val s = service(rec.engine, null)
        s.fetchClientRelease("android")
        s.fetchOwnMembership("tok", "u")
        assertEquals(2, rec.seen.size)
        assertEquals(emptyList(), rec.seen.filter { it.second != null })
    }
}
