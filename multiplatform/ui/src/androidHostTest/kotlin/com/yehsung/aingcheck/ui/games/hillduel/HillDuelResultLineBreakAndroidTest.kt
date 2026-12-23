// 언덕 1:1 결과 카드 까닭 글의 줄바꿈 — 안드로이드 몫(12-07 안드로이드 검토).
// 아이폰 결과 카드(GamesHillDuelResultCard — SwiftUI 기본 줄바꿈)는 한글을 어절 사이에서만 꺾는다. 안드로이드 기본 줄바꿈은 어절 가운데서도
// 꺾는다(데스크톱 렌더 320dp 촘촘한 카드: '…더 멀리 간 쪽이 이' / '겨요'). 까닭 글은 폰 폭에서 두 줄이 되는 것이 많다(커피 · 3분 · 무효 · 준비 안 함).
// 그래서 까닭 글은 앱의 안내 줄과 같은 어절 단위 줄바꿈(noticeLineBreak — 말풍선 BubbleLineBreak)을 쓴다. 데스크톱(Windows v1)은 손대지 않는다.
package com.yehsung.aingcheck.ui.games.hillduel

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelNoticeText
import com.yehsung.aingcheck.core.stores.hillduel.snapshot
import com.yehsung.aingcheck.core.wire.games.HillDuelEndReason
import com.yehsung.aingcheck.core.wire.games.HillDuelStatePayload
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "ko-rKR-w360dp-h800dp-xhdpi")
class HillDuelResultLineBreakAndroidTest {
    private val me = "00000000-0000-4000-8000-0000000000e1"

    private fun finished(nowMs: Double): HillDuelStatePayload = SwiftJson.decode(
        HillDuelStatePayload.serializer(),
        """{"match_id":"dddddddd-0000-4000-8000-0000000000d1","status":"finished","stake":3,"seed":20261206,"terrain_version":2,"physics_version":2,""" +
            """"goal_m":1000,"limit_s":180,"server_now_ms":${nowMs.toLong()},"start_at_ms":${(nowMs - 90_000).toLong()},"report_ms":1000,""" +
            """"checkpoint_ms":3000,"frame_ms":200,"me":{"id":"$me","display_name":"나","ready":true,"seq":9,"dist_m":1000},""" +
            """"opponent":{"id":"00000000-0000-4000-8000-0000000000e2","display_name":"한결","character":"fox","ready":true,"seq":1,"dist_m":712},""" +
            """"result":"challenger_win","winner":"$me","end_reason":"fuel","final":{"me_m":1000,"opponent_m":712},"my_device":"this","frames":null,""" +
            """"ruby_balance":23}""",
    )

    /** 둘째 줄부터 각 줄 첫 글자 앞이 빈칸이 아닌 자리(어절 가운데서 꺾인 자리). */
    private fun midWordBreaks(layout: TextLayoutResult): List<Int> {
        val text = layout.layoutInput.text.text
        return (1 until layout.lineCount).map { layout.getLineStart(it) }.filter { it in 1 until text.length && !text[it - 1].isWhitespace() }
    }

    /**
     * 결과 카드(다 쓴 · 까닭 작게 두 카드)의 까닭 글은 폭이 어떻든 어절 사이에서만 꺾인다. 폰 폭 안 여러 카드 폭에서 실제 배치(GetTextLayoutResult)로 잰다.
     * ★ 기준선: 같은 글 · 같은 글자 크기 · 같은 폭을 줄바꿈 설정 없는 Text 로 그리면 어절 가운데서 꺾이는 폭이 있다(이 재기가 꺾인 자리를 본다).
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun resultReasonBreaksOnlyBetweenWords() {
        assertEquals("전제: 기기 언어가 한국어여야 한다(어구 줄바꿈은 한국어 글에서만 어절 단위)", "ko", java.util.Locale.getDefault().language)
        val rig = BoardGameRig(me = me, withHillDuel = true)
        assertNotNull(rig.hillDuel)
        val store = rig.hillDuel!!
        store.uptime = { 1_000.0 }
        store.applyState(finished(rig.clock().timeIntervalSince1970 * 1000))
        val reason = HillDuelNoticeText.reasonText(HillDuelEndReason.fuel, won = true)
        var cardWidth by mutableStateOf(300)
        var density by mutableStateOf(HillDuelResultDensity.full)
        var plainWidthPx by mutableStateOf(0) // 0 이 아니면 카드 대신 기준선 글을 그린다
        var plainSp by mutableStateOf(14)
        val cardBreaks = mutableListOf<String>()
        var plainMidWord = 0
        var twoLines = 0
        runComposeUiTest {
            setContent {
                if (plainWidthPx == 0) {
                    Box(Modifier.width(cardWidth.dp)) { HillDuelResultCard(store, store.snapshot(1_000.0), density) }
                } else {
                    // 기준선 — 카드 까닭 글과 같은 글 · 같은 글자 크기 · 같은 폭, 줄바꿈 설정만 없다(카드와 번갈아 그려 같은 글 노드가 하나다).
                    val w = with(LocalDensity.current) { plainWidthPx.toDp() }
                    Text(reason, style = TextStyle(fontSize = plainSp.sp), modifier = Modifier.width(w))
                }
            }
            fun layout(): TextLayoutResult {
                val layouts = mutableListOf<TextLayoutResult>()
                onNodeWithText(reason, useUnmergedTree = true).fetchSemanticsNode().config[SemanticsActions.GetTextLayoutResult].action?.invoke(layouts)
                return layouts.single()
            }
            for (d in listOf(HillDuelResultDensity.full, HillDuelResultDensity.compact)) {
                for (w in 200..340 step 6) {
                    density = d
                    cardWidth = w
                    plainWidthPx = 0
                    waitForIdle()
                    val card = layout()
                    if (card.lineCount >= 2) twoLines += 1
                    val mid = midWordBreaks(card)
                    if (mid.isNotEmpty()) cardBreaks += "$d ${w}dp: $mid"
                    plainSp = if (d == HillDuelResultDensity.full) 14 else 12
                    plainWidthPx = card.layoutInput.constraints.maxWidth
                    waitForIdle()
                    if (midWordBreaks(layout()).isNotEmpty()) plainMidWord += 1
                }
            }
        }
        assertTrue("전제: 폰 폭 카드에서 까닭 글이 두 줄이 되는 폭이 있어야 한다($twoLines)", twoLines > 0)
        assertTrue("★ 기준선: 줄바꿈 설정 없는 글이 어절 가운데서 꺾이는 폭이 없다 — 이 시험이 꺾인 자리를 못 본다", plainMidWord > 0)
        assertEquals("결과 카드 까닭 글이 어절 가운데서 꺾였다(아이폰은 어절 사이에서만)", emptyList<String>(), cardBreaks)
        rig.close()
    }
}
