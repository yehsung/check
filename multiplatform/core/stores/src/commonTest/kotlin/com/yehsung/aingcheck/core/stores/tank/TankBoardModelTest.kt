// 원본 없음 — 아잉 탱크 아래 줄 서버 순위(TankBoardModel)를 아이폰 미니게임 화면(ios-tank-1206 a81c8074 `rankings` · `header`)의 글로 잰다.
//  ① 점수 글 = 탱크 것('13번째 판 · 1:23.4' · 0 = '깬 판 없음') — 순위 행 · 어제 1등 · 머리 줄 '최고 …'.
//  ② 서버에 'tank' 가 없을 때(함수 · 표 없음) 오늘 판 = "아직 기록이 없어요"(실패 아님) · 역대 판 = "준비 중"(다시 시도 없음).
//  ③ 그 밖의 실패 = "순위를 불러오지 못했어요"(오늘) · "역대 순위를 불러오지 못했어요"(역대) + 다시 시도.
//  ④ 머리 줄 등수: 오늘 N위 · 순위표를 알고 내가 없으면 '오늘 기록 없음' · 모르면(실패) 없음. 서버 최고는 오늘 · 역대 중 큰 것.
package com.yehsung.aingcheck.core.stores.tank

import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.games.MobileLoadKnowledge
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.models.MiniGameAllTimeEntry
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardEntry
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardScope
import com.yehsung.aingcheck.core.wire.models.MiniGameWinner
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class TankBoardModelTest {
    /** 13번째 판 · 묶음 1:23.4(834 × 0.1초) — 설계서 §8.1 `c × 100000 + (99999 − 묶음 0.1초)`. */
    private val s13 = 13L * 100_000 + (99_999 - 834)
    private val s6 = 6L * 100_000 + (99_999 - 412)

    private fun entry(id: String, score: Long) = MiniGameBoardEntry(id, id.uppercase(), null, score, null, 1)
    private fun ever(id: String, score: Long) = MiniGameAllTimeEntry(id, id.uppercase(), null, score, null, "2026-12-08")

    @Test
    fun scoreTextIsTheTankOne() {
        assertEquals("13번째 판 · 1:23.4", TankBoardText.score(s13))
        assertEquals("깬 판 없음", TankBoardText.score(0))
        assertEquals("최고 13번째 판 · 1:23.4", TankBoardText.bestLine(s13.toInt()))
        assertEquals("최고 깬 판 없음", TankBoardText.bestLine(0))
        assertEquals("tank", TankBoardText.GAME)
    }

    @Test
    fun rowsRankAndServerBest() = runTest {
        val m = TankBoardModel(
            fetchToday = { listOf(entry("a", s13), entry("me", s6)) },
            fetchWinner = { MiniGameWinner("2026-12-07", "a", "A", null, s13, false) },
            fetchAllTime = { listOf(ever("me", s13)) },
        )
        assertNull(m.rankLine("me"), "받기 전에는 머리 줄 등수가 없다")
        m.loadToday()
        assertEquals(2, m.myRank("ME"))
        assertEquals("오늘 2위", m.rankLine("me"))
        assertEquals(GamesMiniGameText.noRankToday, m.rankLine("someone"))
        assertEquals("13번째 판 · 1:23.4", TankBoardText.score(m.board.yesterdayWinner!!.score))
        assertEquals(s6.toInt(), m.serverBest("me"))
        // 게임 고르기 탱크 칸 딱지 — 오늘 순위표의 내 점수(대소문자 무시) · 없는 사람은 null.
        assertEquals(s6.toInt(), m.myTodayBest("ME"))
        assertNull(m.myTodayBest("someone"))
        assertNull(m.myTodayBest(null))
        m.select(MiniGameBoardScope.allTime)
        assertEquals(MiniGameBoardScope.allTime, m.scope)
        assertTrue(m.allTimeLoaded)
        assertEquals(s13.toInt(), m.serverBest("me"), "역대 최고가 더 크면 그것")
    }

    @Test
    fun serverWithoutTankSaysEmptyAndPreparing() = runTest {
        val m = TankBoardModel(
            fetchToday = { throw SupabaseWorkServiceError.DatabaseSchemaMissing },
            fetchWinner = { throw SupabaseWorkServiceError.DatabaseSchemaMissing },
            fetchAllTime = { throw SupabaseWorkServiceError.DatabaseSchemaMissing },
        )
        m.loadToday()
        assertFalse(m.board.failed)
        assertEquals(MobileLoadKnowledge.Placeholder.empty, m.board.placeholder, "함수 없는 서버는 빈 순위(아이폰과 같다)")
        assertEquals(GamesMiniGameText.noRankToday, m.rankLine("me"))
        m.select(MiniGameBoardScope.allTime)
        assertEquals(GamesMiniGameText.allTimeUnavailableCaption, m.allTimeEmptyText)
        assertFalse(m.allTimeShowsRetry)
    }

    @Test
    fun otherFailuresSayFailedWithRetry() = runTest {
        var fail = true
        val m = TankBoardModel(
            fetchToday = { if (fail) throw IllegalStateException("망") else emptyList() },
            fetchWinner = { null },
            fetchAllTime = { if (fail) throw IllegalStateException("망") else emptyList() },
        )
        m.loadToday()
        assertEquals(MobileLoadKnowledge.Placeholder.failed, m.board.placeholder)
        assertNull(m.rankLine("me"), "실패는 머리 줄에 등수를 안 쓴다")
        m.select(MiniGameBoardScope.allTime)
        assertEquals(GamesMiniGameText.allTimeFailedCaption, m.allTimeEmptyText)
        assertTrue(m.allTimeShowsRetry)
        fail = false
        m.loadToday()
        assertEquals(MobileLoadKnowledge.Placeholder.empty, m.board.placeholder)
        assertEquals(GamesMiniGameText.emptyBoard, "아직 기록이 없어요 — 첫 기록의 주인공이 되세요")
        m.loadAllTime()
        assertEquals(GamesMiniGameText.emptyBoard, m.allTimeEmptyText)
    }
}
