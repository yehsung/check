// 12-06 얼굴 규칙(#d_ZyQZSTg31DEm · 판정 J6 · 인계 .claude/face-rule-1206/handoff-android.md 같이-1 · 같이-6):
//  ① 판·탁자 위 남의 캐릭터는 한 곳([boardSeatCharacter])에서 고른다 — 표 → 줄 값(이 빌드가 그릴 수 있는 것) → 아잉. 판 자리는 비우지 않는다.
//     기준선: 줄 얼굴(공용 아바타 판정)은 같은 모르는 값을 아잉으로 단정하지 않고 이니셜로 둔다 — 두 판정이 일부러 다르다.
//  ② 초상이 읽어 주는 말: 내 자리만 '내 캐릭터', 상대는 '상대 캐릭터', 관전 두 선수는 '선수 캐릭터'.
package com.yehsung.aingcheck.ui.games.gomoku

import androidx.compose.foundation.layout.Column
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.wire.models.AppUserAvatar
import com.yehsung.aingcheck.core.wire.models.AppUserCharacterDirectory
import com.yehsung.aingcheck.core.wire.models.AppUserCharacterRow
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.PortraitSubject
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class)
class BoardSeatFaceDesktopTest {
    private val known = listOf("aing", "fox", "robot")
    private val dir = AppUserCharacterDirectory(
        known,
        listOf(AppUserCharacterRow("u-fox", "fox"), AppUserCharacterRow("u-new", "zebra"), AppUserCharacterRow("u-none", null)),
    )

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    @Test
    fun boardSeatsPickTableThenRowThenAingAndNeverLeaveTheSeatBlank() {
        assertEquals("fox", boardSeatCharacter(dir, "u-fox", "robot"), "표가 아는 사람은 표가 이긴다")
        assertEquals("aing", boardSeatCharacter(dir, "u-none", "robot"), "표의 null 착용 = 아잉")
        assertEquals("robot", boardSeatCharacter(dir, "u-new", "robot"), "표 값을 이 빌드가 못 그리면 줄 값")
        assertEquals("robot", boardSeatCharacter(dir, null, " robot "), "나 · 로봇 자리(사람 id 없음)는 줄 값")
        assertEquals("aing", boardSeatCharacter(dir, "u-new", "zebra"), "둘 다 못 그리면 아잉(빈 받침 아님)")
        assertEquals("aing", boardSeatCharacter(dir, "u-stranger", null))
        assertEquals("aing", boardSeatCharacter(dir, null, ""))
        // 기준선: 줄 얼굴은 같은 모르는 값을 아잉으로 단정하지 않는다(이니셜) — 판 자리만 아잉으로 채운다.
        assertEquals(AppUserAvatar.Initials, dir.avatar("u-stranger", null, "zebra"))
    }

    @Test
    fun portraitsReadMineOnlyAtMySeat() = runComposeUiTest {
        setContent {
            BoardTestTheme(dark = false) {
                Column {
                    BoardPortrait("fox", CharacterMood.Working, 44.dp, stoneIsBlack = true, Modifier.testTag("mine"))
                    BoardPortrait("fox", CharacterMood.Working, 44.dp, stoneIsBlack = false, Modifier.testTag("opponent"), userID = "u-fox", subject = PortraitSubject.OPPONENT)
                    BoardPortrait("fox", CharacterMood.Plain, 44.dp, stoneIsBlack = null, Modifier.testTag("player"), userID = "u-fox", subject = PortraitSubject.PLAYER)
                    com.yehsung.aingcheck.ui.games.tetris.GamesPortrait("fox", CharacterMood.Off, 26.dp, Modifier.testTag("tetris"), userID = "u-fox")
                }
            }
        }
        onNodeWithTag("mine").assertContentDescriptionEquals("내 캐릭터, 근무 중")
        onNodeWithTag("opponent").assertContentDescriptionEquals("상대 캐릭터, 근무 중")
        onNodeWithTag("player").assertContentDescriptionEquals("선수 캐릭터")
        onNodeWithTag("tetris").assertContentDescriptionEquals("상대 캐릭터, 근무 안 함")
    }
}
