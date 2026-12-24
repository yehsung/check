package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.stores.chess.ChessPhoneText
import com.yehsung.aingcheck.core.stores.reversi.ReversiPhoneText
import com.yehsung.aingcheck.core.stores.rummy.RummyNoticeText
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** 〔판 20〕 잘 된 일에 경고 세모가 붙던 고장 · 루비를 걸지 않은 판의 기권 글. */
class GamesNoticeToneTest {
    @Test
    fun sentRequestsAreGoodNewsAndRefusalsAreNot() {
        assertTrue(GamesNoticeTone.isGoodNews("신청을 보냈어요"))
        assertTrue(GamesNoticeTone.isGoodNews(RummyNoticeText.invited))
        assertFalse(GamesNoticeTone.isGoodNews("루비가 모자라요"))
        assertFalse(GamesNoticeTone.isGoodNews(""))
    }

    @Test
    fun aFreeMatchDoesNotThreatenRubies() {
        assertEquals("기권할까요?", GomokuPhoneText.freeResignConfirm)
        for (staked in listOf(GomokuPhoneText.resignConfirm, ChessPhoneText.resignConfirmTitle, ReversiPhoneText.resignConfirmTitle)) assertTrue("루비" in staked)
    }
}
