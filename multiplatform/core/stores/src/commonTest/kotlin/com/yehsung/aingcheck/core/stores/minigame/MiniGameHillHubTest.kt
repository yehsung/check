// 원본: 없음 — 언덕 드라이브의 **부르는 자리**(허브 → 구동기 → 엔진): 오늘의 코스 씨앗은 허브의 주입 시계(서울 날짜)이고, 앱 내림 · 백그라운드는
// 허브가 판을 얼리며 페달을 놓는다. 구동기만 재는 HillPlayControllerTest 가 못 보는 배선(허브가 씨앗을 안 건네거나 얼림이 구동기를 안 지나는 일)을 막는다.
package com.yehsung.aingcheck.core.stores.minigame

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.minigame.hill.HillCourse
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.stores.games.MemoryPrefs
import com.yehsung.aingcheck.core.stores.games.Reply
import com.yehsung.aingcheck.core.stores.games.StoreHarness
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MiniGameHillHubTest {
    private var tokens = 0

    private fun route(r: RecordedRequest): Reply? = when {
        r.rpcName == "minigame_start_round" -> {
            tokens += 1
            Reply.Json("""{"status":"ok","token":"t$tokens"}""")
        }
        r.rpcName == "minigame_submit_score" -> Reply.Json("""{"status":"ok","best_score":55,"plays":4,"improved":true}""")
        r.rpcName == "minigame_board" || r.rpcName == "minigame_yesterday_winner" -> Reply.Json("[]")
        r.path == "/rest/v1/profiles" && r.method == "GET" -> Reply.Json("""[{"minigame_public":true}]""")
        else -> null
    }

    private suspend fun TestScope.hub(): Pair<StoreHarness, GamesMiniGameHub> {
        val h = StoreHarness(this, prefs = MemoryPrefs(), route = ::route)
        h.signIn()
        val hub = GamesMiniGameHub(h.context)
        hub.phonePauseRules = true
        hub.pauseSleep = { awaitCancellation() }
        return h to hub
    }

    /** 화면을 열면 오늘(주입 시계의 서울 날짜) 코스다 — 데모 시각 2026-09-17 14:05 KST. 기준선: 엔진 기본 씨앗(만든 시각 밀리초 섞임)과 다르다. */
    @Test
    fun openingUsesTodaysCourseFromTheInjectedClock() = runTest {
        val (h, hub) = hub()
        hub.openScreen(MiniGameKind.hill)
        advanceUntilIdle()
        val c = assertNotNull(hub.controller)
        val today = HillCourse.seedForEpochSeconds(h.clock.now().timeIntervalSince1970.toLong())
        assertEquals(20_260_917uL, today, "전제: 데모 시계는 2026-09-17(서울)")
        assertEquals(today, c.hill.seed, "허브가 주입 시계로 코스를 안 건넸다")
        // 다른 날 시계 → 다른 코스(같은 함수 · 다른 입력 — 위 단언이 상수와 우연히 맞는 게 아니다).
        assertEquals(20_260_918uL, HillCourse.seedForEpochSeconds(SwiftDate(h.clock.now().timeIntervalSince1970 + 10 * 3_600).timeIntervalSince1970.toLong()))
    }

    /** 앱 내림(ON_PAUSE) · 백그라운드: 허브가 판을 얼리고 그 길에 페달을 놓는다. 돌아와도 안 밟혀 있다. */
    @Test
    fun resigningReleasesThePedalsThroughTheHub() = runTest {
        val (_, hub) = hub()
        hub.openScreen(MiniGameKind.hill)
        advanceUntilIdle()
        val c = assertNotNull(hub.controller)
        c.setHillPedals(gas = true, brake = true)
        assertEquals(HillGame.Phase.Running, c.hill.phase, "전제: 페달이 판을 켰다")
        assertTrue(c.hill.gasHeld && c.hill.brakeHeld, "전제: 둘 다 밟는 중")
        hub.appWillResignActive()
        assertEquals(MiniGamePauseState.Paused, c.pauseState)
        assertFalse(c.hill.gasHeld || c.hill.brakeHeld, "앱이 내려갔는데 페달이 밟힌 채다")
        hub.sceneDidComeForward()
        assertFalse(c.hill.gasHeld || c.hill.brakeHeld, "돌아오며 옛 누름이 되살아났다")

        c.setHillPedals(gas = false, brake = false)
        hub.togglePause() // [이어하기]
        while (hub.advanceResumeCountdown()) Unit
        assertEquals(MiniGamePauseState.None, c.pauseState)
        c.setHillPedals(gas = true, brake = false)
        assertTrue(c.hill.gasHeld, "기준선: 풀린 뒤 누름은 엔진에 닿는다")
        hub.appDidEnterBackground()
        assertFalse(c.hill.gasHeld, "백그라운드로 갔는데 가속이 밟힌 채다")
    }
}
