// 〔판 14 · A04 · 대표 #d_L1GVZpIsbMRG〕 처음 쓰는 사람 첫 안내의 알림 두 끝:
// [알림 켜기] = 설명 시트와 같은 권한 창(한 번) · 안내 동안 띄워 둔(그려지지 않은) 시트는 거둔다 — 안내가 닫혀 탭이 서도 또 묻지 않는다.
// [나중에] · [건너뛰기] = 시트 "나중에"와 같은 7일 쉼 · 로그인 유예로 미뤄 둔 시트도 거둔다. 권한 창이 떠 있는 동안에는 시트를 띄우지 않는다.
package com.yehsung.aingcheck.feature.phone.push

import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class FirstRunGuidePushTest {
    private fun TestScope.rig(): PhoneHarness {
        val h = PhoneHarness(this) { r ->
            when (r.rpcName) {
                "message_unread_summary" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
                "message_history_with_pokes", "message_history_with_reads", "message_history" -> Reply.missingFunction
                "gomoku_inbox", "gomoku_lobby", "chess_lobby", "tetris_lobby", "rummy_lobby" -> Reply.missingFunction
                "work_phone_touch" -> Reply.Json("""{"status":"not_working"}""")
                else -> null
            }
        }
        h.pushSystem.status = PhonePushAuthorization.notDetermined
        h.app.push.attach(h.pushSystem)
        h.signIn()
        return h
    }

    private fun PhoneHarness.stamp(): String? = prefs.getString(PhonePushCoordinator.PRIMER_DISMISSED_AT_KEY)

    /** 폼 로그인(새 가입과 같은 길) — 저장 창 유예가 붙는다. */
    private fun TestScope.formSignIn(grace: CompletableDeferred<Unit>): PhoneHarness {
        val h = PhoneHarness(this)
        h.pushSystem.status = PhonePushAuthorization.notDetermined
        h.app.push.credentialPromptGraceSleep = { grace.await() }
        h.app.push.attach(h.pushSystem)
        h.app.start()
        advanceUntilIdle()
        h.tokenReply = Reply.Json("""{"access_token":"${h.jwt(PhoneHarness.ME, "form")}","refresh_token":"r1","user":{"id":"${PhoneHarness.ME}"}}""")
        return h
    }

    // 없으면: 안내 마지막 장에서 [알림 켜기]를 눌렀는데 탭이 서자마자 설명 시트가 또 묻는다(같은 질문 두 번) · 권한 창이 안 뜬다.
    @Test
    fun allowAsksOnceAndWithdrawsTheWaitingSheet() = runTest {
        val h = rig()
        h.app.push.appDidBecomeActive()
        advanceUntilIdle()
        assertTrue(h.app.push.isPrimerPresented, "안내 뒤에서 조정자는 시트를 띄워 둔다(탭이 없어 안 그려진다)")
        h.app.push.guideAllow()
        advanceUntilIdle()
        assertFalse(h.app.push.isPrimerPresented)
        assertEquals(1, h.pushSystem.count("dismissPrimer"), "띄워 둔 시트를 거둔다")
        assertEquals(1, h.pushSystem.count("requestAuthorization"), "설명 시트와 같은 권한 창 한 번")
        assertEquals(PhonePushAuthorization.authorized, h.app.push.authorization)
        assertEquals(1, h.pushSystem.count("register"), "허락이면 토큰을 받으러 간다")
        assertNull(h.stamp(), "고른 것은 '켜기'다 — 7일 쉼을 적지 않는다")
        h.app.push.appDidEnterBackground()
        h.app.push.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(1, h.pushSystem.count("presentPrimer"), "다시 묻지 않는다")
    }

    // 없으면: [나중에] · [건너뛰기] 뒤 탭이 서자마자 시트가 또 뜬다(7일 쉼이 없다).
    @Test
    fun laterRestsSevenDaysLikeTheSheet() = runTest {
        val h = rig()
        h.app.push.appDidBecomeActive()
        advanceUntilIdle()
        assertTrue(h.app.push.isPrimerPresented)
        h.app.push.guideLater()
        assertFalse(h.app.push.isPrimerPresented)
        assertEquals(1, h.pushSystem.count("dismissPrimer"))
        assertNotNull(h.stamp(), "시트 '나중에'와 같은 7일 쉼")
        assertEquals(0, h.pushSystem.count("requestAuthorization"))
        h.app.push.appDidEnterBackground()
        h.clockShift += 6 * 24 * 3600.0
        h.app.push.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(1, h.pushSystem.count("presentPrimer"), "7일 안에는 다시 묻지 않는다")
        h.app.push.appDidEnterBackground()
        h.clockShift += 24 * 3600.0 + 1
        h.app.push.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(2, h.pushSystem.count("presentPrimer"), "7일이 지나면 시트가 다시 묻는다")
    }

    // 없으면: 가입 직후 3초 안에 [건너뛰기]를 누르면(시트가 아직 유예 중) 유예가 끝나는 순간 탭 위로 시트가 뜬다.
    @Test
    fun laterDuringTheSignInGraceCancelsTheDeferredSheet() = runTest {
        val grace = CompletableDeferred<Unit>()
        val h = formSignIn(grace)
        h.app.session.signIn("me@example.invalid", "pw")
        advanceUntilIdle()
        h.app.push.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(PhonePushCoordinator.PrimerDeferral.credentialPromptGrace, h.app.push.primerDeferralState)
        h.app.push.guideLater()
        assertNull(h.app.push.primerDeferralState, "미뤄 둔 시트도 거둔다")
        assertNull(h.app.push.pendingCredentialPromptGrace)
        grace.complete(Unit)
        advanceUntilIdle()
        assertEquals(0, h.pushSystem.count("presentPrimer"))
        assertNotNull(h.stamp())
    }

    // 없으면: 유예 중 [알림 켜기] — 권한 창 위로(또는 뒤에) 시트가 겹친다.
    @Test
    fun allowDuringTheSignInGraceRequestsWithoutAnySheet() = runTest {
        val grace = CompletableDeferred<Unit>()
        val h = formSignIn(grace)
        h.app.session.signIn("me@example.invalid", "pw")
        advanceUntilIdle()
        h.app.push.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(PhonePushCoordinator.PrimerDeferral.credentialPromptGrace, h.app.push.primerDeferralState)
        h.app.push.guideAllow()
        grace.complete(Unit)
        advanceUntilIdle()
        assertEquals(1, h.pushSystem.count("requestAuthorization"))
        assertEquals(0, h.pushSystem.count("presentPrimer"))
        assertEquals(PhonePushAuthorization.authorized, h.app.push.authorization)
    }

    // 없으면: 권한 창이 떠 있는 동안 앱이 앞으로 다시 오면(창이 닫히며 생기는 수명 신호) 아직 '미결정'이라 시트가 그 위에 뜬다.
    @Test
    fun noSheetWhileThePermissionDialogIsUp() = runTest {
        val h = rig()
        h.app.push.appDidBecomeActive()
        advanceUntilIdle()
        val dialog = CompletableDeferred<Unit>()
        h.pushSystem.requestGate = dialog
        val allowing = launch { h.app.push.guideAllow() }
        runCurrent()
        assertTrue(h.app.push.isRequestingAuthorization)
        assertEquals(1, h.pushSystem.count("presentPrimer"))
        h.app.push.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(1, h.pushSystem.count("presentPrimer"), "권한 창이 떠 있는 동안 시트를 띄우지 않는다")
        h.app.push.guideLater()
        assertNull(h.stamp(), "권한 창을 기다리는 중의 '나중에'는 무시(시트 가드와 같다)")
        dialog.complete(Unit)
        allowing.join()
        advanceUntilIdle()
        assertFalse(h.app.push.isRequestingAuthorization)
        assertEquals(PhonePushAuthorization.authorized, h.app.push.authorization)
        assertEquals(1, h.pushSystem.count("presentPrimer"))
    }
}
