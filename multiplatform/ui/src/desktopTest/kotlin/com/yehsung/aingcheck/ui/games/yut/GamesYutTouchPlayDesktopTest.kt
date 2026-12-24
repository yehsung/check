@file:OptIn(ExperimentalTestApi::class)
// 원본 없음 — 12-21 폰 조작 훑기(탱크 1:1 '안 움직임' 고장 #d_QTeHg0KMNYRG 뒤 · 대표 상시 규칙 #r_xIFgOU2arRYq).
// 아잉 윷놀이를 진짜 폰 화면(GamesYutScreen — 로비 → 판)에 **손가락을 넣어** 둔다. 기존 GamesYutMatchDesktopTest 는 멈춘 장면을 그리거나
// 말 한 번 누름만 쟀다. 여기서는 스토어의 판(연습판 · 서버 판)이 실제로 바뀌는지를 잰다.
//  ① 연습판 한 판 끝까지 — 손가락만으로: 로비 [연습] → [윷 던지기] → (결과가 둘이면 결과 칩 고르기) → 빛나는 말(판 위) 또는 기다리는 말(자리 카드)을
//     누르고 → 도착 고리를 누르거나 같은 말을 한 번 더 눌러 옮긴다 → 컴퓨터 차례는 컴퓨터가 둔다 → 끝 카드 → [다시 하기] → [나가기].
//  ② 서버 판 — [윷 던지기]가 서버 던지기(p_seq)로 가고, 결과 칩 · 기다리는 말 · 도착 고리 누름이 서버 옮기기(p_result · p_piece)로 간다.
//  ③ 새 말은 윷이 걷힌 뒤에 선다 · 말 바꾸기 · 빈 곳 누르면 취소.
// 사람 박자: 판이 바뀐 직후 1~2장(약 30ms)은 움직임이 아직 안 선 장면이 그려진다(움직임 시각이 앞 움직임 값에 머문 채 — 다음 장에 0 부터 다시 센다).
// 그 틈에 누르면 곧 사라질 칸을 누르게 되어, 사람이 낼 수 없는 박자로 거짓 빨강이 난다. 그래서 던진 뒤 · 칩 뒤 0.15초, 옮긴 뒤 1.2초를 기다린다.
package com.yehsung.aingcheck.ui.games.yut

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asSkiaBitmap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.percentOffset
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.ui.games.GamesNewRoundsGate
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
import kotlin.test.assertFalse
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

        /** 지금 보이는 갈 곳(잔상) 꼬리표. */
        fun targets(): List<String> = ui.onAllNodes(
            SemanticsMatcher("갈 곳 꼬리표") { it.config.getOrNull(SemanticsProperties.TestTag)?.startsWith(YutTags.TARGET_PREFIX) == true },
            useUnmergedTree = true,
        ).fetchSemanticsNodes().mapNotNull { it.config.getOrNull(SemanticsProperties.TestTag) }

        fun enabled(tag: String): Boolean = exists(tag) &&
            SemanticsProperties.Disabled !in ui.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().config
    }

    /** 서버가 윷놀이를 꺼 둔 상태(화면 입구가 주는 값). */
    private var switchedOff by mutableStateOf(false)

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
            it.playNow = { rig.clock().timeIntervalSince1970 }
        }
        val ctx = object : GamesContext by rig.context {
            override val yut: YutStore get() = store
        }
        val games = GamesStore(ctx)
        games.appDidBecomeActive()
        mainClock.autoAdvance = false
        setContent { AingTheme(dark = true) { GamesNewRoundsGate(switchedOff) { GamesYutScreen(games, store, me, Modifier.fillMaxSize()) } } }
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
        var autoPicks = 0
        var switches = 0
        var laterFirst = 0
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
                val tokens = y.glowingTokens(side)
                // 하나뿐인 말은 저절로 골라져 갈 곳이 이미 보인다. 아니면 말을 누르고(가끔 다른 말로 바꾸고) 잔상을 누른다.
                if (y.targets().isEmpty()) {
                    val all = tokens + listOf(YutTags.ENTER).filter(y::exists)
                    if (all.size > 1 && switches < 3) {
                        y.tap(onNodeWithTag(all.last(), useUnmergedTree = true))
                        switches += 1
                    }
                    val target = when {
                        tokens.isNotEmpty() && (boardTaps <= enterTaps || !y.exists(YutTags.ENTER)) -> tokens.first().also { boardTaps += 1 }
                        y.exists(YutTags.ENTER) -> YutTags.ENTER.also { enterTaps += 1 }
                        else -> null
                    }
                    if (target != null) y.tap(onNodeWithTag(target, useUnmergedTree = true))
                } else {
                    autoPicks += 1
                }
                val spots = y.targets()
                if (spots.isNotEmpty()) {
                    val before = y.yut.practice?.game
                    y.tap(onNodeWithTag(spots.last(), useUnmergedTree = true))
                    val after = y.yut.practice?.game
                    assertTrue(after != before, "갈 곳(${spots.last()})을 눌렀는데 판이 안 바뀌었다(${g.pending} · 고를 수 ${t.legal.map { "${it.result}/${it.piece}→${it.to}" }} · 알림 ${y.yut.notice})")
                    // 나중에 나온 결과를 먼저 썼나(맨 앞 결과가 남아 있다).
                    if (g.pending.size > 1 && after != null && after.turnSeat == g.turnSeat && after.pending.firstOrNull() == g.pending.first() && g.pending[0] != g.pending[1]) laterFirst += 1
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
        // 결과는 마지막 말이 다 나간 뒤에 덮인다(대표 12-22 — 움직임이 끝나야 다음).
        var waited = 0
        val ending = listOf(com.yehsung.aingcheck.core.stores.yut.YutNoticeText.youWon, com.yehsung.aingcheck.core.stores.yut.YutNoticeText.youLost)
        while (!y.exists(YutTags.RESULT) && waited < 60 * 5) {
            for (line in ending) assertTrue(onAllNodes(hasText(line), useUnmergedTree = true).fetchSemanticsNodes().isEmpty(), "마지막 말이 나가는 중에 '$line' 이 먼저 떴다")
            y.frame()
            waited += 1
        }
        assertTrue(waited > 5, "마지막 움직임이 끝나기 전에 결과가 덮였다(${waited}장)")
        onNodeWithTag(YutTags.RESULT, useUnmergedTree = true).assertExists()
        assertTrue(throws >= 5 && boardTaps + enterTaps >= 5, "손가락 조작이 너무 적다: 던짐 $throws · 말 ${boardTaps + enterTaps}")
        assertTrue(enterTaps >= 1 && boardTaps >= 1, "기다리는 말 · 판 위 말을 둘 다 눌러 보지 못했다: 기다리는 말 $enterTaps · 판 위 $boardTaps")
        assertTrue(switches >= 1 && autoPicks >= 1, "말 바꾸기 · 저절로 고르기를 둘 다 겪지 못했다: $switches · $autoPicks")
        assertTrue(laterFirst >= 1, "나중에 나온 결과를 먼저 쓴 적이 없다")
        assertTrue(botTurns >= 1, "컴퓨터가 한 번도 두지 않았다")
        val winner = done.game.winnerSide
        println(
            "YUT-PRACTICE 끝 — 이긴 편 $winner(나 ${done.mySide}) · ${frame}장 · 던짐 $throws · 판 위 말 $boardTaps · 기다리는 말 $enterTaps · " +
                "말 바꿈 $switches · 저절로 고름 $autoPicks · 나중 결과 먼저 $laterFirst · 컴퓨터 차례 $botTurns",
        )
        // 그사이 서버가 윷놀이를 끄면 새 연습판의 문만 사라지고 [로비로]는 남는다.
        switchedOff = true
        y.frames(2)
        assertFalse(y.exists(YutTags.AGAIN), "꺼진 게임에 [한 판 더]가 남았다")
        assertTrue(y.exists(YutTags.BACK_TO_LOBBY))
        switchedOff = false
        y.frames(2)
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
        y.frames(180) // 윷이 떨어지고 걷힐 때까지(약 2.8초) — 새 말은 그 뒤에 선다
        // 쌓인 결과 둘(모 · 걸) — 새 말이 하나뿐이라 갈 곳 둘(5 · 3)이 바로 보인다. 나중에 나온 걸(3)을 먼저 쓴다.
        assertEquals(setOf(YutTags.target(5), YutTags.target(3)), y.targets().toSet())
        y.tap(onNodeWithTag(YutTags.target(3), useUnmergedTree = true))
        y.frames(3)
        assertEquals(1, y.rig.server.count("yut_move"), "갈 곳을 눌렀는데 서버 옮기기가 안 갔다")
        val body = y.rig.server.last("yut_move").body
        assertEquals(3, body["p_seq"]?.jsonPrimitive?.int)
        assertEquals(3, body["p_result"]?.jsonPrimitive?.int, "누른 갈 곳(걸)이 아닌 결과로 옮겼다")
        assertEquals(0, body["p_piece"]?.jsonPrimitive?.int)
        assertEquals(4L, y.yut.match?.seq, "옮긴 뒤 서버 판을 받지 않았다")
        y.rig.close()
    }
    // MARK: ③ 새 말은 윷이 걷힌 뒤에 · 빈 곳을 누르면 취소

    @Test
    fun newPieceAppearsAfterTheSticksAndEmptyTapCancels() = runDesktopComposeUiTest(W, H) {
        val y = yut("00000000-0000-4000-8000-0000000000e1") {}
        // 자리 0(나 먼저) → 도(1) → 컴퓨터 개(4) → 나 걸(11).
        val rolls = ArrayDeque(listOf(0, 1, 4, 11))
        y.yut.practiceRoll = { rolls.removeFirstOrNull() ?: 4 }
        y.tap(onNodeWithTag(YutTags.PRACTICE, useUnmergedTree = true).performScrollTo())
        y.tap(onNodeWithTag(YutTags.THROW))
        y.frames(90)
        assertFalse(y.exists(YutTags.ENTER) || y.targets().isNotEmpty(), "윷이 깔려 있는데 새 말이 섰다")
        y.frames(90)
        assertTrue(y.exists(YutTags.ENTER) && y.targets() == listOf(YutTags.target(1)), "윷이 걷혔는데 새 말 · 갈 곳이 안 섰다")
        y.tap(onNodeWithTag(YutTags.target(1), useUnmergedTree = true))
        var n = 0
        // 컴퓨터의 말이 다 옮겨진 뒤에야 [윷 던지기]가 켜진다.
        while (!(y.yut.table?.isMyTurn == true && y.enabled(YutTags.THROW)) && n < 60 * 20) { y.frame(); n += 1 }
        y.tap(onNodeWithTag(YutTags.THROW))
        y.frames(200)
        assertTrue(y.targets().isEmpty(), "말이 둘인데 저절로 골랐다")
        y.tap(onNodeWithTag(YutTags.token(0, 1), useUnmergedTree = true))
        assertEquals(listOf(YutTags.target(4)), y.targets())
        y.tap(onNodeWithTag(YutTags.ENTER, useUnmergedTree = true))
        assertEquals(listOf(YutTags.target(3)), y.targets(), "다른 말로 안 바뀐다")
        onNodeWithTag(YutTags.BOARD, useUnmergedTree = true).performTouchInput { click(percentOffset(0.3f, 0.45f)) }
        y.frames(2)
        assertTrue(y.targets().isEmpty(), "빈 곳을 눌렀는데 취소가 안 된다")
        y.rig.close()
    }

    // MARK: ④ 1:1 이모지 — 한 화면에서 손가락으로 누르면 상대 화면의 그 사람 자리 카드에 뜬다

    @Test
    fun reactionTapReachesTheOpponentScreen() {
        val dark = reactionBounds(dark = true)
        val light = reactionBounds(dark = false)
        assertEquals(dark, light, "두 모드의 자리가 다르다")
    }

    /** 좁은 폰(360×780) · 이름이 긴 상대: 빈자리가 있으면 이름이 안 잘리고, 차례 표시는 카드 오른쪽 끝에 선다. */
    @Test
    fun longNamesAndTurnTagFitTheSeatCardOnANarrowPhone() {
        val dark = reactionBounds(dark = true, width = 360, height = 780)
        val light = reactionBounds(dark = false, width = 360, height = 780)
        assertEquals(dark, light, "두 모드의 자리가 다르다")
    }

    private fun reactionBounds(dark: Boolean, width: Int = W, height: Int = H): List<androidx.compose.ui.geometry.Rect> {
        var bounds = emptyList<androidx.compose.ui.geometry.Rect>()
        runDesktopComposeUiTest(width * 2, height) {
            val rows = mutableListOf<Triple<Int, String, Long>>()
            val base = listOf("state_move_mine", "state_move_theirs").map { Json.parseToJsonElement(fixtureText(FIX, it)).jsonObject }
            lateinit var rigs: List<BoardGameRig>
            fun now(): Long = (rigs[0].clock().timeIntervalSince1970 * 1000).toLong()
            rigs = listOf(0, 1).map { seat ->
                val me = base[seat].getValue("state").jsonObject.getValue("seats").jsonArray.map { it.jsonObject }
                    .first { it["seat_no"]?.jsonPrimitive?.int == seat }.getValue("user").jsonObject.getValue("user_id").jsonPrimitive.content
                BoardGameRig(me = me) {
                    respondWith("yut_lobby") { _, _ -> fixtureText(FIX, "lobby") }
                    respondWith("yut_ranking") { _, _ -> fixtureText(FIX, "ranking") }
                    respondWith("yut_react") { body, _ ->
                        rows += Triple(seat, body.getValue("p_key").jsonPrimitive.content, now())
                        """{"status":"ok"}"""
                    }
                    respondWith("yut_state") { _, _ ->
                        val recent = rows.joinToString(",", "[", "]") { """{"seat_no":${it.first},"key":"${it.second}","at_ms":${it.third}}""" }
                        val state = JsonObject(base[seat].getValue("state").jsonObject + ("reactions" to Json.parseToJsonElement(recent)))
                        """{"status":"ok","server_now_ms":${now()},"state":$state}"""
                    }
                }
            }
            val stores = rigs.map { rig ->
                YutStore(rig.host, rig.scope, rig.clock).also {
                    it.pollStepSeconds = 3_600.0
                    it.lobbyPollSeconds = 3_600.0
                    it.playNow = { rig.clock().timeIntervalSince1970 }
                }
            }
            val games = rigs.indices.map { i ->
                GamesStore(object : GamesContext by rigs[i].context { override val yut: YutStore get() = stores[i] }).also { it.appDidBecomeActive() }
            }
            mainClock.autoAdvance = false
            setContent {
                AingTheme(dark = dark) {
                    androidx.compose.foundation.layout.Row(Modifier.fillMaxSize()) {
                        for (i in 0..1) {
                            androidx.compose.foundation.layout.Box(Modifier.weight(1f).testTag("side$i")) {
                                GamesYutScreen(games[i], stores[i], rigs[i].host.session?.userID ?: "", Modifier.fillMaxSize())
                            }
                        }
                    }
                }
            }
            fun frames(n: Int) = repeat(n) {
                mainClock.advanceTimeByFrame()
                rigs.forEach { it.testScope.testScheduler.advanceTimeBy(16); it.settle() }
            }
            fun find(side: Int, tag: String) = onAllNodes(hasTestTag(tag) and hasAnyAncestor(hasTestTag("side$side")), useUnmergedTree = true)
            for (i in 0..1) stores[i].applyState(SwiftJson.decode(YutMatchState.serializer(), base[i].getValue("state").toString()))
            frames(5)
            find(0, YutTags.react("heart"))[0].performScrollTo().performTouchInput { click(center) }
            frames(3)
            assertEquals(listOf("heart"), rows.map { it.second }, "이모지를 눌렀는데 서버로 안 갔다")
            assertEquals(1, find(0, YutTags.reaction(0)).fetchSemanticsNodes().size, "누른 화면에 안 떴다")
            assertEquals(0, find(1, YutTags.reaction(0)).fetchSemanticsNodes().size)
            stores[1].handleSignal()
            frames(6)
            val mark = find(1, YutTags.reaction(0)).fetchSemanticsNodes().singleOrNull()
            assertNotNull(mark, "상대 화면에 안 떴다")
            assertTrue(mark.config[SemanticsProperties.ContentDescription].single().endsWith("이모지 ❤️"))
            assertEquals(0, find(1, YutTags.reaction(1)).fetchSemanticsNodes().size, "상대의 자기 자리에도 떴다")
            find(0, YutTags.THROW)[0].performScrollTo()
            frames(2)
            val board = find(1, YutTags.BOARD).fetchSemanticsNodes().first().boundsInRoot
            assertTrue(mark.boundsInRoot.bottom <= board.top, "말풍선이 말판을 가린다")
            // 내 화면(왼쪽)의 이름 줄: 상대 이름은 다 보이고, 내 카드의 차례 표시는 오른쪽 끝(카드 안쪽 여백 10 · 카드 사이 10).
            fun text(value: String) = onAllNodes(hasText(value) and hasAnyAncestor(hasTestTag("side0")), useUnmergedTree = true)[0]
            val name = text("코코넛나무밑다람쥐")
            val laid = mutableListOf<androidx.compose.ui.text.TextLayoutResult>()
            name.performSemanticsAction(androidx.compose.ui.semantics.SemanticsActions.GetTextLayoutResult) { it(laid) }
            assertTrue(laid.single().multiParagraph.maxIntrinsicWidth <= laid.single().size.width + 1f, "빈자리가 있는데 이름이 잘렸다")
            val nameBox = name.fetchSemanticsNode().boundsInRoot
            val tag = text(com.yehsung.aingcheck.core.stores.yut.YutNoticeText.myTurnTag).fetchSemanticsNode().boundsInRoot
            assertEquals(nameBox.left - 30f, tag.right, 9f, "차례 표시가 카드 오른쪽 끝이 아니다")
            bounds = listOf(mark.boundsInRoot, board, nameBox, tag)
            System.getenv("CHECK_SNAPSHOT_DIR")?.let { dir ->
                val image = org.jetbrains.skia.Image.makeFromBitmap(onRoot().captureToImage().asSkiaBitmap())
                val file = java.io.File(dir, "yut-react-$width-${if (dark) "dark" else "light"}.png")
                file.parentFile.mkdirs()
                file.writeBytes(assertNotNull(image.encodeToData()).bytes)
            }
            frames(170)
            assertEquals(0, find(1, YutTags.reaction(0)).fetchSemanticsNodes().size, "안 걷혔다")
            rigs.forEach { it.close() }
        }
        return bounds
    }
}
