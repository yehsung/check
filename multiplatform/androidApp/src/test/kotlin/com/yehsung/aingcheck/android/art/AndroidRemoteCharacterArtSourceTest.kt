// 원본: 없음 — 〔판 14 · A13 눈사람 아잉이〕 Android 원격 그림 받기 · 디스크(AndroidRemoteCharacterArtSource).
// 공개 Storage 주소 · 조건부 요청 머리글 · 실패는 null · 캐시 파일과 메타가 다음 실행에 그대로 읽힌다. 망은 MockEngine — 운영 Storage 를 부르지 않는다.
package com.yehsung.aingcheck.android.art

import com.yehsung.aingcheck.ui.components.RemoteArtValidators
import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.respond
import io.ktor.client.request.HttpRequestData
import io.ktor.http.HttpStatusCode
import io.ktor.http.headersOf
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException

class AndroidRemoteCharacterArtSourceTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private val project = "https://project.example.invalid"
    private val requests = ArrayList<HttpRequestData>()

    private fun source(root: File, engine: MockEngine) = AndroidRemoteCharacterArtSource({ HttpClient(engine) }, project, root)

    @Test
    fun itAsksThePublicStorageObjectWithTheValidatorsItWasGiven() = runBlocking {
        val png = byteArrayOf(9, 8, 7)
        val engine = MockEngine { request ->
            requests += request
            respond(png, HttpStatusCode.OK, headersOf("ETag" to listOf("\"e2\""), "Last-Modified" to listOf("Tue, 12 Jan 2027 00:00:00 GMT")))
        }
        val src = source(tmp.newFolder("check.game-art"), engine)
        val first = src.fetch("game-art/snowman/neutral.png", null)!!
        assertEquals("$project/storage/v1/object/public/game-art/snowman/neutral.png", requests[0].url.toString())
        assertNull("캐시가 없던 첫 받기는 조건 없이", requests[0].headers["If-None-Match"])
        assertNull(requests[0].headers["If-Modified-Since"])
        assertEquals(200, first.status)
        assertArrayEquals(png, first.bytes)
        assertEquals("\"e2\"", first.etag)
        assertEquals("Tue, 12 Jan 2027 00:00:00 GMT", first.lastModified)

        src.fetch("game-art/snowman/negative.png", RemoteArtValidators("\"e1\"", "Mon, 11 Jan 2027 00:00:00 GMT"))
        assertEquals("\"e1\"", requests[1].headers["If-None-Match"])
        assertEquals("Mon, 11 Jan 2027 00:00:00 GMT", requests[1].headers["If-Modified-Since"])
    }

    @Test
    fun a404ComesBackAsA404AndANetworkFailureAsNull() = runBlocking {
        val notFound = source(tmp.newFolder("a"), MockEngine { respond("{\"error\":\"not_found\"}", HttpStatusCode.NotFound) })
        assertEquals(404, notFound.fetch("game-art/snowman/neutral.png", null)!!.status)
        val broken = source(tmp.newFolder("b"), MockEngine { throw IOException("끊김") })
        assertNull("망 실패 = null(화면은 아잉 기본 초상)", broken.fetch("game-art/snowman/neutral.png", null))
    }

    @Test
    fun theCacheAndItsValidatorsSurviveToTheNextRun() = runBlocking {
        val root = File(tmp.root, "check.game-art")
        val never = MockEngine { error("디스크만 쓴다 — 망 요청 0") }
        val src = source(root, never)
        assertNull(src.readCached("snowman", "neutral"))
        assertNull(src.readValidators("snowman", "neutral"))
        val png = byteArrayOf(1, 2, 3, 4)
        src.writeCache("snowman", "neutral", png, RemoteArtValidators("\"e1\"", null))
        assertTrue(File(root, "snowman/neutral.png").isFile)
        assertFalse("반쪽 파일이 남지 않는다", File(root, "snowman/neutral.tmp").exists())

        val nextRun = source(root, never)
        assertArrayEquals(png, nextRun.readCached("snowman", "neutral"))
        assertEquals(RemoteArtValidators("\"e1\"", null), nextRun.readValidators("snowman", "neutral"), "빈 줄은 null")
        assertNull("다른 표정은 따로", nextRun.readCached("snowman", "negative"))

        val newer = byteArrayOf(5, 6)
        nextRun.writeCache("snowman", "neutral", newer, RemoteArtValidators(null, "Tue, 12 Jan 2027 00:00:00 GMT"))
        assertArrayEquals("덮어쓴다", newer, nextRun.readCached("snowman", "neutral"))
        assertEquals(RemoteArtValidators(null, "Tue, 12 Jan 2027 00:00:00 GMT"), nextRun.readValidators("snowman", "neutral"))
    }

    private fun assertEquals(expected: Any?, actual: Any?, message: String) = assertEquals(message, expected, actual)
}
