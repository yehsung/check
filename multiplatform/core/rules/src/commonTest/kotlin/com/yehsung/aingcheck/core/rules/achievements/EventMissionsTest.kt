// 원본: Tests/CheckCoreTests/EventMissionTests.swift(맥 0.4.0) · 서버 초안 xmas-aing/reindeer-server/NOTES.md '맥 디코드 계약'(하네스에서 찍은 응답)
package com.yehsung.aingcheck.core.rules.achievements

import com.yehsung.aingcheck.core.rules.character.CharacterCatalog
import com.yehsung.aingcheck.core.rules.character.DevAingMission
import com.yehsung.aingcheck.core.rules.character.ReindeerAingEvent
import com.yehsung.aingcheck.core.rules.character.SnowmanAingShowcase
import com.yehsung.aingcheck.core.rules.gacha.ShopWire
import kotlinx.serialization.json.Json
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * 판 13 A01 — 크리스마스 근무 미션(순록 아잉이)의 코어: 응답 읽기 · 줄 상태 · 받음은 되돌아가지 않음 · 받기 응답 어휘 · 능력 번호 12 · 잠긴 칸 글자.
 * 본문은 서버 초안 하네스가 찍은 응답 꼴 그대로다(snake_case · KST 오프셋 시각).
 */
class EventMissionsTest {
    private fun item(
        progress: Long = 0, achieved: Boolean = false, claimed: Boolean = false, state: String = "open", key: String = "xmas2026_work20",
        character: String = "aing_reindeer", sort: Long = 10,
    ) = """{"key":"$key","character_id":"$character","title":"크리스마스 근무 미션","subtitle":"12월 14일~25일에 20시간 근무하기",""" +
        """"target_seconds":72000,"progress_seconds":$progress,"starts_at":"2026-12-14T00:00:00+09:00","ends_at":"2026-12-26T00:00:00+09:00",""" +
        """"claim_until":"2027-01-01T00:00:00+09:00","state":"$state","achieved":$achieved,"claimed":$claimed,"sort":$sort}"""

    private fun status(vararg items: String, extra: String = "") =
        """{"launch_at_ms":1795380650480,"missions":[],"claimable_count":0,"claimable_ruby":0,"ruby_balance":30,""" +
            """"server_now_ms":1795381610074,"streak_days":0,"character_missions":[],"event_missions":[${items.joinToString(",")}]$extra}"""

    private fun decode(json: String) = AchievementStatus.decode(Json.parseToJsonElement(json))

    @Test
    fun readsTheServerShapeOfTheHarness() {
        val s = decode(status(item(progress = 25_200)))
        val m = s.eventMissions.single()
        assertEquals("xmas2026_work20", m.key)
        assertEquals("aing_reindeer", m.characterID)
        assertEquals("크리스마스 근무 미션", m.title)
        assertEquals("12월 14일~25일에 20시간 근무하기", m.subtitle)
        assertEquals(72_000L, m.targetSeconds)
        assertEquals(25_200L, m.progressSeconds)
        assertEquals(EventMission.Phase.running, m.phase, "state \"open\" = 기간 중")
        assertEquals(ReindeerAingEvent.startsAt, m.startsAt, "KST 오프셋 시각 = 코어 상수와 같은 순간")
        assertEquals(ReindeerAingEvent.endsAt, m.endsAt)
        assertEquals(ReindeerAingEvent.claimUntil, m.claimUntil)
        assertEquals(EventMission.RowState.inProgress, m.rowState)
        assertEquals("7/20시간", EventMissionCopy.count(m), "진행은 내림 · 목표는 올림")
        assertEquals(0, s.claimableCount, "이벤트 줄은 누적 미션 수에 섞지 않는다(맥과 같다 — 배지는 스토어가 그릴 수 있는 줄만 더한다)")
    }

    @Test
    fun aBrokenItemDropsAloneAndAMissingKeyMeansNoEvent() {
        val broken = """{"key":"","character_id":"aing_reindeer","title":"x","target_seconds":72000}"""
        val noTarget = """{"key":"k2","character_id":"aing_reindeer","title":"x","target_seconds":0}"""
        val s = decode(status(broken, item(), noTarget))
        assertEquals(listOf("xmas2026_work20"), s.eventMissions.map { it.key }, "깨진 칸만 빠지고 나머지는 산다")
        val without = decode("""{"missions":[],"claimable_count":0}""")
        assertEquals(emptyList(), without.eventMissions, "키가 없는 서버(적용 전) = 이벤트 없음")
        val notArray = decode("""{"missions":[],"event_missions":{"key":"x"}}""")
        assertEquals(emptyList(), notArray.eventMissions)
        val dup = decode(status(item(sort = 5), item(progress = 1, sort = 6)))
        assertEquals(1, dup.eventMissions.size, "같은 키는 한 줄")
    }

    @Test
    fun rowStatesFollowTheServerAndTheClaimableRowSurvivesTheEnd() {
        assertEquals(EventMission.RowState.claimable, decode(status(item(progress = 72_000, achieved = true))).eventMissions.single().rowState)
        val endedMet = decode(status(item(progress = 80_000, achieved = true, state = "ended"))).eventMissions.single()
        assertEquals(EventMission.RowState.claimable, endedMet.rowState, "끝났어도 채웠으면 받기 마감 전까지 [받기]")
        assertEquals("20/20시간", EventMissionCopy.count(endedMet), "진행은 목표에서 자른다")
        assertEquals(1.0, endedMet.fraction)
        val endedUnmet = decode(status(item(progress = 3_600, state = "ended"))).eventMissions.single()
        assertEquals(EventMission.RowState.endedUnmet, endedUnmet.rowState)
        assertFalse(endedUnmet.isClaimable)
        val claimed = decode(status(item(progress = 72_000, achieved = true, claimed = true))).eventMissions.single()
        assertEquals(EventMission.RowState.claimed, claimed.rowState)
        val weird = decode(status(item(progress = 10, achieved = false, claimed = true))).eventMissions.single()
        assertTrue(weird.achieved, "받았으면 달성이다(서버가 achieved 를 빠뜨려도)")
        assertEquals(EventMission.Phase.running, decode(status(item(state = "zzz"))).eventMissions.single().phase, "모르는 state = 기간 중")
    }

    @Test
    fun claimedNeverRevertsWhenAnOlderAnswerArrivesLate() {
        val claimedNow = decode(status(item(progress = 72_000, achieved = true, claimed = true)))
        val older = decode(status(item(progress = 72_000, achieved = true, claimed = false)))
        val merged = older.merged(claimedNow)
        assertEquals(EventMission.RowState.claimed, merged.eventMissions.single().rowState, "받기 전 조회가 늦게 와도 [받기]가 되살아나지 않는다")
        assertEquals(0, merged.eventClaimable.size)
        val notYet = decode(status(item(progress = 72_000, achieved = true)))
        assertEquals(EventMission.RowState.claimable, notYet.merged(older).eventMissions.single().rowState, "받은 적이 없으면 그대로")
    }

    @Test
    fun claimAnswersMapToShortRowNotices() {
        fun claim(word: String, extra: String = "") = EventMissionClaimResponse.decode(
            Json.parseToJsonElement(status(item(progress = 72_000, achieved = true, claimed = word == "ok"), extra = ""","status":"$word"$extra""")),
        )
        val ok = EventMissionClaimResponse.decode(Json.parseToJsonElement(status(item(progress = 72_000, achieved = true, claimed = true),
            extra = ""","status":"ok","claimed_now":[{"key":"xmas2026_work20","title":"크리스마스 근무 미션","character_id":"aing_reindeer"}]""")))
        assertEquals(EventMissionClaimResponse.Outcome.ok, ok.outcome)
        assertEquals(listOf("aing_reindeer"), ok.claimedCharacterIDs)
        assertEquals(EventMission.RowState.claimed, ok.status.eventMissions.single().rowState, "응답이 곧 새 상태")
        assertNull(EventMissionCopy.claimFailure(ok.outcome))

        val update = claim("needs_update", ""","min_protocol":12""")
        assertEquals(12L, update.minProtocol)
        assertEquals("앱을 업데이트해 주세요", EventMissionCopy.claimFailure(update.outcome))
        assertEquals("아직 이벤트 전이에요", EventMissionCopy.claimFailure(claim("not_open").outcome))
        assertEquals("받기 기간이 끝났어요", EventMissionCopy.claimFailure(claim("closed").outcome))
        assertEquals("아직 다 못 채웠어요", EventMissionCopy.claimFailure(claim("not_met").outcome))
        assertEquals("지금은 받을 수 없어요", EventMissionCopy.claimFailure(claim("unknown_key").outcome))
        assertNull(EventMissionCopy.claimFailure(claim("already").outcome), "다른 기기에서 받았다 — 실패가 아니다")
        assertNull(EventMissionCopy.claimFailure(claim("hidden").outcome))
        assertEquals(EventMissionCopy.claimFailed, EventMissionCopy.claimFailure(claim("brand_new_word").outcome), "모르는 낱말 = 못 받았다")
    }

    @Test
    fun theProtocolSaysTwelveOnlyWhenTheReindeerIsDrawable() {
        val santaBuild = setOf(
            "aing", "aing_gold", "aing_rainbow", "aing_cake_strawberry", "aing_cake_choco", "fox", "ghost", "jellyfish", "robot", "shiba", "squirrel",
            "aing_isul", "aing_pepero", "aing_hwoo", "aing_ruby", "aing_dev", "aing_busan", "aing_seoul", "aing_santa",
        )
        assertEquals(11, ShopWire.protocolVersion(santaBuild), "판 9~12 그림 = 11")
        assertEquals(12, ShopWire.protocolVersion(santaBuild + "aing_reindeer"), "순록 초상이 실리면 12(서버 초안 min_protocol 12)")
        assertEquals(ShopWire.regionProtocol, ShopWire.protocolVersion(santaBuild - "aing_santa" + "aing_reindeer"), "번호는 누적 — 산타가 없으면 순록이 있어도 10")
        assertEquals(12, ShopWire.reindeerProtocol)
        assertEquals(listOf("aing_reindeer"), ShopWire.reindeerCharacterIDs)
    }

    @Test
    fun lockedCellsSayEachRewardsOwnWay() {
        assertTrue(CharacterCatalog.isMissionRewardBuiltIn("aing_reindeer"), "순록은 미션 보상 — 사는 줄 · 뽑는 줄이 아니다")
        assertTrue(CharacterCatalog.isEventRewardBuiltIn("aing_reindeer"))
        assertFalse(CharacterCatalog.isEventRewardBuiltIn("aing_dev"))
        assertEquals("크리스마스 이벤트", CharacterCatalog.missionRewardLockedCaption("aing_reindeer"))
        assertEquals(DevAingMission.lockedCaption, CharacterCatalog.missionRewardLockedCaption("aing_dev"))
        val during = ReindeerAingEvent.startsAt.addingTimeInterval(3_600.0)
        assertEquals("12/14~12/25 근무 20시간이면 받아요", CharacterCatalog.missionRewardLockedHint("aing_reindeer", during))
        assertEquals("12/14~12/25 근무 20시간이면 받아요", CharacterCatalog.missionRewardLockedHint("aing_reindeer", ReindeerAingEvent.endsAt.addingTimeInterval(-1.0)))
        assertEquals("2026 크리스마스 이벤트 보상이에요", CharacterCatalog.missionRewardLockedHint("aing_reindeer", ReindeerAingEvent.endsAt), "12-26 00:00 부터")
        assertEquals(DevAingMission.lockedHint, CharacterCatalog.missionRewardLockedHint("aing_dev", during), "개발 아잉이 글자는 그대로")
        assertEquals(
            setOf(
                DevAingMission.lockedHint, ReindeerAingEvent.lockedHintDuring, ReindeerAingEvent.lockedHintAfter, SnowmanAingShowcase.lockedHint,
                com.yehsung.aingcheck.core.rules.santa.SantaBossCopy.lockedHint,
            ),
            CharacterCatalog.missionRewardLockedHints.toSet(),
        )
    }

    /** 〔판 16 · #d_r0BGZibHjzXD〕 눈사람 잠긴 칸 — '1월 공개 예정'. 아이폰 · 맥과 같은 글자. */
    @Test
    fun theSnowmanCellSaysJanuaryAndFollowsAnEventRowWhenOneComes() {
        val any = ReindeerAingEvent.startsAt
        assertTrue(CharacterCatalog.isMissionRewardBuiltIn("aing_snowman"), "판매 아님 갈래 — 뽑기 전용 · 구매하기 · 조각 교환이 서지 않는다")
        assertTrue(CharacterCatalog.isShowcaseLockedBuiltIn("aing_snowman"))
        assertFalse(CharacterCatalog.isShowcaseLockedBuiltIn("aing_reindeer"))
        assertFalse(CharacterCatalog.isShowcaseLockedBuiltIn(" aing_snowman"), "정확히 그 id 만")
        assertFalse(CharacterCatalog.isEventRewardBuiltIn("aing_snowman"), "순록 번호 12 의 재료가 아니다")
        assertFalse(CharacterCatalog.isGachaOnlyBuiltIn("aing_snowman"))
        assertFalse(CharacterCatalog.isGiftOnlyBuiltIn("aing_snowman"))
        assertEquals("1월 공개 예정", CharacterCatalog.missionRewardLockedCaption("aing_snowman"))
        assertEquals("얻는 방법은 1월에 공개돼요", CharacterCatalog.missionRewardLockedHint("aing_snowman", any))
        // 행사 줄이 오면 그 줄의 글자(앱 업데이트 없이). 부제가 비면 제목.
        val row = EventMission.of(key = "winter2027_work30", characterID = "aing_snowman", title = "겨울 근무 미션", subtitle = "1/11~1/24 근무 30시간이면 받아요", targetSeconds = 108_000)
        assertEquals("겨울 이벤트", CharacterCatalog.missionRewardLockedCaption("aing_snowman", row))
        assertEquals("1/11~1/24 근무 30시간이면 받아요", CharacterCatalog.missionRewardLockedHint("aing_snowman", any, row))
        assertEquals("겨울 근무 미션", CharacterCatalog.missionRewardLockedHint("aing_snowman", any, row.copy(subtitle = "")))
        // 다른 캐릭터 글자는 행사 줄과 상관없이 그대로.
        assertEquals("크리스마스 이벤트", CharacterCatalog.missionRewardLockedCaption("aing_reindeer", row))
        assertEquals(DevAingMission.lockedHint, CharacterCatalog.missionRewardLockedHint("aing_dev", any, row))
        assertEquals("이벤트", EventMissionCopy.sectionTitle, "판 16 — 1월 대비 묶음 머리(순록 잠긴 칸 글자는 그대로)")
    }
}
