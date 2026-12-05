// 〔다음 판 · 프로필 12-05〕 명단 한 줄 → 프로필 시트 입구(인계 .claude/profile-1205/handoff-android.md §7 androidApp).
// 줄은 톡백 한 덩이(clearAndSetSemantics)라 누름 의미(버튼 · '프로필 보기')가 블록 **안**에 있어야 톡백이 누를 수 있다 — 블록 밖 clickable 의 의미는 지워진다.
// 기준선: 재료 없음(onOpen = null — Windows · 그룹 문 닫힘)은 지금처럼 누름 의미가 없다.
package com.yehsung.aingcheck.android.screens.now

import androidx.compose.foundation.layout.Column
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.stores.now.NowTeamRosterRow
import com.yehsung.aingcheck.core.stores.profile.PersonProfileText
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.test.assertEquals

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w360dp-h800dp-xhdpi")
class TeamRosterProfileTest {
    private val now = SwiftDate(1_789_621_000.0)

    private fun row(id: String, name: String, isMe: Boolean = false) = NowTeamRosterRow(
        id = id, name = name, avatarURL = null, center = null, isMe = isMe, isWorking = true, isStale = false,
        elapsedSeconds = 3_600, lastSeenAt = null, statusMessage = null, weekSeconds = 7_200, goalProgress = 0.5, isGoalMet = false,
        workVisible = true, character = "aing",
    )

    private val clickLabel = SemanticsMatcher("누름 의미 = '${PersonProfileText.openHint}'") {
        it.config.getOrNull(SemanticsActions.OnClick)?.label == PersonProfileText.openHint
    }
    private val button = SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Button)
    private val noClick = SemanticsMatcher.keyNotDefined(SemanticsActions.OnClick)

    // 없으면: 명단에서 사람을 눌러도 아무것도 안 뜨거나(대표 12-05 '사람 클릭하면 아무것도 안뜨는게 이상해'), 톡백이 줄을 누를 수 없다.
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun rosterRowSpeaksAsButtonAndOpensProfileOnlyWithDeps() = runComposeUiTest {
        val opened = mutableListOf<String>()
        val mate = row("u-mate", "민트")
        val mine = row("u-me", "나", isMe = true)
        val plain = row("u-plain", "라임")
        setContent {
            AingTheme(dark = false) {
                Column {
                    TeamRosterRow(mate, now) { opened += mate.id }
                    TeamRosterRow(mine, now) { opened += mine.id }
                    TeamRosterRow(plain, now)
                }
            }
        }
        waitForIdle()
        onNodeWithTag(TeamRosterTags.row("u-mate")).assert(clickLabel).assert(button)
        onNodeWithTag(TeamRosterTags.row("u-me")).assert(clickLabel)
        onNodeWithTag(TeamRosterTags.row("u-plain")).assert(noClick)
        // 줄의 말(이름 · 근무)은 그대로 한 덩이.
        onNodeWithTag(TeamRosterTags.row("u-mate")).assert(SemanticsMatcher.expectValue(SemanticsProperties.ContentDescription, listOf(mate.spokenSummary(now))))
        onNodeWithTag(TeamRosterTags.row("u-mate")).performClick()
        onNodeWithTag(TeamRosterTags.row("u-me")).performClick()
        onNodeWithTag(TeamRosterTags.row("u-plain")).performClick()
        waitForIdle()
        assertEquals(listOf("u-mate", "u-me"), opened)
    }
}
