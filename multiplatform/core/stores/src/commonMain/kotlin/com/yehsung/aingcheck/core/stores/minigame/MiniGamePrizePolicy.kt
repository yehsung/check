// codex23 U02 1단계: 미니게임 자정 상품(루비 금액 · 정족수)을 이 앱 안에서 **한 곳**에만 적는다.
package com.yehsung.aingcheck.core.stores.minigame

/**
 * 미니게임 자정 상품 정책. 게임 탭(`GamesMiniGameText`)과 순위 탭(`RankingsText`)이 **이 값만** 읽는다 — 두 탭에 따로 적던 사본을 걷었다.
 *
 * 서버 `ruby_prize_amounts()`(= array[20,10,5]) · `minigame_prize_quorum()`(= 5) 과 짝인 상수다. 서버는 아직 금액을 내려 주지 않으므로
 * 바꿀 땐 서버와 다른 앱(맥 `MiniGamePanel.rubyPrizes`·`prizeQuorum` · 아이폰 CheckMobileKit `GamesText`·`RankingsText`)도 함께 바꾼다.
 * 2026-10-22(맥 0.3.64 · 서버 20261023131000) 사용자 결정("일반 미니게임 3종 상금루비 올려야할듯 20 10 5 로 다시 해줘")으로 20·10·5.
 */
object MiniGamePrizePolicy {
    /** 1·2·3등 루비(순서가 곧 등수). */
    val rubyPrizes: List<Int> = listOf(20, 10, 5)

    /** 상품 정족수 — 그날 참여한 사람이 이만큼(이상) 되어야 지급한다. */
    const val quorum: Int = 5
}
