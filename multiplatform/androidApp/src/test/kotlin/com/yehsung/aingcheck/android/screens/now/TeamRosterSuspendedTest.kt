// 계약: server-contract.md §13-7 (team_status_board.members[].suspended — 11-26 서버 안정화 더함, G04b) · WBS 판 10 WP-22 시험
// 〔판 10 · WP-22〕 지금 탭 전체 명단 한 줄의 정지 규칙(아이폰 · 맥 · 안드로이드 같음):
//  · 정지된 다른 그룹원 → 이름 · 캐릭터 + '이용 정지' 꼬리표, 근무 칸 없음(근무 점 · 주간 시간 · 경과 · 막대 · 상태메시지).
//  · 근무 안 보이기(정지 아님) → 지금 그대로(이름 · 얼굴만, 꼬리표 없음).
//  · 정지된 내 줄 → 내 카드 · 근무 그대로(꼬리표 없음).
// 줄은 톡백 한 덩이(clearAndSetSemantics)라 자식 글자를 찾지 않고 줄의 말([NowTeamRosterRow.spokenSummary]) · 그리기 판정([TeamRosterRowRules]) ·
// 줄 높이(근무 칸이 없으면 근무 중 줄보다 낮다)로 잰다.
package com.yehsung.aingcheck.android.screens.now

import androidx.compose.foundation.layout.Column
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.stores.messages.PresenceStatus
import com.yehsung.aingcheck.core.stores.now.NowTeamRosterRow
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w360dp-h800dp-xhdpi")
class TeamRosterSuspendedTest {
    private val now = SwiftDate(1_789_621_000.0)

    private fun row(
        id: String,
        name: String,
        isMe: Boolean = false,
        working: Boolean = false,
        visible: Boolean = true,
        suspended: Boolean = false,
    ) = NowTeamRosterRow(
        id = id, name = name, avatarURL = null, center = null, isMe = isMe, isWorking = working, isStale = false,
        elapsedSeconds = if (working) 3_600 else null, lastSeenAt = null, statusMessage = null,
        weekSeconds = if (visible) 7_200 else 0, goalProgress = if (visible) 0.5 else 0.0, isGoalMet = false,
        workVisible = visible, character = "aing", suspended = suspended,
    )

    // 근무 칸 · 꼬리표 판정: 정지된 다른 사람만 꼬리표 · 근무 칸 없음. 근무 안 보이기는 꼬리표 없이 근무 칸 없음. 정지된 내 줄은 근무 칸 그대로.
    @Test
    fun rulesSplitSuspendedHiddenAndMine() {
        val banned = row("u-ban", "코랄", visible = false, suspended = true)
        val hidden = row("u-hid", "숨김", visible = false)
        val mine = row("u-me", "나", isMe = true, working = true)
        val mate = row("u-mate", "민트", working = true)
        assertTrue(TeamRosterRowRules.showsSuspendedTag(banned))
        assertFalse(TeamRosterRowRules.showsWorkCell(banned))
        assertEquals(PresenceStatus.off, TeamRosterRowRules.presence(banned))
        assertFalse(TeamRosterRowRules.showsSuspendedTag(hidden))
        assertFalse(TeamRosterRowRules.showsWorkCell(hidden))
        assertFalse(TeamRosterRowRules.showsSuspendedTag(mine))
        assertTrue(TeamRosterRowRules.showsWorkCell(mine))
        assertEquals(PresenceStatus.working, TeamRosterRowRules.presence(mine))
        assertTrue(TeamRosterRowRules.showsWorkCell(mate))
        // 방어: 근무가 보인다고 잘못 실린 정지 줄도 근무 칸 · 근무 점이 없다.
        val wrong = row("u-x", "잘못", working = true, visible = true, suspended = true)
        assertFalse(TeamRosterRowRules.showsWorkCell(wrong))
        assertEquals(PresenceStatus.off, TeamRosterRowRules.presence(wrong))
        // 방어: 내 줄에 정지가 실려도 꼬리표를 달지 않는다.
        assertFalse(TeamRosterRowRules.showsSuspendedTag(row("u-me", "나", isMe = true, suspended = true)))
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun suspendedRowSaysSuspendedAndDrawsNoWorkCell() = runComposeUiTest {
        val banned = row("u-ban", "코랄", visible = false, suspended = true)
        val hidden = row("u-hid", "숨김", visible = false)
        val mine = row("u-me", "나", isMe = true, working = true)
        val mate = row("u-mate", "민트", working = true)
        setContent {
            AingTheme(dark = false) {
                Column {
                    TeamRosterRow(banned, now)
                    TeamRosterRow(hidden, now)
                    TeamRosterRow(mine, now)
                    TeamRosterRow(mate, now)
                }
            }
        }
        waitForIdle()
        onNodeWithTag(TeamRosterTags.row("u-ban")).assert(hasContentDescription("코랄, 이용 정지"))
        onNodeWithTag(TeamRosterTags.row("u-hid")).assert(hasContentDescription("숨김"))
        val mineSpoken = mine.spokenSummary(now)
        assertFalse("이용 정지" in mineSpoken, mineSpoken)
        assertTrue(mineSpoken.startsWith("나, 나, 근무 중"), mineSpoken)
        onNodeWithTag(TeamRosterTags.row("u-me")).assert(hasContentDescription(mineSpoken))
        val bannedHeight = onNodeWithTag(TeamRosterTags.row("u-ban")).getBoundsInRoot().let { it.bottom - it.top }
        val mateHeight = onNodeWithTag(TeamRosterTags.row("u-mate")).getBoundsInRoot().let { it.bottom - it.top }
        assertTrue(bannedHeight < mateHeight, "근무 칸(경과 · 막대)이 없어 근무 중 줄보다 낮다: $bannedHeight vs $mateHeight")
    }
}
