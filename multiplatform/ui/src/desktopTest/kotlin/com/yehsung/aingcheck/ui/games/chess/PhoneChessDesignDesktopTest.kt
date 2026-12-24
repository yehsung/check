// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §6-1(아이폰 f375305ff · 체스) · 상시 #r_HxsSbcUerv2o(두 모드 구성 하나)
// 〔새 디자인 4단계 · 체스〕 폰 그림(LocalGamesPhoneDesign = true) — 선수 띠 둘(시계 글자 둘) · 판 위 결과 덮개 · 아래 막대를 두 모드로 그려 기준 그림과 대조한다.
// Windows 길(거짓)은 chess-match-* 옛 기준 그림이 그대로 지킨다.
// 기준 그림 = ui/snapshots/games/chess/desktop/phone-chess-{match,result-won,result-lost}-{dark,light}.png.
package com.yehsung.aingcheck.ui.games.chess

import com.yehsung.aingcheck.ui.games.GamesRematchTags
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.wire.games.ChessStatePayload
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.games.GamesFrameTags
import com.yehsung.aingcheck.ui.games.LocalGamesPhoneDesign
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameMe
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.gomoku.CHESS_FIXTURES
import com.yehsung.aingcheck.ui.games.gomoku.fixtureText
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class PhoneChessDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun mid(opponent: String? = null): ChessStatePayload = payload(edit(opponent = opponent))

    /** 진행 중 판(실서버 픽스처 · 백(나) 차례)을 끝난 판으로 — 이기면 white_win, 지면 black_win · 기권. */
    private fun finished(won: Boolean, opponent: String? = null): ChessStatePayload = payload(
        edit(opponent = opponent) { m ->
            m + mapOf(
                "status" to JsonPrimitive("finished"), "result" to JsonPrimitive(if (won) "white_win" else "black_win"),
                "end_reason" to JsonPrimitive("resign"), "finished_ms" to JsonPrimitive(1791182760000L), "deadline_ms" to JsonNull,
            )
        },
    )

    private fun edit(opponent: String?, match: (Map<String, JsonElement>) -> Map<String, JsonElement> = { it }): JsonObject {
        val root = Json.parseToJsonElement(fixtureText(CHESS_FIXTURES, "chess_state__ok_mid_since0")).jsonObject
        val m = match(root["match"]!!.jsonObject)
        val opp = root["opponent"]!!.jsonObject.let { o -> if (opponent == null) o else JsonObject(o + ("display_name" to JsonPrimitive(opponent))) }
        return JsonObject(root + mapOf("match" to JsonObject(m), "opponent" to opp))
    }

    private fun payload(json: JsonObject): ChessStatePayload = SwiftJson.decode(ChessStatePayload.serializer(), json.toString())

    @Composable
    private fun phone(dark: Boolean, content: @Composable () -> Unit) {
        BoardTestTheme(dark) { CompositionLocalProvider(LocalGamesPhoneDesign provides true, content = content) }
    }

    private val me = BoardGameMe("나백", "fox", CharacterMood.Working)

    /** 그릴 때마다 새 스토어(앞 그림이 내려가며 끝난 판을 로비로 돌린다) — 컴포지션 밖에서 미리 세운 묶음에서 하나씩. */
    private fun scene(dark: Boolean, state: () -> ChessStatePayload, meName: String = "나백"): @Composable () -> Unit {
        val pool = ArrayDeque(List(POOL) { BoardGameRig(me = ME).also { it.chess.applyState(state()) } })
        return {
            val rig = remember { pool.removeFirst() }
            phone(dark) { ChessScreen(rig.games, rig.chess, BoardGameMe(meName, "fox", CharacterMood.Working), onLeave = {}, modifier = Modifier.size(W.dp, H.dp)) }
        }
    }

    private fun mode(dark: Boolean) = if (dark) "dark" else "light"

    private fun matchShot(dark: Boolean) = W4cDesktopSnapshots.check(
        "games/chess", "phone-chess-match-${mode(dark)}", W, H, scene(dark, { mid() }), scene(dark, { mid() }, meName = "나백둘"),
    )

    private fun resultShot(dark: Boolean, won: Boolean) = W4cDesktopSnapshots.check(
        "games/chess", "phone-chess-result-${if (won) "won" else "lost"}-${mode(dark)}", W, H,
        scene(dark, { finished(won) }), scene(dark, { finished(won, opponent = "체스상대둘") }),
    )

    @Test fun matchDark() = matchShot(true)
    @Test fun matchLight() = matchShot(false)
    @Test fun resultWonDark() = resultShot(true, won = true)
    @Test fun resultWonLight() = resultShot(false, won = true)
    @Test fun resultLostDark() = resultShot(true, won = false)
    @Test fun resultLostLight() = resultShot(false, won = false)

    private fun DesktopComposeUiTest.settle(rig: BoardGameRig) {
        waitForIdle()
        rig.settle()
        waitForIdle()
    }

    /** 폰 대국: 선수 띠 둘(키 52 이상) · 시계 둘(체스는 차례가 아니어도 선다) · 옛 판 위 결과 카드 없음. */
    @Test
    fun phoneMatchHasTwoBandsAndTwoClocks() = runDesktopComposeUiTest(420, 1300) {
        val rig = BoardGameRig(me = ME)
        setContent { BoardTestTheme { CompositionLocalProvider(LocalGamesPhoneDesign provides true) { ChessScreen(rig.games, rig.chess, me, onLeave = {}) } } }
        settle(rig)
        rig.chess.applyState(mid())
        settle(rig)
        val bands = onAllNodesWithTag(GamesFrameTags.PLAYER_BAND, useUnmergedTree = true).fetchSemanticsNodes()
        assertEquals(2, bands.size)
        bands.forEach { assertTrue(it.size.height >= with(density) { 52.dp.roundToPx() }, "띠 키 ${it.size.height}px < 52dp") }
        onAllNodesWithTag("chess-clock-white", useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag("chess-clock-black", useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GamesFrameTags.BOTTOM_BAR).assertCountEquals(1)
        rig.close()
    }

    /** 폰 결과: 판 위 덮개(루비 +5 칸) · 접기 → 알약 → 펼치기 · 아래 막대는 [로비로][다시 신청](판 22). */
    @Test
    fun phoneResultSitsOnTheBoardAndFolds() = runDesktopComposeUiTest(420, 1300) {
        val rig = BoardGameRig(me = ME)
        setContent { BoardTestTheme { CompositionLocalProvider(LocalGamesPhoneDesign provides true) { ChessScreen(rig.games, rig.chess, me, onLeave = {}) } } }
        settle(rig)
        rig.chess.applyState(finished(won = true))
        settle(rig)
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(1)
        onAllNodesWithTag(GamesFrameTags.RESULT_RUBY, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GamesFrameTags.LOBBY, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GamesRematchTags.AGAIN, useUnmergedTree = true).assertCountEquals(1)
        onNodeWithTag(GamesFrameTags.RESULT_FOLD).performClick()
        waitForIdle()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(0)
        onNodeWithTag(GamesFrameTags.RESULT_PILL).performClick()
        waitForIdle()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(1)
        rig.close()
    }

    private companion object {
        const val W = 390
        const val H = 1000
        const val POOL = 6
        const val ME = "aa000000-0000-4000-8000-0000000000a1"
    }
}
