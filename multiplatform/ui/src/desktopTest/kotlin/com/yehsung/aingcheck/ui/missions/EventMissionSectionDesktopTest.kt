// 원본: Tests/CheckTests/CheckEventMissionRowRenderTests.swift(맥 0.4.0 — 이벤트 줄 상태 다섯) · Sources/check/CheckEventMissionRows.swift @ b72e9bc0
//
// 판 13 A01 — 미션 화면 맨 위 「크리스마스 이벤트」 카드(데스크톱 오프스크린). 진짜 나 탭 스토어를 데모 픽스처 + 서버 초안 꼴의 event_missions 로 채운다.
//  ① 줄 상태 넷(진행 · 받기 · 받음 · 끝남) — 글자 · [받기] 단추 · 흐림 · 스냅숏(밝음 · 어두움)
//  ② 자리: 일일보다 위(맥과 같은 자리)
//  ③ 순록 초상이 없는 빌드엔 카드째 없다
package com.yehsung.aingcheck.ui.missions

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.ui.shop.MeScene
import com.yehsung.aingcheck.ui.shop.MeScreenFixtures
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.shop.loadedMeStore
import kotlin.test.Test
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class EventMissionSectionDesktopTest {
    private val key = "xmas2026_work20"
    private val withReindeer = MeScreenFixtures.allPortraits + "aing_reindeer"

    private fun item(progress: Long, achieved: Boolean, claimed: Boolean = false, state: String = "open") =
        """{"key":"$key","character_id":"aing_reindeer","title":"크리스마스 근무 미션","subtitle":"12월 14일~25일에 20시간 근무하기",""" +
            """"target_seconds":72000,"progress_seconds":$progress,"starts_at":"2026-12-14T00:00:00+09:00","ends_at":"2026-12-26T00:00:00+09:00",""" +
            """"claim_until":"2027-01-01T00:00:00+09:00","state":"$state","achieved":$achieved,"claimed":$claimed,"sort":10}"""

    private fun achievements(item: String?): String {
        val json = MeScreenFixtures.achievements
        val at = json.indexOf('{')
        require(at >= 0)
        return if (item == null) json else json.substring(0, at + 1) + "\"event_missions\": [$item], " + json.substring(at + 1)
    }

    private val inProgress = item(25_200, achieved = false)
    private val claimable = item(72_000, achieved = true)
    private val claimed = item(72_000, achieved = true, claimed = true)
    private val endedUnmet = item(3_600, achieved = false, state = "ended")

    private fun store(item: String?, drawable: Set<String> = withReindeer): MeStore =
        loadedMeStore(MeScene(achievements = achievements(item)), drawable = drawable)

    /** 상태 넷을 한 장에 — 카드마다 따로 채운 스토어(서버는 키 하나에 줄 하나다). */
    private fun states(dark: Boolean, items: List<String>): @Composable () -> Unit {
        val stores = items.map { store(it) }
        return W4cDesktopSnapshots.frame(dark, W, H) {
            Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                stores.forEach { MeEventMissionsSection(it, reduceMotion = true) }
            }
        }
    }

    private val all get() = listOf(inProgress, claimable, claimed, endedUnmet)

    // 기준선: 받기 줄 하나만 진행 줄로 — [받기] 단추 · 막대 하나가 다르다.
    private val baseline get() = listOf(inProgress, inProgress, claimed, endedUnmet)

    @Test fun eventStatesLight() = W4cDesktopSnapshots.check("missions", "event-states-light", W, H, states(false, all), states(false, baseline))
    @Test fun eventStatesDark() = W4cDesktopSnapshots.check("missions", "event-states-dark", W, H, states(true, all), states(true, baseline))

    @Test
    fun eachStateSaysItsOwnWords() {
        fun check(item: String, assertions: androidx.compose.ui.test.ComposeUiTest.() -> Unit) = runDesktopComposeUiTest(W, H) {
            val s = store(item)
            setContent { W4cDesktopSnapshots.frame(false, W, H) { MeEventMissionsSection(s, reduceMotion = true) }() }
            waitForIdle()
            onNodeWithTag(EventMissionTags.SECTION).assertExists()
            onAllNodes(hasText("이벤트"), useUnmergedTree = true).assertCountEquals(1) // 판 16 묶음 머리 — '크리스마스 이벤트'에서 바뀜
            onAllNodes(hasText("크리스마스 이벤트"), useUnmergedTree = true).assertCountEquals(0)
            assertions()
        }
        check(inProgress) {
            onAllNodes(hasText("7/20시간"), useUnmergedTree = true).assertCountEquals(1)
            onAllNodes(hasContentDescription("받기, 순록 아잉이"), useUnmergedTree = true).assertCountEquals(0)
            onAllNodes(hasContentDescription("크리스마스 근무 미션, 7/20시간, 달성하면 순록 아잉이")).assertCountEquals(1)
        }
        check(claimable) {
            onAllNodes(hasContentDescription("받기, 순록 아잉이"), useUnmergedTree = true).assertCountEquals(1)
            onAllNodes(hasText("받을 보상 1개"), useUnmergedTree = true).assertCountEquals(1)
            onAllNodes(hasText("7/20시간"), useUnmergedTree = true).assertCountEquals(0)
        }
        check(claimed) {
            onAllNodes(hasText("받음"), useUnmergedTree = true).assertCountEquals(1)
            onAllNodes(hasContentDescription("받기, 순록 아잉이"), useUnmergedTree = true).assertCountEquals(0)
        }
        check(endedUnmet) {
            onAllNodes(hasText("끝났어요"), useUnmergedTree = true).assertCountEquals(1)
            onAllNodes(hasContentDescription("받기, 순록 아잉이"), useUnmergedTree = true).assertCountEquals(0)
        }
    }

    @Test
    fun theEventCardSitsAboveTheDailyCard() = runDesktopComposeUiTest(W, 2400) {
        val s = store(claimable)
        setContent { W4cDesktopSnapshots.frame(false, W, 2400) { MeMissionsContent(s, scrolls = false) }() }
        waitForIdle()
        val event = onNodeWithTag(EventMissionTags.SECTION).getBoundsInRoot()
        val daily = onNodeWithTag(MissionTags.DAILY).getBoundsInRoot()
        assertTrue(event.bottom <= daily.top, "이벤트 카드($event)가 일일 카드($daily) 위에 선다")
    }

    @Test
    fun aBuildWithoutTheReindeerPortraitShowsNoCard() = runDesktopComposeUiTest(W, H) {
        val s = store(claimable, drawable = MeScreenFixtures.allPortraits)
        setContent { W4cDesktopSnapshots.frame(false, W, H) { MeMissionsContent(s, scrolls = false) }() }
        waitForIdle()
        onAllNodes(hasTestTag(EventMissionTags.SECTION)).assertCountEquals(0)
        onAllNodes(hasText("이벤트"), useUnmergedTree = true).assertCountEquals(0)
        // 같은 픽스처의 일일 카드는 그대로 선다(이벤트 줄만 거른다).
        onNodeWithTag(MissionTags.DAILY).assertExists()
    }

    private companion object {
        const val W = 390
        const val H = 600
    }
}
