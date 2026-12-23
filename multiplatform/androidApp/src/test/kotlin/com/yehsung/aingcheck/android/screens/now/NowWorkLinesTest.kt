// 원본: Sources/CheckMobileKit/Now/NowTab.swift @ 3bd04bd (NowWorkControlRow.lines · NowStatusCard.mood/subtitle · NowWorkingRow.elapsed)
package com.yehsung.aingcheck.android.screens.now

import com.yehsung.aingcheck.core.stores.now.NowMyCard
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.now.NowWorkOrigin
import com.yehsung.aingcheck.core.stores.now.NowWorkingPerson
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.components.CharacterMood
import org.junit.Assert.assertEquals
import org.junit.Test

class NowWorkLinesTest {
    /** 〔B4 · 동작 바뀜〕 근무 단추 아래는 최대 한 줄 — 폰 · 맥 · PC 근무 설명 줄은 없다(설정 '근무' 묶음으로). 옛 줄 목록이면 실패한다. */
    @Test
    fun atMostOneNoticeUnderTheButton() {
        // 근무 중 설명 줄은 서지 않는다(어디서 연 근무든).
        for (origin in NowWorkOrigin.entries) {
            assertEquals("$origin 근무 중 설명 줄이 남았다", null, NowWorkLines.notice(false, working = true, origin = origin, pushDenied = false, result = null))
        }
        // ① 폰 근무 중 알림 꺼짐 = 경고 한 줄(결과 줄보다 먼저).
        assertEquals(NowText.pushOffWarning to true, NowWorkLines.notice(false, true, NowWorkOrigin.phone, pushDenied = true, result = NowText.startFailed))
        // 맥에서 연 근무는 폰 알림과 상관없다.
        assertEquals(null, NowWorkLines.notice(false, true, NowWorkOrigin.mac, pushDenied = true, result = null))
        // ② 방금 누른 결과.
        assertEquals(NowText.startFailed to false, NowWorkLines.notice(false, false, NowWorkOrigin.unknown, pushDenied = false, result = NowText.startFailed))
        // ③ legacy 무소속(단추가 꺼진 까닭).
        assertEquals(NowText.workNeedsTeam to false, NowWorkLines.notice(true, false, NowWorkOrigin.unknown, pushDenied = false, result = null))
        assertEquals(null, NowWorkLines.notice(false, false, NowWorkOrigin.phone, pushDenied = true, result = null))
        // 〔판 16 · 13번〕 저절로 끝난 근무 한 줄 — 근무 안 함일 때만 · 방금 누른 결과가 먼저 · 무소속보다 먼저.
        val ended = NowText.autoEnded("sleep", "13:20")
        assertEquals("잠자기로 13:20에 자동 종료됐어요", ended)
        assertEquals(ended to false, NowWorkLines.notice(false, false, NowWorkOrigin.unknown, pushDenied = false, result = null, autoEnded = ended))
        assertEquals(NowText.startFailed to false, NowWorkLines.notice(false, false, NowWorkOrigin.unknown, pushDenied = false, result = NowText.startFailed, autoEnded = ended))
        assertEquals(ended to false, NowWorkLines.notice(true, false, NowWorkOrigin.unknown, pushDenied = false, result = null, autoEnded = ended))
        assertEquals(null, NowWorkLines.notice(false, true, NowWorkOrigin.mac, pushDenied = false, result = null, autoEnded = ended))
        // 〔판 16 · 24번〕 '근무 확인' 종류만 꺼져도 폰 근무 중이면 같은 경고 자리 — 앱 알림 전체 꺼짐이 먼저 · 맥 근무엔 없음.
        assertEquals("확인 알림이 꺼져 있어 근무가 저절로 끝날 수 있어요" to true,
            NowWorkLines.notice(false, true, NowWorkOrigin.phone, pushDenied = false, result = NowText.workStarted, workCheckOff = true))
        assertEquals(NowText.pushOffWarning to true, NowWorkLines.notice(false, true, NowWorkOrigin.phone, pushDenied = true, result = null, workCheckOff = true))
        assertEquals(null, NowWorkLines.notice(false, true, NowWorkOrigin.mac, pushDenied = false, result = null, workCheckOff = true))
        assertEquals(null, NowWorkLines.notice(false, false, NowWorkOrigin.phone, pushDenied = false, result = null, workCheckOff = true))
        // 옮긴 글은 설정 '근무' 묶음 설명 줄에 있다.
        assertEquals("근무", NowText.settingsWorkSection)
        assertEquals(2, NowText.settingsWorkFooter.size)
    }

    @Test
    fun cardMoodAndSubtitle() {
        val started = SwiftDate(1_789_610_400.0) // 11:00 KST
        val working = NowMyCard(true, false, started, 3600, 7200, 40)
        assertEquals(CharacterMood.Working, NowWorkLines.mood(working))
        assertEquals(NowText.sessionSince("11:00"), NowWorkLines.subtitle(working))
        val stale = working.copy(isStale = true)
        assertEquals(CharacterMood.Lost, NowWorkLines.mood(stale))
        assertEquals(NowText.staleSubtitle, NowWorkLines.subtitle(stale))
        val off = NowMyCard(false, false, null, 0, 0, 40)
        assertEquals(CharacterMood.Off, NowWorkLines.mood(off))
        assertEquals(NowText.offSubtitle, NowWorkLines.subtitle(off))
    }

    @Test
    fun teammateElapsed() {
        val now = SwiftDate(1_789_621_500.0)
        val live = NowWorkingPerson("a", "가", null, null, true, SwiftDate(now.timeIntervalSince1970 - 5_400), null, false)
        assertEquals(5_400, NowWorkingElapsed.seconds(live, now))
        // 끊긴 사람은 스토어가 멈춘 값(시작 시각에서 세지 않는다).
        val stale = live.copy(isStale = true, elapsedSeconds = 1_200)
        assertEquals(1_200, NowWorkingElapsed.seconds(stale, now))
        assertEquals(0, NowWorkingElapsed.seconds(live.copy(startedAt = SwiftDate(now.timeIntervalSince1970 + 60)), now))
    }
}
