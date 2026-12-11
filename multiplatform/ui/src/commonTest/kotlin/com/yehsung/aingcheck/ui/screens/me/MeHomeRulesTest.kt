// 원본: Tests/CheckMobileKitTests/MeDesignContractTests.swift @ 3bd04bd (나 탭 루트 배치 계약 · MeAnchor 이름) · Sources/CheckMobileShared/AILimitColumnStyle.swift(값 계약)
package com.yehsung.aingcheck.ui.screens.me

import com.yehsung.aingcheck.core.rules.ailimit.AILimitDeviceNameParts
import com.yehsung.aingcheck.core.rules.insights.WorkRhythmHeatmap
import com.yehsung.aingcheck.core.stores.me.AILimitFetchedRow
import com.yehsung.aingcheck.core.stores.me.MeDestination
import com.yehsung.aingcheck.core.stores.me.MeLoadState
import com.yehsung.aingcheck.core.stores.me.MeStageMood
import com.yehsung.aingcheck.core.stores.now.NowMyCard
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import com.yehsung.aingcheck.ui.components.CharacterMood
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class MeHomeRulesTest {
    /** 〔판 10 · WP-03〕 '내 그룹' 줄: 문이 닫히면(legacy) null — 지금처럼 팀 이름 줄. 열리면 고른 그룹 이름 + 나머지 수. */
    @Test
    fun myGroupsRowOnlyWhenGroupUiIsOpen() {
        fun g(id: String, name: String?) = com.yehsung.aingcheck.core.wire.models.GroupSummary(teamId = id, name = name)
        val groups = listOf(g("a", "가"), g("b", "나"), g("c", "다"))
        assertNull(MeHomeRules.myGroupsRow(isOpen = false, groups, "b"), "legacy = 팀 이름 줄 그대로")
        assertEquals(MeMyGroupsRow("내 그룹 3개", "나", showsGroupIcon = true), MeHomeRules.myGroupsRow(isOpen = true, groups, "b"))
        assertEquals(MeMyGroupsRow("내 그룹 1개", "가", showsGroupIcon = true), MeHomeRules.myGroupsRow(isOpen = true, groups.take(1), "a"))
        assertEquals(MeMyGroupsRow("내 그룹 3개", "가", showsGroupIcon = true), MeHomeRules.myGroupsRow(isOpen = true, groups, null), "고른 것을 모르면 첫 그룹")
        assertEquals(MeMyGroupsRow("내 그룹", "아직 든 그룹이 없어요"), MeHomeRules.myGroupsRow(isOpen = true, emptyList(), null), "그룹이 없으면 표지 없음")
        assertEquals(MeMyGroupsRow("내 그룹 1개", "이름 없는 그룹", showsGroupIcon = true), MeHomeRules.myGroupsRow(isOpen = true, listOf(g("x", null)), "x"))
        // 〔판 13 · 그룹 사진 #19〕 고른 그룹의 사진 경로를 싣는다(다른 그룹 것이 아니다).
        val photo = "0f8fad5b-d9cb-469f-a165-70867728950e.jpg"
        val withPhoto = listOf(g("a", "가"), g("b", "나").copy(photoPath = photo))
        assertEquals(photo, MeHomeRules.myGroupsRow(isOpen = true, withPhoto, "b")?.photoPath)
        assertNull(MeHomeRules.myGroupsRow(isOpen = true, withPhoto, "a")?.photoPath)
    }

    @Test
    fun presenceUsesNowCardThenSnapshotElseUnknown() {
        val card = NowMyCard(isWorking = true, isStale = false, sessionStartedAt = null, todaySeconds = 0, weekSeconds = 0, goalHours = 40)
        assertEquals(MeStageMood.working, MeHomeRules.presence(card, MeStageMood.off), "지금 탭 카드가 이긴다")
        assertEquals(MeStageMood.lost, MeHomeRules.presence(card.copy(isStale = true)))
        assertEquals(MeStageMood.off, MeHomeRules.presence(card.copy(isWorking = false)))
        assertEquals(MeStageMood.off, MeHomeRules.presence(null, MeStageMood.off), "카드가 없으면 스냅숏")
        assertNull(MeHomeRules.presence(null, null), "모르면 null — 지어내지 않는다")
        assertEquals(listOf(CharacterMood.Working, CharacterMood.Lost, CharacterMood.Off, CharacterMood.Plain, null),
            listOf(MeStageMood.working, MeStageMood.lost, MeStageMood.off, MeStageMood.plain, null).map(MeHomeRules::characterMood))
    }

    @Test
    fun identityNameNeverPromotesEmailBeforeProfileLoaded() {
        assertEquals("새벽", MeHomeRules.identityName("새벽", headerLoaded = false, email = "a@b.co"))
        assertEquals("나", MeHomeRules.identityName(null, headerLoaded = false, email = "a@b.co"), "못 받은 채 이메일을 제목으로 세우지 않는다(E-me)")
        assertEquals("a@b.co", MeHomeRules.identityName(null, headerLoaded = true, email = "a@b.co"))
        assertEquals("나", MeHomeRules.identityName(null, headerLoaded = true, email = null))
    }

    @Test
    fun wearLineAndHeaderRetry() {
        assertEquals("여우 착용 중" to MeWearKind.Value, MeHomeRules.wearLine(true, false, "fox"))
        assertEquals("착용 정보를 불러오지 못했어요" to MeWearKind.Failed, MeHomeRules.wearLine(false, true, "aing"))
        assertEquals("불러오는 중…" to MeWearKind.Loading, MeHomeRules.wearLine(false, false, "aing"))
        val failedNever = MeLoadState().apply { hasFailed = true }
        assertTrue(MeHomeRules.showsHeaderRetry(failedNever))
        val failedAfterLoad = MeLoadState().apply { hasFailed = true; hasLoaded = true }
        assertTrue(!MeHomeRules.showsHeaderRetry(failedAfterLoad), "받은 값이 있으면 다시 시도 줄을 세우지 않는다")
    }

    @Test
    fun recordsPhaseAndRhythmCaption() {
        assertEquals(MeRecordsPhase.Loading, MeHomeRules.recordsPhase(MeLoadState()))
        assertEquals(MeRecordsPhase.Failed, MeHomeRules.recordsPhase(MeLoadState().apply { hasFailed = true }))
        assertEquals(MeRecordsPhase.Ready, MeHomeRules.recordsPhase(MeLoadState().apply { hasLoaded = true; hasFailed = true }), "받은 값이 있으면 준비됨")
        assertEquals("불러오는 중…", MeHomeRules.rhythmCaption(MeRecordsPhase.Loading, WorkRhythmHeatmap.empty))
        assertEquals("기록을 불러오지 못했어요", MeHomeRules.rhythmCaption(MeRecordsPhase.Failed, WorkRhythmHeatmap.empty))
        assertEquals("지난주 근무 기록이 없어요", MeHomeRules.rhythmCaption(MeRecordsPhase.Ready, WorkRhythmHeatmap.empty))
        // 격자 치수(Swift MeRhythmMetrics): 361 폭 = (361 − 18 − 2×23)/24 = 12.375 · 상한 13 · 하한 3.
        assertEquals(12.375f, MeRhythmMetrics.cellSize(361f))
        assertEquals(13f, MeRhythmMetrics.cellSize(2000f))
        assertEquals(3f, MeRhythmMetrics.cellSize(10f))
        assertEquals(15f + 12.375f * 7 + 2f * 6, MeRhythmMetrics.height(361f))
    }

    @Test
    fun menuAndMissionsRow() {
        val rows = MeHomeRules.menuRows(hasUnseenFeedbackReply = true)
        // 〔B13〕 설정 줄 없음 — 설정은 머리 톱니 하나로(MeSettingsEntryDesktopTest).
        assertEquals(listOf(MeDestination.Profile, MeDestination.Feedback), rows.map { it.destination })
        assertEquals(listOf("프로필", "제보"), rows.map { it.title })
        assertEquals(listOf(false, true), rows.map { it.showsReply }, "답장 배지는 제보 행에만")
        assertEquals("받을 보상 2개" to true, MeHomeRules.missionsTrailing(2))
        assertEquals("일일 · 이번 주 · 누적 미션" to false, MeHomeRules.missionsTrailing(0))
    }

    /** 스크린샷 명령이 쓰는 앵커 이름(Swift MeAnchor rawValue)이 같다 — 바꾸면 저장소 밖 스크립트가 깨진다(MeDesignContractTests). */
    @Test
    fun anchorNamesMatchSwift() {
        val swift = RepoFiles.readText("Sources/CheckMobileKit/Me/MeTab.swift")
        val enumBody = swift.substringAfter("enum MeAnchor: String {").substringBefore("\n}")
        val names = Regex("""case ([a-zA-Z, ]+)""").findAll(enumBody).flatMap { m -> m.groupValues[1].split(',').map { it.trim() } }.filter { it.isNotEmpty() }.toSet()
        assertEquals(names, MeAnchor.entries.map { it.raw }.toSet())
    }

    /** 열 색·단계·채움 산식이 Swift 공유 모듈 값과 같다(원문을 제자리에서 읽는다 — 손으로 옮긴 값의 오타를 잡는다). */
    @Test
    fun aiLimitStyleConstantsMatchSwift() {
        val style = RepoFiles.readText("Sources/CheckMobileShared/AILimitColumnStyle.swift")
        assertTrue(style.contains("warnPercent = ${AILimitUsageStage.warnPercent}") && style.contains("dangerPercent = ${AILimitUsageStage.dangerPercent}"))
        assertTrue(style.contains("max(2, barWidth * 0.08)"), "최소 채움 산식이 바뀌었다")
        val surface = RepoFiles.readText("Sources/CheckMobileShared/AILimitSurfaceRules.swift")
        assertTrue(surface.contains("floorOpacity: Double = ${AILimitFloorFill.floorOpacity}"))
        // 채움 폭(같은 입력 → Swift 산식의 손 계산 값).
        assertEquals(0.0, AILimitBarFill.width(40.0, null), "모르면 채움 없음")
        assertEquals(0.0, AILimitBarFill.width(40.0, 0.0), "0% 는 0")
        assertEquals(3.2, AILimitBarFill.width(40.0, 1.0), "1% 도 8% 만큼 보인다")
        assertEquals(20.0, AILimitBarFill.width(40.0, 50.0))
        assertEquals(40.0, AILimitBarFill.width(40.0, 140.0), "100 을 넘지 않는다")
        assertEquals(AILimitUsageStage.calm, AILimitUsageStage.stage(null), "모르는 값에 경고를 붙이지 않는다")
        assertEquals(AILimitUsageStage.warn, AILimitUsageStage.stage(70))
        assertEquals(AILimitUsageStage.danger, AILimitUsageStage.stage(90))
    }

    /** 맥 두 대·이름 겹침 묶음은 스토어 두 함수를 지난다 — 꼬리는 이름과 따로 실린다(INV-MeAILimitsCard-54a8727b). */
    @Test
    fun twinDeviceGroupsCarryTailSeparately() {
        val now = SwiftDate(1_789_621_500.0)
        fun row(device: String, label: String?, provider: String, ago: Double) = AILimitFetchedRow(
            device, label, provider, 27.0, SwiftDate(now.timeIntervalSince1970 + 9_000), 60.0, SwiftDate(now.timeIntervalSince1970 + 450_000), "max",
            SwiftDate(now.timeIntervalSince1970 - ago),
        )
        val groups = MeAILimitsScenes.fold(listOf(row("twin-aaaa-a1b2", "Mac mini", "claude", 120.0), row("twin-bbbb-c3d4", "Mac mini", "claude", 600.0)), now)
        assertEquals(2, groups.size)
        assertTrue(groups.all { it.nameParts.base == "Mac mini" && it.nameParts.tail != null }, "같은 이름 둘이면 둘 다 꼬리: ${groups.map { it.nameParts }}")
        assertTrue(groups[0].nameParts.tail != groups[1].nameParts.tail)
        assertEquals("Mac mini (${groups[0].nameParts.tail})", groups[0].name)
        assertEquals("(A1B2)", AILimitDeviceNameParts.tailText("A1B2"))
    }

    // ------------------------------------------------------------ 〔새 디자인 2단계 · SCREENS §5〕 루트 미션 카드 · 이번 주 근무 카드

    private fun daily(vararg states: Pair<Boolean, Boolean>): List<com.yehsung.aingcheck.core.rules.achievements.DailyMissionStatus.Mission> =
        states.mapIndexed { i, (achieved, claimed) ->
            com.yehsung.aingcheck.core.rules.achievements.DailyMissionStatus.Mission(
                game = "chess",
                row = com.yehsung.aingcheck.core.rules.achievements.AchievementStatus.Mission.of(key = "d$i", title = "미션 $i", reward = 5, achieved = achieved, claimed = claimed),
            )
        }

    /** 오늘 칸: 받을 수 있음 · 받음 = 완료, 진행 중은 아님. 줄이 없으면 칸을 세우지 않는다(숫자를 지어내지 않는다). */
    @Test
    fun missionDailyCountsAchievedRowsAndHidesWithoutRows() {
        assertNull(MeHomeRules.missionDaily(null), "절을 감춘 서버 · 아직 모름")
        assertNull(MeHomeRules.missionDaily(emptyList()))
        val rows = daily(true to true, true to false, false to false, false to false, true to true, false to false)
        assertEquals(MeMissionDaily(done = 3, total = 6), MeHomeRules.missionDaily(rows))
        assertEquals("/6 완료", MeHomeRules.missionDailyTail(6))
    }

    private fun weekly(workedHours: Double, vararg tiers: Long) = com.yehsung.aingcheck.core.rules.weekly.WeeklyWorkStatus(
        workedSeconds = (workedHours * 3_600).toLong(),
        tiers = tiers.map { com.yehsung.aingcheck.core.rules.weekly.WeeklyWorkStatus.Tier(hours = it, ruby = 50, claimed = false) },
    )

    /** 주간 칸: 다음 단계까지 남은 시간(미션 화면 게이지와 같은 단계) · 다 채우면 '이번 주 근무 완료' · 값이 없거나 카드를 안 세우면 null. */
    @Test
    fun missionWeeklyShowsTimeLeftToTheNextTier() {
        val s = weekly(15.8, 10, 20, 30) // 15시간 48분
        assertEquals("주간 20시간 보상까지", MeHomeRules.missionWeekly(s, shows = true)?.title, "10시간은 지났다 — 다음 단계")
        assertEquals("4시간 12분", MeHomeRules.missionWeekly(s, shows = true)?.value)
        assertEquals(0.79, MeHomeRules.missionWeekly(s, shows = true)!!.fraction, 1e-9)
        val done = MeHomeRules.missionWeekly(weekly(31.0, 10, 20, 30), shows = true)
        assertEquals(MeMissionWeekly("이번 주 근무 완료", "31시간", 1.0), done)
        assertNull(MeHomeRules.missionWeekly(s, shows = false), "카드를 안 세우는 서버")
        assertNull(MeHomeRules.missionWeekly(null, shows = true), "불러오는 중 · 실패")
        assertNull(MeHomeRules.missionWeekly(weekly(3.0), shows = true), "단계가 없는 응답")
    }

    @Test
    fun weekWorkValueAndSpokenSentence() {
        assertEquals("15시간 48분", MeHomeRules.weekWorkValue(weekly(15.8, 10, 20), shows = true))
        assertEquals("–", MeHomeRules.weekWorkValue(null, shows = true), "모르면 0 이 아니라 '–'")
        assertEquals("–", MeHomeRules.weekWorkValue(weekly(15.8, 10), shows = false))
        assertEquals("연속 5일", MeHomeRules.streakPill(5))
        assertEquals(
            "미션, 오늘 3/6 완료, 주간 20시간 보상까지 4시간 12분, 받을 보상 2개",
            MeHomeRules.missionsCardSpoken(MeMissionDaily(3, 6), MeMissionWeekly("주간 20시간 보상까지", "4시간 12분", 0.79), "받을 보상 2개"),
        )
        assertEquals("미션", MeHomeRules.missionsCardSpoken(null, null, null))
    }

    /** AI 리밋 막대: 두 창 모두 강조색 · 위험 단계(글자가 빨개지는 그 경계)만 위험색. 머리 글은 두 창 모두 label2. */
    @Test
    fun aiLimitBarsAreAccentUntilDanger() {
        val c = com.yehsung.aingcheck.ui.theme.AingColors.Dark
        for (w in com.yehsung.aingcheck.core.rules.ailimit.AILimitWindow.entries) {
            assertEquals(c.accent, MeAILimitColumnColor.bar(w, 40.0, c))
            assertEquals(c.accent, MeAILimitColumnColor.bar(w, 75.0, c), "주의 단계는 막대가 아니라 글자가 말한다")
            assertEquals(c.accent, MeAILimitColumnColor.bar(w, null, c), "모르는 값")
            assertEquals(c.danger, MeAILimitColumnColor.bar(w, 89.5, c), "글자가 90% 라고 적으면 막대도 위험")
            assertEquals(c.danger, MeAILimitColumnColor.bar(w, 97.0, c))
            assertEquals(c.label2, MeAILimitColumnColor.header(w, c))
        }
    }
}
