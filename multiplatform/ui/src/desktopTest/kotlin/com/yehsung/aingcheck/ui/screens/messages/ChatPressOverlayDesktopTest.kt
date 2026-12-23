// 정본: phone-1020/pics-1218/HANDOFF-pics-1218.md 'A06 · 말풍선 꾹 누르기(새 메뉴)' 절 6 '위치' · 그림 a06v3-mine-* · a06v3-group-theirs-*
// 〔판 16 다음 · 미룬 A06 둘째 판〕 길게 누르기 덮개: 위치 셈(아이폰 Pics1218PressOverlay.alignedCenter · shift 와 같은 셈) · 두 모드 그림.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.ChatPressText
import com.yehsung.aingcheck.core.rules.text.ChatUnsendText
import com.yehsung.aingcheck.core.rules.text.TeamChatHideText
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

class ChatPressOverlayDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    // ---------------------------------------------------------------- 위치 셈

    // 없으면: 막대 · 카드가 말풍선 반대쪽에 붙거나 · 화면 밖으로 삐져나간다.
    @Test
    fun barAndCardAlignToTheBubbleSideAndStayInsideTheMargins() {
        val mine = Rect(200f, 400f, 370f, 440f)
        assertEquals(370f - 228f, ChatPressPlacement.alignedLeft(228f, mine, isMine = true, screenWidth = 390f, margin = 12f), "내 글 = 오른쪽 끝 맞춤")
        val theirs = Rect(56f, 400f, 200f, 440f)
        assertEquals(56f, ChatPressPlacement.alignedLeft(228f, theirs, isMine = false, screenWidth = 390f, margin = 12f), "받은 글 = 왼쪽 끝 맞춤")
        // 짧은 내 글이 왼쪽 가까이 · 넓은 막대(300)는 왼쪽 여백 12 안으로.
        assertEquals(12f, ChatPressPlacement.alignedLeft(300f, Rect(100f, 0f, 200f, 40f), isMine = true, screenWidth = 390f, margin = 12f))
        // 받은 글이 오른쪽까지 · 카드가 오른쪽 여백을 넘으면 안쪽으로.
        assertEquals(390f - 12f - 228f, ChatPressPlacement.alignedLeft(228f, Rect(250f, 0f, 380f, 40f), isMine = false, screenWidth = 390f, margin = 12f))
    }

    // 없으면: 맨 아래 말풍선의 카드가 입력줄 · 화면 밖으로 잘리거나 · 맨 위 말풍선의 막대가 상태 막대 밑으로 숨는다.
    @Test
    fun overflowPushesAllThreeTogether() {
        // 넘치지 않으면 그대로.
        assertEquals(0f, ChatPressPlacement.shift(top = 100f, bottom = 500f, height = 800f, safeTop = 40f, safeBottom = 20f, margin = 12f))
        // 아래가 넘치면 위로(아래 끝 = 800 − 20 − 12).
        assertEquals(768f - 900f, ChatPressPlacement.shift(top = 400f, bottom = 900f, height = 800f, safeTop = 40f, safeBottom = 20f, margin = 12f))
        // 위가 넘치면 아래로(위 끝 = 40 + 12).
        assertEquals(52f - 10f, ChatPressPlacement.shift(top = 10f, bottom = 300f, height = 800f, safeTop = 40f, safeBottom = 20f, margin = 12f))
        // 둘 다 넘치면(아주 긴 말풍선) 위를 맞춘다.
        val both = ChatPressPlacement.shift(top = -100f, bottom = 1000f, height = 800f, safeTop = 40f, safeBottom = 20f, margin = 12f)
        assertEquals(52f, -100f + both, "위 끝이 안전 영역 + 12 에 닿는다")
        // 막대가 없으면 막대 자리를 세지 않는다.
        val bubble = Rect(200f, 60f, 380f, 100f)
        val withBar = ChatPressPlacement.place(bubble, true, 300f, 52f, 228f, 200f, 390f, 800f, 40f, 20f, 12f, 8f)
        val noBar = ChatPressPlacement.place(bubble, true, null, 52f, 228f, 200f, 390f, 800f, 40f, 20f, 12f, 8f)
        assertEquals(52f - (60f - 60f), withBar.shiftY, "막대 위 끝(60 − 60 = 0)이 52 로 밀린다")
        assertEquals(0f, noBar.shiftY)
    }

    // ---------------------------------------------------------------- 그림

    /** 말풍선 대역 — [fill] 이면 받은 칸을 꽉 채운다(덮개의 복제는 원래 말풍선 크기로 잰 칸에 그린다). */
    private fun bubble(text: String, mine: Boolean, fill: Boolean = false): @Composable () -> Unit = {
        val colors = AingTheme.colors
        Box(
            (if (fill) Modifier.fillMaxSize() else Modifier).background(if (mine) colors.accentFill else colors.bubbleIn, RoundedCornerShape(19.dp)).padding(start = 13.dp, end = 13.dp, top = 8.dp, bottom = 9.dp),
        ) { Text(text, style = MaterialTheme.typography.titleSmall, color = if (mine) colors.onAccentFill else colors.label) }
    }

    private fun scene(dark: Boolean, open: Boolean, mine: Boolean, lessRows: Boolean = false): @Composable () -> Unit = W4cDesktopSnapshots.frame(dark, W, H) {
        val d = LocalDensity.current
        val state = remember {
            ChatPressState(translator = {}).also { s ->
                if (!open) return@also
                val rect = with(d) {
                    // 내 글은 맨 아래(카드가 넘쳐 셋이 위로 밀린 모습) · 받은 글은 위쪽.
                    if (mine) Rect(196.dp.toPx(), 760.dp.toPx(), 378.dp.toPx(), 800.dp.toPx())
                    else Rect(56.dp.toPx(), 160.dp.toPx(), 226.dp.toPx(), 200.dp.toPx())
                }
                val items = if (mine) {
                    listOf(
                        ChatPressItem(TeamChatText.copyAction, "doc.on.doc", AppIcon.ContentCopy, ChatPressTags.COPY) {},
                        ChatPressItem(ChatUnsendText.action, "trash", AppIcon.Delete, ChatPressTags.DELETE, destructive = true) {},
                    )
                } else {
                    listOf(
                        ChatPressItem(TeamChatText.copyAction, "doc.on.doc", AppIcon.ContentCopy, ChatPressTags.COPY) {},
                        ChatPressItem(ChatPressText.reportGroup, "exclamationmark.bubble", AppIcon.Feedback, ChatPressTags.REPORT, destructive = true) {},
                        ChatPressItem(TeamChatHideText.hideAction, "eye.slash", AppIcon.VisibilityOff, ChatPressTags.HIDE, destructive = true) {},
                        ChatPressItem(TeamChatText.blockAction, "nosign", AppIcon.Block, ChatPressTags.BLOCK, destructive = true) {},
                    )
                }
                s.open(
                    ChatPressTarget(
                        key = if (mine) "m" else "t", bounds = rect, isMine = mine, timeLine = if (mine) "오늘 13:52" else "오늘 13:41",
                        owner = if (mine) "m" else "t", reactionMine = if (mine) null else "check", onReact = {}, items = if (lessRows) items.drop(1) else items,
                        translateText = "글", liftShape = RoundedCornerShape(19.dp),
                        bubble = bubble(if (mine) "회의실은 제가 잡을게요" else "넵 확인했어요 🙌", mine, fill = true),
                    ),
                )
            }
        }
        ChatPressHost(state) {
            Column(Modifier.fillMaxSize().padding(top = 160.dp, start = 12.dp, end = 12.dp)) {
                Box(Modifier.padding(start = 44.dp)) { bubble("넵 확인했어요 🙌", false)() }
                Box(Modifier.padding(top = 560.dp, start = 184.dp)) { bubble("회의실은 제가 잡을게요", true)() }
            }
        }
    }

    // 기준선: 같은 덮개에 카드 줄 하나([복사])만 없다(맨 아래 말풍선은 카드가 짧아지면 셋이 덜 밀려 함께 움직인다 — 그래서 내 글 장면은 바뀐 픽셀 상한 30%)(덮개가 화면 전체를 흐리게 하므로 '덮개 없음'은 한 군데 차이가 아니다).
    @Test fun mineDark() = W4cDesktopSnapshots.check("chat-press", "mine-dark", W, H, scene(true, true, true), scene(true, true, true, lessRows = true), maxChangedFraction = 0.3)
    @Test fun mineLight() = W4cDesktopSnapshots.check("chat-press", "mine-light", W, H, scene(false, true, true), scene(false, true, true, lessRows = true), maxChangedFraction = 0.3)
    @Test fun groupTheirsDark() = W4cDesktopSnapshots.check("chat-press", "group-theirs-dark", W, H, scene(true, true, false), scene(true, true, false, lessRows = true))
    @Test fun groupTheirsLight() = W4cDesktopSnapshots.check("chat-press", "group-theirs-light", W, H, scene(false, true, false), scene(false, true, false, lessRows = true))

    private companion object {
        const val W = 390
        const val H = 844
    }
}
