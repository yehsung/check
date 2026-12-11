// 원본: Sources/CheckMobileKit/Games/GamesMiniGameScreen.swift `rankings` · `header`(아잉 탱크 갈래) @ ios-tank-1206 a81c8074
//   · 허브 순위 받기(GamesMiniGameHub.loadBoard · performLoadAllTimeBoard)와 같은 3플래그 규약 · 같은 글(GamesMiniGameText).
//
// 아잉 탱크 화면 아래 줄의 **서버 미니게임 순위**(`minigame_board` · `minigame_alltime_board` 의 game 'tank'). 안드로이드 탱크는 공용 미니게임 허브
// (MiniGameKind 넷) 밖의 화면이라 순위 칸만 따로 든다 — 받는 함수 · 정렬 · 빈 자리 판정 · 글자는 허브와 한 벌이다.
//   · 서버에 'tank' 가 아직 없을 수 있다(운영 미반영). 함수 · 표가 없으면(DatabaseSchemaMissing) 오늘 판은 "아직 기록이 없어요", 역대 판은 "준비 중" —
//     그 밖의 실패는 "순위를 불러오지 못했어요" + [다시 시도]. 아이폰과 같은 글이다.
//   · 점수 글은 탱크 것('13번째 판 · 1:23.4' — 아이폰 `MiniGameKind.tank.scoreText` = 코어 [TankScoreText.score]).
//   · 상금이 없다(§8.4) — 어제 1등 행은 그대로 두되 상금 · 정족수 줄은 화면이 숨긴다(아이폰 `showsPrize(.tank) == false`).
package com.yehsung.aingcheck.core.stores.tank

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchMiniGameAllTimeBoard
import com.yehsung.aingcheck.core.net.fetchMiniGameBoard
import com.yehsung.aingcheck.core.net.fetchMiniGameYesterdayWinner
import com.yehsung.aingcheck.core.rules.minigame.tank.TankConst
import com.yehsung.aingcheck.core.rules.minigame.tank.TankScoreText
import com.yehsung.aingcheck.core.rules.text.BlockReportRules
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.minigame.GamesMiniGameBoard
import com.yehsung.aingcheck.core.stores.minigame.GamesMiniGameContext
import com.yehsung.aingcheck.core.stores.minigame.miniGameServiceErrorFacts
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.models.MiniGameAllTimeEntry
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardEntry
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardScope
import com.yehsung.aingcheck.core.wire.models.MiniGameWinner
import com.yehsung.aingcheck.core.wire.models.sortedForMiniGameAllTimeBoard
import com.yehsung.aingcheck.core.wire.models.sortedForMiniGameBoard
import kotlin.coroutines.cancellation.CancellationException

/** 탱크 점수 글(아이폰 `MiniGameKind.tank.scoreText` · `GamesMiniGameText.bestLine(_:kind:)` 와 같은 규칙). */
object TankBoardText {
    /** 서버 표 `minigame_scores.game` 값(아이폰 `MiniGameKind.tank.rawValue`). */
    const val GAME = "tank"

    /** 순위 행 · 어제 1등 점수 — '13번째 판 · 1:23.4'(0 = '깬 판 없음'). */
    fun score(value: Long): String = TankScoreText.score(value.coerceIn(0L, TankConst.maxScore.toLong()).toInt())

    /** 머리 줄 '최고 …'. */
    fun bestLine(best: Int): String = "최고 " + score(best.toLong())
}

/**
 * 탱크 순위 칸. [fetchToday] · [fetchWinner] · [fetchAllTime] 은 받기만(정렬은 [of] 가 허브와 같은 규칙으로) — 시험은 가짜 받기를 넣는다.
 * 계정이 바뀌면 화면이 새로 만든다(화면 하나에 하나 — 열 때마다 받는다).
 */
class TankBoardModel(
    private val fetchToday: suspend () -> List<MiniGameBoardEntry>,
    private val fetchWinner: suspend () -> MiniGameWinner?,
    private val fetchAllTime: suspend () -> List<MiniGameAllTimeEntry>,
    private val isSignedIn: () -> Boolean = { true },
) {
    /** 보는 판 [오늘 | 역대](아이폰 허브 `boardScope` — 앱 실행의 보기 선택, 영속 안 함). */
    var scope: MiniGameBoardScope by mutableStateOf(MiniGameBoardScope.today)
        private set

    /** 오늘 순위(+ 어제 1등). 3플래그 규약은 허브 [GamesMiniGameBoard] 그대로. */
    var board: GamesMiniGameBoard by mutableStateOf(GamesMiniGameBoard())
        private set

    var allTime: List<MiniGameAllTimeEntry> by mutableStateOf(emptyList())
        private set
    var allTimeLoaded: Boolean by mutableStateOf(false)
        private set
    var allTimeLoading: Boolean by mutableStateOf(false)
        private set
    var allTimeFailed: Boolean by mutableStateOf(false)
        private set
    var allTimeUnavailable: Boolean by mutableStateOf(false)
        private set

    /** [역대] 빈 자리 글(실패 → 준비 중 → 불러오는 중 → 아직 없음 — 허브와 같은 순서). */
    val allTimeEmptyText: String get() = GamesMiniGameText.allTimeEmpty(allTimeFailed, allTimeLoaded, allTimeUnavailable)
    val allTimeShowsRetry: Boolean get() = allTimeFailed && !allTimeLoaded

    /** 오늘 내 등수(1부터 · 없으면 null). */
    fun myRank(userID: String?): Int? {
        val me = userID?.lowercase() ?: return null
        val i = board.entries.indexOfFirst { it.userID.lowercase() == me }
        return if (i < 0) null else i + 1
    }

    /** 오늘 순위표의 내 점수(없으면 null) — 게임 고르기 탱크 칸 딱지(아이폰 허브 `myTodayBest(.tank)` 와 같은 뜻). */
    fun myTodayBest(userID: String?): Int? {
        val me = userID?.lowercase() ?: return null
        return board.entries.firstOrNull { it.userID.lowercase() == me }?.bestScore?.coerceIn(0L, TankConst.maxScore.toLong())?.toInt()
    }

    /** 머리 줄 오른쪽 글('오늘 N위' · '오늘 기록 없음' · 모르면 null — 아이폰 `rankLine`). */
    fun rankLine(userID: String?): String? = GamesMiniGameText.rankLine(myRank(userID), board.knowsPlayerCount)

    /** 서버가 아는 내 최고(오늘 · 역대 줄 중 큰 것 — 아이폰 허브가 순위를 받으면 로컬 최고를 올리는 것과 같은 뜻). */
    fun serverBest(userID: String?): Int {
        val me = userID?.lowercase() ?: return 0
        val today = board.entries.filter { it.userID.lowercase() == me }.maxOfOrNull { it.bestScore } ?: 0L
        val ever = allTime.filter { it.userID.lowercase() == me }.maxOfOrNull { it.bestScore } ?: 0L
        return maxOf(today, ever).coerceIn(0L, TankConst.maxScore.toLong()).toInt()
    }

    /** [오늘 | 역대] 전환. 역대로 넘어갈 때 아직 못 받았거나 실패한 채면 받는다(허브 `selectBoardScope` 와 같은 뜻). */
    suspend fun select(next: MiniGameBoardScope) {
        if (next == scope) return
        scope = next
        if (next == MiniGameBoardScope.allTime && (!allTimeLoaded || allTimeFailed)) loadAllTime()
    }

    /** 오늘 순위 + 어제 1등. 두 조회는 독립 실패다. */
    suspend fun loadToday(withWinner: Boolean = true) {
        if (!isSignedIn()) return
        if (!board.loading) board = board.copy(loading = true, failed = false)
        try {
            val entries = fetchToday()
            board = board.copy(entries = entries, loaded = true, loading = false, failed = false)
        } catch (e: Exception) {
            if (e is CancellationException && !AuthErrorRules.isTransport(e)) throw e
            if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) {
                board = board.copy(loading = false)
                return
            }
            // 함수 · 표가 아직 없는 서버('tank' 운영 미반영 창): 실패가 아니라 "아직 기록이 없어요"(허브와 같다).
            board = if (e == SupabaseWorkServiceError.DatabaseSchemaMissing) board.copy(loading = false, loaded = true)
            else board.copy(loading = false, failed = true)
            return
        }
        if (!withWinner) return
        val winner = try {
            fetchWinner()
        } catch (e: Exception) {
            if (e is CancellationException && !AuthErrorRules.isTransport(e)) throw e
            null
        }
        if (board.yesterdayWinner != winner) board = board.copy(yesterdayWinner = winner)
    }

    /**
     * 판이 서버에 올라간 뒤([TankRoundRecorder.recordedRevision] — 허브 performSubmit 꼬리와 같은 자리). 오늘 순위를 다시 받고(어제 1등은 그대로),
     * 역대는 [역대] 를 보고 있을 때만 받는다 — 아니면 낡았다고만 적어 두고 다음 전환이 받는다(허브 `allTimeInvalidation` 과 같은 뜻).
     */
    suspend fun refreshAfterSubmit() {
        loadToday(withWinner = false)
        if (scope == MiniGameBoardScope.allTime) loadAllTime() else allTimeLoaded = false
    }

    /** 역대 순위. 함수가 없으면 "준비 중"(실패 아님 · [다시 시도] 없음), 그 밖은 실패. */
    suspend fun loadAllTime() {
        if (!isSignedIn()) return
        allTimeLoading = true
        val failedBefore = allTimeFailed
        allTimeFailed = false
        try {
            val entries = fetchAllTime()
            allTime = entries
            allTimeLoaded = true
            allTimeUnavailable = false
        } catch (e: Exception) {
            if (e is CancellationException && !AuthErrorRules.isTransport(e)) throw e
            if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) {
                allTimeFailed = failedBefore
                return
            }
            if (BlockReportRules.isMissingFunction(miniGameServiceErrorFacts(e))) {
                allTime = emptyList()
                allTimeUnavailable = true
                allTimeLoaded = true
            } else {
                allTimeFailed = true
            }
        } finally {
            allTimeLoading = false
        }
    }

    companion object {
        /** 앱 배선 — 허브와 같은 문맥 · 같은 받기 함수 · 같은 정렬(game 'tank'). */
        fun of(context: GamesMiniGameContext): TankBoardModel = TankBoardModel(
            fetchToday = {
                context.withSessionRetry { s -> context.service.fetchMiniGameBoard(s.accessToken, TankBoardText.GAME, null) }
                    .sortedForMiniGameBoard(context.collation)
            },
            fetchWinner = { context.withSessionRetry { s -> context.service.fetchMiniGameYesterdayWinner(s.accessToken, TankBoardText.GAME) } },
            fetchAllTime = {
                context.withSessionRetry { s -> context.service.fetchMiniGameAllTimeBoard(s.accessToken, TankBoardText.GAME) }
                    .sortedForMiniGameAllTimeBoard()
            },
            isSignedIn = { context.sessionStore.isSignedIn },
        )
    }
}
