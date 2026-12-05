// 계약: server-contract.md §1-11 avatars · §3-1 아바타 PATCH · §13-1 #1b(저장소는 판 머리글 없음) · §13-7(avatar_folder) · 서버 초안 g1_01 (g1)
// 〔판 10 · WP-09〕 새 경로 아바타 길: 올리기(경로 소문자 · image/jpeg · x-upsert 없음) → 서버 avatar_url 읽기 → PATCH 값 → '내 폴더 안'일 때만 옛 파일
// 지우기 · 403 안전망 · 되돌리기 · 계정 삭제 전 단계를 스텁 엔진으로 잰다(망 0).
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.WireTextRules
import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.respond
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.content.OutgoingContent
import io.ktor.http.headersOf
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class AvatarFolderRpcTest {
    private class Seen(val method: String, val path: String, val query: List<Pair<String, String>>, val headers: Map<String, List<String>>, val contentType: String?, val body: String) {
        val key: String get() = "$method $path"
        fun has(name: String): Boolean = headers.keys.any { it.equals(name, ignoreCase = true) }
        fun header(name: String): String? = headers.entries.firstOrNull { it.key.equals(name, ignoreCase = true) }?.value?.single()
    }

    /** "METHOD /path" → 응답(상태, 본문). 없는 열쇠는 418 로 끊고 [unrouted] 에 남긴다. */
    private class Server(private val routes: Map<String, Pair<Int, String>>) {
        val seen = mutableListOf<Seen>()
        val unrouted = mutableListOf<String>()
        val engine = MockEngine { request ->
            val content = request.body as? OutgoingContent.ByteArrayContent
            val entry = Seen(
                request.method.value, request.url.encodedPath,
                request.url.parameters.entries().flatMap { (k, vs) -> vs.map { k to it } },
                request.headers.entries().associate { it.key to it.value },
                content?.contentType?.toString(), content?.bytes()?.decodeToString() ?: "",
            )
            synchronized(this@Server) { seen += entry }
            val (status, body) = routes[entry.key] ?: (418 to """{"message":"unrouted"}""").also { synchronized(this@Server) { unrouted += entry.key } }
            respond(body, HttpStatusCode.fromValue(status), headersOf(HttpHeaders.ContentType, "application/json"))
        }
        val keys: List<String> get() = seen.map { it.key }
    }

    private object NoText : WireTextRules {
        override fun sanitized(raw: String): String = raw
        override fun hasVisibleContent(text: String): Boolean = text.isNotEmpty()
        override fun statusMessageSanitized(raw: String): String = raw
    }

    private fun service(server: Server) = SupabaseWorkService(
        PROJECT, "anon", HttpClient(server.engine) { SupabaseWorkService.clientConfig(this) },
        { SwiftDate(1_789_621_500.0) }, NoText, clientHeader = "android/10", newUUIDString = { "ABCDEF12-0000-4000-8000-000000000000" },
    )

    private fun currentAvatar(url: String?): Pair<Int, String> = 200 to (if (url == null) """[{"avatar_url":null}]""" else """[{"avatar_url":"$url"}]""")

    private fun uploadRoutes(previous: Pair<Int, String>, deleteOld: Pair<Int, String> = 200 to "{}") = mapOf(
        "POST $NEW_OBJECT" to (200 to """{"Key":"avatars/$ME/$FILE.jpg"}"""),
        "GET /rest/v1/profiles" to previous,
        "PATCH /rest/v1/profiles" to (204 to ""),
        "DELETE $OLD_OBJECT" to deleteOld,
    )

    // 없으면: 대문자 uuid 로 올려 403 · x-upsert 로 남의 시도를 덮음 · 판 머리글이 저장소로 샘 · PATCH 가 옛 주소 꼴(`?v=`)로 감 ·
    // 옛 폴더 파일이 하루 넘게 공개 주소로 남음 · PATCH 전에 옛 파일을 지워 잠깐 얼굴이 깨짐.
    @Test
    fun uploadGoesToLowercaseFolderThenPatchesThenDeletesTheOldFolderFile(): Unit = runBlocking {
        val server = Server(uploadRoutes(currentAvatar("$PUBLIC/$OLD_PATH")))
        val url = service(server).uploadFolderAvatar(TOKEN, ME.uppercase(), byteArrayOf(1, 2, 3), FILE.uppercase())
        assertEquals("$PUBLIC/$ME/$FILE.jpg", url, "꼬리 ?v= 없음 — 주소가 매번 새것")
        assertEquals(listOf("POST $NEW_OBJECT", "GET /rest/v1/profiles", "PATCH /rest/v1/profiles", "DELETE $OLD_OBJECT"), server.keys)
        val (post, get, patch, delete) = server.seen
        assertEquals("image/jpeg", post.contentType)
        assertFalse(post.has("x-upsert"), "덮어쓰기 금지 — 매번 새 경로")
        assertEquals("Bearer $TOKEN", post.header("Authorization"))
        assertNull(post.header(SupabaseWorkService.clientHeaderName), "저장소에는 판 머리글을 싣지 않는다")
        assertEquals(listOf("id" to "eq.${ME.uppercase()}", "select" to "avatar_url"), get.query)
        assertEquals("""{"avatar_url":"$PUBLIC/$ME/$FILE.jpg"}""", patch.body)
        assertEquals("return=minimal", patch.header("Prefer"))
        assertEquals("android/10", patch.header(SupabaseWorkService.clientHeaderName))
        assertNull(delete.header(SupabaseWorkService.clientHeaderName))
        assertTrue(server.unrouted.isEmpty())
    }

    // 없으면: 옛 `<uid>.jpg`(아직 서버가 옮기지 않은 판 9 사진) · 남의 폴더 · 모르는 주소 · 사진 없음에서 엉뚱한 파일을 지운다.
    @Test
    fun oldFileIsDeletedOnlyWhenItIsInsideMyFolder(): Unit = runBlocking {
        val other = "bb000000-0000-4000-8000-0000000000b2"
        val keep = listOf(
            "$PUBLIC/$ME.jpg?v=1789621500000-ABCDEF12" to "옛 경로",
            "$PUBLIC/$other/$OLD_FILE.jpg" to "남의 폴더",
            "https://example.com/me.jpg" to "모르는 주소",
            "$PUBLIC/$ME/$FILE.jpg" to "방금 올린 그 파일",
            null to "사진 없음",
        )
        for ((previous, why) in keep) {
            val server = Server(uploadRoutes(currentAvatar(previous)))
            service(server).uploadFolderAvatar(TOKEN, ME, byteArrayOf(1), FILE)
            assertEquals(0, server.seen.count { it.method == "DELETE" }, why)
            assertEquals(listOf("POST $NEW_OBJECT", "GET /rest/v1/profiles", "PATCH /rest/v1/profiles"), server.keys, why)
        }
    }

    // 없으면: 옛 값 읽기 · 옛 파일 지우기가 실패했다고 올리기 전체가 실패로 보여 사용자가 같은 사진을 또 올린다.
    @Test
    fun oldValueReadAndOldFileDeletionAreBestEffort(): Unit = runBlocking {
        val readFails = Server(uploadRoutes(500 to """{"message":"boom"}"""))
        assertEquals("$PUBLIC/$ME/$FILE.jpg", service(readFails).uploadFolderAvatar(TOKEN, ME, byteArrayOf(1), FILE))
        assertEquals(0, readFails.seen.count { it.method == "DELETE" }, "모르면 지우지 않는다")
        assertEquals(1, readFails.seen.count { it.method == "PATCH" })

        val deleteFails = Server(uploadRoutes(currentAvatar("$PUBLIC/$OLD_PATH"), deleteOld = 500 to """{"message":"boom"}"""))
        assertEquals("$PUBLIC/$ME/$FILE.jpg", service(deleteFails).uploadFolderAvatar(TOKEN, ME, byteArrayOf(1), FILE))
        assertEquals("DELETE $OLD_OBJECT", deleteFails.keys.last())
    }

    // 없으면: legacy 서버가 문을 잘못 열었을 때(정책 없음) 사진을 못 바꾼다 · group 모드에서도 거둬진 옛 길로 접는다 · 403 아닌 실패까지 옛 길로 샌다.
    @Test
    fun forbiddenFolderUploadFallsBackToTheLegacyPathOnlyWhenAsked(): Unit = runBlocking {
        val rls = 400 to """{"statusCode":"403","error":"Unauthorized","message":"new row violates row-level security policy"}"""
        for (refusal in listOf(rls, 403 to """{"message":"forbidden"}""")) {
            val server = Server(
                mapOf(
                    "POST $NEW_OBJECT" to refusal,
                    "POST $LEGACY_OBJECT" to (200 to "{}"),
                    "PATCH /rest/v1/profiles" to (204 to ""),
                ),
            )
            val url = service(server).uploadFolderAvatar(TOKEN, ME, byteArrayOf(1), FILE, legacyFallbackOn403 = true)
            assertEquals(listOf("POST $NEW_OBJECT", "POST $LEGACY_OBJECT", "PATCH /rest/v1/profiles"), server.keys, "한 번만 접는다")
            assertEquals("true", server.seen[1].header("x-upsert"), "옛 길은 판 9 그대로(덮어쓰기)")
            assertTrue(url.startsWith("$PUBLIC/$ME.jpg?v="), url)
        }

        val noFallback = Server(mapOf("POST $NEW_OBJECT" to rls))
        assertFailsWith<Exception> { service(noFallback).uploadFolderAvatar(TOKEN, ME, byteArrayOf(1), FILE, legacyFallbackOn403 = false) }
        assertEquals(listOf("POST $NEW_OBJECT"), noFallback.keys, "group 모드: 접지 않고 실패")

        val serverDown = Server(mapOf("POST $NEW_OBJECT" to (503 to """{"message":"down"}""")))
        assertFailsWith<Exception> { service(serverDown).uploadFolderAvatar(TOKEN, ME, byteArrayOf(1), FILE, legacyFallbackOn403 = true) }
        assertEquals(listOf("POST $NEW_OBJECT"), serverDown.keys, "403 이 아니면 옛 길로 가지 않는다")
    }

    private fun removalRoutes(
        current: Pair<Int, String>,
        folder: Pair<Int, String> = 200 to "{}",
        legacy: Pair<Int, String> = 200 to "{}",
        legacyPublic: Pair<Int, String>? = 404 to "",
    ) = buildMap {
        put("GET /rest/v1/profiles", current)
        put("DELETE $OLD_OBJECT", folder)
        put("DELETE $LEGACY_OBJECT", legacy)
        put("PATCH /rest/v1/profiles", 204 to "")
        if (legacyPublic != null) put("HEAD $LEGACY_PUBLIC", legacyPublic)
    }

    // 없으면: 되돌리기가 옛 `<uid>.jpg` 만 지워 폴더의 얼굴이 공개 주소로 남는데 "되돌렸어요"라고 말한다.
    @Test
    fun removalDeletesTheCurrentFolderFileAndJudgesByIt(): Unit = runBlocking {
        val ok = Server(removalRoutes(currentAvatar("$PUBLIC/$OLD_PATH")))
        assertEquals(AvatarRemovalOutcome.removed, service(ok).removeFolderAvatar(TOKEN, ME))
        assertEquals(listOf("GET /rest/v1/profiles", "DELETE $OLD_OBJECT", "DELETE $LEGACY_OBJECT", "PATCH /rest/v1/profiles", "HEAD $LEGACY_PUBLIC"), ok.keys)
        assertEquals("""{"avatar_url":null}""", ok.seen.single { it.method == "PATCH" }.body, "키를 빼지 않고 null")

        val folderLeft = Server(removalRoutes(currentAvatar("$PUBLIC/$OLD_PATH"), folder = 500 to """{"message":"boom"}"""))
        assertEquals(AvatarRemovalOutcome.tableClearedFileLeft, service(folderLeft).removeFolderAvatar(TOKEN, ME))
        assertEquals(1, folderLeft.seen.count { it.method == "PATCH" }, "표는 어느 쪽이든 비운다")

        // 〔검토 고침〕 지금 사진이 폴더여도 옛 `<uid>.jpg` 결과는 판정에 든다 — 옛 파일은 주소를 지어낼 수 있는 얼굴이고(SF-04), 표를 null 로 비우면
        // 서버 청소(옛 파일은 avatar_url 이 폴더로 옮겨 갔을 때만 지움 — g1_06 ①)도 다시는 안 치운다. 폴더 파일을 지웠다고 "되돌렸어요"라고 말하면 안 된다.
        // 없는 파일은 Storage 가 정책보다 먼저 404 not_found 로 답하므로(gone) 켜는 날 뒤(옛 쓰기 정책 거둠)에도 사진이 없는 사람은 그대로 removed 다.
        val legacyLeft = Server(removalRoutes(currentAvatar("$PUBLIC/$OLD_PATH"), legacy = 500 to """{"message":"boom"}"""))
        assertEquals(AvatarRemovalOutcome.tableClearedFileLeft, service(legacyLeft).removeFolderAvatar(TOKEN, ME))
        assertEquals(listOf("GET /rest/v1/profiles", "DELETE $OLD_OBJECT", "DELETE $LEGACY_OBJECT", "PATCH /rest/v1/profiles"), legacyLeft.keys)
        val legacyRefused = Server(removalRoutes(currentAvatar("$PUBLIC/$OLD_PATH"), legacy = 403 to """{"message":"forbidden"}"""))
        assertEquals(AvatarRemovalOutcome.tableClearedFileLeft, service(legacyRefused).removeFolderAvatar(TOKEN, ME))
        val legacyMissing = Server(
            removalRoutes(currentAvatar("$PUBLIC/$OLD_PATH"), legacy = 400 to """{"statusCode":"404","error":"not_found","message":"Object not found"}"""),
        )
        assertEquals(AvatarRemovalOutcome.removed, service(legacyMissing).removeFolderAvatar(TOKEN, ME), "옛 파일이 없으면(404) 폴더 결과대로")
    }

    // 없으면: 판 9 사진(옛 경로) · 사진 없음에서 판정이 판 9 와 달라지거나, 남의 폴더 파일을 지운다 · 어디 있는지 모르는데 지웠다고 말한다.
    @Test
    fun removalWithoutAFolderFileBehavesLikePan9AndNeverTouchesOtherFolders(): Unit = runBlocking {
        val other = "bb000000-0000-4000-8000-0000000000b2"
        for (current in listOf("$PUBLIC/$ME.jpg?v=1-AB", null, "$PUBLIC/$other/$OLD_FILE.jpg")) {
            val gone = Server(removalRoutes(currentAvatar(current)))
            assertEquals(AvatarRemovalOutcome.removed, service(gone).removeFolderAvatar(TOKEN, ME), "$current")
            assertEquals(listOf("GET /rest/v1/profiles", "DELETE $LEGACY_OBJECT", "PATCH /rest/v1/profiles", "HEAD $LEGACY_PUBLIC"), gone.keys, "$current")
            val left = Server(removalRoutes(currentAvatar(current), legacy = 500 to """{"message":"boom"}"""))
            assertEquals(AvatarRemovalOutcome.tableClearedFileLeft, service(left).removeFolderAvatar(TOKEN, ME), "$current")
        }
        val unknown = Server(removalRoutes(500 to """{"message":"boom"}"""))
        assertFailsWith<Exception> { service(unknown).removeFolderAvatar(TOKEN, ME) }
        assertEquals(listOf("GET /rest/v1/profiles"), unknown.keys, "모르면 지우지도 비우지도 않는다(실패 문구)")
    }

    // 〔판 13 · 아이폰 1.0.23 과 맞춤〕 없으면: 12-01 전 옛 경로 사진(`<uid>.jpg`)은 켜는 날부터 앱이 지울 수도 볼 수도 없어 Storage 가 not_found 로
    // 답하는데, 그것을 '없다'로 읽어 "되돌렸어요"라고 말한다 — 파일은 공개 주소에 그대로 남는다(거짓 성공). 공개 주소 HEAD 로 한 번 더 본다.
    @Test
    fun legacyNotFoundIsCheckedAgainstThePublicAddress(): Unit = runBlocking {
        val notFound = 400 to """{"statusCode":"404","error":"not_found","message":"Object not found"}"""
        for (current in listOf("$PUBLIC/$ME.jpg?v=1-AB", "$PUBLIC/$OLD_PATH")) {
            // 정책이 못 보게 해서 not_found 지만 공개 주소엔 있다 — 남았다.
            val stillPublic = Server(removalRoutes(currentAvatar(current), legacy = notFound, legacyPublic = 200 to ""))
            assertEquals(AvatarRemovalOutcome.tableClearedFileLeft, service(stillPublic).removeFolderAvatar(TOKEN, ME), "$current")
            assertEquals(1, stillPublic.seen.count { it.method == "PATCH" }, "표는 비운다(사진은 기본 캐릭터로)")
            val head = stillPublic.seen.single { it.method == "HEAD" }
            assertEquals("Bearer anon", head.header("Authorization"), "공개 주소 확인에 로그인 토큰을 싣지 않는다")
            assertEquals(emptyList(), stillPublic.unrouted)
        }
        // 공개 주소에도 없다(404 · 빈 400 · not_found 본문) — 정말 지워졌다.
        for (gone in listOf(404 to "", 400 to "", 400 to """{"statusCode":"404","error":"not_found"}""")) {
            val s = Server(removalRoutes(currentAvatar("$PUBLIC/$ME.jpg?v=1"), legacy = notFound, legacyPublic = gone))
            assertEquals(AvatarRemovalOutcome.removed, service(s).removeFolderAvatar(TOKEN, ME), "$gone")
        }
        // 확인이 안 되면(그 밖 상태 · 길 없음) 남았다고 본다 — 모를 때는 지웠다고 말하지 않는다.
        for (unknown in listOf<Pair<Int, String>?>(500 to """{"message":"boom"}""", 403 to "", null)) {
            val s = Server(removalRoutes(currentAvatar("$PUBLIC/$ME.jpg?v=1"), legacy = notFound, legacyPublic = unknown))
            assertEquals(AvatarRemovalOutcome.tableClearedFileLeft, service(s).removeFolderAvatar(TOKEN, ME), "$unknown")
        }
        // DELETE 가 이미 '남았다'면 HEAD 를 부르지 않는다(답이 같다).
        val deleteLeft = Server(removalRoutes(currentAvatar("$PUBLIC/$ME.jpg?v=1"), legacy = 500 to """{"message":"boom"}"""))
        assertEquals(AvatarRemovalOutcome.tableClearedFileLeft, service(deleteLeft).removeFolderAvatar(TOKEN, ME))
        assertEquals(0, deleteLeft.seen.count { it.method == "HEAD" })
    }

    // 없으면: 탈퇴 뒤에도 폴더의 얼굴이 청소(매일)까지 공개 주소로 보인다 · 이 단계의 실패가 계정 삭제를 막는다 · 폴더 밖을 지운다.
    @Test
    fun accountDeletionStepDeletesOnlyMyFolderFileAndNeverThrows(): Unit = runBlocking {
        val folder = Server(removalRoutes(currentAvatar("$PUBLIC/$OLD_PATH")))
        service(folder).deleteFolderAvatarIfAny(TOKEN, ME)
        assertEquals(listOf("GET /rest/v1/profiles", "DELETE $OLD_OBJECT"), folder.keys)
        assertEquals("Bearer $TOKEN", folder.seen.last().header("Authorization"))

        for (current in listOf("$PUBLIC/$ME.jpg?v=1", null)) {
            val none = Server(removalRoutes(currentAvatar(current)))
            service(none).deleteFolderAvatarIfAny(TOKEN, ME)
            assertEquals(listOf("GET /rest/v1/profiles"), none.keys, "$current")
        }
        val readFails = Server(removalRoutes(500 to """{"message":"boom"}"""))
        service(readFails).deleteFolderAvatarIfAny(TOKEN, ME)
        assertEquals(listOf("GET /rest/v1/profiles"), readFails.keys)
        val deleteFails = Server(removalRoutes(currentAvatar("$PUBLIC/$OLD_PATH"), folder = 500 to """{"message":"boom"}"""))
        service(deleteFails).deleteFolderAvatarIfAny(TOKEN, ME)
        assertEquals("DELETE $OLD_OBJECT", deleteFails.keys.last())
    }

    private companion object {
        const val PROJECT = "https://golden.invalid"
        const val PUBLIC = "$PROJECT/storage/v1/object/public/avatars"
        const val TOKEN = "user-token"
        const val ME = "aa000000-0000-4000-8000-0000000000a1"
        const val FILE = "abcdef12-0000-4000-8000-000000000000"
        const val OLD_FILE = "0ld00000-0000-4000-8000-000000000000"
        const val OLD_PATH = "$ME/$OLD_FILE.jpg"
        const val NEW_OBJECT = "/storage/v1/object/avatars/$ME/$FILE.jpg"
        const val OLD_OBJECT = "/storage/v1/object/avatars/$OLD_PATH"
        const val LEGACY_OBJECT = "/storage/v1/object/avatars/$ME.jpg"
        const val LEGACY_PUBLIC = "/storage/v1/object/public/avatars/$ME.jpg"
    }
}
