// 원본 없음 — 12-24 고장 고치기(BUGS-OPEN-1224 "작은 화면에서 줄다리기 [기권]이 화면 밖이에요").
// 360×640 폰(시스템 막대와 머리 줄을 빼면 516)에서 판 높이 330 이 고정이라 [당기기] 아래 [기권]이 화면 밖으로 밀렸다.
// 밀지 않고도 단추가 다 화면 안에 서고 눌리는지, 보통 폰에서는 판이 330 그대로인지를 잰다.
@file:OptIn(ExperimentalTestApi::class)

package com.yehsung.aingcheck.ui.games.tug

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.Density
import com.yehsung.aingcheck.core.stores.tug.TugNoticeText
import com.yehsung.aingcheck.core.stores.tug.TugScreen
import com.yehsung.aingcheck.core.stores.tug.TugStore
import com.yehsung.aingcheck.core.wire.games.TugStatePayload
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class GamesTugSmallScreenDesktopTest {
    private companion object {
        const val ME = "00000000-0000-4000-8000-0000000000e1"
        const val PEER = "00000000-0000-4000-8000-0000000000d2"
    }

    /** 세 판 중 2판(진행 중) · 같은 판의 끝(3판째에서 이김). */
    private fun payload(rig: BoardGameRig, finished: Boolean): TugStatePayload {
        val now = rig.clock().timeIntervalSince1970 * 1000
        val start = if (finished) now - 30_000 else now - 8_700
        val hits = List(16) { if (it % 5 == 2) "null" else "${it * 5}" }.joinToString(",", "[", "]")
        val extras = List(16) { "0" }.joinToString(",", "[", "]")
        val tail = if (finished) {
            """"result": "challenger_win", "winner": "$ME", "end_reason": "rounds", "final": {"pos": 15, "decided_beat": 12}"""
        } else {
            """"result": null, "winner": null, "end_reason": null, "final": null"""
        }
        return SwiftJson.decode(
            TugStatePayload.serializer(),
            """
            {"match_id": "aaaaaaaa-0000-4000-8000-00000000d0d1", "status": "${if (finished) "finished" else "active"}", "stake": 5,
             "server_now_ms": ${now.toLong()}, "accepted_at_ms": ${(start - 5000).toLong()}, "start_at_ms": ${start.toLong()},
             "beats": 41, "line": 15, "duration_ms": 20000, "report_ms": 1000, "countdown_ms": 3000,
             "rounds": 3, "round_no": ${if (finished) 3 else 2}, "round_break_ms": 4000, "round_results": ${if (finished) """["me","op","me"]""" else """["me"]"""},
             "me": {"id": "$ME", "display_name": "나", "ready": true, "seq": 9, "hits": $hits, "extras": $extras},
             "opponent": {"id": "$PEER", "display_name": "솜사탕", "ready": true, "seq": 9, "hits": $hits, "extras": $extras},
             $tail, "my_device": null, "frames": null, "ruby_balance": 120}
            """.trimIndent(),
        )
    }

    private fun DesktopComposeUiTest.show(rig: BoardGameRig, finished: Boolean, dark: Boolean = true, fontScale: Float = 1f): TugStore {
        val tug = TugStore(rig.host, rig.scope, rig.clock)
        tug.loopStepSeconds = 3_600.0
        tug.outgoingPollSeconds = 3_600.0
        tug.lobbyPollSeconds = 3_600.0
        tug.makeFrameChannel = { null }
        tug.applyState(payload(rig, finished))
        val frozen = tug.uptime()
        tug.uptime = { frozen }
        assertEquals(if (finished) TugScreen.finished else TugScreen.playing, tug.snapshot(frozen).screen)
        // 판 중엔 프레임 루프가 늘 돈다 — 시계를 멈추고 몇 장만 넘긴다.
        mainClock.autoAdvance = false
        setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                AingTheme(dark = dark) { GamesTugMatchView(tug, 60, Modifier.fillMaxSize()) }
            }
        }
        frames(4)
        return tug
    }

    private fun DesktopComposeUiTest.frames(n: Int) = repeat(n) { mainClock.advanceTimeByFrame() }

    /** 잘리지 않은 자리(화면 밖으로 나간 몫까지). */
    private fun DesktopComposeUiTest.whole(tag: String): Rect {
        val node = onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode()
        val p = node.positionInRoot
        return Rect(p.x, p.y, p.x + node.size.width, p.y + node.size.height)
    }

    @Test
    fun everyButtonStandsInsideASmallScreen() {
        for ((w, h) in listOf(360 to 516, 360 to 560, 320 to 516)) for (dark in listOf(true, false)) runDesktopComposeUiTest(w, h) {
            show(BoardGameRig(me = ME), finished = false, dark = dark)
            val field = whole(TugTags.FIELD)
            val pull = whole(TugTags.PULL)
            val resign = whole(TugTags.RESIGN)
            assertTrue(resign.top >= pull.bottom && resign.bottom <= h, "${w}x$h: [기권]이 화면 밖이다 — $resign")
            assertTrue(resign.height >= 40f, "${w}x$h: [기권]이 눌렸다 — $resign")
            assertTrue(pull.height >= 120f && pull.top >= field.bottom, "${w}x$h: [당기기]가 작아졌거나 판과 겹친다 — $pull · 판 $field")
            assertTrue(field.height >= 160f, "${w}x$h: 판이 너무 낮다 — $field")
        }
    }

    /** 보이기만 하는 것이 아니라 눌린다 — [기권]이 묻는 창을 연다. */
    @Test
    fun resignCanBeTappedOnASmallScreen() = runDesktopComposeUiTest(360, 516) {
        show(BoardGameRig(me = ME), finished = false)
        onNodeWithTag(TugTags.RESIGN).performTouchInput { click(center) }
        frames(40)
        onNodeWithText(TugNoticeText.resignConfirm, useUnmergedTree = true).assertExists()
    }

    /** 글자를 키운 폰(안드로이드의 가장 큰 글자는 두 배)에서도 [기권]이 화면 안에 서고 눌린다. */
    @Test
    fun resignStaysInsideAndCanBeTappedWithLargeText() {
        for (scale in listOf(1.3f, 2f)) runDesktopComposeUiTest(360, 516) {
            show(BoardGameRig(me = ME), finished = false, fontScale = scale)
            val field = whole(TugTags.FIELD)
            val pull = whole(TugTags.PULL)
            val resign = whole(TugTags.RESIGN)
            println("TUG-LARGE-TEXT $scale 판 ${field.height} 당기기 ${pull.height} 기권 $resign")
            assertTrue(resign.top >= pull.bottom && resign.bottom <= 516f && resign.height >= 40f, "글자 ${scale}배: [기권]이 화면 밖이거나 눌렸다 — $resign")
            assertTrue(pull.height >= 120f && pull.top >= field.bottom, "글자 ${scale}배: [당기기]가 작아졌거나 판과 겹친다 — $pull · 판 $field")
            onNodeWithTag(TugTags.RESIGN).performTouchInput { click(center) }
            frames(40)
            onNodeWithText(TugNoticeText.resignConfirm, useUnmergedTree = true).assertExists()
        }
    }

    /** 끝난 화면의 [로비로]도 잘리지 않는다. */
    @Test
    fun theLobbyButtonStandsInsideASmallScreenAfterTheMatch() = runDesktopComposeUiTest(360, 516) {
        show(BoardGameRig(me = ME), finished = true)
        val lobby = whole(TugTags.BACK_TO_LOBBY)
        assertTrue(lobby.height >= 48f && lobby.bottom <= 516f - 12f + 0.5f, "[로비로]가 눌렸거나 아래로 밀렸다 — $lobby")
        val field = whole(TugTags.FIELD)
        val card = whole(TugTags.RESULT).inflate(20f) // 이름표는 카드 안쪽 여백(20) 안에 붙어 있다.
        assertTrue(card.top >= field.top && card.bottom <= field.bottom, "결과 카드가 판 밖이다 — $card · 판 $field")
    }

    /** 보통 폰은 전과 같다 — 판 330, [기권]은 맨 아래. */
    @Test
    fun anOrdinaryPhoneStaysAsItWas() {
        for ((w, h) in listOf(411 to 767, 390 to 720)) runDesktopComposeUiTest(w, h) {
            show(BoardGameRig(me = ME), finished = false)
            assertEquals(330f, whole(TugTags.FIELD).height, "${w}x$h: 판 높이가 바뀌었다")
            assertTrue(h - whole(TugTags.RESIGN).bottom in 0f..8f, "${w}x$h: [기권]이 맨 아래가 아니다")
        }
    }
}
