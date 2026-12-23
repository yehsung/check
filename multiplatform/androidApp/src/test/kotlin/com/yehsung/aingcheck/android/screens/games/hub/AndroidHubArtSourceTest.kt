// 원본: 없음 — 〔판 14 · B9〕 게임 칸 그림 받기 · 디스크(AndroidHubArtSource). 공개 Storage 주소(game-art/hub/<artKey>.webp) · 조건부 요청 머리글 ·
// 실패는 null · 캐시 파일과 메타가 다음 실행에 그대로 읽히고 지우기로 사라진다. 망은 MockEngine — 운영 Storage 를 부르지 않는다.
package com.yehsung.aingcheck.android.screens.games.hub

import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubArtValidators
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

class AndroidHubArtSourceTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private val project = "https://project.example.invalid"
    private val requests = ArrayList<HttpRequestData>()

    private fun source(dir: File, engine: MockEngine) = AndroidHubArtSource({ HttpClient(engine) }, project, dir)

    @Test
    fun itAsksThePublicHubObjectWithTheValidatorsItWasGiven() = runBlocking {
        val webp = byteArrayOf(9, 8, 7)
        val engine = MockEngine { request ->
            requests += request
            respond(webp, HttpStatusCode.OK, headersOf("ETag" to listOf("\"e2\""), "Last-Modified" to listOf("Fri, 11 Dec 2026 00:00:00 GMT")))
        }
        val src = source(tmp.newFolder("hub"), engine)
        val first = src.fetch("chess", null)!!
        assertEquals("$project/storage/v1/object/public/game-art/hub/chess.webp", requests[0].url.toString())
        assertNull("캐시가 없던 첫 받기는 조건 없이", requests[0].headers["If-None-Match"])
        assertEquals(200, first.status)
        assertArrayEquals(webp, first.bytes)
        assertEquals("\"e2\"", first.etag)
        assertEquals("Fri, 11 Dec 2026 00:00:00 GMT", first.lastModified)

        src.fetch("tetris", GamesHubArtValidators("\"e1\"", "Thu, 10 Dec 2026 00:00:00 GMT"))
        assertEquals("$project/storage/v1/object/public/game-art/hub/tetris.webp", requests[1].url.toString())
        assertEquals("\"e1\"", requests[1].headers["If-None-Match"])
        assertEquals("Thu, 10 Dec 2026 00:00:00 GMT", requests[1].headers["If-Modified-Since"])
    }

    @Test
    fun a400ComesBackAsA400AndANetworkFailureAsNull() = runBlocking {
        val missing = source(tmp.newFolder("a"), MockEngine { respond("{\"statusCode\":\"404\",\"error\":\"not_found\"}", HttpStatusCode.BadRequest) })
        assertEquals(400, missing.fetch("chess", null)!!.status)
        val broken = source(tmp.newFolder("b"), MockEngine { throw IOException("끊김") })
        assertNull("망 실패 = null(칸은 앱 안 그림)", broken.fetch("chess", null))
    }

    @Test
    fun theCacheSurvivesToTheNextRunAndClearsCleanly() = runBlocking {
        val dir = File(tmp.root, "check.game-art/hub")
        val never = MockEngine { error("디스크만 쓴다 — 망 요청 0") }
        val src = source(dir, never)
        assertNull(src.readCached("chess"))
        assertNull(src.readValidators("chess"))
        val webp = byteArrayOf(1, 2, 3, 4)
        src.writeCache("chess", webp, GamesHubArtValidators("\"e1\"", null))
        assertTrue(File(dir, "chess.webp").isFile)
        assertFalse("반쪽 파일이 남지 않는다", File(dir, "chess.tmp").exists())

        val nextRun = source(dir, never)
        assertArrayEquals(webp, nextRun.readCached("chess"))
        assertEquals(GamesHubArtValidators("\"e1\"", null), nextRun.readValidators("chess"))
        assertNull("다른 그림은 따로", nextRun.readCached("tetris"))

        nextRun.clearCache("chess")
        assertNull(nextRun.readCached("chess"))
        assertNull(nextRun.readValidators("chess"))
        assertEquals("check.game-art/hub", AndroidHubArtSource.CACHE_DIR)
    }
}
