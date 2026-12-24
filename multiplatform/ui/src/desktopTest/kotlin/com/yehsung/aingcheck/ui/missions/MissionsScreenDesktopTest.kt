// 원본: Tests/CheckMobileKitTests/V1013MissionPageTests.swift @ 3bd04bd (미션 화면 세 묶음 · 순서) · Tests/CheckMobileKitTests/MeDailyMissionViewTests.swift @ 3bd04bd (일일 줄 그림)
//
// 「미션」 화면(데스크톱 오프스크린) — 진짜 나 탭 스토어를 데모 픽스처(미션 · 일일 · 이번 주 근무)로 채워 그린다.
//  ① 스냅숏(밝음 · 어두움) · 받기 연출 한 순간
//  ② 순서: 일일 → 이번 주 근무 → 누적(맥 0.3.64 와 같은 순서)
//  ③ 일일 줄은 **서버가 주는 대로**(G §8-18 7): 데모 일곱 줄(큐브 포함)은 일곱 · 길건너를 더하면 여덟 · 서버의 아홉째 daily_reversi 까지 아홉(글자 그대로)
//  ④ 서버에 기능이 없으면 그 절이 통째로 빠진다(INV-MeMissionsView-ea2bbdd7): 일일 없는 응답 → 일일 카드 0
package com.yehsung.aingcheck.ui.missions

import com.yehsung.aingcheck.core.stores.me.missionsPageDidDisappear
import androidx.compose.runtime.CompositionLocalProvider
import com.yehsung.aingcheck.core.stores.me.dailyMissionSection
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.performClick
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.ui.shop.MeScene
import com.yehsung.aingcheck.ui.shop.MeScreenFixtures
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.shop.loadedMeStore
import com.yehsung.aingcheck.ui.shop.replacingOnce
import com.yehsung.aingcheck.core.stores.me.MeRewardClaim
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.rewardBox
import androidx.compose.ui.test.assertIsNotEnabled
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class MissionsScreenDesktopTest {
    private fun store(workedSeconds: Int = 83520, achievements: String = MeScreenFixtures.achievements): MeStore =
        loadedMeStore(
            MeScene(
                weekly = MeScreenFixtures.weekly.replacingOnce("\"worked_seconds\": 83520", "\"worked_seconds\": $workedSeconds"),
                achievements = achievements,
            ),
        )

    /**
     * [flappyUnclaimed] — 음성 기준선: 일일 「플래피」 한 줄만 받음 → 받을 수 있음으로(✓받음 → 다 찬 막대, 맨 위 칸 "8개" → "9개").
     */
    private fun scene(dark: Boolean, flappyUnclaimed: Boolean): @Composable () -> Unit {
        val achievements = if (!flappyUnclaimed) MeScreenFixtures.achievements else MeScreenFixtures.achievements.let { json ->
            val at = json.indexOf("\"key\": \"daily_flappy\"")
            val claimed = json.indexOf("\"claimed\": true", at)
            require(at >= 0 && claimed > at) { "픽스처에 받은 일일 플래피 줄이 없다" }
            json.substring(0, claimed) + "\"claimed\": false" + json.substring(claimed + "\"claimed\": true".length)
        }
        val s = store(achievements = achievements)
        return W4cDesktopSnapshots.frame(dark, W, H) { MeMissionsContent(s, scrolls = false) }
    }

    @Test fun missionsLight() = W4cDesktopSnapshots.check("missions", "missions-light", W, H, scene(false, false), scene(false, true))
    @Test fun missionsDark() = W4cDesktopSnapshots.check("missions", "missions-dark", W, H, scene(true, false), scene(true, true))

    /** 떠올랐다 사라지는 알약 한 순간(다 오름 · 아직 흐려지기 전). */
    @Test
    fun claimBurstFrame() {
        fun burst(progress: Float) = W4cDesktopSnapshots.frame(false, 160, 80) {
            Box(Modifier.padding(16.dp), contentAlignment = Alignment.Center) { MeClaimBurstView(5, serial = 1, frozenProgress = progress) }
        }
        // 기준선: 같은 연출의 끝 무렵(0.95 — 흐려지는 꼬리 안). 알약 하나만 다르다.
        W4cDesktopSnapshots.check("missions", "claim-burst-light", 160, 80, burst(0.6f), burst(0.95f), maxChangedFraction = 0.5)
    }

    /** 알약은 다 오른 뒤에만 흐려진다(아이폰 V1031MissionBurstTests 와 같은 값). */
    @Test
    fun thePillFadesOnlyAfterItHasRisen() {
        assertEquals(-16f, MeClaimBurstCurve.pill(0.6f).y, 1e-4f)
        assertEquals(1f, MeClaimBurstCurve.pill(0.62f).opacity, 1e-4f)
        assertEquals(0f, MeClaimBurstCurve.pill(1f).opacity, 1e-4f)
    }

    private fun rewardStore(claim: MeRewardClaim? = null): MeStore = loadedMeStore(MeScene(rewardClaim = claim))

    /** 〔판 20 · 대표 12-23〕 '+N' 은 받은 순간 한 번이다 — 다 보인 뒤에도, 보이는 도중 떠났다가 돌아와도 다시 움직이지 않는다. */
    @Test
    fun claimBurstPlaysOnceAndNeverAgain() {
        for (leavesAt in listOf(300L, 1_200L)) runDesktopComposeUiTest(W, H) {
            val s = rewardStore(MeRewardClaim.Ruby)
            assertTrue(s.missionClaimBursts.isNotEmpty(), "장면: 방금 받은 것이 있다")
            mainClock.autoAdvance = false
            var shown by mutableStateOf(true)
            setContent { if (shown) W4cDesktopSnapshots.frame(false, W, H) { MeMissionsContent(s, scrolls = false) }() }
            s.missionsPageDidDisappear() // 장면이 대신 서 있던 화면을 진짜 화면에 넘긴다
            onNodeWithTag(MissionTags.BURST, useUnmergedTree = true).assertExists()
            mainClock.advanceTimeBy(leavesAt)
            shown = false
            mainClock.advanceTimeBy(100)
            shown = true
            mainClock.advanceTimeBy(100)
            onNodeWithTag(MissionTags.DAILY).assertExists()
            onNodeWithTag(MissionTags.BURST, useUnmergedTree = true).assertDoesNotExist()
            assertTrue(s.missionClaimBursts.isEmpty(), "끝난 연출이 스토어에 남았다(${leavesAt}ms)")
        }
    }

    /** 다 받아도 '+N' 이 다 떠오를 때까지 칸이 남고, 그 뒤 칸째 걷힌다. 동작 줄이기면 칸이 바로 없다. */
    @Test
    fun theBoxStaysUntilTheLastRewardIsSeen() {
        for (reduce in listOf(false, true)) runDesktopComposeUiTest(W, H) {
            val s = rewardStore(MeRewardClaim.Ruby)
            assertEquals(null, s.rewardBox, "장면: 받을 것이 더 없다")
            mainClock.autoAdvance = false
            setContent { W4cDesktopSnapshots.frame(false, W, H) { MeRewardBoxSection(s, reduceMotion = reduce) }() }
            mainClock.advanceTimeBy(600)
            onAllNodesWithTag(MissionTags.REWARDS).assertCountEquals(if (reduce) 0 else 1)
            onAllNodesWithTag(MissionTags.BURST, useUnmergedTree = true).assertCountEquals(if (reduce) 0 else 1)
            mainClock.advanceTimeBy(900)
            onAllNodesWithTag(MissionTags.REWARDS).assertCountEquals(0)
        }
    }

    /** 맨 위 칸: 이벤트 · 일일보다 위에 서고, 받는 단추는 그 칸에만 있다. 루비만 있으면 줄 하나라 [모두 받기]가 없다. */
    @Test
    fun theRewardBoxIsOnTopAndHoldsTheOnlyClaimButtons() = runDesktopComposeUiTest(W, 3200) {
        val s = store()
        setContent { W4cDesktopSnapshots.frame(false, W, 3200) { MeMissionsContent(s, scrolls = false) }() }
        waitForIdle()
        val box = onNodeWithTag(MissionTags.REWARDS).getBoundsInRoot()
        assertTrue(box.bottom <= onNodeWithTag(MissionTags.DAILY).getBoundsInRoot().top)
        onAllNodes(hasText(MeText.claimButton), useUnmergedTree = true).assertCountEquals(1)
        onNodeWithTag(MissionTags.REWARDS_RUBY).assertContentDescriptionEquals("받기, 루비 155개")
        onAllNodesWithTag(MissionTags.REWARDS_ALL).assertCountEquals(0)
        onNodeWithText("타이밍 바 한 판 하기 외 7개", useUnmergedTree = true).assertExists()
    }

    /** 줄의 [받기] · [모두 받기]가 저마다 제 것을 받는다 — 도는 동안에는 그 칸의 단추가 모두 잠긴다. */
    @Test
    fun theButtonsClaimAndLockEachOther() {
        fun tap(tag: String): MeRewardClaim? {
            var claim: MeRewardClaim? = null
            runDesktopComposeUiTest(W, H) {
                val s = loadedMeStore(MeScene(achievements = withDevCharacter))
                setContent { W4cDesktopSnapshots.frame(false, W, H) { MeRewardBoxSection(s) }() }
                waitForIdle()
                onNodeWithTag(tag).performClick()
                claim = s.rewardClaimRunning
                waitForIdle()
                for (other in listOf(MissionTags.REWARDS_ALL, MissionTags.REWARDS_RUBY, MissionTags.reward("achievement-work100"))) onNodeWithTag(other).assertIsNotEnabled()
            }
            return claim
        }
        assertEquals(MeRewardClaim.All, tap(MissionTags.REWARDS_ALL))
        assertEquals(MeRewardClaim.Ruby, tap(MissionTags.REWARDS_RUBY))
        assertEquals(MeRewardClaim.Character("achievement-work100"), tap(MissionTags.reward("achievement-work100")))
    }

    /** 데모 미션 + 받을 캐릭터 하나(개발에 찌든 아잉이). */
    private val withDevCharacter: String
        get() = MeScreenFixtures.achievements.let { json ->
            val at = json.indexOf('{') + 1
            json.substring(0, at) + """"character_missions": [{"key":"work100","character_id":"aing_dev","title":"누적 근무 100시간","detail":"",""" +
                """"target":100,"progress":100,"achieved":true,"claimed":false,"sort":900}], """ + json.substring(at)
        }

    private fun box(dark: Boolean, achievements: String = withDevCharacter): @Composable () -> Unit {
        val s = store(achievements = achievements)
        return W4cDesktopSnapshots.frame(dark, W, 260) { Box(Modifier.padding(16.dp)) { MeRewardBoxSection(s) } }
    }

    @Test fun rewardBoxLight() = W4cDesktopSnapshots.check("missions", "reward-box-light", W, 260, box(false), box(false, MeScreenFixtures.achievements), maxChangedFraction = 0.6)
    @Test fun rewardBoxDark() = W4cDesktopSnapshots.check("missions", "reward-box-dark", W, 260, box(true), box(true, MeScreenFixtures.achievements), maxChangedFraction = 0.6)

    /** 원본: Sources/check/CheckAchievementRows.swift:454(MissionRubyBalance) — 받는 순간 숫자가 넘어간다. 넘어가는 동안 옛 숫자 · 새 숫자가 함께 있고, 끝나면 새 숫자만. */
    @Test
    fun rubyBalanceTicksWhenItGoesUp() = runDesktopComposeUiTest(W, H) {
        var balance by mutableStateOf<Long?>(100)
        setContent { W4cDesktopSnapshots.frame(false, W, H) { MissionRubyBalance(balance, reduceMotion = false) }() }
        waitForIdle()
        onNodeWithText("100", useUnmergedTree = true).assertExists()
        mainClock.autoAdvance = false
        balance = 120
        mainClock.advanceTimeBy(250)
        onNodeWithText("100", useUnmergedTree = true).assertExists()
        onNodeWithText("120", useUnmergedTree = true).assertExists()
        mainClock.advanceTimeBy(600)
        onNodeWithText("100", useUnmergedTree = true).assertDoesNotExist()
        onNodeWithText("120", useUnmergedTree = true).assertExists()
    }

    /** 제목 줄 칩 한 장(밝음). 기준선 = 숫자 한 칸. */
    @Test
    fun rubyBalanceChipSnapshot() {
        fun chip(balance: Long?) = W4cDesktopSnapshots.frame(false, 120, 44) { MissionRubyBalance(balance, reduceMotion = true) }
        // 기준선은 숫자 셋이 다 빠진 '–'(모르는 값). 한 자리만 바꾼 판은 CI 글꼴의 굵은 대조(문턱 64)가 못 가른다(max 59).
        W4cDesktopSnapshots.check("missions", "mission-ruby-balance-light", 120, 44, chip(120), chip(null), maxChangedFraction = 0.5)
    }

    /** 동작 줄이기: 넘기지 않고 바로 바꾼다. 모르면 0 으로 지어내지 않는다. */
    @Test
    fun rubyBalanceJumpsWhenReducedAndSaysUnknown() = runDesktopComposeUiTest(W, H) {
        var balance by mutableStateOf<Long?>(null)
        setContent { W4cDesktopSnapshots.frame(false, W, H) { MissionRubyBalance(balance, reduceMotion = true) }() }
        waitForIdle()
        onNodeWithText("–", useUnmergedTree = true).assertExists()
        mainClock.autoAdvance = false
        balance = 120
        mainClock.advanceTimeByFrame()
        mainClock.advanceTimeByFrame()
        onNodeWithText("–", useUnmergedTree = true).assertDoesNotExist()
        onNodeWithText("120", useUnmergedTree = true).assertExists()
    }

    /** 칩은 인자로 켠다 — 기본값은 Windows 미션 판(W4f 스냅숏)을 건드리지 않는다. */
    @Test
    fun rubyBalanceChipIsOptIn() = runDesktopComposeUiTest(W, H) {
        val s = store()
        var shows by mutableStateOf(false)
        setContent { W4cDesktopSnapshots.frame(false, W, H) { MeMissionsScreen(s, onBack = null, showsRubyBalance = shows) }() }
        waitForIdle()
        onAllNodesWithTag(MissionTags.RUBY_BALANCE).assertCountEquals(0)
        shows = true
        waitForIdle()
        onNodeWithTag(MissionTags.RUBY_BALANCE).assertContentDescriptionEquals("루비 ${s.rubyBalance}개")
    }

    /** 〔판 16 · 12-18 기능 조사 17번〕 아직 안 한 일일 줄을 누르면 그 게임으로 — 받을 수 있는 줄 · 받은 줄 · 손잡이가 없는 조립은 누를 수 없다. */
    @Test
    fun unfinishedDailyRowsOpenTheirGameAndTheRestStayPut() = runDesktopComposeUiTest(W, 3200) {
        val s = store()
        val opened = mutableListOf<com.yehsung.aingcheck.core.stores.me.MissionDestination>()
        var withOpener by mutableStateOf(true)
        val opener = MissionOpener(isOpen = { true }, open = { opened += it })
        setContent {
            androidx.compose.runtime.CompositionLocalProvider(LocalMissionOpener provides (if (withOpener) opener else null)) {
                W4cDesktopSnapshots.frame(false, W, 3200) { MeMissionsContent(s, scrolls = false) }()
            }
        }
        waitForIdle()
        val rows = (s.dailyMissionSection as com.yehsung.aingcheck.core.stores.me.MeDailyMissionSection.Loaded).rows
        val inProgress = com.yehsung.aingcheck.core.rules.achievements.AchievementStatus.RowState.inProgress
        val expected = rows.filter { it.row.state == inProgress }.mapNotNull { m ->
            com.yehsung.aingcheck.core.stores.me.MissionDestinations.daily(m.game) { k -> com.yehsung.aingcheck.core.stores.me.MissionDestinations.hasDoor(k, s.context.meLinks) }?.let { m.key to it }
        }
        assertTrue(expected.isNotEmpty(), "픽스처에 아직 안 한 게임 줄이 하나는 있어야 잰다")
        for ((key, destination) in expected) {
            opened.clear()
            onNodeWithTag(MissionTags.row(key)).performClick()
            assertEquals(listOf(destination), opened, key)
        }
        val clickable = SemanticsMatcher.keyIsDefined(androidx.compose.ui.semantics.SemanticsActions.OnClick)
        for (m in rows.filter { it.row.state != inProgress }) onNodeWithTag(MissionTags.row(m.key)).assert(clickable.not())
        withOpener = false
        waitForIdle()
        for ((key, _) in expected) onNodeWithTag(MissionTags.row(key)).assert(clickable.not())
    }

    @Test
    fun sectionsAreInMacOrder() = runDesktopComposeUiTest(W, H) {
        val s = store()
        setContent { W4cDesktopSnapshots.frame(false, W, H) { MeMissionsContent(s, scrolls = false) }() }
        val daily = onNodeWithTag(MissionTags.DAILY).getBoundsInRoot()
        val weekly = onNodeWithTag(MissionTags.WEEKLY).getBoundsInRoot()
        val achievements = onNodeWithTag(MissionTags.ACHIEVEMENTS).getBoundsInRoot()
        assertTrue(daily.bottom <= weekly.top && weekly.bottom <= achievements.top, "순서가 일일 → 이번 주 → 누적이 아니다: $daily · $weekly · $achievements")
    }

    @Test
    fun dailyRowsFollowTheServer() {
        // 기준선(판 8 — 맥 main e4995a3a 데모 픽스처): 서버가 주는 열두 줄이면 열두 줄(타이밍 바 · 플래피 · 테트리스 · 길건너 · 오목 · 체스 ·
        // 1:1 테트리스 · 아잉 큐브 · 아잉 뒤집기 · 아잉 마작 · 1:1 길건너 · 1:1 알까기). 화면이 거르지 않는다(G §8-18 7 — '모두에게 보이기').
        assertEquals(12, dailyRows(MeScreenFixtures.achievements))
        // 한 줄을 빼면 열한 줄 — 줄 수는 서버가 정한다.
        val eleven = MeScreenFixtures.achievements.replace(Regex(""",\s*\{[^{}]*"key":\s*"daily_alkkagi"[^{}]*\}"""), "")
        assertEquals(11, dailyRows(eleven))
        val nine = MeScreenFixtures.achievements
        runDesktopComposeUiTest(W, H) {
            val s = store(achievements = nine)
            setContent { W4cDesktopSnapshots.frame(false, W, H) { MeMissionsContent(s, scrolls = false) }() }
            val inReversiRow = hasAnyAncestor(hasTestTag(MissionTags.row("daily_reversi")))
            onNode(hasText(REVERSI_TITLE) and inReversiRow, useUnmergedTree = true).assertExists()
            onNode(hasText(REVERSI_DETAIL) and inReversiRow, useUnmergedTree = true).assertExists()
        }
    }

    @Test
    fun missingDailyServerHidesTheDailyCard() {
        val withoutDaily = MeScreenFixtures.achievements.replacingOnce("\"daily\":", "\"daily_gone\":")
        var cards = -1
        var others = -1
        runDesktopComposeUiTest(W, H) {
            val s = store(achievements = withoutDaily)
            setContent { W4cDesktopSnapshots.frame(false, W, H) { MeMissionsContent(s, scrolls = false) }() }
            cards = onAllNodesWithTag(MissionTags.DAILY).fetchSemanticsNodes().size
            others = onAllNodesWithTag(MissionTags.WEEKLY).fetchSemanticsNodes().size + onAllNodesWithTag(MissionTags.ACHIEVEMENTS).fetchSemanticsNodes().size
        }
        assertEquals(0, cards, "일일 미션이 없는 서버인데 일일 카드가 섰다")
        assertEquals(2, others, "기준선: 이번 주 · 누적 카드는 그대로 선다")
    }

    /** 화면에 선 일일 줄 수(꼬리표가 "missions.row.daily_" 로 시작하는 마디 — 스토어 값으로 세지 않는다). */
    private fun dailyRows(achievements: String): Int {
        var n = -1
        runDesktopComposeUiTest(W, H) {
            val s = store(achievements = achievements)
            setContent { W4cDesktopSnapshots.frame(false, W, H) { MeMissionsContent(s, scrolls = false) }() }
            val prefix = MissionTags.row("daily_")
            n = onAllNodes(SemanticsMatcher("꼬리표가 $prefix 로 시작") { it.config.getOrNull(SemanticsProperties.TestTag)?.startsWith(prefix) == true }, useUnmergedTree = true)
                .fetchSemanticsNodes().size
        }
        return n
    }

    private companion object {
        const val W = 390
        const val H = 1640
        /** 서버 글자 그대로 — /Users/yesung/check/supabase/migrations/20261108200000_reversi.sql:2041 의 daily_reversi 정의(title · detail). */
        const val REVERSI_TITLE = "아잉 뒤집기 한 판 하기"
        const val REVERSI_DETAIL = "맥에서 할 수 있어요"
    }
}
