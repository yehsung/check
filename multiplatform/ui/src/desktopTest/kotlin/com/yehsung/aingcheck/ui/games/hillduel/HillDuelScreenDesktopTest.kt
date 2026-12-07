// 원본: Tests/checkTests/V04xxHillDuelRenderTests.swift · V04xxHillDuelWiringTests.swift @ bb540cd4(맥 1:1 판 그림 · 입구) — Android 폰 화면
//
// 아잉 언덕 드라이브 1:1 화면을 **화면으로** 잰다 — 허브 카드가 문(능력 협상)을 따르는가 · 유령이 1초 끊기면 실제로 흐려지고 '연결 확인 중'이
// 뜨는가 · 3-2-1 동안 누른 페달이 엔진을 굴리지 않는가 · 결과 카드의 [로비로] 가 판을 접는가. 서버는 RpcStub(가상 시간), 시각은 시험이 쥔다.
// 결과마다 값 하나만 다른 기준선(문 값 · 흐림 전/후 · 출발 전/후)을 같이 잰다.
package com.yehsung.aingcheck.ui.games.hillduel

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelGhost
import com.yehsung.aingcheck.ui.games.minigame.hill.rememberHillTextKit
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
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
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelFrame
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelNoticeText
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelStore
import com.yehsung.aingcheck.core.stores.hillduel.applyFrame
import com.yehsung.aingcheck.core.stores.hillduel.catchUpEngine
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.HillDuelStatePayload
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedalTags
import com.yehsung.aingcheck.ui.games.minigame.hill.HillRGB
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubBoardFactsSnapshot
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubScreen
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubTags
import kotlinx.coroutines.launch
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
        """{"status":"ok","server_now_ms":${nowMs.toLong()},"stakes":[3,5,10],"goal_m":1000,"limit_s":180,"terrain_version":1,"physics_version":1,""" +
            """"me":{"ruby_balance":20,"wins":0,"losses":0,"draws":0,"active_match_id":null,"incoming":[{"match_id":"eeeeeeee-0000-4000-8000-000000000001",""" +
            """"from":{"id":"$PEER","display_name":"비"},"stake":3,"expires_at_ms":${nowMs.toLong() + 600_000},"terrain_version":1,"physics_version":1}],"outgoing":null},""" +
            """"users":[{"id":"$PEER","display_name":"비","capable":true,"is_working":true}]}"""

    private fun state(
        nowMs: Double, startMs: Double?, status: String = "active", result: String? = null, winner: String? = null, reason: String? = null,
        finalMe: Int? = null, finalOp: Int? = null, meDist: Int? = null,
    ): HillDuelStatePayload {
        fun q(v: String?) = v?.let { "\"$it\"" } ?: "null"
        val final = if (finalMe != null) """{"me_m":$finalMe,"opponent_m":${finalOp ?: 0}}""" else "null"
        return SwiftJson.decode(
            HillDuelStatePayload.serializer(),
            """{"match_id":"$MATCH","status":"$status","stake":3,"seed":$SEED,"terrain_version":1,"physics_version":1,"goal_m":1000,"limit_s":180,""" +
                """"server_now_ms":${nowMs.toLong()},"start_at_ms":${startMs?.toLong()},"report_ms":1000,"checkpoint_ms":3000,"frame_ms":200,""" +
                """"me":{"id":"$ME","display_name":"나","ready":true,"seq":1,"dist_m":${meDist ?: finalMe ?: 0}},""" +
                """"opponent":{"id":"$PEER","display_name":"비","character":"fox","ready":true,"seq":1,"dist_m":${finalOp ?: 0}},""" +
                """"result":${q(result)},"winner":${q(winner)},"end_reason":${q(reason)},"final":$final,"my_device":"this","frames":null,"ruby_balance":23}""",
        )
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

    // MARK: 판 화면 — 3-2-1 페달(규칙 10)

    /** 3-2-1 동안 아래 페달을 누르면 값만 서고(엔진 0걸음) · 출발 뒤 그 가속으로 달린다 · 떼면 놓인다. */
    @Test
    fun pedalPressedDuringCountdownOnlySetsTheValue() = runDesktopComposeUiTest(400, 1100) {
        val h = hill()
        h.store.applyState(state(h.wallMs, startMs = h.wallMs + 3_000))
        var now by mutableStateOf(h.up + 1.0)
        setContent { BoardTestTheme(dark = true) { GamesHillDuelMatchView(h.store, 60, MiniGameArt.empty, Modifier.fillMaxSize(), fixedNow = now) } }
        h.up += 1.0
        waitForIdle()
        onNodeWithText(HillDuelNoticeText.pedalsBeforeStart, useUnmergedTree = true).assertExists()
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

    private fun boardClockMs(): Double = 1_900_000_000_000.0
}
