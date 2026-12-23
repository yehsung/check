// codex23 U02 1단계: 상금·정족수를 한 곳([MiniGamePrizePolicy])으로 모은 뒤에도 두 탭의 화면 글자가 **바이트까지 같다**.
package com.yehsung.aingcheck.core.stores.minigame

import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.rankings.RankingsText
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertSame
import kotlin.test.assertTrue

class MiniGamePrizePolicyTest {
    /** 글자와 그 UTF-8 바이트를 함께 잰다(가운뎃점 `·` 이 다른 글자로 바뀌어도 잡힌다). */
    private fun assertSameText(expected: String, actual: String, message: String) {
        assertEquals(expected, actual, message)
        assertTrue(expected.encodeToByteArray().contentEquals(actual.encodeToByteArray()), "$message — 바이트가 다르다")
    }

    /** 서버 `ruby_prize_amounts()` = array[20,10,5] · `minigame_prize_quorum()` = 5 (운영 카탈로그 2026-12-18) 와 같은 값. */
    @Test
    fun policyMatchesTheServerValues() {
        assertEquals(listOf(20, 10, 5), MiniGamePrizePolicy.rubyPrizes)
        assertEquals(5, MiniGamePrizePolicy.quorum)
    }

    /** 두 탭은 사본을 들지 않고 정책 하나를 읽는다 — 한 곳만 바꾸면 두 탭이 함께 바뀐다. */
    @Test
    fun bothTabsReadTheOnePolicy() {
        assertSame(MiniGamePrizePolicy.rubyPrizes, GamesMiniGameText.rubyPrizes, "게임 탭이 금액 사본을 들었다")
        assertSame(MiniGamePrizePolicy.rubyPrizes, RankingsText.rubyPrizes, "순위 탭이 금액 사본을 들었다")
        assertEquals(MiniGamePrizePolicy.quorum, GamesMiniGameText.prizeQuorum)
        assertEquals(MiniGamePrizePolicy.quorum, RankingsText.prizeQuorum)
    }

    /** 모으기 전(c-v16-next 8ca2e30d4)의 화면 글자 그대로. 정족수 경계 4·5·6 과 0 을 다 본다. */
    @Test
    fun renderedTextsAreByteIdenticalToBeforeTheMove() {
        for ((tab, caption, chip) in listOf(
            Triple("게임 탭", GamesMiniGameText.prizeCaption, GamesMiniGameText.awardedChip),
            Triple("순위 탭", RankingsText.prizeCaption, RankingsText.awardedChip),
        )) {
            assertSameText("자정에 1·2·3등에게 루비 20·10·5", caption, "$tab 상금 문장")
            assertSameText("루비 +20 받음", chip, "$tab 받음 칩")
        }
        assertSameText("20·10·5", RankingsText.prizeAmounts, "순위 탭 맨 아래 금액")
        val quorum = mapOf(
            0 to "오늘은 아직 아무도 안 했어요 · 5명부터 지급",
            1 to "오늘 1명 참여 · 5명부터 지급",
            4 to "오늘 4명 참여 · 5명부터 지급",
            5 to "오늘 5명 참여 · 지급 조건 충족",
            6 to "오늘 6명 참여 · 지급 조건 충족",
        )
        for ((players, expected) in quorum) {
            assertSameText(expected, GamesMiniGameText.quorumCaption(players), "게임 탭 정족수 $players")
            assertSameText(expected, RankingsText.quorumCaption(players), "순위 탭 정족수 $players")
        }
    }
}
