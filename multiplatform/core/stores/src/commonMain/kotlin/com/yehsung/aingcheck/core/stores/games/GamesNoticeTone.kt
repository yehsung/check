// 원본: Sources/CheckMobileKit/Games/GamesNoticeTone.swift @ 40604a220
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.stores.rummy.RummyNoticeText

/** 〔판 20〕 게임 로비의 한 줄 안내(`notice`) 가운데 좋은 소식 — 경고 세모를 붙이지 않는다. */
object GamesNoticeTone {
    const val requestSent = "신청을 보냈어요"
    fun isGoodNews(text: String): Boolean = text == requestSent || text == RummyNoticeText.invited
}
