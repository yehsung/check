// 12-06 얼굴 규칙(#d_ZyQZSTg31DEm) 프로필 문구 — 그룹 문이 열린 동안은 아이폰과 같은 새 세 줄, 닫힌 동안(legacy)은 판 9 세 줄 그대로(대표 DV-09 #d_rqHKpxTJvoil).
// 기대값은 글자 리터럴(상수를 기대값으로 쓰지 않는다). 기준선: 같은 화면을 두 모드로 그려 서로 다른 글이 선다.
package com.yehsung.aingcheck.ui.screens.me

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class ProfileFaceRuleWordingDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val groupLines = listOf(
        "사진과 별명은 목록·순위·대화에 나와요. 사진이 없거나 같은 그룹이 아닌 사람에게는 착용 캐릭터가 대신 보여요.",
        "크게 보이는 자리에는 캐릭터가 나와요",
        "지금 탭 카드·나 탭·프로필 위·게임 판, 맥 메뉴바와 맥·PC 오버레이에서 착용 캐릭터가 나를 대신해요.",
    )
    private val legacyLines = listOf(
        "사진과 별명은 메시지·순위에서 다른 사람에게 보여요. 사진이 없으면 착용 캐릭터가 대신 보여요.",
        "내 화면에는 캐릭터가 나와요",
        "지금·나 탭, 맥 메뉴바와 맥·PC 오버레이에서 착용 캐릭터가 나를 대신해요.",
    )

    /** [mode] 서버로 로그인해 프로필 고치기를 그리고, 두 묶음 가운데 화면에 선 줄을 센다(그룹 줄 수, legacy 줄 수). */
    private fun shown(mode: TestServerMode): Pair<Int, Int> {
        var out = 0 to 0
        runTest {
            val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me")
            h.serverMode = mode
            h.signIn()
            advanceUntilIdle()
            val store = h.meStore()
            store.loadHeader()
            advanceUntilIdle()
            assertEquals(mode == TestServerMode.group, store.context.serverGate.stateFlow.value.groupWording, "시험 조립: 그룹 문")
            runComposeUiTest {
                setContent { ScreenScene(false, art, Modifier) { Box(Modifier.size(380.dp, 1800.dp)) { ProfileScreen(store, h.storeScope, onPickPhoto = {}, openCharacters = {}) } } }
                testScheduler.advanceUntilIdle()
                waitForIdle()
                fun count(lines: List<String>) = lines.count { onAllNodesWithText(it, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
                out = count(groupLines) to count(legacyLines)
            }
        }
        return out
    }

    @Test
    fun groupModeShowsTheNewFaceRuleLines() = assertEquals(3 to 0, shown(TestServerMode.group))

    @Test
    fun legacyKeepsThePan9Lines() = assertEquals(0 to 3, shown(TestServerMode.legacy))
}
