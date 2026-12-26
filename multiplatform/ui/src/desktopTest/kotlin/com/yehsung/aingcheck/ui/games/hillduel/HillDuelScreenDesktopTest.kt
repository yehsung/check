// 원본: Tests/checkTests/V04xxHillDuelRenderTests.swift · V04xxHillDuelWiringTests.swift @ bb540cd4(맥 1:1 판 그림 · 입구) — Android 폰 화면
//
// 아잉 언덕 드라이브 1:1 화면을 **화면으로** 잰다 — 허브 카드가 문(능력 협상)을 따르는가 · 유령이 1초 끊기면 실제로 흐려지고 '연결 확인 중'이
// 뜨는가 · 3-2-1 동안 누른 페달이 엔진을 굴리지 않는가 · 결과 카드의 [로비로] 가 판을 접는가. 서버는 RpcStub(가상 시간), 시각은 시험이 쥔다.
// 결과마다 값 하나만 다른 기준선(문 값 · 흐림 전/후 · 출발 전/후)을 같이 잰다.
package com.yehsung.aingcheck.ui.games.hillduel

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.Composable
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesHeaderBar
import com.yehsung.aingcheck.ui.theme.AingTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import com.yehsung.aingcheck.core.wire.games.HillDuelEndReason
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelGhost
import com.yehsung.aingcheck.ui.games.minigame.hill.rememberHillTextKit
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.toAwtImage
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStuntPiece
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelFrame
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelNoticeText
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelPhoneText
import com.yehsung.aingcheck.core.wire.games.HillDuelWire
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelStore
import com.yehsung.aingcheck.core.stores.hillduel.applyFrame
import com.yehsung.aingcheck.core.stores.hillduel.catchUpEngine
import com.yehsung.aingcheck.core.stores.hillduel.pedal
import com.yehsung.aingcheck.core.stores.hillduel.snapshot
import com.yehsung.aingcheck.core.stores.hillduel.tick
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.HillDuelStatePayload
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.hill.HillDrawing
import com.yehsung.aingcheck.ui.games.minigame.hill.HillFrame
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedalTags
import com.yehsung.aingcheck.ui.games.minigame.hill.HillRGB
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubBoardFactsSnapshot
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubScreen
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubTags
import kotlinx.coroutines.launch
import java.io.File
import javax.imageio.ImageIO
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class HillDuelScreenDesktopTest {
    private companion object {
        const val ME = "00000000-0000-4000-8000-0000000000e1"
        const val PEER = "00000000-0000-4000-8000-0000000000e2"
        const val MATCH = "dddddddd-0000-4000-8000-0000000000d1"
        const val SEED = 20_261_206L
    }

    private fun DesktopComposeUiTest.settle(rig: BoardGameRig) {
        waitForIdle()
        rig.settle()
        waitForIdle()
    }

    private fun lobbyJson(nowMs: Double): String =
        """{"status":"ok","server_now_ms":${nowMs.toLong()},"stakes":[3,5,10],"goal_m":1000,"limit_s":180,"terrain_version":2,"physics_version":4,""" +
            """"me":{"ruby_balance":20,"wins":0,"losses":0,"draws":0,"active_match_id":null,"incoming":[{"match_id":"eeeeeeee-0000-4000-8000-000000000001",""" +
            """"from":{"id":"$PEER","display_name":"비"},"stake":3,"expires_at_ms":${nowMs.toLong() + 600_000},"terrain_version":2,"physics_version":4}],"outgoing":null},""" +
            """"users":[{"id":"$PEER","display_name":"비","capable":true,"is_working":true}]}"""

    private fun state(
        nowMs: Double, startMs: Double?, status: String = "active", result: String? = null, winner: String? = null, reason: String? = null,
        finalMe: Int? = null, finalOp: Int? = null, meDist: Int? = null, opGoalMs: Double? = null, opOutMs: Double? = null, opName: String = "비",
        meSeq: Long = 1, meReady: Boolean = true, meOutMs: Double? = null, matchID: String = MATCH, myDevice: String = "this",
    ): HillDuelStatePayload = SwiftJson.decode(
        HillDuelStatePayload.serializer(),
        stateJson(nowMs, startMs, status, result, winner, reason, finalMe, finalOp, meDist, opGoalMs, opOutMs, opName, meSeq, meReady, meOutMs, matchID, myDevice),
    )

    private fun stateJson(
        nowMs: Double, startMs: Double?, status: String = "active", result: String? = null, winner: String? = null, reason: String? = null,
        finalMe: Int? = null, finalOp: Int? = null, meDist: Int? = null, opGoalMs: Double? = null, opOutMs: Double? = null, opName: String = "비",
        meSeq: Long = 1, meReady: Boolean = true, meOutMs: Double? = null, matchID: String = MATCH, myDevice: String = "this",
    ): String {
        fun q(v: String?) = v?.let { "\"$it\"" } ?: "null"
        fun ms(v: Double?) = v?.toLong()?.toString() ?: "null"
        val final = if (finalMe != null) """{"me_m":$finalMe,"opponent_m":${finalOp ?: 0}}""" else "null"
        return """{"match_id":"$matchID","status":"$status","stake":3,"seed":$SEED,"terrain_version":2,"physics_version":4,"goal_m":1000,"limit_s":180,""" +
            """"server_now_ms":${nowMs.toLong()},"start_at_ms":${startMs?.toLong()},"report_ms":1000,"checkpoint_ms":3000,"frame_ms":200,""" +
            """"me":{"id":"$ME","display_name":"나","ready":$meReady,"seq":$meSeq,"dist_m":${meDist ?: finalMe ?: 0},"out_at_ms":${ms(meOutMs)}},""" +
            """"opponent":{"id":"$PEER","display_name":"$opName","character":"fox","ready":true,"seq":1,"dist_m":${finalOp ?: 0},""" +
            """"goal_at_ms":${ms(opGoalMs)},"out_at_ms":${ms(opOutMs)}},""" +
            """"result":${q(result)},"winner":${q(winner)},"end_reason":${q(reason)},"final":$final,"my_device":"$myDevice","frames":null,"ruby_balance":23}"""
    }

    /** 단조 시계를 시험이 쥔 언덕 1:1 스토어(보고 · 조회는 서버 스텁이 받는다). */
    private class Hill(val rig: BoardGameRig, val store: HillDuelStore) {
        var up: Double = 1_000.0
        val wallMs: Double get() = rig.clock().timeIntervalSince1970 * 1000
    }

    private fun hill(configure: com.yehsung.aingcheck.ui.games.gomoku.RpcStub.() -> Unit = {}): Hill {
        val rig = BoardGameRig(me = ME, withHillDuel = true, configure = configure)
        val store = assertNotNull(rig.hillDuel)
        val h = Hill(rig, store)
        store.uptime = { h.up }
        return h
    }

    // MARK: 입구 — 문(규칙 5)

    /** 허브 카드 · 받은 신청 칩은 문이 열렸을 때만. 문이 다시 닫히면(서버가 문을 올림) 들고 있던 로비가 있어도 사라진다. 다른 카드는 그대로. */
    @Test
    fun hubCardAndInviteChipFollowTheDoor() = runDesktopComposeUiTest(420, 3200) {
        var minBuild = 11L
        val h = hill {
            respondWith("hill_duel_android_min_build") { _, _ -> "$minBuild" }
            respondWith("hill_duel_lobby") { _, _ -> lobbyJson(boardClockMs()) }
        }
        h.store.appBuild = { 10 }
        val opened = mutableListOf<GamesDestination>()
        setContent { BoardTestTheme { GamesHubScreen(h.rig.games, GamesHubBoardFactsSnapshot(), MiniGameArt.empty, { SwiftDate(1_900_000_000.0) }, { opened += it }, {}, {}) } }
        // 문이 닫힌 채 로비가 받은 신청 하나를 들고 온다(경합 — 문을 읽기 전 초인종 등). 허브의 문 · 로비 조회 흐름은 PhoneHillDuelWiringTest 가 잰다.
        h.rig.scope.launch {
            h.store.refreshDoor(force = true)
            h.store.loadLobby(users = true)
        }
        settle(h.rig)
        assertEquals(1, h.store.lobby?.me?.incoming?.size)
        onNodeWithTag(GamesHubTags.HILL_DUEL).assertDoesNotExist()
        onNodeWithText("${HillDuelNoticeText.incomingHeading} 1", useUnmergedTree = true).assertDoesNotExist()
        onNodeWithTag(GamesHubTags.CHESS).assertExists()

        // ★ 기준선: 같은 허브 · 문만 열린다(min 10 ≤ build 10).
        minBuild = 10
        h.rig.scope.launch {
            h.store.refreshDoor(force = true)
            h.store.loadLobby(users = false)
        }
        settle(h.rig)
        onNodeWithTag(GamesHubTags.HILL_DUEL).performScrollTo().assertExists()
        onNodeWithText("${HillDuelNoticeText.incomingHeading} 1", useUnmergedTree = true).assertExists()
        // 글 맞춤 ①(12-07 세 기기 대조): 카드 부제는 아이폰 `cardSubtitle` 그대로 — 옛 '같은 길 유령 경주 · 1,000 m 또는 3분'이 아니다.
        onNodeWithText(HillDuelPhoneText.cardSubtitle, useUnmergedTree = true).assertExists()
        assertEquals("같은 길 동시 출발 · 1,000 m 먼저 닿으면 이겨요", HillDuelPhoneText.cardSubtitle)
        assertEquals(0, onAllNodesWithText("유령 경주", substring = true, useUnmergedTree = true).fetchSemanticsNodes().size, "카드에 옛 부제가 남았다")
        onNodeWithTag(GamesHubTags.HILL_DUEL).performClick()
        assertEquals(listOf<GamesDestination>(GamesDestination.HillDuel), opened)

        minBuild = 11
        h.rig.scope.launch { h.store.refreshDoor(force = true) }
        settle(h.rig)
        assertEquals(1, h.store.lobby?.me?.incoming?.size, "서버 사실은 든다")
        onNodeWithTag(GamesHubTags.HILL_DUEL).assertDoesNotExist()
        onNodeWithText("${HillDuelNoticeText.incomingHeading} 1", useUnmergedTree = true).assertDoesNotExist()
        h.rig.close()
    }

    /** 스토어가 없는 조립(떼어 내기 깃발 끔 · Windows v1 — GamesContext.hillDuel 기본 null)은 문이 열려도 카드가 없다. */
    @Test
    fun assemblyWithoutTheStoreHasNoCard() = runDesktopComposeUiTest(420, 3200) {
        val rig = BoardGameRig(me = ME, withHillDuel = false) {
            respondWith("hill_duel_android_min_build") { _, _ -> "1" }
        }
        setContent { BoardTestTheme { GamesHubScreen(rig.games, GamesHubBoardFactsSnapshot(), MiniGameArt.empty, { SwiftDate(1_900_000_000.0) }, {}, {}, {}) } }
        settle(rig)
        onNodeWithTag(GamesHubTags.HILL_DUEL).assertDoesNotExist()
        onNodeWithTag(GamesHubTags.CHESS).assertExists()
        assertFalse(rig.games.hillDuelEntryVisible)
        assertEquals(0, rig.server.count("hill_duel_android_min_build"), "스토어가 없는데 문을 물었다")
        rig.close()
    }

    // MARK: 판 화면 — 유령(규칙 9)

    /** 유령 색 · 불투명도는 계약 §7 값(#FFC978 · 0.38 · 끊기면 0.2). */
    @Test
    fun ghostPaletteIsTheContractOne() {
        assertEquals(HillRGB.hex(0xFFC978), HillDuelPalette.ghost)
        assertEquals(0.38f, HillDuelPalette.ghostAlpha(stale = false))
        assertEquals(0.2f, HillDuelPalette.ghostAlpha(stale = true))
        assertEquals("연결 확인 중", HillDuelNoticeText.connectionTrouble)
    }

    private fun ImageBitmap.diff(other: ImageBitmap): Double {
        val a = toPixelMap()
        val b = other.toPixelMap()
        assertEquals(a.width, b.width)
        var sum = 0.0
        for (y in 0 until a.height) for (x in 0 until a.width) {
            val p = a[x, y]
            val q = b[x, y]
            sum += abs(p.red - q.red) + abs(p.green - q.green) + abs(p.blue - q.blue)
        }
        return sum
    }

    /**
     * 없으면: 방송이 끊겨도 유령이 그대로 진하게 서서 상대가 멈춘 줄 안다(맥 검토 규칙 9). 판 그림만(위 글 겹 없이) 같은 판에 그려,
     * '유령 없음' 그림과 견준 차이가 흐림에서 진함보다 작다(불투명도 0.2 < 0.38 · 이름표 0.45 < 0.95).
     */
    @Test
    fun ghostDrawingIsDimmerWhenStale() = runDesktopComposeUiTest(400, 400) {
        val game = HillGame(SEED.toULong(), HillGame.Mode.duelStandard)
        game.action()
        repeat(240) { game.step() }
        val ahead = HillGame(SEED.toULong(), HillGame.Mode.duelStandard)
        ahead.setControls(gas = true, brake = false)
        ahead.action()
        repeat(144) { ahead.step() }
        val pose = HillDuelGhost.pose(HillDuelFrame.of(ahead, 1))
        var mode by mutableStateOf(0)
        setContent {
            val text = rememberHillTextKit()
            Canvas(Modifier.size(343.dp, 354.dp).testTag("stage")) {
                HillDuelDrawing.draw(this, game, 1_000, if (mode == 0) null else pose, "비", mode == 2, null, text)
            }
        }
        fun shot(m: Int): ImageBitmap {
            mode = m
            waitForIdle()
            return onNodeWithTag("stage").captureToImage()
        }
        val none = shot(0)
        val fresh = shot(1)
        val stale = shot(2)
        val freshInk = fresh.diff(none)
        val staleInk = stale.diff(none)
        assertTrue(freshInk > 0, "유령이 그려지지 않았다(판 밖?)")
        assertTrue(staleInk > 0, "흐린 유령이 아예 사라졌다")
        assertTrue(staleInk < freshInk * 0.8, "흐린 유령이 덜 흐리다 — 진함 $freshInk · 흐림 $staleInk")
        assertTrue(staleInk > freshInk * 0.2, "흐린 유령이 너무 사라졌다 — 진함 $freshInk · 흐림 $staleInk")
    }

    /** 1초 넘게 프레임이 안 오면 판 위에 '연결 확인 중' — 0.5초 전에 왔으면 없다(같은 판 · 시각만 다르다). */
    @Test
    fun staleGhostSaysConnectionCheck() = runDesktopComposeUiTest(400, 1100) {
        val bare = hill()
        val ghosted = hill()
        for (h in listOf(bare, ghosted)) h.store.applyState(state(h.wallMs, startMs = h.wallMs - 2_000))
        // 상대 엔진(같은 씨앗)을 1.2초 가속해 내 차보다 조금 앞에 둔다.
        val ahead = HillGame(SEED.toULong(), HillGame.Mode.duelStandard)
        ahead.setControls(gas = true, brake = false)
        ahead.action()
        repeat(144) { ahead.step() }
        ghosted.store.applyFrame(HillDuelFrame.of(ahead, 1))
        var shown by mutableStateOf(bare)
        var now by mutableStateOf(bare.up + 0.5)
        setContent { BoardTestTheme(dark = true) { GamesHillDuelMatchView(shown.store, 60, MiniGameArt.empty, Modifier.fillMaxSize(), fixedNow = now) } }
        fun shot(h: Hill, at: Double): ImageBitmap {
            // 두 판의 엔진을 같은 자리까지 미리 먹인다(한 번 부름의 따라잡기 상한 2초 — 그리기 횟수에 따라 갈리지 않게).
            repeat(3) { h.store.catchUpEngine(at) }
            h.up = at
            shown = h
            now = at
            waitForIdle()
            return onNodeWithTag(HillDuelTags.CANVAS).captureToImage()
        }
        fun trouble(): Int = onAllNodesWithText(HillDuelNoticeText.connectionTrouble).fetchSemanticsNodes().size
        val t0 = ghosted.up
        val bareFresh = shot(bare, t0 + 0.5)
        val fresh = shot(ghosted, t0 + 0.5)
        assertEquals(0, trouble(), "프레임이 0.5초 전에 왔는데 '연결 확인 중'이 떴다")
        val bareStale = shot(bare, t0 + 1.5)
        val stale = shot(ghosted, t0 + 1.5)
        assertEquals(1, trouble(), "1초 넘게 끊겼는데 '연결 확인 중'이 없다")
        assertTrue(fresh.diff(bareFresh) > 0, "유령이 판에 그려지지 않았다")
        assertTrue(stale.diff(bareStale) > 0)
        bare.rig.close()
        ghosted.rig.close()
    }

    // MARK: 상대 끝(결승 · 커피 끝) — 유령 이름표 칩 · '연결 확인 중' 끔(12-07 검토 F1 · 맥 24449481 · 42bf9774 · 아이폰 6e61f22a · 243f4edb 와 같은 뜻)

    /** 그림에서 유령 색(#FFC978)에 거의 같은 픽셀 수 — 칩 바탕(유령 색 0.95)이 서면 크게 는다(이름 글자 · 0.38 차체는 거의 안 걸린다). */
    private fun ImageBitmap.ghostInk(): Int {
        val map = toPixelMap()
        var n = 0
        for (y in 0 until map.height) for (x in 0 until map.width) {
            val c = map[x, y]
            if (abs(c.red - 1f) < 0.06f && abs(c.green - 0.788f) < 0.06f && abs(c.blue - 0.47f) < 0.06f) n += 1
        }
        return n
    }

    /** 두 그림이 갈린 줄(y)의 처음 · 끝. 같으면 null. */
    private fun ImageBitmap.changedRows(other: ImageBitmap): IntRange? {
        val a = toPixelMap()
        val b = other.toPixelMap()
        var lo = Int.MAX_VALUE
        var hi = -1
        for (y in 0 until a.height) for (x in 0 until a.width) {
            val p = a[x, y]
            val q = b[x, y]
            if (abs(p.red - q.red) + abs(p.green - q.green) + abs(p.blue - q.blue) > 0.004f) {
                lo = minOf(lo, y)
                hi = maxOf(hi, y)
            }
        }
        return if (hi < 0) null else lo..hi
    }

    /**
     * 없으면: 상대가 끝나 방송이 멎은 판에서 유령이 왜 서 있는지 말하는 것이 없다(맥 · 아이폰은 이름표 옆 '결승' · '커피 끝' 칩).
     * 같은 판 · 같은 유령 자리에서 상대 상태만 바꿔 그린다 — 결승 · 커피 끝이면 칩이 서고(유령 색 바탕 픽셀이 는다 · 갈린 픽셀은 이름표 줄에만),
     * ★ 기준선: 달림 · 넘어짐 · 모름은 칩이 없어 그림이 똑같다.
     */
    @Test
    fun ghostChipSitsBesideTheNameTagOnlyWhenTheOpponentIsDone() = runDesktopComposeUiTest(400, 400) {
        val game = HillGame(SEED.toULong(), HillGame.Mode.duelStandard)
        game.action()
        repeat(240) { game.step() }
        val ahead = HillGame(SEED.toULong(), HillGame.Mode.duelStandard)
        ahead.setControls(gas = true, brake = false)
        ahead.action()
        repeat(144) { ahead.step() }
        val pose = HillDuelGhost.pose(HillDuelFrame.of(ahead, 1))
        var status by mutableStateOf<HillGame.DuelStatus?>(null)
        setContent {
            val text = rememberHillTextKit()
            Canvas(Modifier.size(343.dp, 354.dp).testTag("stage")) {
                HillDuelDrawing.draw(this, game, 1_000, pose, "비", false, null, text, ghostStatus = status)
            }
        }
        fun shot(s: HillGame.DuelStatus?): ImageBitmap {
            status = s
            waitForIdle()
            return onNodeWithTag("stage").captureToImage()
        }
        val none = shot(null)
        val running = shot(HillGame.DuelStatus.running)
        val crashed = shot(HillGame.DuelStatus.respawning)
        val goal = shot(HillGame.DuelStatus.finished)
        val out = shot(HillGame.DuelStatus.outOfCoffee)
        assertNull(running.changedRows(none), "★ 기준선: 달리는 상대에 칩이 섰다")
        assertNull(crashed.changedRows(none), "★ 기준선: 넘어져 쉬는 상대에 칩이 섰다")
        for ((label, img) in listOf("결승" to goal, "커피 끝" to out)) {
            val rows = assertNotNull(img.changedRows(none), "$label: 칩이 안 그려졌다")
            assertTrue(rows.last - rows.first <= 22, "$label: 이름표 줄(16 × 배율) 밖까지 갈렸다 — 줄 ${rows.first}..${rows.last}")
            assertTrue(img.ghostInk() > none.ghostInk() + 150, "$label: 유령 색 바탕 칩이 없다 — ${img.ghostInk()} vs ${none.ghostInk()}")
        }
        assertNotNull(goal.changedRows(out), "결승 · 커피 끝 칩 글이 같다")
    }

    /**
     * 없으면(12-07 안드로이드 검토 — 맥 · 아이폰도 이 자리 시험이 없었다): 유령이 판 오른쪽 끝에 걸려 있으면 이름표만 판 안에 가두고 칩을 그 오른쪽에
     * 붙이면 칩이 판 밖으로 잘린다. 이름표 + 칩 **묶음**을 가둬야 칩이 온전히 선다(`drawGhost` 의 group). 긴 이름(묶음이 넓다)으로
     * 판 가운데와 오른쪽 끝에서 칩이 더한 유령 색(칩 바탕) 픽셀을 견준다 — 끝에서도 가운데만큼 선다.
     * ★ 기준선: 오른쪽 끝 자리는 정말 판 끝이다 — 칩 없는 같은 그림에서 유령 차체가 잘려 유령 색이 가운데보다 적다.
     */
    @Test
    fun ghostNameTagAndChipStayWholeAtTheRightEdge() = runDesktopComposeUiTest(400, 400) {
        val game = HillGame(SEED.toULong(), HillGame.Mode.duelStandard)
        game.action()
        repeat(240) { game.step() }
        val frame = HillFrame(game)
        fun poseAt(sx: Float) = HillDuelGhost.Pose(
            x = (frame.camX + (sx - HillGame.screenAnchorX) / frame.ppm).toDouble(), y = frame.cy.toDouble(), angle = 0.0,
            status = HillGame.DuelStatus.running, distance = 300,
        )
        var pose by mutableStateOf(poseAt(170f))
        var status by mutableStateOf<HillGame.DuelStatus?>(null)
        setContent {
            val text = rememberHillTextKit()
            Canvas(Modifier.size(343.dp, 354.dp).testTag("stage")) {
                HillDuelDrawing.draw(this, game, 1_000, pose, "아주긴이름을가진상대", false, null, text, ghostStatus = status)
            }
        }
        fun ink(sx: Float, s: HillGame.DuelStatus?): Int {
            pose = poseAt(sx)
            status = s
            waitForIdle()
            return onNodeWithTag("stage").captureToImage().ghostInk()
        }
        val middle = 170f
        val edge = HillDrawing.logicalWidth - 8f
        val plainMiddle = ink(middle, null)
        val plainEdge = ink(edge, null)
        assertTrue(plainEdge < plainMiddle - 40, "★ 기준선: 오른쪽 끝 유령이 판 밖으로 잘리지 않는다 — 끝 자리가 아니다($plainEdge vs $plainMiddle)")
        for (s in listOf(HillGame.DuelStatus.finished, HillGame.DuelStatus.outOfCoffee)) {
            val gainMiddle = ink(middle, s) - plainMiddle
            val gainEdge = ink(edge, s) - plainEdge
            assertTrue(gainMiddle > 150, "$s: 가운데 칩이 안 그려졌다($gainMiddle)")
            assertTrue(gainEdge > gainMiddle * 0.8, "$s: 오른쪽 끝에서 칩이 판 밖으로 잘렸다 — 칩 유령 색 끝 $gainEdge · 가운데 $gainMiddle")
        }
    }

    /**
     * 없으면(12-07 검토 F1): 상대가 결승 · 커피 끝을 내면 방송은 1초 뒤 멎는다 — 아직 달리는 내 판에 '연결 확인 중'이 떴다. 판 화면으로 잰다:
     *  · 상대 결승(서버 goal_at + 끝 장) 뒤 1.5초 멎음 → '연결 확인 중' 없음 · 유령 이름표에 칩(유령 색 바탕 픽셀).
     *  · ★ 기준선: 같은 멎음인데 상대가 달림이면 '연결 확인 중' 하나.
     *  · 상대 커피 끝 뒤에도 **내 보고가 두 번 연달아 실패**하면 '연결 확인 중'(진짜 끊김) — 한 번 실패는 아직 없음.
     */
    @Test
    fun opponentDoneSilenceIsNotConnectionTroubleButMyFailedReportsAre() = runDesktopComposeUiTest(400, 1100) {
        val running = hill()
        val done = hill()
        val cut = hill() // 보고 rpc 를 안 짠다 — 스텁이 500 으로 돌려준다(보고 실패)
        running.store.applyState(state(running.wallMs, startMs = running.wallMs - 2_000))
        done.store.applyState(state(done.wallMs, startMs = done.wallMs - 2_000, opGoalMs = done.wallMs - 100))
        cut.store.applyState(state(cut.wallMs, startMs = cut.wallMs - 2_000, opOutMs = cut.wallMs - 100, meSeq = 5))
        val ahead = HillGame(SEED.toULong(), HillGame.Mode.duelStandard)
        ahead.setControls(gas = true, brake = false)
        ahead.action()
        repeat(132) { ahead.step() }
        val first = HillDuelFrame.of(ahead, 1)
        repeat(12) { ahead.step() }
        val second = HillDuelFrame.of(ahead, 2)
        running.store.applyFrame(first)
        running.store.applyFrame(second)
        done.store.applyFrame(first)
        done.store.applyFrame(second.copy(status = HillGame.DuelStatus.finished))
        cut.store.applyFrame(first)
        cut.store.applyFrame(second.copy(status = HillGame.DuelStatus.outOfCoffee))
        var shown by mutableStateOf(running)
        var now by mutableStateOf(running.up)
        setContent { BoardTestTheme(dark = true) { GamesHillDuelMatchView(shown.store, 60, MiniGameArt.empty, Modifier.fillMaxSize(), fixedNow = now) } }
        fun shot(h: Hill, at: Double): ImageBitmap {
            repeat(3) { h.store.catchUpEngine(at) }
            h.up = at
            shown = h
            now = at
            waitForIdle()
            return onNodeWithTag(HillDuelTags.CANVAS).captureToImage()
        }
        fun trouble(): Int = onAllNodesWithText(HillDuelNoticeText.connectionTrouble).fetchSemanticsNodes().size
        val t0 = running.up
        val fresh = shot(running, t0 + 0.5)
        assertEquals(0, trouble())
        shot(running, t0 + 1.5)
        assertEquals(1, trouble(), "★ 기준선: 달리는 상대의 방송이 1.5초 멎으면 '연결 확인 중'")
        val goal = shot(done, t0 + 1.5)
        assertEquals(0, trouble(), "상대 결승 뒤 방송이 멎었을 뿐인데 '연결 확인 중'이 떴다")
        assertTrue(goal.ghostInk() > fresh.ghostInk() + 150, "판 화면 유령 이름표에 '결승' 칩(유령 색 바탕)이 없다 — ${goal.ghostInk()} vs ${fresh.ghostInk()}")
        // 진짜 끊김: 상대 커피 끝 뒤 내 보고가 실패한다.
        shot(cut, t0 + 1.5)
        cut.rig.settle() // 판 루프 첫 걸음 — 첫 보고(500)
        waitForIdle()
        assertTrue(cut.rig.server.count("hill_duel_report") >= 1)
        assertEquals(0, trouble(), "★ 기준선: 보고 한 번 실패는 아직 '연결 확인 중'이 아니다")
        cut.up += 1.1
        cut.store.tick()
        cut.rig.settle()
        shot(cut, cut.up)
        assertTrue(cut.store.connectionTrouble)
        assertEquals(1, trouble(), "상대 커피 끝 뒤 내 보고가 두 번 연달아 실패했는데 '연결 확인 중'이 없다")
        for (h in listOf(running, done, cut)) h.rig.close()
    }

    // MARK: 판 화면 — 3-2-1 페달(규칙 10)

    /**
     * 3-2-1 동안 아래 페달을 누르면 값만 서고(엔진 0걸음) · 출발 뒤 그 가속으로 달린다 · 떼면 놓인다.
     * 3-2-1 겹은 숫자만이다(12-07 결정 G4 — 아이폰 시안엔 판 아래 '출발 전에 눌러 두면 …' 알약이 없다 · 화면 기준은 아이폰).
     */
    @Test
    fun pedalPressedDuringCountdownOnlySetsTheValue() = runDesktopComposeUiTest(400, 1100) {
        val h = hill()
        h.store.applyState(state(h.wallMs, startMs = h.wallMs + 3_000))
        var now by mutableStateOf(h.up + 1.0)
        setContent { BoardTestTheme(dark = true) { GamesHillDuelMatchView(h.store, 60, MiniGameArt.empty, Modifier.fillMaxSize(), fixedNow = now) } }
        h.up += 1.0
        waitForIdle()
        onNodeWithText("2", useUnmergedTree = true).assertExists() // 3-2-1 숫자(출발 3초 전 + 1초)
        assertEquals(0, onAllNodesWithText("출발 전에", substring = true, useUnmergedTree = true).fetchSemanticsNodes().size, "3-2-1 에 아이폰에 없는 알약이 남았다")
        onNodeWithTag(HillPedalTags.GAS).performTouchInput { down(center) }
        waitForIdle()
        val game = assertNotNull(h.store.game)
        assertTrue(h.store.gasHeld && game.gasHeld, "3-2-1 동안 누른 페달이 안 들어갔다")
        assertEquals(0, game.tick, "출발 전에 엔진이 굴렀다")
        assertEquals(HillGame.Phase.Ready, game.phase)
        h.up += 3.0
        now = h.up
        waitForIdle()
        assertEquals(120, game.tick, "출발(+3초) 뒤 1초 = 120걸음 — 누른 때가 아니라 start_at 부터 센다")
        assertTrue(game.score > 0, "밟아 둔 가속으로 달린다")
        onNodeWithTag(HillPedalTags.GAS).performTouchInput { up() }
        waitForIdle()
        assertFalse(h.store.gasHeld || game.gasHeld, "손을 뗐는데 가속이 눌려 있다")
        h.rig.close()
    }

    // MARK: 머리 줄 — 어두운 판 창

    /** 화면 그림에서 [text] 글자 칸의 가장 밝은 · 가장 어두운 밝기(0~1). */
    private fun DesktopComposeUiTest.titleLuma(text: String): Pair<Double, Double> {
        val box = onNodeWithText(text, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val map = onRoot().captureToImage().toPixelMap()
        var hi = 0.0
        var lo = 1.0
        for (y in box.top.toInt() until box.bottom.toInt().coerceAtMost(map.height)) for (x in box.left.toInt() until box.right.toInt().coerceAtMost(map.width)) {
            val c = map[x, y]
            val l = 0.2126 * c.red + 0.7152 * c.green + 0.0722 * c.blue
            if (l > hi) hi = l
            if (l < lo) lo = l
        }
        return hi to lo
    }

    /**
     * 없으면: 판 창(#1E2029)은 어두운데 머리 줄 제목이 밝은 테마 글자색(검정)이라 묻힌다(12-07 에뮬레이터 증거). 같은 화면 · 판 유무만 다르다 —
     * 로비(밝은 바탕)는 검은 글자(가장 어두운 점 < 0.3), 판은 흰 글자(가장 밝은 점 > 0.8).
     */
    @Test
    fun matchHeaderTitleIsLightOnTheDarkWindow() = runDesktopComposeUiTest(400, 900) {
        val h = hill()
        setContent {
            BoardTestTheme {
                GamesHillDuelScreen(h.rig.games, h.store, ME, 60, MiniGameArt.empty, Modifier.fillMaxSize(), onBack = {}, fixedNow = h.up)
            }
        }
        settle(h.rig)
        val (_, lobbyLo) = titleLuma(HillDuelNoticeText.title)
        assertTrue(lobbyLo < 0.3, "기준선: 로비 제목은 밝은 바탕의 검은 글자 — 가장 어두운 점 $lobbyLo")
        h.store.applyState(state(h.wallMs, startMs = h.wallMs + 3_000))
        settle(h.rig)
        onNodeWithTag(HillDuelTags.MATCH).assertExists()
        val (matchHi, _) = titleLuma(HillDuelNoticeText.title)
        assertTrue(matchHi > 0.8, "판 창 제목이 어두운 바탕에 묻힌다 — 가장 밝은 점 $matchHi")
        h.rig.close()
    }

    // MARK: 큰 거리 숫자 — 서버 거리(12-07 결정)

    /** 판 그림 사진에서 오른쪽 위(큰 거리 숫자 자리 — 너비 오른쪽 45% · 높이 위 15%) 안 · 밖 차이. */
    private fun ImageBitmap.hudDiff(other: ImageBitmap): Pair<Double, Double> {
        val a = toPixelMap()
        val b = other.toPixelMap()
        assertEquals(a.width, b.width)
        assertEquals(a.height, b.height)
        var inside = 0.0
        var outside = 0.0
        for (y in 0 until a.height) for (x in 0 until a.width) {
            val p = a[x, y]
            val q = b[x, y]
            val d = (abs(p.red - q.red) + abs(p.green - q.green) + abs(p.blue - q.blue)).toDouble()
            if (x >= a.width * 0.55 && y <= a.height * 0.15) inside += d else outside += d
        }
        return inside to outside
    }

    /**
     * 없으면: 판 중 앱을 다시 켜면 새 엔진은 출발선부터라 판 그림의 큰 숫자가 엔진 거리(16 m)로 찍히고 진행 막대는 서버 거리(38 m)다
     * (12-07 에뮬레이터 resume 장면). 결정: 큰 숫자도 서버 거리(더 큰 쪽). 같은 판 · 같은 엔진 · 서버 거리만 다른 두 판을 그려
     * 큰 숫자 자리만 달라야 한다(엔진 거리를 그리면 두 그림이 똑같다). 결과 화면도 같다 — 큰 숫자 = 결과 카드의 서버 최종.
     */
    @Test
    fun bigDistanceNumberIsTheServerDistanceAfterARestartAndOnTheResult() = runDesktopComposeUiTest(400, 1100) {
        val fresh = hill()
        val revived = hill()
        fresh.store.applyState(state(fresh.wallMs, startMs = fresh.wallMs - 2_000))
        revived.store.applyState(state(revived.wallMs, startMs = revived.wallMs - 2_000, meDist = 38))
        var shown by mutableStateOf(fresh)
        var now by mutableStateOf(fresh.up)
        setContent { BoardTestTheme(dark = true) { GamesHillDuelMatchView(shown.store, 60, MiniGameArt.empty, Modifier.fillMaxSize(), fixedNow = now) } }
        fun shot(h: Hill, at: Double): ImageBitmap {
            repeat(3) { h.store.catchUpEngine(at) }
            h.up = at
            shown = h
            now = at
            waitForIdle()
            return onNodeWithTag(HillDuelTags.CANVAS).captureToImage()
        }
        val t = fresh.up + 0.5
        val base = shot(fresh, t)
        val resumed = shot(revived, t)
        val engine = assertNotNull(revived.store.game).score
        assertTrue(engine < 38, "기준선: 다시 켠 엔진($engine m)이 서버 거리(38 m)보다 짧지 않다 — 이 장면이 결함을 재지 못한다")
        assertEquals(engine, assertNotNull(fresh.store.game).score, "두 판의 엔진이 같은 자리가 아니다")
        val (inside, outside) = resumed.hudDiff(base)
        assertTrue(inside > 0, "다시 켠 판의 큰 숫자가 엔진 거리다 — 서버 거리(38 m)가 아니다")
        assertEquals(0.0, outside, "큰 숫자 자리 밖이 달라졌다 — 이 비교가 숫자만 재지 않는다")

        // 결과(서버 최종): 엔진이 없는 끝난 판(다시 켠 앱이 끝난 판을 받는다) — 큰 숫자가 결과 카드와 같은 서버 최종이어야 한다.
        val lost = hill()
        val won = hill()
        lost.store.applyState(state(lost.wallMs, startMs = lost.wallMs - 90_000, status = "finished", result = "opponent_win", winner = PEER, reason = "goal", finalMe = 0, finalOp = 1_000))
        won.store.applyState(state(won.wallMs, startMs = won.wallMs - 90_000, status = "finished", result = "opponent_win", winner = PEER, reason = "goal", finalMe = 712, finalOp = 1_000))
        val zero = shot(lost, lost.up)
        val final = shot(won, won.up)
        val (resultInside, _) = final.hudDiff(zero)
        assertTrue(resultInside > 0, "결과 화면의 큰 숫자가 서버 최종(712 m)이 아니다")
        for (h in listOf(fresh, revived, lost, won)) h.rig.close()
    }

    // MARK: 결과

    @Test
    fun resultCardShowsTheOutcomeAndBackToLobbyFoldsTheMatch() = runDesktopComposeUiTest(400, 1100) {
        val h = hill { respondWith("hill_duel_lobby") { _, _ -> lobbyJson(boardClockMs()) } }
        h.store.applyState(
            state(h.wallMs, startMs = h.wallMs - 90_000, status = "finished", result = "challenger_win", winner = ME, reason = "goal", finalMe = 1_000, finalOp = 712),
        )
        setContent { BoardTestTheme(dark = true) { GamesHillDuelMatchView(h.store, 60, MiniGameArt.empty, Modifier.fillMaxSize(), fixedNow = h.up) } }
        settle(h.rig)
        onNodeWithTag(HillDuelTags.RESULT).assertExists()
        onNodeWithText(HillDuelNoticeText.won, useUnmergedTree = true).assertExists()
        onNodeWithText(HillDuelNoticeText.rubyDelta(3), useUnmergedTree = true).assertExists()
        onNodeWithText(HillDuelNoticeText.lost, useUnmergedTree = true).assertDoesNotExist()
        val lobbies = h.rig.server.count("hill_duel_lobby")
        onNodeWithTag(HillDuelTags.BACK_TO_LOBBY).performClick()
        settle(h.rig)
        assertNull(h.store.match, "[로비로] 가 판을 접지 않았다")
        assertTrue(h.rig.server.count("hill_duel_lobby") > lobbies, "로비를 다시 읽는다")
        h.rig.close()
    }

    // MARK: 결과 카드 — 판 화면 안에 맞는 카드(12-07 검토 F2 · 아이폰 dc12d7d3 꼴)

    /**
     * 없으면: 판 화면이 결과 카드보다 낮아지면(가로로 눕힌 폰 · 화면 나누기 — 앱이 방향을 잠그지 않는다) 카드가 판 화면 키에 눌려 [로비로] 단추가
     * 40dp 중 20dp 로 찌그러졌다(320×300 · 글자 1.3). 크기 · 글자 배율마다 결과 겹의 카드가 판 화면 안에 온전히 서고 [로비로] 가 40dp 다 서는지 잰다:
     *  · 작은 폰 세로 + 큰 글자(320×445dp 판 화면 · 글자 2.0 → 판 상한 1.3) — 다 쓴 카드 그대로(까닭 글 있음 · 키 = 다 쓴 카드 제 키).
     *  · 320×300 · 640×284(가로) — 까닭 작게(까닭 글 있음 · 다 쓴 카드보다 낮음). · 320×240 — 까닭 없이 촘촘히.
     *  · ★ 기준선: 고르지 않고 다 쓴 카드를 같은 320×300 에 두면 [로비로] 가 40dp 보다 찌그러진다.
     * 카드는 한 벌만 짓는다(제목 글 노드 하나).
     */
    @Test
    fun resultCardPicksTheDensityThatFitsTheMatchView() = runDesktopComposeUiTest(700, 1000) {
        val h = hill()
        h.store.applyState(
            state(
                h.wallMs, startMs = h.wallMs - 90_000, status = "finished", result = "challenger_win", winner = ME, reason = "fuel",
                finalMe = 1_000, finalOp = 712, opName = "아주긴이름을가진상대방친구",
            ),
        )
        val reason = HillDuelNoticeText.reasonText(HillDuelEndReason.fuel, won = true)
        var w by mutableStateOf(320)
        var ht by mutableStateOf(900)
        var scale by mutableStateOf(1.3f)
        var direct by mutableStateOf(true)
        setContent {
            BoardTestTheme(dark = true) {
                val d = LocalDensity.current
                CompositionLocalProvider(LocalDensity provides Density(d.density, scale)) {
                    Box(Modifier.size(w.dp, ht.dp).testTag("view")) {
                        if (direct) {
                            // 고르지 않은 다 쓴 카드(지난 배치 — 판 화면 여백 16 안 가운데).
                            Box(Modifier.fillMaxSize().padding(16.dp), contentAlignment = Alignment.Center) {
                                HillDuelResultCard(h.store, h.store.snapshot(h.up), HillDuelResultDensity.full)
                            }
                        } else {
                            GamesHillDuelMatchView(h.store, 60, MiniGameArt.empty, Modifier.fillMaxSize(), fixedNow = h.up)
                        }
                    }
                }
            }
        }
        fun bounds(tag: String): Rect = onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        fun hasReason(): Boolean = onAllNodesWithText(reason, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        fun at(width: Int, height: Int, fontScale: Float, plain: Boolean) {
            w = width
            ht = height
            scale = fontScale
            direct = plain
            waitForIdle()
        }
        /** 다 쓴 카드의 제 키 — 같은 너비 · 넉넉한 판 화면 · 글자 1.3(판 화면 글자 상한). */
        fun fullHeight(width: Int): Float {
            at(width, 900, 1.3f, plain = true)
            return bounds(HillDuelTags.RESULT).height.also { assertTrue(it > 250, "다 쓴 카드 키가 이상하다 — $it") }
        }

        // ★ 기준선: 다 쓴 카드를 320×300 에 그대로 두면 찌그러진다.
        at(320, 300, 1.3f, plain = true)
        assertTrue(bounds(HillDuelTags.BACK_TO_LOBBY).height < 39.5f, "기준선이 결함을 재지 못한다 — 다 쓴 카드가 320×300 에 들어간다")

        data class Case(val width: Int, val height: Int, val fontScale: Float, val reason: Boolean, val full: Boolean)
        for (c in listOf(
            Case(320, 445, 2.0f, reason = true, full = true),
            Case(360, 516, 1.3f, reason = true, full = true),
            Case(320, 300, 1.3f, reason = true, full = false),
            Case(640, 284, 1.3f, reason = true, full = false),
            Case(320, 240, 1.3f, reason = false, full = false),
        )) {
            val fullHeight = fullHeight(c.width)
            at(c.width, c.height, c.fontScale, plain = false)
            val label = "${c.width}×${c.height} 글자 ${c.fontScale}"
            val view = bounds("view")
            val card = bounds(HillDuelTags.RESULT)
            val button = bounds(HillDuelTags.BACK_TO_LOBBY)
            assertTrue(card.top >= view.top - 0.5f && card.bottom <= view.bottom + 0.5f, "$label: 결과 카드가 판 화면 위아래로 넘친다 — $card / $view")
            assertTrue(card.left >= view.left - 0.5f && card.right <= view.right + 0.5f, "$label: 결과 카드가 판 화면 옆으로 넘친다 — $card / $view")
            assertTrue(abs(button.height - 40f) < 0.5f, "$label: [로비로] 가 찌그러졌다 — ${button.height}")
            assertTrue(button.top >= card.top && button.bottom <= card.bottom + 0.5f, "$label: [로비로] 가 카드 밖이다")
            assertEquals(c.reason, hasReason(), "$label: 까닭 글")
            if (c.full) assertEquals(fullHeight, card.height, 0.5f, "$label: 넉넉한데 다 쓴 카드가 아니다")
            else assertTrue(card.height < fullHeight - 1f, "$label: 촘촘한 카드가 아니다 — ${card.height} vs $fullHeight")
            assertEquals(1, onAllNodesWithText(HillDuelNoticeText.won, useUnmergedTree = true).fetchSemanticsNodes().size, "$label: 카드가 두 벌이다")
        }
        h.rig.close()
    }

    // MARK: G1 — 결과 카드가 뜨면 뒤의 판 그림 · 남은 시간이 멈춘다

    /**
     * 없으면: 끝난 판 화면이 다시 그려질 때마다(결과 카드 · 받은 신청 초읽기 · 모드 바꿈) 엔진을 지금으로 밀어 결과 카드 뒤에서 차가 굴러가고
     * 남은 시간이 줄었다. 같은 끝난 판을 5초 뒤 시각으로 다시 그려도 화면 전체가 한 픽셀도 안 바뀐다.
     * ★ 기준선: 같은 판이 끝나기 전에는 같은 5초에 판 그림 · 남은 시간이 바뀐다.
     */
    @Test
    fun finishedMatchViewIsAStillPicture() = runDesktopComposeUiTest(400, 1100) {
        val h = hill()
        h.store.applyState(state(h.wallMs, startMs = h.wallMs - 2_000, meSeq = 3))
        h.store.pedal(gas = true, down = true)
        var now by mutableStateOf(h.up)
        setContent { BoardTestTheme(dark = true) { GamesHillDuelMatchView(h.store, 60, MiniGameArt.empty, Modifier.fillMaxSize(), fixedNow = now) } }
        fun shot(at: Double): ImageBitmap {
            repeat(3) { h.store.catchUpEngine(at) }
            h.up = at
            now = at
            waitForIdle()
            return onRoot().captureToImage()
        }
        val t0 = h.up
        val live0 = shot(t0 + 0.5)
        val live1 = shot(t0 + 5.5)
        assertTrue(live1.diff(live0) > 0, "기준선: 판 중 5초면 판 그림 · 남은 시간이 바뀐다")
        h.store.applyState(
            state(
                h.wallMs, startMs = h.wallMs - 7_500, status = "finished", result = "challenger_win", winner = ME, reason = "resign",
                finalMe = 40, finalOp = 30, meSeq = 9,
            ),
        )
        val end0 = shot(t0 + 5.5)
        onNodeWithTag(HillDuelTags.RESULT).assertExists()
        val tick = assertNotNull(h.store.game).tick
        val end1 = shot(t0 + 10.5)
        assertEquals(tick, h.store.game?.tick, "결과 카드 뒤에서 엔진이 더 굴렀다")
        assertEquals(0.0, end1.diff(end0), "결과 카드 뒤 판 그림 · 남은 시간이 5초 사이 바뀌었다")
        h.rig.close()
    }

    /**
     * G1 경계(12-07 안드로이드 검토) — 끝나기 **전에** 방송이 멎어 흐렸던 유령(상대 연결 끊김으로 닫힌 판)도 결과 카드 뒤에선 흐리지 않는다
     * (맥 9c0a5c82 · 아이폰 Swift 코어 — 끝난 판 한 장은 유령을 흐리지 않는다). 없으면: 끝난 순간의 흐림이 굳어 결과 카드 뒤 유령이 아이폰보다 흐렸다.
     * 같은 판 둘 — 마지막 장이 2초 전인 판(멎음)과 0.8초 전인 판(같은 자리 장이 한 번 더 — 산 방송) — 을 같은 시각에 그려 판 그림을 견준다.
     * ★ 기준선: 판 중에는 둘이 다르다(멎은 쪽 유령이 흐리고 '연결 확인 중'). 결과 카드가 뜨면 두 판 그림이 같다.
     * 두 모드 화면 한 장씩을 ui/build/hill-review-g1 에 남긴다(구성 같음 · 색만 다름을 눈으로 대조).
     */
    @Test
    fun aGhostThatWentQuietBeforeTheEndIsNotDimmedBehindTheResult() = runDesktopComposeUiTest(400, 1100) {
        val quiet = hill()
        val live = hill()
        val ahead = HillGame(SEED.toULong(), HillGame.Mode.duelStandard)
        ahead.setControls(gas = true, brake = false)
        ahead.action()
        repeat(132) { ahead.step() }
        val head = HillDuelFrame.of(ahead, 1)
        for (h in listOf(quiet, live)) {
            h.store.applyState(state(h.wallMs, startMs = h.wallMs - 2_000, meSeq = 5))
            h.store.applyFrame(head)
        }
        val t0 = quiet.up
        live.up = t0 + 1.2
        live.store.applyFrame(head.copy(seq = 2)) // 같은 자리 장이 1.2초 뒤 한 번 더 — 방송이 살아 있다(자세는 같다)
        var shown by mutableStateOf(quiet)
        var now by mutableStateOf(t0)
        var dark by mutableStateOf(true)
        setContent { BoardTestTheme(dark = dark) { GamesHillDuelMatchView(shown.store, 60, MiniGameArt.empty, Modifier.fillMaxSize(), fixedNow = now) } }
        fun board(h: Hill, at: Double): ImageBitmap {
            repeat(3) { h.store.catchUpEngine(at) }
            h.up = at
            shown = h
            now = at
            waitForIdle()
            return onNodeWithTag(HillDuelTags.CANVAS).captureToImage()
        }
        val at = t0 + 2.0
        val quietPlaying = board(quiet, at)
        assertTrue(quiet.store.snapshot(at).ghostStale, "기준선: 마지막 장이 2초 전이면 판 중엔 흐림")
        val livePlaying = board(live, at)
        assertFalse(live.store.snapshot(at).ghostStale)
        assertTrue(quietPlaying.diff(livePlaying) > 0, "★ 기준선: 판 중엔 멎은 유령이 흐려 두 판 그림이 다르다")

        // 서버가 판을 닫는다(상대 연결 끊김 — 내 승). 결과 카드가 뜬다.
        for (h in listOf(quiet, live)) {
            h.store.applyState(
                state(
                    h.wallMs, startMs = h.wallMs - 2_000, status = "finished", result = "challenger_win", winner = ME, reason = "disconnect",
                    finalMe = 40, finalOp = 30, meSeq = 6,
                ),
            )
        }
        val quietEnd = board(quiet, at)
        onNodeWithTag(HillDuelTags.RESULT).assertExists()
        val liveEnd = board(live, at)
        assertEquals(0.0, quietEnd.diff(liveEnd), "끝나기 전에 흐렸던 유령이 결과 카드 뒤에서도 흐리다(아이폰 · 맥은 끝난 판 유령을 흐리지 않는다)")
        assertEquals(0.0, board(quiet, at + 5.0).diff(quietEnd), "결과 카드 뒤 판 그림이 5초 사이 바뀌었다")
        val out = File(System.getProperty("aingcheck.mpRoot"), "ui/build/hill-review-g1").apply { mkdirs() }
        for (mode in listOf(true, false)) {
            dark = mode
            board(quiet, at)
            ImageIO.write(onRoot().captureToImage().toAwtImage(), "png", File(out, "result-after-quiet-ghost-${if (mode) "dark" else "light"}.png"))
        }
        for (h in listOf(quiet, live)) h.rig.close()
    }

    // MARK: G2 — 출발 30초가 지난 판에서 다시 켠 앱은 다시 켠 자리에서 끝난다

    /**
     * 없으면: 출발 30초 뒤에 다시 켠 앱은 새 엔진이 따라잡는 사이 커피가 떨어져 다시 켠 자리(서버 거리)에서 끝나는데, 판정 기다림 알약과 결과 까닭이
     * '커피가 떨어졌어요'였다. 다시 켠 판은 '앱을 다시 켜서 이 판은 여기서 멈췄어요'(세 기기 같은 글).
     * ★ 기준선: 다시 켜지 않은 판이 같은 40초를 손 떼고 있으면 같은 자리에 커피 끝 글이 그대로 선다.
     */
    @Test
    fun restartedRunSaysItStoppedWhereTheAppRestarted() = runDesktopComposeUiTest(400, 1100) {
        val revived = hill()
        val plain = hill()
        // 다시 켠 앱: 서버엔 내 보고 7번 · 120 m · 출발 40초 전.
        revived.store.applyState(state(revived.wallMs, startMs = revived.wallMs - 40_000, meSeq = 7, meDist = 120))
        // 다시 켜지 않은 앱: 준비 전(내 보고 0)에 엔진을 지었고 같은 판이 40초 흘렀다.
        plain.store.applyState(state(plain.wallMs, startMs = null, meSeq = 0, meReady = false))
        plain.store.applyState(state(plain.wallMs, startMs = plain.wallMs - 40_000, meSeq = 6, meDist = 120))
        var shown by mutableStateOf(revived)
        var now by mutableStateOf(revived.up)
        setContent { BoardTestTheme(dark = true) { GamesHillDuelMatchView(shown.store, 60, MiniGameArt.empty, Modifier.fillMaxSize(), fixedNow = now) } }
        fun show(h: Hill) {
            repeat(30) { h.store.catchUpEngine(h.up) }
            shown = h
            now = h.up
            waitForIdle()
        }
        fun has(text: String) = onAllNodesWithText(text, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        show(plain)
        assertTrue(has(HillDuelNoticeText.outOfCoffee) && !has(HillDuelNoticeText.restartStopped), "기준선: 다시 켜지 않은 판의 커피 끝은 커피 글")
        show(revived)
        assertTrue(revived.store.stoppedByRestart, "출발 40초 뒤 다시 켠 앱이 다시 켠 자리 끝으로 안 섰다")
        assertTrue(has(HillDuelNoticeText.restartStopped), "다시 켠 판 판정 기다림에 다시 켬 글이 없다")
        assertFalse(has(HillDuelNoticeText.outOfCoffee), "다시 켠 판에 '커피가 떨어졌어요'가 남았다")
        assertTrue(has(HillDuelNoticeText.judging))

        // 결과(둘 다 커피 끝 — 상대가 더 멀리): 까닭 한 줄도 다시 켬. ★ 기준선: 다시 켜지 않은 판의 같은 결과는 커피 까닭.
        for (h in listOf(plain, revived)) {
            h.store.applyState(
                state(
                    h.wallMs, startMs = h.wallMs - 42_000, status = "finished", result = "challenger_win", winner = PEER, reason = "fuel",
                    finalMe = 120, finalOp = 300, meSeq = 9, meOutMs = h.wallMs - 1_000,
                ),
            )
        }
        val fuelLine = HillDuelNoticeText.reasonText(HillDuelEndReason.fuel, won = false)
        show(plain)
        onNodeWithTag(HillDuelTags.RESULT).assertExists()
        assertTrue(has(fuelLine) && !has(HillDuelNoticeText.restartStopped), "기준선: 다시 켜지 않은 판의 결과 까닭은 커피")
        show(revived)
        assertTrue(has(HillDuelNoticeText.lost) && has(HillDuelNoticeText.restartStopped), "다시 켠 판의 결과 까닭이 다시 켬이 아니다")
        assertFalse(has(fuelLine), "다시 켠 판 결과에 커피 까닭이 남았다")
        assertTrue(has(HillDuelNoticeText.meters(120)), "다시 켠 판의 내 거리는 서버 거리 그대로")
        for (h in listOf(plain, revived)) h.rig.close()
    }

    // MARK: G3 — 결과를 보는 동안 온 신청(다시 하기) — 아이폰 7cc8be12

    /**
     * 없으면: 판 화면은 탭 막대가 숨어 결과를 보는 동안 온 신청(다시 하기)이 로비로 나가기 전엔 어디에도 안 보인다(60초면 만료). 결과 카드 밑에
     * 받은 신청 한 장(거절 · 수락)이 서고, 수락하면 이 화면이 그대로 새 판(준비 기다림)으로 넘어간다. 두 카드는 화면 안에 겹치지 않고 [로비로] 는 40dp.
     * ★ 기준선: 받은 신청이 없으면 자리도 없다.
     */
    @Test
    fun resultShowsTheRematchInviteAndAcceptingStartsTheNextMatch() = runDesktopComposeUiTest(400, 1100) {
        val rematch = "eeeeeeee-0000-4000-8000-000000000001"
        var offer = false
        val h = hill {
            respondWith("hill_duel_android_min_build") { _, _ -> "1" }
            respondWith("hill_duel_lobby") { _, _ ->
                if (offer) lobbyJson(boardClockMs()) else lobbyJson(boardClockMs()).replace(Regex(""""incoming":\[.*?\],"outgoing""""), """"incoming":[],"outgoing"""")
            }
            respondWith("hill_duel_respond") { _, _ ->
                """{"status":"ok","accepted":true,"state":${stateJson(boardClockMs(), startMs = null, meSeq = 0, meReady = false, matchID = rematch)}}"""
            }
        }
        h.store.appBuild = { 10 }
        h.store.applyState(
            state(h.wallMs, startMs = h.wallMs - 90_000, status = "finished", result = "challenger_win", winner = ME, reason = "goal", finalMe = 1_000, finalOp = 712),
        )
        var w by mutableStateOf(400)
        var ht by mutableStateOf(1_000)
        var dark by mutableStateOf(false)
        setContent {
            BoardTestTheme(dark = dark) {
                Box(Modifier.size(w.dp, ht.dp).testTag("view")) {
                    GamesHillDuelScreen(h.rig.games, h.store, ME, 60, MiniGameArt.empty, Modifier.fillMaxSize(), onBack = {}, fixedNow = h.up)
                }
            }
        }
        h.rig.scope.launch { h.store.refreshDoor(force = true) }
        settle(h.rig)
        assertTrue(h.store.doorOpen)
        onNodeWithTag(HillDuelTags.RESULT).assertExists()
        onNodeWithTag(HillDuelTags.REMATCH).assertDoesNotExist() // ★ 기준선: 받은 신청이 없으면 자리도 없다.
        // 결과를 보는 동안 다시 하기 신청이 온다(초인종 → 로비).
        offer = true
        h.store.handleSignal()
        settle(h.rig)
        assertEquals(1, h.store.visibleInvites.size)
        fun bounds(tag: String): Rect = onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        for ((width, height) in listOf(400 to 1_000, 360 to 640, 320 to 568)) {
            w = width
            ht = height
            waitForIdle()
            val label = "${width}×$height"
            val view = bounds("view")
            val card = bounds(HillDuelTags.RESULT)
            val slot = bounds(HillDuelTags.REMATCH)
            val back = bounds(HillDuelTags.BACK_TO_LOBBY)
            assertTrue(slot.top >= card.bottom - 0.5f, "$label: 다시 하기 카드가 결과 카드와 겹친다 — $card / $slot")
            assertTrue(card.top >= view.top - 0.5f && slot.bottom <= view.bottom + 0.5f, "$label: 결과 · 다시 하기 카드가 화면 밖이다 — $card / $slot / $view")
            assertTrue(abs(back.height - 40f) < 0.5f, "$label: [로비로] 가 찌그러졌다 — ${back.height}")
            assertTrue(bounds(HillDuelTags.accept(rematch)).bottom <= view.bottom + 0.5f, "$label: [수락] 이 화면 밖이다")
        }
        // H1: 다시 하기 카드 글도 아이폰 카드 그대로('비님의 신청' / '판돈 3루비 · 이기면 +3') — 옛 '…을 신청했어요' · '판돈 3 · 이기면 +3' 이 아니다.
        onNodeWithText(HillDuelNoticeText.incomingFrom("비"), useUnmergedTree = true).assertExists()
        onNodeWithText("판돈 3루비 · 이기면 +3", substring = true, useUnmergedTree = true).assertExists()
        assertEquals(0, onAllNodesWithText("신청했어요", substring = true, useUnmergedTree = true).fetchSemanticsNodes().size, "다시 하기 카드에 옛 제목 글이 남았다")
        // 두 모드 한 장씩(구성 같음 · 색만 다름 — 대표 상시 규칙) — 폰 크기 360×640.
        w = 360
        ht = 640
        for (mode in listOf(true, false)) {
            dark = mode
            waitForIdle()
            savePng("h1-rematch-${if (mode) "dark" else "light"}")
        }
        dark = false
        waitForIdle()
        onNodeWithTag(HillDuelTags.accept(rematch)).performClick()
        settle(h.rig)
        assertEquals(1, h.rig.server.count("hill_duel_respond"))
        val body = h.rig.server.last("hill_duel_respond")
        assertTrue(body.str("p_match_id") == rematch && body.body["p_accept"].toString() == "true", "수락이 다시 하기 판으로 안 갔다 — ${body.body}")
        assertEquals(rematch, h.store.match?.id, "수락했는데 새 판으로 안 넘어갔다")
        waitForIdle()
        onNodeWithTag(HillDuelTags.RESULT).assertDoesNotExist()
        onNodeWithTag(HillDuelTags.REMATCH).assertDoesNotExist()
        onNodeWithText(HillDuelNoticeText.waitingReady, useUnmergedTree = true).assertExists()
        h.rig.close()
    }

    /**
     * 12-18 묘기 코스 1:1(#d_PZX2vbgQZGea 디자인 확인 장) — 앱의 1:1 은 묘기 코스다. 가속만 밟아 점프대 골 · 웅덩이 · 다리 · 고리가
     * 판 앞쪽에 서는 첫 때를 두 모드로 찍는다(AINGCHECK_HILL_STUNT_RENDER_DIR 이 있으면 그 폴더에 android-<모드>-duel-race.png).
     */
    @Test
    fun stuntCourseRacePictures() {
        for (dark in listOf(true, false)) runDesktopComposeUiTest(390, 844) {
            val h = hill()
            assertEquals(HillGame.Course.stunt, h.store.course)
            h.store.applyState(state(h.wallMs, startMs = h.wallMs))
            h.store.pedal(gas = true, down = true)
            var now by mutableStateOf(h.up)
            // 앱 판 화면 틀 그대로(GamesHillDuelScreen 의 판 갈래 — 판 창 바탕 + 어두운 머리 줄) · 바깥 테마만 모드를 따른다.
            setContent { BoardTestTheme(dark = dark) { MatchFrame(h.store, now) } }
            val t0 = h.up
            var t = 1.0
            var found = false
            while (t <= 30.0) {
                repeat(3) { h.store.catchUpEngine(t0 + t) }
                val game = h.store.game
                val course = game?.terrain?.stunt
                if (game != null && course != null && game.phase == HillGame.Phase.Running) {
                    val frame = com.yehsung.aingcheck.ui.games.minigame.hill.HillFrame(game)
                    found = course.zones.any { z ->
                        val feature = when (z.piece) {
                            HillStuntPiece.kicker, HillStuntPiece.pit -> z.lipN
                            HillStuntPiece.bridge -> z.anchorN
                            HillStuntPiece.loop -> z.entryN
                            else -> return@any false
                        }
                        val x = frame.sx(feature * 0.5f)
                        x > 190 && x < com.yehsung.aingcheck.ui.games.minigame.hill.HillDrawing.logicalWidth - 40
                    }
                }
                if (found) break
                t += 0.2
            }
            assertTrue(found, "30초 안에 점프대 · 웅덩이 · 다리 · 고리가 판에 서는 때를 못 찾았다")
            h.up = t0 + t
            now = t0 + t
            waitForIdle()
            val dir = System.getenv("AINGCHECK_HILL_STUNT_RENDER_DIR")?.let { File(it) } ?: File(System.getProperty("aingcheck.mpRoot"), "ui/build/hill-stunt")
            dir.mkdirs()
            ImageIO.write(onRoot().captureToImage().toAwtImage(), "png", File(dir, "android-${if (dark) "dark" else "light"}-duel-race.png"))
            h.rig.close()
        }
    }

    private fun boardClockMs(): Double = 1_900_000_000_000.0

    // MARK: 12-07 결정 H1~H4 — 렌더는 ui/build/hill-review-h 에(두 모드)

    private fun DesktopComposeUiTest.savePng(name: String) {
        val out = File(System.getProperty("aingcheck.mpRoot"), "ui/build/hill-review-h").apply { mkdirs() }
        ImageIO.write(onRoot().captureToImage().toAwtImage(), "png", File(out, "$name.png"))
    }

    /** 앱 판 화면 그대로의 틀(`GamesHillDuelScreen` 의 판 갈래 — 어두운 창 바탕 + 어두운 머리 줄). 판 화면만 그리면 바탕이 비어 흰 글자가 안 보인다. */
    @Composable
    private fun MatchFrame(store: HillDuelStore, now: Double) {
        Column(Modifier.fillMaxSize().background(HillDuelPalette.window)) {
            AingTheme(dark = true) { GamesHeaderBar(HillDuelNoticeText.title, onBack = {}) }
            GamesHillDuelMatchView(store, 60, MiniGameArt.empty, Modifier.fillMaxSize(), fixedNow = now)
        }
    }

    private fun DesktopComposeUiTest.has(text: String): Boolean = onAllNodesWithText(text, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    /** 받은 신청 둘(판돈 5 · 판돈 없이) 로비. [outgoingStake] 가 있으면 보낸 신청 한 줄(단팥에게 · 33초 남음)도 싣는다. */
    private fun twoInviteLobbyJson(nowMs: Double, outgoingStake: Int? = null): String {
        val outgoing = outgoingStake?.let {
            """{"match_id":"eeeeeeee-0000-4000-8000-000000000009","to":{"id":"00000000-0000-4000-8000-0000000000e4","display_name":"단팥"},"stake":$it,""" +
                """"expires_at_ms":${nowMs.toLong() + 33_000},"terrain_version":2,"physics_version":4}"""
        } ?: "null"
        return """{"status":"ok","server_now_ms":${nowMs.toLong()},"stakes":[3,5,10],"goal_m":1000,"limit_s":180,"terrain_version":2,"physics_version":4,""" +
            """"me":{"ruby_balance":20,"wins":0,"losses":0,"draws":0,"active_match_id":null,"incoming":[""" +
            """{"match_id":"eeeeeeee-0000-4000-8000-000000000001","from":{"id":"$PEER","display_name":"구름빵"},"stake":5,""" +
            """"expires_at_ms":${nowMs.toLong() + 42_000},"terrain_version":2,"physics_version":4},""" +
            """{"match_id":"eeeeeeee-0000-4000-8000-000000000002","from":{"id":"00000000-0000-4000-8000-0000000000e3","display_name":"초코칩"},"stake":0,""" +
            """"expires_at_ms":${nowMs.toLong() + 51_000},"terrain_version":2,"physics_version":4}],"outgoing":$outgoing},""" +
            """"users":[{"id":"$PEER","display_name":"구름빵","capable":true,"is_working":true}]}"""
    }

    /**
     * H5 · H7(12-07 결정 — 앞 물결 H1 의 '판돈 없으면 남은 초만'을 바꿈): 받은 신청 카드 제목은 아이폰 그대로('구름빵님의 신청'), 둘째 줄은
     * '판돈 5루비 · 이기면 +5 · 42초 남음' · 판돈 없는 신청은 다른 대결 게임과 같게 '판돈 없이 · 51초 남음'(H5). 보낸 신청 줄도 같은 꼴
     * '판돈 3루비 · 이기면 +3 · 33초 남음'(판돈 없으면 '판돈 없이 · 33초 남음' — H7 · 아이폰 보낸 신청 줄).
     * 없으면: 판돈 없는 받은 신청이 '51초 남음'만, 보낸 신청 줄이 '3루비 · 33초 남음'이었다. ★ 기준선: 판돈 있는 받은 신청은 앞 물결과 같은 글.
     */
    @Test
    fun h5h7_lobbyInviteLinesReadLikeTheIPhone() = runDesktopComposeUiTest(400, 900) {
        var outgoingStake = 3
        val h = hill {
            respondWith("hill_duel_android_min_build") { _, _ -> "1" }
            respondWith("hill_duel_lobby") { _, _ -> twoInviteLobbyJson(boardClockMs(), outgoingStake) }
        }
        h.store.appBuild = { 10 }
        var dark by mutableStateOf(false)
        setContent { BoardTestTheme(dark = dark) { GamesHillDuelScreen(h.rig.games, h.store, ME, 60, MiniGameArt.empty, Modifier.fillMaxSize(), onBack = {}, fixedNow = h.up) } }
        h.rig.scope.launch {
            h.store.refreshDoor(force = true)
            h.store.loadLobby(users = true)
        }
        settle(h.rig)
        assertEquals(2, h.store.visibleInvites.size, "기준선: 받은 신청 둘이 보인다")
        assertEquals(3L, h.store.outgoing?.stake, "기준선: 보낸 신청 한 줄(판돈 3)")
        assertTrue(has("구름빵님의 신청") && has("초코칩님의 신청"), "받은 신청 제목이 아이폰 글('…님의 신청')이 아니다")
        assertTrue(has("판돈 5루비 · 이기면 +5 · 42초 남음"), "★ 기준선: 판돈 있는 신청의 둘째 줄이 아이폰 글이 아니다")
        assertTrue(has("판돈 없이 · 51초 남음"), "판돈 없는 받은 신청의 둘째 줄이 '판돈 없이 · 51초 남음'이 아니다(H5 — 다른 대결 게임 꼴)")
        assertFalse(has("51초 남음"), "판돈 없는 받은 신청이 남은 초만('51초 남음')이다 — 앞 물결 글이 남았다(H5)")
        assertTrue(has("단팥님의 대답을 기다려요"), "기준선: 보낸 신청 줄 제목")
        assertTrue(has("판돈 3루비 · 이기면 +3 · 33초 남음"), "보낸 신청 줄 판돈 글이 아이폰 꼴('판돈 3루비 · 이기면 +3 · 33초 남음')이 아니다(H7)")
        assertEquals(0, onAllNodesWithText("이기면 +0", substring = true, useUnmergedTree = true).fetchSemanticsNodes().size, "판돈 없는 신청에 '이기면 +0' 줄이 섰다")
        assertEquals(0, onAllNodesWithText("신청했어요", substring = true, useUnmergedTree = true).fetchSemanticsNodes().size, "옛 제목 글이 남았다")
        for (mode in listOf(true, false)) {
            dark = mode
            waitForIdle()
            savePng("h5h7-lobby-invites-${if (mode) "dark" else "light"}")
        }
        // 판돈 없는 보낸 신청(H7 — '판돈 없이').
        outgoingStake = 0
        h.rig.scope.launch { h.store.loadLobby(users = false) }
        settle(h.rig)
        assertEquals(0L, h.store.outgoing?.stake)
        assertTrue(has("판돈 없이 · 33초 남음"), "판돈 없는 보낸 신청 줄이 '판돈 없이 · 33초 남음'이 아니다(H7)")
        assertFalse(has("판돈 3루비 · 이기면 +3 · 33초 남음"), "판돈이 바뀐 보낸 신청 줄이 옛 판돈 글을 들고 있다")
        for (mode in listOf(true, false)) {
            dark = mode
            waitForIdle()
            savePng("h7-outgoing-free-${if (mode) "dark" else "light"}")
        }
        h.rig.close()
    }

    /**
     * H5(12-07 결정): 결과 화면 다시 하기 자리의 판돈 없는 받은 신청도 로비 카드와 같은 글 '판돈 없이 · 51초 남음'(같은 카드 부품).
     * ★ 기준선: 결과 카드 · 다시 하기 자리가 선다.
     */
    @Test
    fun h5_rematchCardWithoutAStakeSaysNoStake() = runDesktopComposeUiTest(360, 640) {
        val h = hill {
            respondWith("hill_duel_android_min_build") { _, _ -> "1" }
            // 판돈 없는 신청 하나만(다시 하기 자리는 가장 먼저 온 한 장).
            respondWith("hill_duel_lobby") { _, _ ->
                twoInviteLobbyJson(boardClockMs()).replace(Regex("""\{"match_id":"eeeeeeee-0000-4000-8000-000000000001".*?\},\{"match_id":"eeeeeeee-0000-4000-8000-000000000002""""),
                    """{"match_id":"eeeeeeee-0000-4000-8000-000000000002"""")
            }
        }
        h.store.appBuild = { 10 }
        h.store.applyState(
            state(h.wallMs, startMs = h.wallMs - 90_000, status = "finished", result = "challenger_win", winner = ME, reason = "goal", finalMe = 1_000, finalOp = 712),
        )
        var dark by mutableStateOf(true)
        setContent { BoardTestTheme(dark = dark) { GamesHillDuelScreen(h.rig.games, h.store, ME, 60, MiniGameArt.empty, Modifier.fillMaxSize(), onBack = {}, fixedNow = h.up) } }
        h.rig.scope.launch {
            h.store.refreshDoor(force = true)
            h.store.loadLobby(users = true)
        }
        settle(h.rig)
        assertEquals(listOf(0L), h.store.visibleInvites.map { it.stake }, "기준선: 판돈 없는 받은 신청 하나")
        onNodeWithTag(HillDuelTags.RESULT).assertExists()
        onNodeWithTag(HillDuelTags.REMATCH).assertExists()
        assertTrue(has("초코칩님의 신청"), "다시 하기 카드 제목")
        assertTrue(has("판돈 없이 · 51초 남음"), "다시 하기 카드의 판돈 없는 신청 줄이 '판돈 없이 · 51초 남음'이 아니다(H5)")
        assertFalse(has("51초 남음"), "다시 하기 카드가 남은 초만이다 — 앞 물결 글(H5)")
        for (mode in listOf(true, false)) {
            dark = mode
            waitForIdle()
            savePng("h5-rematch-free-${if (mode) "dark" else "light"}")
        }
        h.rig.close()
    }

    /**
     * H8(12-07 결정): 다른 기기에서 하는 판을 지켜보는 화면엔 [기권]이 없다(아이폰 판 머리 [기권]과 같은 문 — 안 끝난 이 기기 판만).
     * 없으면: 지켜보는 화면 맨 아래에 [기권]이 섰다. ★ 기준선: 같은 시각 이 기기가 두는 판에는 [기권]이 있다.
     */
    @Test
    fun h8_watchingAnotherDevicesRunHasNoResign() = runDesktopComposeUiTest(400, 1100) {
        val mine = hill()
        val other = hill()
        mine.store.applyState(state(mine.wallMs, startMs = mine.wallMs - 50_000, meSeq = 0))
        other.store.applyState(state(other.wallMs, startMs = other.wallMs - 50_000, myDevice = "other"))
        var shown by mutableStateOf(mine)
        var dark by mutableStateOf(true)
        setContent { BoardTestTheme(dark = dark) { MatchFrame(shown.store, shown.up) } }
        waitForIdle()
        assertNotNull(mine.store.game, "기준선: 이 기기 판엔 엔진이 있다")
        onNodeWithTag(HillDuelTags.RESIGN, useUnmergedTree = true).assertExists() // ★ 기준선: 이 기기 판은 [기권]이 있다.
        shown = other
        waitForIdle()
        assertTrue(has(HillDuelNoticeText.otherDevice), "기준선: 다른 기기 카드")
        onNodeWithTag(HillDuelTags.RESIGN, useUnmergedTree = true).assertDoesNotExist()
        assertFalse(has(HillDuelNoticeText.resign), "다른 기기 판을 지켜보는 화면에 [기권] 글이 남았다")
        for (mode in listOf(true, false)) {
            dark = mode
            waitForIdle()
            savePng("h8-other-device-no-resign-${if (mode) "dark" else "light"}")
        }
        for (h in listOf(mine, other)) h.rig.close()
    }

    /**
     * H2(12-07 결정): '다른 기기에서 이 판을 하고 있어요' 카드에는 '곧 출발해요' 부제가 없다(아이폰 7cc8be12 — 다른 기기 판은 판 내내 이 겹이라 이미 달리는
     * 판에도 거짓말이 된다). 같은 카드의 남은 시간은 판 시계로 흐른다(H3 — 엔진이 없어도). ★ 기준선: 이 기기 판의 준비 기다림 카드는 부제 그대로.
     */
    @Test
    fun h2_otherDeviceCardHasNoGetReadyLineAndItsClockRuns() = runDesktopComposeUiTest(400, 1100) {
        val other = hill()
        val waiting = hill()
        other.store.applyState(state(other.wallMs, startMs = other.wallMs - 50_000, myDevice = "other"))
        waiting.store.applyState(state(waiting.wallMs, startMs = null))
        var shown by mutableStateOf(waiting)
        var now by mutableStateOf(waiting.up)
        var dark by mutableStateOf(true)
        setContent { BoardTestTheme(dark = dark) { MatchFrame(shown.store, now) } }
        fun show(h: Hill, at: Double) {
            h.up = at
            shown = h
            now = at
            waitForIdle()
        }
        show(waiting, waiting.up)
        assertTrue(has(HillDuelNoticeText.waitingReady) && has(HillDuelNoticeText.getReady), "★ 기준선: 이 기기 판 준비 기다림 카드는 '곧 출발해요'가 있다")
        show(other, other.up)
        assertTrue(has(HillDuelNoticeText.otherDevice), "다른 기기 카드가 없다")
        assertFalse(has(HillDuelNoticeText.getReady), "다른 기기 카드에 '곧 출발해요'가 남았다")
        assertNull(other.store.game, "기준선: 다른 기기 판엔 엔진이 없다")
        assertTrue(has("2:10") && !has("3:00"), "다른 기기 판 남은 시간이 판 시계(출발 50초 뒤 = 2:10)가 아니다")
        for (mode in listOf(true, false)) {
            dark = mode
            waitForIdle()
            savePng("h2-other-device-${if (mode) "dark" else "light"}")
        }
        show(other, other.up + 10.0)
        assertTrue(has("2:00"), "다른 기기 판 남은 시간이 안 흐른다")
        for (h in listOf(other, waiting)) h.rig.close()
    }

    /**
     * H3(12-07 결정): 판 화면 '남은 시간'은 판 시계다 — 내 판이 먼저 끝난 판(손 떼고 30초에 커피 끝) · 출발 40초 뒤 다시 켠 판에서도 상대가 달리는 동안
     * 실제 남은 시간이 흐른다. 결과 카드가 뜨면 멈추되 그 값은 판이 끝난 시각의 판 시계(3분 끝이면 0:00).
     * 없으면: 엔진이 커피 끝에 서서 '2:30' 에 굳었고, 3분 끝 결과 뒤에도 '2:30' 이었다. ★ 기준선: 그 자리 엔진이 센 남은 시간은 2:30 이다.
     */
    @Test
    fun h3_clockRunsAfterMyRunEndsAndFreezesAtTheEndOfTheMatch() = runDesktopComposeUiTest(400, 1100) {
        val first = hill()
        val revived = hill()
        // 내 판이 먼저 끝난 판: 준비 전(내 보고 0)에 엔진을 짓고 같은 판이 40초 흘렀다(손 뗌 — 30초에 커피 끝).
        first.store.applyState(state(first.wallMs, startMs = null, meSeq = 0, meReady = false))
        first.store.applyState(state(first.wallMs, startMs = first.wallMs - 40_000, meSeq = 6, meDist = 120))
        // 다시 켠 앱: 서버엔 내 보고 7번 · 120 m · 출발 40초 전.
        revived.store.applyState(state(revived.wallMs, startMs = revived.wallMs - 40_000, meSeq = 7, meDist = 120))
        var shown by mutableStateOf(first)
        var now by mutableStateOf(first.up)
        var dark by mutableStateOf(true)
        setContent { BoardTestTheme(dark = dark) { MatchFrame(shown.store, now) } }
        fun show(h: Hill, at: Double) {
            repeat(30) { h.store.catchUpEngine(at) }
            h.up = at
            shown = h
            now = at
            waitForIdle()
        }
        fun engineClock(h: Hill): Int = kotlin.math.ceil(assertNotNull(h.store.game?.duelTicksLeft).toDouble() / HillGame.stepsPerSecond).toInt()
        for ((label, h) in listOf("먼저 끝난 판" to first, "다시 켠 판" to revived)) {
            val t = h.up
            show(h, t)
            assertEquals(HillGame.EndReason.outOfCoffee, h.store.game?.endReason, "$label: 기준선 — 내 판은 커피 끝으로 섰다")
            assertEquals(150, engineClock(h), "$label: ★ 기준선 — 엔진이 센 남은 시간은 2:30 에 서 있다")
            assertTrue(has("2:20") && !has("2:30"), "$label: 남은 시간이 판 시계(출발 40초 뒤 = 2:20)가 아니다")
            show(h, t + 10.0)
            assertTrue(has("2:10"), "$label: 상대가 달리는 동안 남은 시간이 안 흐른다")
            if (h === revived) {
                for (mode in listOf(true, false)) {
                    dark = mode
                    waitForIdle()
                    savePng("h3-restarted-clock-${if (mode) "dark" else "light"}")
                }
                dark = true
            }
        }
        // 3분 끝으로 닫힌 판(내 커피는 30초에 떨어졌다) — 결과 카드 뒤 남은 시간 0:00, 5초 뒤에도 그대로.
        first.store.applyState(
            state(
                first.wallMs, startMs = first.wallMs - 184_000, status = "finished", result = "challenger_win", winner = PEER, reason = "time",
                finalMe = 120, finalOp = 640, meSeq = 9, meOutMs = first.wallMs - 154_000,
            ),
        )
        show(first, first.up)
        onNodeWithTag(HillDuelTags.RESULT).assertExists()
        assertEquals(150, engineClock(first), "★ 기준선: 엔진은 2:30 에 서 있다")
        assertTrue(has("0:00") && !has("2:30"), "3분 끝으로 닫힌 판의 결과 뒤 남은 시간이 0:00 이 아니다")
        for (mode in listOf(true, false)) {
            dark = mode
            waitForIdle()
            savePng("h3-time-result-${if (mode) "dark" else "light"}")
        }
        show(first, first.up + 5.0)
        assertTrue(has("0:00"))
        for (h in listOf(first, revived)) h.rig.close()
    }

    /**
     * H4(12-07 결정): 3분이 지나 판정을 기다리는 사이 앱을 다시 켜면 끝 알약은 '다시 켬' 글이 아니라 3분 끝 글('3분 끝! 판정을 기다려요' · '판정 중…').
     * 없으면: 새 엔진이 따라잡다 커피가 떨어져 '앱을 다시 켜서 이 판은 여기서 멈췄어요'가 섰다. ★ 기준선: 3분 전(출발 178초)에 다시 켠 앱은 다시 켬 글.
     */
    @Test
    fun h4_relaunchAfterTheThreeMinutesSaysTimeUp() = runDesktopComposeUiTest(400, 1100) {
        val late = hill()
        val early = hill()
        late.store.applyState(state(late.wallMs, startMs = late.wallMs - 181_500, meSeq = 40, meDist = 640))
        early.store.applyState(state(early.wallMs, startMs = early.wallMs - 178_000, meSeq = 40, meDist = 640))
        // 처음엔 다른 판을 그려 둔다 — 보여 줄 판을 바꿔야 다시 그린다(같은 판 · 같은 시각이면 따라잡은 엔진을 화면이 모른다).
        var shown by mutableStateOf(late)
        var now by mutableStateOf(late.up)
        var dark by mutableStateOf(true)
        setContent { BoardTestTheme(dark = dark) { MatchFrame(shown.store, now) } }
        waitForIdle()
        // 12-07 세 기기 대조: 따라잡기 전 첫 장(엔진은 아직 달림 — 한 번에 2초씩)부터 3분 끝 알약 · 0:00(맥 · 아이폰 Swift `clockEnded` 와 같다).
        assertNull(late.store.game?.endReason, "★ 기준선: 첫 장은 새 엔진이 따라잡기 전이다")
        assertTrue(has(HillDuelNoticeText.timeUpLine) && has("0:00"), "3분 뒤 다시 켠 앱의 첫 장(따라잡기 전)에 3분 끝 알약이 없다")
        fun show(h: Hill) {
            repeat(120) { h.store.catchUpEngine(h.up) }
            shown = h
            now = h.up
            waitForIdle()
        }
        show(early)
        assertTrue(early.store.stoppedByRestart && has(HillDuelNoticeText.restartStopped), "★ 기준선: 3분 전 다시 켠 앱은 다시 켬 글")
        show(late)
        assertEquals(HillGame.EndReason.outOfCoffee, late.store.game?.endReason, "기준선: 새 엔진은 따라잡다 커피가 떨어진다")
        assertTrue(has(HillDuelNoticeText.timeUpLine) && has(HillDuelNoticeText.judging), "3분 뒤 다시 켠 앱의 끝 알약이 3분 끝 글이 아니다")
        assertFalse(has(HillDuelNoticeText.restartStopped), "3분 뒤 다시 켠 앱에 다시 켬 글이 섰다")
        assertFalse(has(HillDuelNoticeText.outOfCoffee), "3분 뒤 다시 켠 앱에 커피 글이 섰다")
        assertTrue(has("0:00"), "3분 뒤 남은 시간이 0:00 이 아니다")
        for (mode in listOf(true, false)) {
            dark = mode
            waitForIdle()
            savePng("h4-relaunch-after-3min-${if (mode) "dark" else "light"}")
        }
        for (h in listOf(late, early)) h.rig.close()
    }

    // MARK: 12-07 세 기기 대조 — 폰 글 맞춤(아이폰 `GamesHillDuelText` 글 그대로 · ①②④⑤⑥⑧⑩)

    /** 폰에만 있는 줄의 글자 — 아이폰 `GamesHillDuelText`(cb7860b4)와 같은 값으로 잰다. 판돈 · 승점 경계(0 · 음수 · 모름)도. */
    @Test
    fun textAlign_phoneLinesAreTheIPhoneText() {
        assertEquals("근무 중이 아니어도 신청하고 받을 수 있어요", HillDuelPhoneText.lobbyCaption)
        assertEquals("상대 목록을 불러오고 있어요", HillDuelPhoneText.loadingUsers)
        assertEquals("순위를 불러오고 있어요", HillDuelPhoneText.rankLoading)
        assertEquals("승점 = 승 − 패", HillDuelPhoneText.rankHelp)
        assertEquals("판 중에 앱을 나가면 판이 멈춰서 15초 뒤에 져요. 대결이 끝날 때까지 앱을 켜 두세요.", HillDuelPhoneText.leaveWarning)
        assertEquals("승점 +3", HillDuelPhoneText.points(3))
        assertEquals("승점 +0", HillDuelPhoneText.points(0), "아이폰 `points(0)` = '승점 +0'")
        assertEquals("승점 -2", HillDuelPhoneText.points(-2))
        assertEquals("아직 기록이 없어요", HillDuelPhoneText.record(null, null, null, 4))
        assertEquals("3승 1패 0무 · 12등", HillDuelPhoneText.record(3, 1, null, 12), "★ 기준선: 승 수가 있으면 전적 · 등수")
        assertEquals("0승 0패 0무", HillDuelPhoneText.record(0, 0, 0, null))
        assertEquals("기권하면 이 판은 지고 판돈 5루비를 잃어요", HillDuelPhoneText.resignWarning(5))
        assertEquals("기권하면 이 판은 져요", HillDuelPhoneText.resignWarning(0))
        assertEquals("기권하면 이 판은 져요", HillDuelPhoneText.resignWarning(null), "판돈을 모르면 잃는 루비를 말하지 않는다(아이폰 guard)")
        assertEquals("기권하기" to "계속하기", HillDuelPhoneText.confirmResign to HillDuelPhoneText.keepPlaying)
    }

    /** 받은 신청 하나 · 사람 둘(근무 중 '비' · 막힘 없는 '초코칩') 로비와 승점 +3 · 0 · −2 순위(나는 2등). */
    private fun alignLobbyJson(nowMs: Double): String = lobbyJson(nowMs).replace(
        """"users":[{"id":"$PEER","display_name":"비","capable":true,"is_working":true}]""",
        """"users":[{"id":"$PEER","display_name":"비","capable":true,"is_working":true},""" +
            """{"id":"00000000-0000-4000-8000-0000000000e3","display_name":"초코칩","capable":true,"is_working":false}]""",
    ).also { check(it.contains("초코칩")) { "로비 픽스처 치환이 빗나갔다" } }

    private fun alignRankingJson(nowMs: Double): String =
        """{"status":"ok","server_now_ms":${nowMs.toLong()},"me":{"rank":2,"wins":0,"losses":0,"draws":0,"points":0},"rows":[""" +
            """{"rank":1,"id":"$PEER","display_name":"비","wins":3,"losses":0,"draws":0,"points":3},""" +
            """{"rank":2,"id":"$ME","display_name":"나","wins":0,"losses":0,"draws":0,"points":0},""" +
            """{"rank":3,"id":"00000000-0000-4000-8000-0000000000e3","display_name":"초코칩","wins":0,"losses":2,"draws":0,"points":-2}]}"""

    /**
     * 글 맞춤 ②④⑤⑥: 로비 맨 위 '근무 중이 아니어도 신청하고 받을 수 있어요' · 불러오는 동안 '상대 목록을 불러오고 있어요' · '순위를 불러오고 있어요' ·
     * 전적을 모르면 '아직 기록이 없어요' · 막힘 없는 사람 줄 '신청할 수 있어요' · 순위 머리 '승점 = 승 − 패' · 줄 끝 '승점 +3'.
     * 없으면: 로비 맨 위가 한 줄 규칙 · 불러오는 동안 '불러오는 중…' · 전적 줄이 없음 · 사람 줄 꼬리 없음 · '승점 = 이긴 판 − 진 판' · '3점'.
     * ★ 기준선: 근무 중인 사람 줄은 '근무 중', 불러온 전적은 '0승 0패 0무 · 2등'.
     */
    @Test
    fun textAlign_lobbyLinesReadLikeTheIPhone() = runDesktopComposeUiTest(400, 2000) {
        val h = hill {
            respondWith("hill_duel_android_min_build") { _, _ -> "1" }
            respondWith("hill_duel_lobby") { _, _ -> alignLobbyJson(boardClockMs()) }
            respondWith("hill_duel_ranking") { _, _ -> alignRankingJson(boardClockMs()) }
        }
        h.store.appBuild = { 10 }
        var dark by mutableStateOf(false)
        setContent { BoardTestTheme(dark = dark) { GamesHillDuelScreen(h.rig.games, h.store, ME, 60, MiniGameArt.empty, Modifier.fillMaxSize(), onBack = {}, fixedNow = h.up) } }
        waitForIdle()
        // 불러오기 전(서버 답이 아직 없다 — 스텁 시계를 돌리지 않았다).
        assertNull(h.store.lobby, "기준선: 로비를 아직 모른다")
        assertNull(h.store.ranking, "기준선: 순위를 아직 모른다")
        assertTrue(has(HillDuelPhoneText.loadingUsers), "사람 목록을 불러오는 동안 글이 아이폰 글이 아니다")
        assertTrue(has(HillDuelPhoneText.rankLoading), "순위를 불러오는 동안 글이 아이폰 글이 아니다")
        assertTrue(has(HillDuelPhoneText.noRecord), "전적을 모르는데 '아직 기록이 없어요'가 없다")
        assertFalse(has("불러오는 중…"), "옛 '불러오는 중…'이 남았다")
        h.rig.scope.launch {
            h.store.refreshDoor(force = true)
            h.store.loadLobby(users = true)
            h.store.loadRanking()
        }
        settle(h.rig)
        waitForIdle()
        assertTrue(h.store.doorOpen && h.store.lobby != null && h.store.ranking != null, "기준선: 문 · 로비 · 순위를 불러왔다")
        assertTrue(has(HillDuelPhoneText.lobbyCaption), "로비 맨 위 줄이 아이폰 글이 아니다")
        assertFalse(has(HillDuelNoticeText.tagline), "로비 맨 위에 옛 한 줄 규칙이 남았다")
        assertTrue(has(HillDuelNoticeText.working), "★ 기준선: 근무 중인 사람 줄은 '근무 중'")
        assertTrue(has(HillDuelPhoneText.canChallenge), "막힘 없는 사람 줄 아래 '신청할 수 있어요'가 없다")
        assertTrue(has("0승 0패 0무 · 2등"), "★ 기준선: 불러온 전적 · 등수")
        assertFalse(has(HillDuelPhoneText.noRecord), "전적을 불러왔는데 '아직 기록이 없어요'가 남았다")
        assertFalse(has(HillDuelPhoneText.loadingUsers) || has(HillDuelPhoneText.rankLoading), "불러왔는데 불러오는 글이 남았다")
        assertTrue(has(HillDuelPhoneText.rankHelp), "순위 머리 오른쪽이 '승점 = 승 − 패'가 아니다")
        assertFalse(has(HillDuelNoticeText.rankingRule), "순위 머리에 옛 '승점 = 이긴 판 − 진 판'이 남았다")
        for (line in listOf("승점 +3", "승점 +0", "승점 -2")) assertTrue(has(line), "순위 줄 끝에 '$line'이 없다")
        assertFalse(has("3점"), "순위 줄 끝에 옛 '3점' 꼴이 남았다")
        // 두 모드 한 장씩(구성 같음 · 색만 다름 — 대표 상시 규칙).
        for (mode in listOf(true, false)) {
            dark = mode
            waitForIdle()
            savePng("text-align-lobby-${if (mode) "dark" else "light"}")
        }
        h.rig.close()
    }

    /**
     * 글 맞춤 ⑧⑩: 판 중(이 기기가 두는 안 끝난 판)에만 판 아래 '판 중에 앱을 나가면 … 앱을 켜 두세요.' 한 줄 — 다른 기기 판을 지켜보는 화면 · 결과 겹엔 없다.
     * 기권 확인은 아이폰 글: 판돈 3이면 '기권하면 이 판은 지고 판돈 3루비를 잃어요', 판돈 없으면 '기권하면 이 판은 져요' · 단추 [기권하기] [계속하기].
     * [계속하기]는 판을 두고, [기권하기]는 기권을 보낸다.
     * 없으면: 판 중 경고 줄이 없고 기권 확인이 '기권하면 판돈을 잃어요' · [기권] [취소]였다. ★ 기준선: 이 기기 판에는 경고 줄 · [기권]이 있다.
     */
    @Test
    fun textAlign_leaveWarningOnlyInMyLiveRunAndResignConfirmReadsLikeTheIPhone() = runDesktopComposeUiTest(400, 1100) {
        val mine = hill()
        val free = hill()
        val other = hill()
        val done = hill()
        mine.store.applyState(state(mine.wallMs, startMs = mine.wallMs - 50_000, meSeq = 0))
        free.store.applyState(
            SwiftJson.decode(HillDuelStatePayload.serializer(), stateJson(free.wallMs, startMs = free.wallMs - 50_000, meSeq = 0).replace("\"stake\":3,", "\"stake\":0,")),
        )
        other.store.applyState(state(other.wallMs, startMs = other.wallMs - 50_000, myDevice = "other"))
        done.store.applyState(
            state(done.wallMs, startMs = done.wallMs - 90_000, status = "finished", result = "challenger_win", winner = ME, reason = "goal", finalMe = 1_000, finalOp = 712),
        )
        assertEquals(3L to 0L, mine.store.match?.stake to free.store.match?.stake, "기준선: 판돈 3 판 · 판돈 없는 판")
        var shown by mutableStateOf(mine)
        var dark by mutableStateOf(true)
        setContent { BoardTestTheme(dark = dark) { MatchFrame(shown.store, shown.up) } }
        waitForIdle()
        onNodeWithTag(HillDuelTags.RESIGN, useUnmergedTree = true).assertExists() // ★ 기준선: 이 기기 판.
        onNodeWithTag(HillDuelTags.LEAVE_WARNING, useUnmergedTree = true).assertExists()
        assertTrue(has(HillDuelPhoneText.leaveWarning), "판 중인데 앱 나가기 경고가 아이폰 글이 아니다")
        for (mode in listOf(true, false)) {
            dark = mode
            waitForIdle()
            savePng("text-align-match-leave-warning-${if (mode) "dark" else "light"}")
        }
        dark = true
        waitForIdle()
        // 기권 확인 — 판돈 3.
        onNodeWithTag(HillDuelTags.RESIGN).performScrollTo().performClick()
        waitForIdle()
        assertTrue(has(HillDuelPhoneText.resignWarning(3)) && has("기권하면 이 판은 지고 판돈 3루비를 잃어요"), "판돈 있는 판의 기권 확인 제목이 아이폰 글이 아니다")
        assertTrue(has(HillDuelPhoneText.confirmResign) && has(HillDuelPhoneText.keepPlaying), "기권 확인 단추가 [기권하기] [계속하기]가 아니다")
        assertFalse(has("기권하면 판돈을 잃어요") || has(HillDuelNoticeText.cancel), "기권 확인에 옛 글('기권하면 판돈을 잃어요' · [취소])이 남았다")
        onNodeWithText(HillDuelPhoneText.keepPlaying).performClick()
        waitForIdle()
        assertFalse(has(HillDuelPhoneText.confirmResign), "[계속하기] 뒤에도 기권 확인이 떠 있다")
        mine.rig.settle()
        assertEquals(0, mine.rig.server.count(HillDuelWire.RPC.resign), "[계속하기]가 기권을 보냈다")
        // 판돈 없는 판 — 제목 '기권하면 이 판은 져요', [기권하기]는 기권을 보낸다.
        shown = free
        waitForIdle()
        onNodeWithTag(HillDuelTags.LEAVE_WARNING, useUnmergedTree = true).assertExists()
        onNodeWithTag(HillDuelTags.RESIGN).performScrollTo().performClick()
        waitForIdle()
        assertTrue(has("기권하면 이 판은 져요"), "판돈 없는 판의 기권 확인 제목이 아이폰 글이 아니다")
        assertFalse(has("루비를 잃어요"), "판돈 없는 판의 기권 확인이 루비를 말한다")
        onNodeWithTag(HillDuelTags.RESIGN_CONFIRM).performClick()
        waitForIdle()
        free.rig.settle()
        assertEquals(1, free.rig.server.count(HillDuelWire.RPC.resign), "[기권하기]가 기권을 안 보냈다")
        // 다른 기기 판을 지켜보는 화면 · 결과 겹 — 경고 줄 없음.
        shown = other
        waitForIdle()
        assertTrue(has(HillDuelNoticeText.otherDevice), "기준선: 다른 기기 카드")
        onNodeWithTag(HillDuelTags.LEAVE_WARNING, useUnmergedTree = true).assertDoesNotExist()
        shown = done
        waitForIdle()
        onNodeWithTag(HillDuelTags.RESULT).assertExists()
        onNodeWithTag(HillDuelTags.LEAVE_WARNING, useUnmergedTree = true).assertDoesNotExist()
        for (h in listOf(mine, free, other, done)) h.rig.close()
    }

    /** 펼친 폴드 · 가로로 든 태블릿: 페달이 제 높이로 화면 안에 서고 [기권]이 눌린다. 폰 세로는 판이 전과 같은 폭이다. 빨강 만들기: 판 폭을 maxWidth 로. */
    @Test
    fun pedalsAndResignStandInsideABigScreen() {
        for ((w, height) in listOf(673 to 740, 841 to 620, 1280 to 728, 390 to 844)) runDesktopComposeUiTest(w, height) {
            val h = hill()
            h.store.applyState(state(h.wallMs, startMs = h.wallMs - 50_000, meSeq = 0))
            setContent { BoardTestTheme(dark = true) { MatchFrame(h.store, h.up) } }
            waitForIdle()
            for (tag in listOf(HillPedalTags.BRAKE, HillPedalTags.GAS)) {
                val node = onNodeWithTag(tag).fetchSemanticsNode()
                assertEquals(92, node.size.height, "${w}x$height: $tag 이 눌렸다")
                assertTrue(node.positionInRoot.y + node.size.height <= height, "${w}x$height: $tag 이 화면 밖이다")
            }
            if (w == 390) assertEquals(358, onNodeWithTag(HillDuelTags.CANVAS).fetchSemanticsNode().size.width)
            onNodeWithTag(HillDuelTags.RESIGN).performScrollTo().performClick()
            waitForIdle()
            onNodeWithTag(HillDuelTags.RESIGN_CONFIRM).assertExists()
            h.rig.close()
        }
    }
}
