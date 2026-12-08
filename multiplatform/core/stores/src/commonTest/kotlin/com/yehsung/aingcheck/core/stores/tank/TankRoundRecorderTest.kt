// 아잉 탱크 서버 점수 올리기(TankRoundRecorder) — 아이폰 허브의 탱크 갈래(beginRound · recordScore · performSubmit · keepRoundTokenFresh)와 같은 길인지 잰다.
//   판 시작 토큰 → 판 끝 제출 → 순위 새로 고침 · 서버에 'tank' 가 없는 창은 조용히 · 〔판 14〕 막힘(§4-2 묻지 않음 · game_blocked → 막힘 다시 읽기 · §4-3 받은 토큰은 그대로)
//   · 공개 꺼짐 · too_fast 백오프 · 연결 끊김 재시도 · no_token 한 번 되살리기 · 로그아웃 · 판 도중 20분 갈아 끼우기 · 판 모델 고리 · 순위 다시 받기.
//   · 〔12-08〕 못 올린 점수를 기기에 남긴다(허브 인편과 같은 저장소 · 계정별 키 · 30분 TTL) — 다음 실행이 같은 토큰으로 올린다 · 남의 계정 · 공개 꺼짐 · 만료 · 계정 삭제.
package com.yehsung.aingcheck.core.stores.tank

import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.rules.minigame.tank.TankScreenNote
import com.yehsung.aingcheck.core.stores.games.MemoryPrefs
import com.yehsung.aingcheck.core.stores.minigame.GamesMiniGameHub
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardScope
import com.yehsung.aingcheck.core.wire.models.MiniGameStartRoundResponse
import com.yehsung.aingcheck.core.wire.models.MiniGameSubmitScoreResponse
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class TankRoundRecorderTest {
    private class Rig(scope: TestScope, prefs: KeyValueStore? = null, user: String? = "u1") {
        var signedIn = true
        var public = true
        var block: String? = null
        var gen = 1
        var tokenN = 0
        var starts = 0
        var publicChecks = 0
        var blockRefreshes = 0
        var achievements = 0
        val submits = mutableListOf<Pair<Long, String>>()

        /** 판 시작 답(기본 ok + 새 토큰). 던지면 함수 없음 · 연결 끊김. */
        var startAnswer: suspend () -> MiniGameStartRoundResponse = { MiniGameStartRoundResponse("ok", token = "t${++tokenN}") }

        /** 제출 답(차례로 — 다 쓰면 ok). */
        val submitAnswers = ArrayDeque<() -> MiniGameSubmitScoreResponse>()

        val recorder = TankRoundRecorder(
            scope = scope,
            now = { SwiftDate(1_800_000_000.0 + scope.testScheduler.currentTime / 1000.0) },
            sessionGeneration = { gen },
            isSignedIn = { signedIn },
            isPublic = { public },
            refreshPublic = { publicChecks += 1 },
            blockReason = { block },
            refreshBlocks = { blockRefreshes += 1 },
            startRound = {
                starts += 1
                startAnswer()
            },
            submitScore = { score, token ->
                submits += score to token
                (submitAnswers.removeFirstOrNull() ?: { MiniGameSubmitScoreResponse("ok") })()
            },
            afterRecorded = { achievements += 1 },
            store = prefs,
            owner = { user },
        )
    }

    private val savedKey = TankRoundRecorder.pendingKey("u1")

    /** 판 하나를 끝내고 첫 제출을 연결 끊김으로 실패시킨 뒤 앱을 끈다(메모리만 사라진다 — 기기의 것은 남는다). */
    private fun TestScope.finishOfflineThenQuit(prefs: KeyValueStore, score: Int): Rig {
        val first = Rig(this, prefs)
        first.submitAnswers += { throw IllegalStateException("offline") }
        first.recorder.roundStarted()
        advanceUntilIdle()
        first.recorder.roundFinished(score)
        advanceTimeBy(1_000)
        assertEquals(1, first.submits.size)
        first.recorder.reset()
        return first
    }

    @Test
    fun unsentScoreSurvivesARestartAndGoesUpWithTheSameToken() = runTest {
        val prefs = MemoryPrefs()
        finishOfflineThenQuit(prefs, 700_000)
        assertNotNull(prefs.getString(savedKey), "못 올린 점수를 기기에 남긴다")
        advanceTimeBy(60_000)
        val next = Rig(this, prefs)
        next.recorder.flush()
        advanceUntilIdle()
        assertEquals(listOf(700_000L to "t1"), next.submits, "다음 실행이 같은 토큰으로 올린다")
        assertEquals(1, next.publicChecks, "올리기 전에 공개 여부를 새로 묻는다")
        assertEquals(0, next.starts, "새 토큰을 받지 않는다")
        assertEquals(1L, next.recorder.recordedRevision)
        assertNull(prefs.getString(savedKey), "올라가면 기기에서도 지운다")
        // 판 시작 방아쇠도 같은 길이다 — 남은 점수를 먼저 밀고 그다음 새 토큰.
        finishOfflineThenQuit(prefs, 300_000)
        val again = Rig(this, prefs)
        again.recorder.roundStarted()
        advanceUntilIdle()
        assertEquals(listOf(300_000L to "t1"), again.submits)
        assertEquals(1, again.starts)
        assertNull(prefs.getString(savedKey))
    }

    @Test
    fun storedScoreStaysWithItsAccountItsPrivacyAndItsThirtyMinutes() = runTest {
        val prefs = MemoryPrefs()
        finishOfflineThenQuit(prefs, 500_000)
        val other = Rig(this, prefs, user = "u2")
        other.recorder.flush()
        advanceUntilIdle()
        assertTrue(other.submits.isEmpty(), "남의 계정으로는 나가지 않는다")
        assertNotNull(prefs.getString(savedKey))
        val hidden = Rig(this, prefs)
        hidden.public = false
        hidden.recorder.flush()
        advanceUntilIdle()
        assertTrue(hidden.submits.isEmpty(), "공개를 껐으면 올리지 않는다")
        assertNotNull(prefs.getString(savedKey), "끈 동안은 남겨 둔다(허브와 같다)")
        advanceTimeBy(30 * 60_000L)
        val late = Rig(this, prefs)
        late.recorder.flush()
        advanceUntilIdle()
        assertTrue(late.submits.isEmpty(), "30분이 지나면 토큰이 죽었다")
        assertNull(prefs.getString(savedKey), "죽은 점수는 지운다")
    }

    @Test
    fun accountDeletionForgetsTheStoredScore() = runTest {
        val prefs = MemoryPrefs()
        finishOfflineThenQuit(prefs, 200_000)
        assertNotNull(prefs.getString(savedKey))
        GamesMiniGameHub.forgetPendingSubmits("U1", prefs)
        assertNull(prefs.getString(savedKey), "지운 계정의 탱크 점수도 기기에서 지운다")
    }

    @Test
    fun startThenFinishSubmitsWithTheRoundTokenAndAsksForFreshRanks() = runTest {
        val rig = Rig(this)
        rig.recorder.roundStarted()
        advanceUntilIdle()
        assertEquals(1, rig.starts, "판 시작에 minigame_start_round('tank') 한 번")
        assertEquals(1, rig.publicChecks, "공개 여부를 먼저 묻는다")
        assertTrue(rig.recorder.holdsToken)
        rig.recorder.roundFinished(1_300_042)
        advanceUntilIdle()
        assertEquals(listOf(1_300_042L to "t1"), rig.submits, "판 끝에 같은 토큰으로 한 번")
        assertEquals(1L, rig.recorder.recordedRevision, "올라가면 순위를 다시 받는다")
        assertEquals(1, rig.achievements, "일일 미션 재조회")
        assertFalse(rig.recorder.holdsToken)
        assertFalse(rig.recorder.hasPending)
    }

    @Test
    fun serverWithoutTankStaysSilent() = runTest {
        // 운영 미반영 창 ① — start_round 가 "invalid"(목록에 'tank' 없음).
        val rig = Rig(this)
        rig.startAnswer = { MiniGameStartRoundResponse("invalid") }
        rig.recorder.roundStarted()
        advanceUntilIdle()
        rig.recorder.keepFresh()
        advanceUntilIdle()
        assertEquals(1, rig.starts, "거절당한 판에서는 판 도중 다시 묻지 않는다")
        rig.recorder.roundFinished(500_000)
        advanceUntilIdle()
        assertTrue(rig.submits.isEmpty(), "토큰이 없으면 올리지 않는다")
        assertEquals(0L, rig.recorder.recordedRevision)
        assertFalse(rig.recorder.hasPending, "남는 인편 · 재시도 없음(띠 없음)")
        assertEquals(0, rig.blockRefreshes)
        // 운영 미반영 창 ② — 함수 자체가 없다.
        val rig2 = Rig(this)
        rig2.startAnswer = { throw SupabaseWorkServiceError.DatabaseSchemaMissing }
        rig2.recorder.roundStarted()
        advanceUntilIdle()
        rig2.recorder.roundFinished(500_000)
        advanceUntilIdle()
        assertTrue(rig2.submits.isEmpty())
        assertFalse(rig2.recorder.hasPending)
    }

    @Test
    fun gameBlockedAnswerRereadsBlocksAndRecordsNothing() = runTest {
        val rig = Rig(this)
        rig.startAnswer = { MiniGameStartRoundResponse("game_blocked") }
        rig.recorder.roundStarted()
        advanceUntilIdle()
        assertEquals(1, rig.blockRefreshes, "§5 — 거절을 받으면 막힘을 곧바로 다시 읽는다(자물쇠 까닭은 판이 끝난 카드에서)")
        rig.recorder.keepFresh()
        rig.recorder.roundFinished(200_000)
        advanceUntilIdle()
        assertEquals(1, rig.starts)
        assertTrue(rig.submits.isEmpty())
    }

    @Test
    fun blockedGameIsNotAskedButATokenTakenBeforeTheBlockStillCounts() = runTest {
        // §4-2 — 막힌 게임은 묻지 않는다.
        val blocked = Rig(this)
        blocked.block = "‘우리 팀’ 그룹이 막아 둔 게임이에요"
        blocked.recorder.roundStarted()
        advanceUntilIdle()
        blocked.recorder.roundFinished(100_000)
        advanceUntilIdle()
        assertEquals(0, blocked.starts)
        assertTrue(blocked.submits.isEmpty())
        // §4-3 — 판 중에 막혀도 그 판은 끝까지, 막히기 전에 받은 토큰으로 올린다(허브 recordScore 와 같다).
        val mid = Rig(this)
        mid.recorder.roundStarted()
        advanceUntilIdle()
        mid.block = "막힘"
        mid.recorder.roundFinished(100_000)
        advanceUntilIdle()
        assertEquals(listOf(100_000L to "t1"), mid.submits)
    }

    @Test
    fun privateRecordsAreNeverAskedNorSent() = runTest {
        val rig = Rig(this)
        rig.public = false
        rig.recorder.roundStarted()
        advanceUntilIdle()
        rig.recorder.roundFinished(300_000)
        advanceUntilIdle()
        assertEquals(1, rig.publicChecks)
        assertEquals(0, rig.starts)
        assertTrue(rig.submits.isEmpty())
    }

    @Test
    fun tooFastRetriesWithTheSameTokenAfterBackoff() = runTest {
        val rig = Rig(this)
        rig.submitAnswers += { MiniGameSubmitScoreResponse("too_fast") }
        rig.submitAnswers += { MiniGameSubmitScoreResponse("too_fast") }
        rig.recorder.roundStarted()
        advanceUntilIdle()
        rig.recorder.roundFinished(2_000_000)
        advanceUntilIdle()
        assertEquals(listOf(2_000_000L to "t1", 2_000_000L to "t1", 2_000_000L to "t1"), rig.submits)
        assertEquals(1L, rig.recorder.recordedRevision)
        assertEquals(1, rig.starts, "새 토큰을 받지 않는다(받으면 되보낼 토큰이 죽는다)")
    }

    @Test
    fun networkFailureKeepsTheScoreAndANewRoundPushesItBeforeAskingAgain() = runTest {
        val rig = Rig(this)
        repeat(3) { rig.submitAnswers += { throw IllegalStateException("offline") } }
        rig.recorder.roundStarted()
        advanceUntilIdle()
        rig.recorder.roundFinished(700_000)
        advanceTimeBy(5_000)
        assertTrue(rig.recorder.hasPending, "연결이 끊기면 점수를 남긴다")
        advanceUntilIdle()
        assertEquals(List(4) { 700_000L to "t1" }, rig.submits, "백오프(2 · 8 · 30초) 뒤 같은 토큰으로 — 넷째에 올라간다")
        assertEquals(1L, rig.recorder.recordedRevision)
        // 다음 판: 인편이 없으니 새 토큰.
        rig.recorder.roundStarted()
        advanceUntilIdle()
        assertEquals(2, rig.starts)
    }

    @Test
    fun deadTokenIsRevivedOnceWithAFreshToken() = runTest {
        val rig = Rig(this)
        rig.submitAnswers += { MiniGameSubmitScoreResponse("no_token") }
        rig.recorder.roundStarted()
        advanceUntilIdle()
        rig.recorder.roundFinished(400_000)
        advanceUntilIdle()
        assertEquals(listOf(400_000L to "t1", 400_000L to "t2"), rig.submits)
        assertEquals(1L, rig.recorder.recordedRevision)
        // 두 번째 no_token 은 버린다.
        val rig2 = Rig(this)
        repeat(2) { rig2.submitAnswers += { MiniGameSubmitScoreResponse("no_token") } }
        rig2.recorder.roundStarted()
        advanceUntilIdle()
        rig2.recorder.roundFinished(400_000)
        advanceUntilIdle()
        assertEquals(2, rig2.submits.size)
        assertEquals(0L, rig2.recorder.recordedRevision)
        assertFalse(rig2.recorder.hasPending)
    }

    @Test
    fun signOutAndAccountChangeNeverSendTheOldToken() = runTest {
        val rig = Rig(this)
        rig.recorder.roundStarted()
        advanceUntilIdle()
        rig.recorder.reset()
        rig.recorder.roundFinished(100_000)
        advanceUntilIdle()
        assertTrue(rig.submits.isEmpty())
        val rig2 = Rig(this)
        rig2.recorder.roundStarted()
        advanceUntilIdle()
        rig2.gen = 2
        rig2.recorder.roundFinished(100_000)
        advanceUntilIdle()
        assertTrue(rig2.submits.isEmpty(), "세대가 바뀐 토큰은 쓰지 않는다")
    }

    @Test
    fun longRoundSwapsTheTokenAfterTwentyMinutes() = runTest {
        val rig = Rig(this)
        rig.recorder.roundStarted()
        advanceUntilIdle()
        advanceTimeBy(19 * 60_000L)
        rig.recorder.keepFresh()
        advanceUntilIdle()
        assertEquals(1, rig.starts, "20분 전에는 그대로")
        advanceTimeBy(2 * 60_000L)
        rig.recorder.keepFresh()
        advanceUntilIdle()
        assertEquals(2, rig.starts, "20분이 넘으면 갈아 끼운다(서버 TTL 30분 안)")
        rig.recorder.roundFinished(1_900_000)
        advanceUntilIdle()
        assertEquals(listOf(1_900_000L to "t2"), rig.submits)
    }

    @Test
    fun roundThatEndsBeforeTheTokenArrivesTakesThatToken() = runTest {
        val rig = Rig(this)
        val gate = CompletableDeferred<Unit>()
        rig.startAnswer = {
            gate.await()
            MiniGameStartRoundResponse("ok", token = "late")
        }
        rig.recorder.roundStarted()
        advanceUntilIdle()
        rig.recorder.roundFinished(100_000)
        assertTrue(rig.recorder.hasPending)
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf(100_000L to "late"), rig.submits)
        assertEquals(1L, rig.recorder.recordedRevision)
    }

    @Test
    fun playModeCallsTheHooksOncePerRound() = runTest {
        var started = 0
        val finished = mutableListOf<Int>()
        val model = TankPlayModel(seed = { 20261208uL })
        model.onRoundStarted = { started += 1 }
        model.onRoundFinished = { finished += it }
        model.start()
        assertEquals(1, started)
        model.start()
        assertEquals(1, started, "도는 판 위 시작은 아무것도 안 한다")
        model.quit()
        assertEquals(1, finished.size, "그만두기 = 그때까지 깬 판으로 결과 한 번")
        model.quit()
        assertEquals(1, finished.size)
        // 막힌 판은 켜지지 않는다 → 고리도 안 울린다.
        val locked = TankPlayModel(seed = { 1uL }, lockReason = { "막힘" })
        locked.onRoundStarted = { started += 1 }
        locked.start()
        assertEquals(1, started)
        // 결과 알림은 그대로 고리로 간다(시험이 직접 넣는 길).
        model.dispatch(listOf(TankScreenNote.Finished(1_234_567)))
        assertEquals(1_234_567, finished.last())
    }

    @Test
    fun ranksAreFetchedAgainAfterASubmit() = runTest {
        var today = 0
        var winner = 0
        var allTime = 0
        val board = TankBoardModel(
            fetchToday = { today += 1; emptyList() },
            fetchWinner = { winner += 1; null },
            fetchAllTime = { allTime += 1; emptyList() },
        )
        board.loadToday()
        board.refreshAfterSubmit()
        assertEquals(2, today)
        assertEquals(1, winner, "어제 1등은 다시 받지 않는다")
        assertEquals(0, allTime, "[오늘] 을 보는 중이면 역대는 받지 않는다")
        board.select(MiniGameBoardScope.allTime)
        assertEquals(1, allTime)
        board.refreshAfterSubmit()
        assertEquals(2, allTime, "[역대] 를 보는 중이면 역대도 다시")
        board.select(MiniGameBoardScope.today)
        board.refreshAfterSubmit()
        board.select(MiniGameBoardScope.allTime)
        assertEquals(3, allTime, "낡은 역대는 다음 전환이 받는다")
    }
}
