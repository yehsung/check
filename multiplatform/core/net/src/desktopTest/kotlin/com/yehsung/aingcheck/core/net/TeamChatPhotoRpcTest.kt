// 계약: server-contract.md §1-11(team-chat-photos · team_chat_photo_readable) · §13-1 #1b(저장소 · 서명 URL GET 은 머리글 없음) (g1)
// 〔판 10 · WP-12〕 대화방 사진 올리기 · 받기 길: 경로 · 방법 · 머리글 · 거절 갈래 · 요청 전 자기 검사(모양 · 5MB)를 MockRouter 로 잰다(망 0).
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.WireTextRules
import com.yehsung.aingcheck.testkit.mock.MockRouter
import com.yehsung.aingcheck.testkit.mock.StubResponse
import io.ktor.client.HttpClient
import io.ktor.http.HttpMethod
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class TeamChatPhotoRpcTest {
    private object UnusedTextRules : WireTextRules {
        override fun sanitized(raw: String): String = error("글자 규칙을 쓰지 않는다")
        override fun hasVisibleContent(text: String): Boolean = error("글자 규칙을 쓰지 않는다")
        override fun statusMessageSanitized(raw: String): String = error("글자 규칙을 쓰지 않는다")
    }

    /** 앱 조립처럼 판 머리글을 켠 서비스 — 저장소 · 서명 URL 받기에는 실리지 않아야 한다(§13-1 #1b). */
    private fun service(router: MockRouter): SupabaseWorkService {
        val client = HttpClient(router.engine) { SupabaseWorkService.clientConfig(this) }
        return SupabaseWorkService("https://golden.invalid", "anon-key", client, { SwiftDate(1_796_083_200.0) }, UnusedTextRules, CLIENT_HEADER) {
            "ABCDEF12-0000-4000-8000-000000000000"
        }
    }

    private fun Map<String, List<String>>.has(name: String): Boolean = keys.any { it.equals(name, ignoreCase = true) }

    // 없으면: 대문자 uuid 로 올려 서버 정책(경로 글자 비교)에 403 · x-upsert 로 남의 시도를 덮음 · 다른 버킷 경로로 올림.
    @Test
    fun uploadGoesToTeamFolderLowercaseJpegWithoutUpsert(): Unit = runBlocking {
        val path = "$TEAM/$ME/$FILE.jpg"
        val router = MockRouter().on(HttpMethod.Post, "/storage/v1/object/team-chat-photos/$path", StubResponse.Json("""{"Key":"team-chat-photos/$path"}"""))
        val returned = service(router).uploadGroupChatPhoto(TOKEN, TEAM.uppercase(), ME.uppercase(), byteArrayOf(1, 2, 3), FILE.uppercase())
        assertEquals(path, returned)
        val r = router.requests.single()
        assertEquals("POST", r.method)
        assertFalse(r.headers.has("x-upsert"), "덮어쓰기 금지")
        assertEquals("Bearer $TOKEN", r.headers.entries.first { it.key.equals("Authorization", true) }.value.single())
        router.assertAllRouted()
    }

    // 없으면: 5MB 넘는 사진을 올려 저장소가 413 으로 끊는 데 왕복 하나 · 모양 틀린 경로로 요청.
    @Test
    fun uploadRefusesOversizeAndBadShapeBeforeAnyRequest(): Unit = runBlocking {
        val router = MockRouter()
        val big = ByteArray((5 * 1024 * 1024) + 1)
        assertFailsWith<PrivateStorageError.tooLarge> { service(router).uploadGroupChatPhoto(TOKEN, TEAM, ME, big, FILE) }
        assertFailsWith<PrivateStorageError.invalidPath> { service(router).uploadGroupChatPhoto(TOKEN, "not-a-uuid", ME, byteArrayOf(1), FILE) }
        assertTrue(router.requests.isEmpty(), "요청 0")
        // 딱 5MB 는 통과(상한 포함).
        val path = "$TEAM/$ME/$FILE.jpg"
        val ok = MockRouter().on(HttpMethod.Post, "/storage/v1/object/team-chat-photos/$path", StubResponse.Json("{}"))
        service(ok).uploadGroupChatPhoto(TOKEN, TEAM, ME, ByteArray(5 * 1024 * 1024), FILE)
        assertEquals(1, ok.requests.size)
    }

    // 없으면: 서명 URL GET 에 토큰 · apikey 가 실려 남의 주소로 새거나, 1:1 버킷에 서명을 구한다.
    @Test
    fun viewingSignsThenGetsWithoutHeaders(): Unit = runBlocking {
        val path = "$TEAM/$OTHER/$FILE.jpg"
        val router = MockRouter()
            .on(HttpMethod.Post, "/storage/v1/object/sign/team-chat-photos/$path", StubResponse.Json("""{"signedURL":"/object/sign/team-chat-photos/$path?token=t"}"""))
            .on(HttpMethod.Get, "/storage/v1/object/sign/team-chat-photos/$path", StubResponse.Json("JPEG"))
        val bytes = service(router).fetchGroupChatPhotoData(TOKEN, path)
        assertContentEquals("JPEG".encodeToByteArray(), bytes)
        val (sign, get) = router.requests
        assertEquals("POST", sign.method)
        assertEquals("""{"expiresIn":3600}""", sign.bodyText)
        assertEquals("GET", get.method)
        assertFalse(get.headers.has("Authorization") || get.headers.has("apikey"), "서명 URL GET 은 머리글 · 토큰 없음")
        // 〔검토〕 판 머리글도 없다 — 서명 URL 은 문지기를 지나지 않고(§13-1 #1b), 절대 URL 이 다른 호스트를 가리켜도 판 정보가 새지 않게.
        assertFalse(get.headers.has(SupabaseWorkService.clientHeaderName), "서명 URL GET 에 x-aing-client 없음")
        assertFalse(sign.headers.has(SupabaseWorkService.clientHeaderName), "저장소(/storage/v1) 서명 요청에도 판 머리글 없음")
        router.assertAllRouted()
    }

    // 없으면: 서명 거절(들어오기 전 글 · 차단 사이 · 가린 글)이 일반 실패로 접혀 화면이 '다시' 단추를 띄우고 계속 다시 묻는다.
    @Test
    fun signRefusalsAreTypedSoTheStoreCanPlaceholder(): Unit = runBlocking {
        val path = "$TEAM/$OTHER/$FILE.jpg"
        fun refused(status: Int, body: String) = MockRouter().on(HttpMethod.Post, "/storage/v1/object/sign/team-chat-photos/$path", StubResponse.Json(body, status))
        assertFailsWith<PrivateStorageError.forbidden> { service(refused(403, """{"message":"denied"}""")).fetchGroupChatPhotoData(TOKEN, path) }
        assertFailsWith<PrivateStorageError.objectMissing> { service(refused(404, """{"message":"Object not found"}""")).fetchGroupChatPhotoData(TOKEN, path) }
        assertFailsWith<PrivateStorageError.forbidden> {
            service(refused(400, """{"statusCode":"403","error":"Unauthorized","message":"new row violates row-level security policy"}""")).fetchGroupChatPhotoData(TOKEN, path)
        }
        val plain400 = runCatching { service(refused(400, """{"message":"bad"}""")).fetchGroupChatPhotoData(TOKEN, path) }.exceptionOrNull()
        assertEquals(SupabaseWorkServiceError.InvalidResponse(400), plain400)
    }

    // 없으면: 1:1 모양(두 마디) · 대문자 · 네 마디 경로를 이 버킷에 서명하라고 보낸다.
    @Test
    fun viewingRejectsBadShapesWithoutRequests(): Unit = runBlocking {
        val router = MockRouter()
        for (bad in listOf("$OTHER/$FILE.jpg", "$TEAM/$OTHER/${FILE.uppercase()}.jpg", "$TEAM/$OTHER/x/$FILE.jpg", "$TEAM/../$FILE.jpg")) {
            assertFailsWith<PrivateStorageError.invalidPath>(bad) { service(router).fetchGroupChatPhotoData(TOKEN, bad) }
        }
        assertTrue(router.requests.isEmpty())
    }

    private companion object {
        const val TOKEN = "user-token"
        const val CLIENT_HEADER = "android/10"
        const val TEAM = "11111111-1111-4111-8111-111111111111"
        const val ME = "00000000-0000-4000-8000-0000000000ee"
        const val OTHER = "22222222-2222-4222-8222-222222222222"
        const val FILE = "abcdef12-3456-4789-8abc-def012345678"
    }
}
