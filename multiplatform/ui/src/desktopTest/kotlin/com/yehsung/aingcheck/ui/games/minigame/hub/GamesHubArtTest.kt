// 원본: 없음 — 〔판 14 · B9〕 게임 칸 그림을 서버에서 받기(GAMES-HUB §6-4 C · behavior-1208 B9 동작 시험 "서버 없음/400 → 앱 안 그림 · 새 그림 → 바뀜").
// 받기 · 디스크를 가짜로 바꿔 값으로 잰다(망 0). 칸 그리기는 받은 그림이 앱 안 그림을 덮는지 픽셀로 잰다(옛 길이면 칸이 늘 앱 안 그림이라 빨강).
package com.yehsung.aingcheck.ui.games.minigame.hub

import com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.TestScope
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

private fun solid(side: Int, color: Color, height: Int = side): ImageBitmap = ImageBitmap(side, height).also { image ->
    Canvas(image).drawRect(Rect(0f, 0f, side.toFloat(), height.toFloat()), Paint().apply { this.color = color })
}

private val red = solid(512, Color.Red)
private val blue = solid(1024, Color.Blue)
private val wide = solid(1024, Color.Green, height = 512)
private val tiny = solid(128, Color.Green)

/** 바이트 첫 값으로 그림을 고르는 가짜 디코더(1 = 빨강 512 · 2 = 파랑 1024 · 3 = 가로로 긴 · 4 = 너무 작음 · 그 밖 = 못 읽음). */
private fun fakeDecode(bytes: ByteArray): ImageBitmap? = when (bytes.firstOrNull()?.toInt()) {
    1 -> red
    2 -> blue
    3 -> wide
    4 -> tiny
    else -> null
}

private class FakeHubSource(
    val cache: MutableMap<String, ByteArray> = mutableMapOf(),
    val replies: MutableMap<String, GamesHubArtResponse?> = mutableMapOf(),
) : GamesHubArtSource {
    val validators = mutableMapOf<String, GamesHubArtValidators>()
    val sent = mutableListOf<Pair<String, GamesHubArtValidators?>>()
    val cleared = mutableListOf<String>()

    override suspend fun readCached(artKey: String): ByteArray? = cache[artKey]
    override suspend fun readValidators(artKey: String): GamesHubArtValidators? = validators[artKey]
    override suspend fun fetch(artKey: String, validators: GamesHubArtValidators?): GamesHubArtResponse? {
        sent += artKey to validators
        return replies[artKey]
    }
    override suspend fun writeCache(artKey: String, bytes: ByteArray, validators: GamesHubArtValidators) {
        cache[artKey] = bytes
        this.validators[artKey] = validators
    }
    override suspend fun clearCache(artKey: String) {
        cache.remove(artKey)
        validators.remove(artKey)
        cleared += artKey
    }
}

private fun ok(first: Int, etag: String = "\"e$first\"") = GamesHubArtResponse(200, byteArrayOf(first.toByte()), etag, null)
private fun status(code: Int) = GamesHubArtResponse(code, ByteArray(0), null, null)

class GamesHubArtTest {
    private fun art(source: GamesHubArtSource?, keys: List<String> = listOf("chess", "tetris")) =
        GamesHubArt(source, decode = { fakeDecode(it) }, keys = { keys })

    @Test
    fun rulesTable() {
        assertTrue(GamesHubArtRules.isAcceptable(1024, 1024))
        assertTrue(GamesHubArtRules.isAcceptable(1024, 1010), "±2% 안")
        assertFalse(GamesHubArtRules.isAcceptable(1024, 990), "±2% 밖")
        assertFalse(GamesHubArtRules.isAcceptable(255, 255))
        assertFalse(GamesHubArtRules.isAcceptable(2049, 2049))
        assertEquals(GamesHubArtOutcome.replace, GamesHubArtRules.outcome(200, 10, 512 to 512))
        assertEquals(GamesHubArtOutcome.keep, GamesHubArtRules.outcome(200, GamesHubArtRules.maxBytes + 1, 512 to 512), "2MB 넘음")
        assertEquals(GamesHubArtOutcome.keep, GamesHubArtRules.outcome(200, 10, null), "못 읽음")
        assertEquals(GamesHubArtOutcome.keep, GamesHubArtRules.outcome(304, 0, null))
        assertEquals(GamesHubArtOutcome.revert, GamesHubArtRules.outcome(404, 0, null))
        assertEquals(GamesHubArtOutcome.revert, GamesHubArtRules.outcome(400, 0, null), "Storage 는 없는 물건에 400 을 준다")
        assertEquals(GamesHubArtOutcome.keep, GamesHubArtRules.outcome(500, 0, null))
        assertEquals("hub/chess.webp", GamesHubArtRules.objectPath("chess"))
        val keys = GamesHubArtRules.artKeys()
        assertTrue("chess" in keys && "rummy" in keys)
        // 〔12-18 다시 엶 · #d_uplcKyndgOiX〕 윷 · 줄다리기 칸 그림은 다시 묻는다.
        assertTrue("yut" in keys && "tug" in keys, "다시 연 게임 그림을 묻지 않는다: $keys")
        // 〔12-12 새 게임 셋 내림〕 언덕(혼자 · 1:1 같은 그림) · 박치기 축구 · 탱크 그림도 묻지 않는다(GamesTakedown 한 곳).
        // 〔12-18〕 그림 하나를 쓰는 칸이 모두 내렸을 때만 안 묻는다(탱크: 혼자 칸은 내림 · 1:1 칸은 스위치가 막아 칸 재료로는 남는다).
        for (down in listOf("hill", "bump_soccer", "tank")) {
            val allDown = GamesHubCatalog.entries.filter { it.artKey == down }.all { GamesTakedown.hidesEntry(it.blockKey, it.group == GamesHubGroup.solo) }
            assertEquals(allDown, down !in keys, "$down 그림 받기: $keys")
        }
        assertEquals(keys.distinct(), keys, "같은 그림을 두 번 묻지 않는다(테트리스 · 1:1 테트리스)")
    }

    @Test
    fun noServerOr400KeepsTheBundledArt() = runBlocking {
        val offline = art(FakeHubSource())
        offline.prepare()
        offline.refreshIfNeeded()
        assertNull(offline["chess"], "서버가 없으면 받은 그림 없음 → 앱 안 그림")
        val source = FakeHubSource(replies = mutableMapOf("chess" to status(400), "tetris" to status(404)))
        val missing = art(source)
        missing.prepare()
        missing.refreshIfNeeded()
        assertNull(missing["chess"])
        assertNull(missing["tetris"])
        assertEquals(0, missing.installedCount)
        assertTrue(source.cleared.isEmpty(), "캐시가 없으면 지울 것도 없다")
    }

    @Test
    fun aNewServerPictureReplacesAndIsCachedWithItsValidators() = runBlocking {
        val source = FakeHubSource(replies = mutableMapOf("chess" to ok(1)))
        val hub = art(source)
        hub.prepare()
        hub.refreshIfNeeded()
        assertSame(red, hub["chess"])
        assertNull(hub["tetris"])
        assertEquals(GamesHubArtValidators("\"e1\"", null), source.validators["chess"])
        assertEquals(listOf<Pair<String, GamesHubArtValidators?>>("chess" to null, "tetris" to null), source.sent, "캐시가 없던 첫 받기는 조건 없이 · 목록 차례로")

        // 다음 실행: 캐시가 먼저 올라오고, 조건부 요청 304 면 그대로.
        source.replies["chess"] = status(304)
        val next = art(source)
        next.prepare()
        assertSame(red, next["chess"], "캐시 그림이 받기 전에 먼저")
        next.refreshIfNeeded()
        assertSame(red, next["chess"])
        assertEquals("chess" to GamesHubArtValidators("\"e1\"", null), source.sent[2], "캐시가 있으면 조건부로 묻는다")

        // 서버 그림이 바뀜 → 새 그림.
        source.replies["chess"] = ok(2, "\"e2\"")
        val third = art(source)
        third.prepare()
        third.refreshIfNeeded()
        assertSame(blue, third["chess"])
    }

    @Test
    fun badPicturesAreDroppedAndARemovedOneFallsBack() = runBlocking {
        val source = FakeHubSource(cache = mutableMapOf("chess" to byteArrayOf(1)))
        source.validators["chess"] = GamesHubArtValidators("\"e1\"", null)
        for (bad in listOf(ok(3), ok(4), ok(9), GamesHubArtResponse(200, ByteArray(GamesHubArtRules.maxBytes + 1) { 2 }, null, null))) {
            source.replies["chess"] = bad
            val hub = art(source)
            hub.prepare()
            hub.refreshIfNeeded()
            assertSame(red, hub["chess"], "어긋난 그림은 버리고 이전 그림")
        }
        assertTrue(source.cleared.isEmpty())

        source.replies["chess"] = status(404)
        val hub = art(source)
        hub.prepare()
        assertSame(red, hub["chess"])
        hub.refreshIfNeeded()
        assertNull(hub["chess"], "서버에서 빠지면 앱 안 그림으로")
        assertEquals(listOf("chess"), source.cleared)
        assertNull(source.cache["chess"])
    }

    @Test
    fun itAsksOnlyOncePerRun() = runBlocking {
        val source = FakeHubSource(replies = mutableMapOf("chess" to ok(1)))
        val hub = art(source)
        hub.prepare()
        hub.refreshIfNeeded()
        hub.prepare()
        hub.refreshIfNeeded()
        assertEquals(2, source.sent.size, "그림 둘 × 한 번")
        art(null).refreshIfNeeded() // 저장소 없음 = 망 0(던지지 않는다)
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun theTileDrawsTheReceivedPictureOverTheBundledOne() = runDesktopComposeUiTest {
        val store = GamesStore(UiGamesHarness(TestScope(), AppConfig()) { null }.context)
        val tile = assertNotNull(phoneHubTiles(store, GamesHubBoardFactsSnapshot()).firstOrNull { it.entry.id == "chess" })
        val hub = GamesHubArt(FakeHubSource(replies = mutableMapOf("chess" to ok(1))), decode = { fakeDecode(it) }, keys = { listOf("chess") })
        setContent {
            AingTheme(dark = true) {
                CompositionLocalProvider(LocalGamesHubArt provides hub) {
                    GamesHubTile(tile, 120.dp, large = false, onOpen = {}, onRefused = {})
                }
            }
        }
        waitForIdle()
        val before = onNodeWithTag(PhoneGamesHubTags.tile("chess")).captureToImage().toPixelMap()
        assertFalse(before[60, 60] == Color.Red, "받기 전부터 빨강 — 기준선이 틀렸다")
        runOnIdle { runBlocking { hub.prepare(); hub.refreshIfNeeded() } }
        mainClock.advanceTimeBy(400)
        waitForIdle()
        val after = onNodeWithTag(PhoneGamesHubTags.tile("chess")).captureToImage().toPixelMap()
        assertEquals(Color.Red, after[60, 60], "받은 그림이 칸에 그려지지 않았다")
    }
}
