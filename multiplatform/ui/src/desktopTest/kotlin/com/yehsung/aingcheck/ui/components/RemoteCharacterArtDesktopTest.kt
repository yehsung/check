// 원본: 없음 — 〔판 14 · A13 눈사람 아잉이〕 원격 그림 캐릭터 초상 창구(받기 한 번 · 조건부 요청 · 200 만 바꾼다 · 404 에 지우지 않는다 · 새 그림이면 경로가 바뀐다).
// 망 · 디스크는 가짜 창구로 — 이 시험은 운영 Storage 를 부르지 않는다.
package com.yehsung.aingcheck.ui.components

import com.yehsung.aingcheck.core.wire.character.RemoteArtCharacters
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class RemoteCharacterArtDesktopTest {
    private val snowman = RemoteArtCharacters.snowman

    /** 가짜 Storage + 디스크. [answer] 는 (경로, 보낸 조건) → 답. */
    private class FakeSource(var answer: (String, RemoteArtValidators?) -> RemoteArtResponse?) : RemoteCharacterArtSource {
        val disk = HashMap<String, ByteArray>()
        val meta = HashMap<String, RemoteArtValidators>()
        val fetches = ArrayList<Pair<String, RemoteArtValidators?>>()

        override suspend fun readCached(folder: String, name: String): ByteArray? = disk["$folder/$name"]

        override suspend fun readValidators(folder: String, name: String): RemoteArtValidators? = meta["$folder/$name"]

        override suspend fun fetch(objectPath: String, validators: RemoteArtValidators?): RemoteArtResponse? {
            fetches += objectPath to validators
            return answer(objectPath, validators)
        }

        override suspend fun writeCache(folder: String, name: String, bytes: ByteArray, validators: RemoteArtValidators) {
            disk["$folder/$name"] = bytes
            meta["$folder/$name"] = validators
        }
    }

    /** 바이트 첫 값으로 크기를 정하는 가짜 디코드(1 = 512 정사각 · 2 = 512×400 · 그 밖 = 못 읽음). */
    private val fakeDecode: suspend (ByteArray) -> Pair<Int, Int>? = { bytes ->
        when (bytes.firstOrNull()?.toInt()) {
            1 -> 512 to 512
            2 -> 512 to 400
            else -> null
        }
    }

    private fun art() = RemoteCharacterArt(listOf(snowman.id), fakeDecode)

    /** 앱 수명 범위 대역 — 시험 스케줄러 위(backgroundScope 의 일은 advanceUntilIdle 이 돌리지 않는다). */
    private fun TestScope.appScope(): CoroutineScope = CoroutineScope(coroutineContext.minusKey(Job) + SupervisorJob())

    private val neutral = "files/characters/aing_snowman/portrait-neutral.png"

    @Test
    fun onlyTheRemoteCharactersPortraitPathsAreItsOwn() {
        val art = art()
        assertEquals(neutral, art.portraitPath(snowman.id, CharacterExpression.Neutral), "받기 전에는 번들 꼴 그대로")
        assertEquals(RemoteCharacterArt.Portrait(snowman, CharacterExpression.Neutral), art.parse(neutral))
        assertEquals(RemoteCharacterArt.Portrait(snowman, CharacterExpression.Negative), art.parse("files/characters/aing_snowman/portrait-negative.png?r=3"))
        assertNull(art.parse("files/characters/aing_reindeer/portrait-neutral.png"), "순록은 번들 그림")
        assertNull(art.parse("files/characters/aing_snowman/portrait-happy.png"), "모르는 표정")
        assertNull(art.parse("files/art/stage-aing_snowman-neutral.png"), "무대 그림 경로는 맡지 않는다")
        assertNull(RemoteCharacterArt(emptyList()).parse(neutral), "그리는 코드가 없는 플랫폼(데스크톱)")
    }

    @Test
    fun withoutASourceNothingIsFetchedAndTheCallerFallsBackToAing() = runTest {
        val art = art()
        assertNull(art.cachedBytes(art.parse(neutral)!!), "받기 · 디스크를 넣지 않은 실행(시험 · 데스크톱) — 부르는 쪽이 아잉 기본 초상")
        assertEquals(0, art.revision)
    }

    @Test
    fun storage404KeepsTheAingFallbackAndAsksOnlyOncePerRun() = runTest {
        val source = FakeSource { _, _ -> RemoteArtResponse(404, "{\"error\":\"not_found\"}".encodeToByteArray(), null, null) }
        val art = art()
        art.install(source, appScope())
        assertEquals(emptyList(), source.fetches, "아무도 그리지 않으면 요청 0(지금 서버는 눈사람 칸을 싣지 않는다)")
        assertNull(art.cachedBytes(art.parse(neutral)!!))
        advanceUntilIdle()
        assertEquals(listOf("game-art/snowman/neutral.png", "game-art/snowman/negative.png"), source.fetches.map { it.first })
        assertNull(art.cachedBytes(art.parse("files/characters/aing_snowman/portrait-negative.png")!!))
        advanceUntilIdle()
        assertEquals(2, source.fetches.size, "실행에 한 번 — 다시 그려도 또 묻지 않는다")
        assertEquals(0, art.revision)
        assertEquals(neutral, art.portraitPath(snowman.id, CharacterExpression.Neutral))
    }

    @Test
    fun a200ReplacesTheCacheBumpsThePathAndTheNextRunAsksConditionally() = runTest {
        val picture = byteArrayOf(1, 7, 7)
        val source = FakeSource { _, _ -> RemoteArtResponse(200, picture, "\"e1\"", "Mon, 11 Jan 2027 00:00:00 GMT") }
        val art = art()
        art.install(source, appScope())
        art.cachedBytes(art.parse(neutral)!!)
        advanceUntilIdle()
        assertEquals(1, art.revision, "두 장을 받아도 한 번 올린다")
        assertEquals("$neutral?r=1", art.portraitPath(snowman.id, CharacterExpression.Neutral), "경로가 바뀌어 그림 캐시들이 새 그림을 읽는다")
        val portrait = assertNotNull(art.parse("$neutral?r=1"))
        assertContentEquals(picture, art.cachedBytes(portrait))
        assertEquals(RemoteArtValidators("\"e1\"", "Mon, 11 Jan 2027 00:00:00 GMT"), source.meta["snowman/neutral"])
        assertTrue(source.fetches.all { it.second == null }, "캐시가 없던 첫 받기는 조건 없이")

        // 다음 실행(같은 디스크) — 조건부 요청 → 304 면 그대로.
        source.answer = { _, _ -> RemoteArtResponse(304, ByteArray(0), null, null) }
        val next = art()
        next.install(source, appScope())
        assertContentEquals(picture, next.cachedBytes(next.parse(neutral)!!), "받아 둔 그림을 바로 그린다")
        advanceUntilIdle()
        assertEquals(RemoteArtValidators("\"e1\"", "Mon, 11 Jan 2027 00:00:00 GMT"), source.fetches.last().second, "If-None-Match · If-Modified-Since")
        assertEquals(0, next.revision)

        // 그다음 실행 — 대표가 그림을 지웠다(404): 받아 둔 그림을 지우지 않는다.
        source.answer = { _, _ -> RemoteArtResponse(404, ByteArray(0), null, null) }
        val third = art()
        third.install(source, appScope())
        third.cachedBytes(third.parse(neutral)!!)
        advanceUntilIdle()
        assertContentEquals(picture, source.disk["snowman/neutral"])
        assertEquals(0, third.revision)
    }

    @Test
    fun aBrokenOrNonSquarePictureNeverReplacesTheCache() = runTest {
        for (body in listOf(byteArrayOf(2, 0), byteArrayOf(9, 9), ByteArray(0))) {
            val source = FakeSource { _, _ -> RemoteArtResponse(200, body, "\"x\"", null) }
            val art = art()
            art.install(source, appScope())
            art.cachedBytes(art.parse(neutral)!!)
            advanceUntilIdle()
            assertTrue(source.disk.isEmpty(), "본문 ${body.toList()} — 쓰지 않는다")
            assertEquals(0, art.revision)
        }
        val failing = FakeSource { _, _ -> null } // 망 실패
        val art = art()
        art.install(failing, appScope())
        assertNull(art.cachedBytes(art.parse(neutral)!!))
        advanceUntilIdle()
        assertFalse(art.revision > 0)
    }
}
