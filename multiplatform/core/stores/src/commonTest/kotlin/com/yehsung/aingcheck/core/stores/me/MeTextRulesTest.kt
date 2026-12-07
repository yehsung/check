// 원본: Tests/CheckMobileKitTests/MeTextTests.swift · MeWeeklyWorkTests.swift(규칙 몫) · MeDailyMissionViewTests.swift · MeRainbowViewTests.swift(타일 상태) · V1013MissionPageTests.swift(미션 줄 글자) @ 1b8260d
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.foundation.identity.ClientIdentity
import com.yehsung.aingcheck.core.foundation.identity.ClientPlatform
import com.yehsung.aingcheck.core.rules.achievements.AchievementStatus
import com.yehsung.aingcheck.core.rules.achievements.DailyMissionStatus
import com.yehsung.aingcheck.core.rules.ailimit.AILimitPlanLabelContract
import com.yehsung.aingcheck.core.rules.character.gift.CakeGiftText
import com.yehsung.aingcheck.core.rules.weekly.WeeklyWorkStatus
import com.yehsung.aingcheck.core.session.app.AppInfo
import com.yehsung.aingcheck.core.wire.SwiftDate
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class MeTextRulesTest {
    private fun mission(key: String, achieved: Boolean, claimed: Boolean, reward: Long = 5, progress: Long = 0) = AchievementStatus.Mission.of(
        key = key, series = key, tier = 1, title = "$key 한 판", detail = "보조", reward = reward, target = 1, progress = progress,
        achieved = achieved, claimed = claimed, achievedAtMs = null, claimedAtMs = null, sort = 1,
    )

    @Test
    fun missionsRowDetailNamesTheThreeGroupsInOrder() {
        val heads = listOf(MeText.dailyMissionsTitle, MeText.weeklyTitle, MeText.missionsTitle).map { it.split(' ').first() }
        assertEquals(listOf("일일", "이번", "누적"), heads)
        var from = 0
        for (head in heads) {
            val at = MeText.missionsRowDetail.indexOf(head, from)
            assertTrue(at >= from, "'$head' 가 순서대로 있어야 한다: ${MeText.missionsRowDetail}")
            from = at + head.length
        }
        assertTrue("도전 미션" !in MeText.missionsRowDetail, "1.0.13 에 「누적 미션」으로 개명됐다")
    }

    @Test
    fun dailyRowContentHasThreeShapesAndShowsFailureOnlyWhereTheButtonIs() {
        val progress = MeDailyMissionRowContent.make(DailyMissionStatus.Mission("tetris", mission("daily_tetris", achieved = false, claimed = false)))
        assertEquals("+5", progress.rewardChip)
        assertNull(progress.claimAmount)
        assertEquals("0/1", progress.progress)
        val claimable = MeDailyMissionRowContent.make(DailyMissionStatus.Mission("gomoku", mission("daily_gomoku", true, false, progress = 1)), failed = true)
        assertNull(claimable.rewardChip, "칩 '+5' 옆 버튼 '+5' 는 헷갈린다 — 칩을 감춘다")
        assertEquals(5L, claimable.claimAmount)
        assertEquals(MeText.claimFailed, claimable.caption)
        assertTrue(claimable.showsFailure)
        assertEquals("circle.grid.3x3.fill", claimable.icon)
        val claimed = MeDailyMissionRowContent.make(DailyMissionStatus.Mission("flappy", mission("daily_flappy", true, true, progress = 1)), failed = true)
        assertEquals(MeText.claimedMark, claimed.claimedMark)
        assertEquals("보조", claimed.caption, "버튼이 없는 줄은 실패를 말하지 않는다")
        assertEquals(MeText.missionFallbackIcon, MeText.dailyMissionIcon("새게임"))
        assertEquals("cube.fill", MeText.dailyMissionIcon("rummy"))
        // 언덕 드라이브 일일 줄(서버 daily_hill)은 코어 MiniGameKind.hill.icon — 맥 · iOS 와 한 벌인 기호(폰은 ui SfSymbols 가 자동차로 잇는다).
        assertEquals("car.side.fill", MeText.dailyMissionIcon("hill"))
        assertEquals("circle.lefthalf.filled", MeText.dailyMissionIcon("reversi"), "아잉 뒤집기 줄은 맥 ReversiEntryIcon.symbol 과 같은 기호")
    }

    /** 서버가 큐브 없는 옛 폰을 위해 싣는 '맥에서 할 수 있어요'는 큐브가 있는 이 폰에선 거짓이다 — 큐브 줄만 비운다. 빈 줄은 안 세운다. */
    @Test
    fun rummyDailyRowHidesTheServerCaption() {
        assertEquals("", MeText.dailyMissionCaption("rummy", "맥에서 할 수 있어요"))
        assertEquals("보조", MeText.dailyMissionCaption("tetris", "보조"))
        // 큐브가 없는 조립(desktopApp)은 서버 글자 그대로다 — 윈도우에서 '맥에서'는 거짓이 아니다.
        assertEquals("보조", MeDailyMissionRowContent.make(DailyMissionStatus.Mission("rummy", mission("daily_rummy", true, false, progress = 1))).caption)
        val claimable = MeDailyMissionRowContent.make(DailyMissionStatus.Mission("rummy", mission("daily_rummy", true, false, progress = 1)), rummyPlayable = true)
        assertEquals("", claimable.caption)
        assertFalse(claimable.showsCaptionLine, "받을 수 있는 큐브 줄에 빈 줄이 선다")
        val progress = MeDailyMissionRowContent.make(DailyMissionStatus.Mission("rummy", mission("daily_rummy", false, false)), rummyPlayable = true)
        assertEquals("", progress.caption)
        assertTrue(progress.showsCaptionLine, "진행 숫자가 있는 줄인데 사라졌다")
        val failed = MeDailyMissionRowContent.make(DailyMissionStatus.Mission("rummy", mission("daily_rummy", true, false, progress = 1)), failed = true, rummyPlayable = true)
        assertEquals(MeText.claimFailed, failed.caption, "실패 문장은 큐브 줄에도 나온다")
        assertTrue(failed.showsCaptionLine)
    }

    /**
     * 판 7: 아잉 뒤집기 줄의 '맥에서 할 수 있어요'는 리버시가 있는 조립에서만 비운다(iOS 1.0.17 `phonePlayableMacFirstGames`). 떼어 내기 깃발이 꺼진 조립 ·
     * Windows 는 서버 글자 그대로다. 큐브 깃발과 서로 섞이지 않는다(큐브만 되는 조립에서 리버시 줄은 그대로 · 리버시만 되는 조립에서 큐브 줄은 그대로).
     */
    @Test
    fun reversiDailyRowHidesTheServerCaptionOnlyWhenPlayable() {
        assertEquals("맥에서 할 수 있어요", MeText.dailyMissionCaption("reversi", "맥에서 할 수 있어요"))
        assertEquals("", MeText.dailyMissionCaption("reversi", "맥에서 할 수 있어요", reversiPlayable = true))
        val row = { mission("daily_reversi", true, false, progress = 1) }
        assertEquals("보조", MeDailyMissionRowContent.make(DailyMissionStatus.Mission("reversi", row())).caption, "리버시가 없는 조립")
        assertEquals("보조", MeDailyMissionRowContent.make(DailyMissionStatus.Mission("reversi", row()), rummyPlayable = true).caption, "큐브 깃발이 리버시 줄을 비웠다")
        val playable = MeDailyMissionRowContent.make(DailyMissionStatus.Mission("reversi", row()), rummyPlayable = true, reversiPlayable = true)
        assertEquals("", playable.caption)
        assertFalse(playable.showsCaptionLine, "받을 수 있는 리버시 줄에 빈 줄이 선다")
        assertEquals(
            "보조",
            MeDailyMissionRowContent.make(DailyMissionStatus.Mission("rummy", mission("daily_rummy", true, false, progress = 1)), reversiPlayable = true).caption,
            "리버시 깃발이 큐브 줄을 비웠다",
        )
        val failed = MeDailyMissionRowContent.make(DailyMissionStatus.Mission("reversi", row()), failed = true, reversiPlayable = true)
        assertEquals(MeText.claimFailed, failed.caption, "실패 문장은 리버시 줄에도 나온다")
    }

    @Test
    fun tileStatusNeverShowsARubyPriceForGachaOrGiftOnlyCharacters() {
        assertEquals(MeCharacterTileStatus.Content.Acquire("뽑기 · 조각 20"), MeCharacterTileStatus.GachaOnly(20).content)
        assertEquals(MeCharacterTileStatus.Content.Acquire("뽑기 전용"), MeCharacterTileStatus.GachaOnly(null).content)
        assertEquals(MeCharacterTileStatus.Content.Locked(CakeGiftText.lockedCaption), MeCharacterTileStatus.GiftOnly().content)
        assertEquals(MeCharacterTileStatus.Content.Ruby(60, 10), MeCharacterTileStatus.Price(60, 10).content)
        assertEquals("무지개 아잉이", MeCharacterName.display("aing_rainbow"))
        assertEquals("future_id", MeCharacterName.display("future_id"), "모르는 캐릭터는 id 그대로(이름을 지어내지 않는다)")
    }

    @Test
    fun knownIDsFollowTheBuiltInOrderThenSorted() {
        assertEquals(
            listOf(
                "aing", "aing_gold", "aing_rainbow", "aing_cake_strawberry", "aing_cake_choco", "aing_isul",
                "aing_pepero", "aing_hwoo", "aing_ruby", "aing_dev", "aing_busan", "aing_seoul", "aing_santa", "aing_reindeer",
                "fox", "ghost", "jellyfish", "robot", "shiba", "squirrel",
            ),
            MeCharacterCards.knownIDs,
            "내장(이슬 — 판 7 · 빼빼로 · 흑우 · 루비 · 개발 — 판 8 · 지역 둘 · 산타 — 판 9 초상에 맞춰 판 13 에 카드 · 순록 — 판 13) 다음 이름순",
        )
        for (drinks in listOf(true, false)) {
            assertEquals("aing", MeCharacterCards.equippedID(" ", drinks), "빈 착용값 = 아잉")
            assertEquals("aing", MeCharacterCards.equippedID("future_id", drinks), "모르는 착용값 = 아잉(서버 값은 건드리지 않는다)")
            assertEquals("robot", MeCharacterCards.equippedID(" robot\n", drinks))
            assertEquals("aing_cake_choco", MeCharacterCards.equippedID("aing_cake_choco", drinks), "케이크는 두 플랫폼 다 안다(번호 4)")
        }
        // 검토 ISUL-1: 술 한잔 선물(이슬)은 그 선물을 받는 플랫폼(Android 판 7)만 안다. 번호 4(Windows v1)는 0.3.73 처럼 아잉으로 접는다.
        assertEquals("aing_isul", MeCharacterCards.equippedID("aing_isul", takesDrinkGift = true))
        assertEquals("aing", MeCharacterCards.equippedID("aing_isul", takesDrinkGift = false))
        assertEquals(MeCharacterCards.knownIDs, MeCharacterCards.knownIDs(takesDrinkGift = true))
        // 판 8: 번호 5 이상에서만 서버가 싣는 내장(이슬 · 빼빼로 · 흑우 · 루비 · 개발 · 판 13 카드의 지역 둘 · 산타 · 순록)은 번호 4 플랫폼이 모른다(같은 ISUL-1 사정).
        assertEquals(
            MeCharacterCards.knownIDs - setOf(
                "aing_isul", "aing_pepero", "aing_hwoo", "aing_ruby", "aing_dev", "aing_busan", "aing_seoul", "aing_santa", "aing_reindeer",
            ),
            MeCharacterCards.knownIDs(takesDrinkGift = false),
        )
        assertEquals("aing", MeCharacterCards.equippedID("aing_dev", takesDrinkGift = false))
        assertEquals("aing_dev", MeCharacterCards.equippedID("aing_dev", takesDrinkGift = true))
        // 판 13: 지역 · 산타 · 순록을 입은 사람이 Android 에서 아잉으로 접히지 않는다(판 9~12 는 카드가 없어 접혔다).
        for (id in listOf("aing_busan", "aing_seoul", "aing_santa", "aing_reindeer")) {
            assertEquals(id, MeCharacterCards.equippedID(id, takesDrinkGift = true), "$id 착용값")
            assertEquals("aing", MeCharacterCards.equippedID(id, takesDrinkGift = false), "$id — 번호 4 플랫폼은 접는다")
        }
        assertEquals("순록 아잉이", MeCharacterCards.displayName("aing_reindeer"))
        assertEquals("부산 갈매기 아잉이", MeCharacterCards.displayName("aing_busan"))
        assertTrue(MeCharacterCards.isKnown("aing_isul"), "이름 · 메타 표에는 두 플랫폼 다 있다(남의 이름을 그릴 수 있게)")
        assertFalse(MeCharacterCards.isKnown("aing_isul", takesDrinkGift = false))
    }

    @Test
    fun fixedDrawableSetsDeriveTheDrinkGiftGateFromTheirProtocol() {
        // 시험 · 데모 재료(DrawableCharacterSource.of)의 술 선물 문은 그 집합이 말하는 번호에서 판다 — 그림 집합과 문이 어긋나지 않는다.
        assertTrue(DrawableCharacterSource.of(MeFixtures.allPortraits + "aing_isul").takesDrinkGift, "이슬까지 다 그린다(번호 5) → 참")
        assertFalse(DrawableCharacterSource.of(MeFixtures.allPortraits).takesDrinkGift, "번호 4 → 거짓")
        assertFalse(DrawableCharacterSource.of(setOf("aing", "aing_isul")).takesDrinkGift, "이슬만 있고 앞 번호가 빠지면(번호 0) 거짓")
        assertFalse(DrawableCharacterSource { emptySet() }.takesDrinkGift, "람다 재료는 기본 거짓(모르는 재료는 0.3.73 쪽으로 틀린다)")
    }

    @Test
    fun displayNameNormalizationMirrorsTheServer() {
        // NFC · 제어/서식 문자 제거(ZWJ 는 남긴다) · 연속 공백 한 칸 · 앞뒤 공백 제거.
        assertEquals("가 나", MeText.normalizedDisplayName("  가\u0000  ​나\t"))
        assertEquals("👩‍💻 코드", MeText.normalizedDisplayName("👩‍💻　　코드"))
        assertEquals(5, MeText.displayNameLength("\uD83D\uDC69\u200D\uD83D\uDCBB  a"), "서버 눈금 = 코드포인트(👩 · ZWJ · 💻 · 공백 하나 · a)")
        assertEquals("유령을", "유령" + MeText.particle("유령", "을", "를"))
        assertEquals("여우를", "여우" + MeText.particle("여우", "을", "를"))
        assertEquals("fox를", "fox" + MeText.particle("fox", "을", "를"))
    }

    @Test
    fun percentRoundsHalfAwayFromZeroAndShortfallStaysBelowOneHundred() {
        assertEquals(13, MeText.percent(workedSeconds = 1, goalSeconds = 8), "12.5 → 13(Swift .rounded())")
        assertEquals(99, MeText.shortfallPercent(workedSeconds = 9_995, goalSeconds = 10_000), "99.95 → 100 이 아니라 99")
        assertEquals(999, MeText.percent(workedSeconds = 1_000_000, goalSeconds = 1))
    }

    @Test
    fun versionAndFeedbackLinesUseThePlatformName() {
        val android = AppInfo(ClientIdentity(ClientPlatform.ANDROID, 7, "0.2.0"), "Android 15")
        assertEquals("아잉체크 Android 0.2.0 (7)", MeText.versionLine(android))
        assertEquals("앱 0.2.0 (7) · Android 15", MeText.feedbackVersionLine(android.feedbackAppVersion, android.osVersion))
        assertEquals("앱 0.2.0 (7) · Android 15 정보가 함께 전송돼요", MeText.feedbackAutoAttach(android.feedbackAppVersion, android.osVersion))
        assertEquals("앱 0.1.0 (1)", MeText.feedbackVersionLine("iOS 0.1.0 (1)", null))
    }

    @Test
    fun weeklySeenRoundTripsAndLegacyServersAnnounceNewlyClaimedTiers() {
        val seen = WeeklyWorkSeen("2026-09-14", setOf(40L, 20L))
        assertEquals("2026-09-14|20,40", seen.encoded)
        assertEquals(seen, WeeklyWorkSeen.decode(seen.encoded))
        assertEquals(WeeklyWorkSeen("2026-09-14", emptySet()), WeeklyWorkSeen.decode("2026-09-14|"))
        assertNull(WeeklyWorkSeen.decode("|20"))
        assertNull(WeeklyWorkSeen.decode("2026-09-14"))
        assertEquals(setOf(20L), WeeklyWorkSeen.decode("2026-09-14|20,x, 40")?.claimedHours, "숫자가 아닌 조각은 버린다")

        val tiers = listOf(WeeklyWorkStatus.Tier(20, 20, claimed = true), WeeklyWorkStatus.Tier(40, 50, claimed = true), WeeklyWorkStatus.Tier(60, 200, claimed = false))
        val legacy = WeeklyWorkStatus.of(weekStart = "2026-09-14", workedSeconds = 150_000, tiers = tiers)
        assertEquals(emptyList(), WeeklyWorkRules.newGrants(null, legacy), "첫 조회는 기준만 잡는다")
        assertEquals(listOf(40L), WeeklyWorkRules.newGrants(WeeklyWorkSeen("2026-09-14", setOf(20L)), legacy).map { it.hours })
        assertEquals(listOf(20L, 40L), WeeklyWorkRules.newGrants(WeeklyWorkSeen("2026-09-07", setOf(20L, 40L)), legacy).map { it.hours }, "지난주 기록이면 이번 주 칸은 다 처음")
        val claimServer = WeeklyWorkStatus.of(weekStart = "2026-09-14", workedSeconds = 150_000, tiers = tiers, claimableRuby = 0, pending = emptyList())
        assertEquals(emptyList(), WeeklyWorkRules.newGrants(WeeklyWorkSeen("2026-09-14", emptySet()), claimServer), "받기 서버는 본 기록과 비교하지 않는다")
        assertEquals(WeeklyWorkGrantNotice(70, listOf(20L, 40L)), WeeklyWorkRules.notice(WeeklyWorkRules.newGrants(WeeklyWorkSeen("2026-09-07", emptySet()), legacy)))
        assertTrue(WeeklyWorkRules.shouldApplyRuby(10, 3, 3))
        assertTrue(!WeeklyWorkRules.shouldApplyRuby(10, 3, 4), "떠난 뒤 한 번이라도 쓰였으면 쓰지 않는다")
        assertTrue(!WeeklyWorkRules.shouldApplyRuby(null, 3, 3))
        assertTrue(WeeklyWorkRules.weekHasRolled(legacy.copy(nextWeekStart = "2026-09-21"), SwiftDate(1_790_182_800.0)), "다음 주 월 0시(KST) 이후")
    }

    @Test
    fun planLabelAndCardBudget() {
        assertEquals("plus", AILimitPlanLabelContract.normalized(" plus\n"))
        assertNull(AILimitPlanLabelContract.normalized("   "))
        assertEquals("가".repeat(32), AILimitPlanLabelContract.normalized("가".repeat(32)))
        assertNull(AILimitPlanLabelContract.normalized("가".repeat(33)))
        val inner = MeAILimitCardBudget.innerWidth(MeAILimitCardBudget.narrowestScreenWidth)
        assertEquals(311.0, inner)
        assertTrue(MeAILimitCardBudget.barWidth(inner) >= MeAILimitCardBudget.minimumBarWidth, "가장 좁은 기기에서도 바가 하한 위")
        assertEquals(MeAILimitCardBudget.cellWidth(inner) * 2 + MeAILimitCardBudget.nameColumnWidth + MeAILimitCardBudget.nameGap + MeAILimitCardBudget.columnGap, inner)
        assertTrue(MeAILimitCardBudget.valueFits(MeAILimitCardBudget.worstValueWidth))
        assertTrue(MeAILimitCardBudget.deviceTailAlwaysFits(MeAILimitCardBudget.worstDeviceTailWidth, MeAILimitCardBudget.narrowestScreenWidth))
    }
}
