@file:OptIn(ExperimentalTestApi::class)
// 원본 없음 — 12-21 폰 조작 훑기(탱크 1:1 '안 움직임' 고장 #d_QTeHg0KMNYRG 뒤 · 대표 상시 규칙 #r_xIFgOU2arRYq).
// 아잉 윷놀이를 진짜 폰 화면(GamesYutScreen — 로비 → 판)에 **손가락을 넣어** 둔다. 기존 GamesYutMatchDesktopTest 는 멈춘 장면을 그리거나
// 말 한 번 누름만 쟀다. 여기서는 스토어의 판(연습판 · 서버 판)이 실제로 바뀌는지를 잰다.
//  ① 연습판 한 판 끝까지 — 손가락만으로: 로비 [연습] → [윷 던지기] → (결과가 둘이면 결과 칩 고르기) → 빛나는 말(판 위) 또는 기다리는 말(자리 카드)을
//     누르고 → 도착 고리를 누르거나 같은 말을 한 번 더 눌러 옮긴다 → 컴퓨터 차례는 컴퓨터가 둔다 → 끝 카드 → [다시 하기] → [나가기].
//  ② 서버 판 — [윷 던지기]가 서버 던지기(p_seq)로 가고, 결과 칩 · 기다리는 말 · 도착 고리 누름이 서버 옮기기(p_result · p_piece)로 간다.
//  ③ 결과 칩을 고른 뒤에도 기다리는 말 · 칩이 그대로 눌린다(던짐 글이 떠 있을 때 · 사라진 뒤).
// 사람 박자: 판이 바뀐 직후 1~2장(약 30ms)은 움직임이 아직 안 선 장면이 그려진다(움직임 시각이 앞 움직임 값에 머문 채 — 다음 장에 0 부터 다시 센다).
// 그 틈에 누르면 곧 사라질 칸을 누르게 되어, 사람이 낼 수 없는 박자로 거짓 빨강이 난다. 그래서 던진 뒤 · 칩 뒤 0.15초, 옮긴 뒤 1.2초를 기다린다.
package com.yehsung.aingcheck.ui.games.yut

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.rules.yut.YutPhase
import com.yehsung.aingcheck.core.stores.games.GamesContext
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.yut.YutScreen
import com.yehsung.aingcheck.core.stores.yut.YutStore
import com.yehsung.aingcheck.core.wire.games.YutMatchState
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.gomoku.fixtureText
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

private const val FIX = "Tests/checkTests/Fixtures/yut-rpc"

class GamesYutTouchPlayDesktopTest {
    private companion object {
        const val W = 390
        const val H = 900
        /** 서버 판 묶음의 '나'(자리 0) — 번호를 여기 적지 않고 자료에서 읽는다(자료가 바뀌어도 따라간다). */
        val FIXTURE_ME: String by lazy {
            Json.parseToJsonElement(fixtureText(FIX, "throw_to_move")).jsonObject.getValue("state").jsonObject
                .getValue("seats").jsonArray.map { it.jsonObject }.first { it["seat_no"]?.jsonPrimitive?.int == 0 }
                .getValue("user").jsonObject.getValue("user_id").jsonPrimitive.content
        }
    }

    private class Yut(val ui: DesktopComposeUiTest, val rig: BoardGameRig, val yut: YutStore, val games: GamesStore) {
        fun frame() {
            ui.mainClock.advanceTimeByFrame()
            rig.testScope.testScheduler.advanceTimeBy(16)
            rig.settle()
        }

        fun frames(n: Int) = repeat(n) { frame() }

        fun tap(node: SemanticsNodeInteraction) {
            node.performTouchInput { click(center) }
            frames(2)
        }

        fun exists(tag: String): Boolean = ui.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

        /** 지금 누를 수 있는 내 말(판 위 빛나는 말) 꼬리표. */
        fun glowingTokens(side: Int): List<String> = ui.onAllNodes(
            SemanticsMatcher("내 말 꼬리표") { it.config.getOrNull(SemanticsProperties.TestTag)?.startsWith("yut.token.$side.") == true } and hasClickAction(),
            useUnmergedTree = true,
        ).fetchSemanticsNodes().mapNotNull { it.config.getOrNull(SemanticsProperties.TestTag) }

        fun enabled(tag: String): Boolean = exists(tag) &&
            SemanticsProperties.Disabled !in ui.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().config
    }

    private fun DesktopComposeUiTest.yut(me: String, configure: com.yehsung.aingcheck.ui.games.gomoku.RpcStub.() -> Unit): Yut {
        val rig = BoardGameRig(me = me) {
            respondWith("yut_lobby") { _, _ -> fixtureText(FIX, "lobby") }
            respondWith("yut_ranking") { _, _ -> fixtureText(FIX, "ranking") }
            configure()
        }
        val store = YutStore(rig.host, rig.scope, rig.clock).also {
            it.pollStepSeconds = 3_600.0
            it.lobbyPollSeconds = 3_600.0
            it.practiceDelaySeconds = 0.5
        }
        val ctx = object : GamesContext by rig.context {
            override val yut: YutStore get() = store
        }
        val games = GamesStore(ctx)
        games.appDidBecomeActive()
        mainClock.autoAdvance = false
        setContent { AingTheme(dark = true) { GamesYutScreen(games, store, me, Modifier.fillMaxSize()) } }
        val y = Yut(this, rig, store, games)
        y.frames(3)
        return y
    }

    // MARK: ① 연습판 한 판 끝까지 — 손가락만으로

    @Test
    fun aWholePracticeGamePlayedOnlyWithFingers() = runDesktopComposeUiTest(W, H) {
        val y = yut("00000000-0000-4000-8000-0000000000e1") {}
        var seed = 20_261_221uL
        y.yut.practiceRoll = {
            seed = seed * 6364136223846793005uL + 1442695040888963407uL
            ((seed shr 33) % 16uL).toInt()
        }
        assertEquals(YutScreen.lobby, y.yut.screen)
        onNodeWithTag(YutTags.PRACTICE, useUnmergedTree = true).performScrollTo()
        y.tap(onNodeWithTag(YutTags.PRACTICE, useUnmergedTree = true))
        assertEquals(YutScreen.playing, y.yut.screen, "[연습]을 눌렀는데 판이 안 섰다")
        var throws = 0
        var boardTaps = 0
        var enterTaps = 0
        var ringTaps = 0
        var secondTaps = 0
        var chipTaps = 0
        var botTurns = 0
        var stuck = 0
        var lastTurnSeat = -1
        var frame = 0
        val limit = 60 * 900
        while (frame < limit) {
            val t = y.yut.table ?: break
            if (t.isFinished) break
            val g = t.game
            if (g.turnSeat != lastTurnSeat) {
                if (!t.isMyTurn) botTurns += 1
                lastTurnSeat = g.turnSeat
            }
            val side = t.mySide ?: 0
            var acted = false
            if (t.isMyTurn && g.phase == YutPhase.throwing && y.enabled(YutTags.THROW)) {
                val before = y.yut.practice?.game
                y.tap(onNodeWithTag(YutTags.THROW))
                assertTrue(y.yut.practice?.game != before, "[윷 던지기]를 눌렀는데 판이 안 바뀌었다")
                throws += 1
                acted = true
                // 사람 박자(0.15초) — 판이 바뀐 직후 1~2장은 움직임이 아직 안 선 장면이라(아래 ③) 그 틈의 누름은 사람이 낼 수 없다.
                y.frames(8)
            } else if (t.isMyTurn && g.phase == YutPhase.moving) {
                // 결과가 둘 이상이면 가끔 둘째 칩을 고른다(칩 → 말 고르기 길).
                if (g.pending.size > 1 && chipTaps < 4 && y.enabled(YutTags.pending(1))) {
                    y.tap(onNodeWithTag(YutTags.pending(1), useUnmergedTree = true))
                    chipTaps += 1
                    y.frames(8)
                }
                val tokens = y.glowingTokens(side)
                val target = when {
                    tokens.isNotEmpty() && (boardTaps <= enterTaps || !y.exists(YutTags.ENTER)) -> tokens.first().also { boardTaps += 1 }
                    y.exists(YutTags.ENTER) -> YutTags.ENTER.also { enterTaps += 1 }
                    else -> null
                }
                if (target != null) {
                    val before = y.yut.practice?.game
                    y.tap(onNodeWithTag(target, useUnmergedTree = true))
                    val movedByFirst = y.yut.practice?.game != before
                    val ringAfterFirst = y.exists(YutTags.CONFIRM)
                    var how = "없음"
                    // 도착 고리가 있으면 고리를, 없으면(또는 짝수 번째엔) 같은 말을 한 번 더 누른다 — 두 길 다 쓴다.
                    if (ringAfterFirst && (ringTaps <= secondTaps)) {
                        y.tap(onNodeWithTag(YutTags.CONFIRM, useUnmergedTree = true))
                        ringTaps += 1
                        how = "고리"
                    } else if (y.exists(target)) {
                        y.tap(onNodeWithTag(target, useUnmergedTree = true))
                        secondTaps += 1
                        how = "두 번"
                    }
                    assertTrue(
                        y.yut.practice?.game != before,
                        "말을 눌러 옮겼는데 판이 안 바뀌었다($target · ${g.pending} · 첫 누름 뒤 고리 $ringAfterFirst · 둘째 $how · " +
                            "고를 수 ${t.legal.map { "${it.result}/${it.piece}→${it.to}" }} · 지금 고리 ${y.exists(YutTags.CONFIRM)} · 알림 ${y.yut.notice} · 첫 누름에 옮김 $movedByFirst)",
                    )
                    acted = true
                    // 사람 박자: 옮긴 말이 길을 따라 가는 움직임(약 1초)을 본 뒤 다음 말을 누른다. 움직이는 동안 그 말은 판 위 누를 칸이 없다
                    // (그 말이 길 위를 날고 있다) — 옮긴 직후 1~2장 안에 누르면 그 칸이 막 사라지는 참이라 사람이 낼 수 없는 박자다.
                    y.frames(75)
                }
            }
            if (t.isMyTurn && !acted) stuck += 1 else stuck = 0
            assertTrue(stuck < 60 * 4, "내 차례인데 4초 동안 누를 곳이 없다 — 단계 ${g.phase} · 결과 ${g.pending} · 고를 수 ${t.legal.size}")
            y.frame()
            frame += 1
        }
        val done = assertNotNull(y.yut.table, "판이 사라졌다")
        assertTrue(done.isFinished, "${limit}장 안에 연습판이 안 끝났다")
        y.frames(5)
        onNodeWithTag(YutTags.RESULT, useUnmergedTree = true).assertExists()
        assertTrue(throws >= 5 && boardTaps + enterTaps >= 5, "손가락 조작이 너무 적다: 던짐 $throws · 말 ${boardTaps + enterTaps}")
        assertTrue(enterTaps >= 1 && boardTaps >= 1, "기다리는 말 · 판 위 말을 둘 다 눌러 보지 못했다: 기다리는 말 $enterTaps · 판 위 $boardTaps")
        assertTrue(ringTaps >= 1 && secondTaps >= 1, "도착 고리 · 두 번 누르기를 둘 다 써 보지 못했다: 고리 $ringTaps · 두 번 $secondTaps")
        assertTrue(botTurns >= 1, "컴퓨터가 한 번도 두지 않았다")
        val winner = done.game.winnerSide
        println(
            "YUT-PRACTICE 끝 — 이긴 편 $winner(나 ${done.mySide}) · ${frame}장 · 던짐 $throws · 판 위 말 $boardTaps · 기다리는 말 $enterTaps · " +
                "도착 고리 $ringTaps · 두 번 누름 $secondTaps · 결과 칩 $chipTaps · 컴퓨터 차례 $botTurns",
        )
        // [다시 하기] → 새 연습판, [나가기] → 로비.
        y.tap(onNodeWithTag(YutTags.AGAIN, useUnmergedTree = true))
        val again = assertNotNull(y.yut.practice, "[다시 하기]를 눌렀는데 연습판이 없다")
        assertNull(again.game.winnerSide, "[다시 하기] 판이 끝난 판이다")
        y.tap(onNodeWithTag(YutTags.LEAVE_MATCH, useUnmergedTree = true))
        assertEquals(YutScreen.lobby, y.yut.screen, "[나가기]를 눌렀는데 로비가 아니다")
        y.rig.close()
    }

    // MARK: ② 서버 판 — 던지기 · 칩 · 기다리는 말 · 도착 고리가 서버까지

    @Test
    fun onlineThrowChipWaitingPieceAndRingReachTheServer() = runDesktopComposeUiTest(W, H) {
        val toMove = Json.parseToJsonElement(fixtureText(FIX, "throw_to_move")).jsonObject
        val moveState = toMove.getValue("state").jsonObject
        val throwState = JsonObject(
            moveState + mapOf(
                "phase" to JsonPrimitive("throw"), "seq" to JsonPrimitive(2), "pending" to JsonArray(emptyList()),
                "legal" to JsonArray(emptyList()), "throws_left" to JsonPrimitive(1), "last_throw" to JsonNull,
            ),
        )
        val y = yut(FIXTURE_ME) {
            respondWith("yut_state") { _, _ -> """{"status":"ok","state":$throwState}""" }
            respondWith("yut_throw") { _, _ -> fixtureText(FIX, "throw_to_move") }
            respondWith("yut_move") { _, _ -> fixtureText(FIX, "move") }
        }
        y.yut.applyState(SwiftJson.decode(YutMatchState.serializer(), throwState.toString()))
        y.frames(5)
        assertEquals(YutScreen.playing, y.yut.screen)
        assertTrue(y.enabled(YutTags.THROW), "내 차례 던지기인데 [윷 던지기]가 꺼져 있다")
        y.tap(onNodeWithTag(YutTags.THROW))
        y.frames(3)
        assertEquals(1, y.rig.server.count("yut_throw"), "[윷 던지기]를 눌렀는데 서버 던지기가 안 갔다")
        assertEquals(2, y.rig.server.last("yut_throw").body["p_seq"]?.jsonPrimitive?.int, "던지기 seq 가 판 seq 가 아니다")
        assertEquals(YutPhase.moving, y.yut.table?.game?.phase, "던진 뒤 고르기 단계가 아니다")
        y.frames(90) // 윷 떨어지는 움직임(1.25초) — 그동안은 말을 못 누른다
        // 결과 칩 둘(모 · 걸) 가운데 둘째(걸)를 고르고 → 기다리는 말 → 도착 고리.
        y.tap(onNodeWithTag(YutTags.pending(1), useUnmergedTree = true))
        y.tap(onNodeWithTag(YutTags.ENTER, useUnmergedTree = true))
        assertTrue(y.exists(YutTags.CONFIRM), "기다리는 말을 눌렀는데 도착 고리가 안 섰다")
        y.tap(onNodeWithTag(YutTags.CONFIRM, useUnmergedTree = true))
        y.frames(3)
        assertEquals(1, y.rig.server.count("yut_move"), "도착 고리를 눌렀는데 서버 옮기기가 안 갔다")
        val body = y.rig.server.last("yut_move").body
        assertEquals(3, body["p_seq"]?.jsonPrimitive?.int)
        assertEquals(3, body["p_result"]?.jsonPrimitive?.int, "고른 칩(걸)이 아닌 결과로 옮겼다")
        assertEquals(0, body["p_piece"]?.jsonPrimitive?.int)
        assertEquals(4L, y.yut.match?.seq, "옮긴 뒤 서버 판을 받지 않았다")
        y.rig.close()
    }
    // MARK: ③ 결과 칩 — 고른 뒤에도 말을 누를 수 있다(던짐 글이 떠 있을 때 · 사라진 뒤)

    @Test
    fun choosingAResultChipKeepsTheWaitingPieceTappable() = runDesktopComposeUiTest(W, H) {
        val rig = BoardGameRig(me = "00000000-0000-4000-8000-0000000000e1")
        val store = YutStore(rig.host, rig.scope, rig.clock)
        val g0 = com.yehsung.aingcheck.core.rules.yut.YutGameState.initial(com.yehsung.aingcheck.core.rules.yut.YutSetup(players = 2, teams = false), 0)
        val g1 = g0.applyThrow(com.yehsung.aingcheck.core.rules.yut.YutThrow.yut)!!
        val g2 = g1.applyThrow(com.yehsung.aingcheck.core.rules.yut.YutThrow.gae)!!
        fun table(g: com.yehsung.aingcheck.core.rules.yut.YutGameState) = com.yehsung.aingcheck.core.stores.yut.YutTable(
            matchID = "ai-chip", isPractice = true, game = g, seatNames = listOf("나", "컴퓨터"), mySeat = 0,
            legal = if (g.phase == YutPhase.moving) g.legalMoves() else emptyList(),
        )
        var shown by mutableStateOf(table(g1))
        mainClock.autoAdvance = false
        setContent { AingTheme(dark = true) { GamesYutMatchView(store, shown, Modifier.fillMaxSize()) } }
        fun ex(tag: String) = onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        fun f(n: Int) = repeat(n) { mainClock.advanceTimeByFrame() }
        f(200)
        assertEquals(listOf(com.yehsung.aingcheck.core.rules.yut.YutThrow.yut, com.yehsung.aingcheck.core.rules.yut.YutThrow.gae), g2.pending)
        shown = table(g2)
        f(3)
        var first = -1
        for (k in 0..200) { if (ex(YutTags.pending(1))) { first = k; break }; f(1) }
        assertTrue(first in 60..90, "던진 윷이 떨어진 뒤(1.25초)에 결과 칩이 보여야 한다: ${first}장")
        f(6)
        onNodeWithTag(YutTags.pending(1), useUnmergedTree = true).performTouchInput { click(center) }
        val trace = ArrayList<String>()
        for (k in 0..100) { val st = "칩${ex(YutTags.pending(0))} 들어가기${ex(YutTags.ENTER)}"; if (trace.lastOrNull()?.substringAfter("=") != st) trace += "$k=$st"; f(1) }
        assertEquals(listOf("0=칩true 들어가기true"), trace, "던짐 글이 떠 있을 때 칩을 골랐더니 칩 · 기다리는 말이 사라졌다")
        f(200)
        onNodeWithTag(YutTags.pending(0), useUnmergedTree = true).performTouchInput { click(center) }
        val trace2 = ArrayList<String>()
        for (k in 0..100) { val st = "칩${ex(YutTags.pending(0))} 들어가기${ex(YutTags.ENTER)}"; if (trace2.lastOrNull()?.substringAfter("=") != st) trace2 += "$k=$st"; f(1) }
        assertEquals(listOf("0=칩true 들어가기true"), trace2, "던짐 글이 사라진 뒤 칩을 골랐더니 칩 · 기다리는 말이 사라졌다")
        // 고른 칩(개)으로 기다리는 말 → 도착 고리가 선다.
        onNodeWithTag(YutTags.ENTER, useUnmergedTree = true).performTouchInput { click(center) }
        f(3)
        assertTrue(ex(YutTags.CONFIRM), "칩을 고른 뒤 기다리는 말을 눌렀는데 도착 고리가 안 섰다")
        rig.close()
    }
}

