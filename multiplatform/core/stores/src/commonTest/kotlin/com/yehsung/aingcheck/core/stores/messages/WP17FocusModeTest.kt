// 〔판 10 · WP-17〕 폰 집중 켜고 끄기(계약 §3-1 `set_focus_mode(p_on) → {status ok|denied, focus_mode}` · §13-6 A 두 모드 · SF-05 · 가정 A-08).
//  ① 켬 · 끔은 `set_focus_mode` 하나 — 본문 `{"p_on":…}`, 응답 `focus_mode` 가 myFocusMode 의 새 값(서버가 이긴다). profiles PATCH 0회(금지 그물).
//  ② denied → '지금은 집중 모드를 켤(끌) 수 없어요' · 서버가 준 값.  ③ PGRST202 → 스위치 · [끄기] 숨김 · 사유 줄은 "맥에서 끄라"로 돌아간다.
//  ④ 연결 실패 → 값 그대로 + 한 줄.  ⑤ 게이트가 꺼진 조립(Windows)은 부르지 않는다.  ⑥ 그 전에 띄운 집중 GET 의 늦은 답이 새 값을 덮지 않는다.
// 기준선은 언제나 다르게(memory comparison-baseline-must-differ): ok/denied · 함수 있음/없음 · 게이트 켬/끔 · 두 모드.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.testkit.mock.PhoneForbiddenCalls
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class WP17FocusModeTest {
    private val peer = "peer-a"

    private class Rig(val h: StoreHarness, val store: MessagesStore, val focus: FocusReplies) {
        fun toggles(): List<RecordedRequest> = h.storeRequests.filter { it.rpcName == "set_focus_mode" }
        fun profileWrites(): List<RecordedRequest> = h.server.requests.filter { it.path == "/rest/v1/profiles" && it.method != "GET" }
    }

    /** 내 집중 GET 과 set_focus_mode 의 응답(시험이 바꾼다). 〔WP-19〕 서버 문은 [bundle](기본 G06 — `set_focus_mode` 가 실린 묶음). */
    private class FocusReplies(val mode: TestServerMode, var bundle: Int = ServerModeFixtures.FOCUS_BUNDLE) {
        var get: Reply = Reply.Json("""[{"focus_mode":false}]""")
        var getGate: CompletableDeferred<Unit>? = null
        val toggle = ArrayDeque<Reply>()
        fun route(r: RecordedRequest): Reply? = when {
            r.rpcName == ServerModeFixtures.APP_BOOTSTRAP -> Reply.Json(ServerModeFixtures.withServerBundle(ServerModeFixtures.appBootstrap(mode), bundle))
            r.rpcName == "set_focus_mode" -> toggle.removeFirstOrNull() ?: Reply.Json("""{"status":"ok","focus_mode":false}""")
            r.method == "GET" && r.path == "/rest/v1/profiles" && r.query.any { it.first == "select" && it.second == "focus_mode" } ->
                getGate?.let { Reply.Gate(it, get) } ?: get
            else -> null
        }
    }

    private suspend fun TestScope.rig(gate: Boolean = true, mode: TestServerMode = TestServerMode.legacy, bundle: Int = ServerModeFixtures.FOCUS_BUNDLE): Rig {
        val server = MessagesServer().apply { received("a1", peer, 0, unread = false) }
        val focus = FocusReplies(mode, bundle)
        val h = StoreHarness(this) { r -> focus.route(r) ?: server.route(r) }
        h.serverMode = mode
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" }, focusSendGate = gate)
        store.appDidBecomeActive()
        advanceUntilIdle()
        return Rig(h, store, focus)
    }

    @Test
    fun onAndOffGoThroughSetFocusModeOnlyAndTheServerValueWins(): Unit = runTest {
        for (mode in listOf(TestServerMode.legacy, TestServerMode.group)) {
            val r = rig(mode = mode)
            r.store.focusSettingsDidAppear()
            advanceUntilIdle()
            assertEquals(false, r.store.myFocusMode, "설정이 서면 내 집중을 묻는다($mode)")
            assertTrue(r.store.showsFocusModeSwitch, "함수를 모르면 있다고 보고 스위치를 세운다($mode)")

            r.focus.toggle += Reply.Json("""{"status":"ok","focus_mode":true}""")
            r.store.setMyFocusMode(true)
            assertTrue(r.store.isSavingFocusMode, "왕복 동안 스위치를 잠근다")
            advanceUntilIdle()
            assertEquals(true, r.store.myFocusMode)
            assertEquals(true, r.store.focusToggleAvailable)
            assertFalse(r.store.isSavingFocusMode)
            assertEquals("""{"p_on":true}""", r.toggles().last().bodyText)
            // 켜지면 보내기가 막히고, 이 폰에서 끌 수 있으니 '[끄기]' 줄 · '맥에서'를 뺀 문장이다.
            assertEquals(MessagesFocusBlock.myself, r.store.focusBlock(peer))
            assertFalse(r.store.canSend(peer))
            assertTrue(r.store.showsFocusOffAction(peer))
            assertEquals(MessageNoticeText.senderFocusedToggleable, r.store.composerNotice(peer))

            // 대화의 [끄기] — 같은 RPC(p_on false). 응답 값이 새 값이다.
            r.focus.toggle += Reply.Json("""{"status":"ok","focus_mode":false}""")
            r.store.setMyFocusMode(false)
            advanceUntilIdle()
            assertEquals(false, r.store.myFocusMode)
            assertNull(r.store.focusBlock(peer))
            assertFalse(r.store.showsFocusOffAction(peer))
            assertEquals("""{"p_on":false}""", r.toggles().last().bodyText)
            assertEquals(2, r.toggles().size)

            // 서버가 이긴다: 켜 달라 했는데 꺼짐이라 답하면 꺼짐.
            r.focus.toggle += Reply.Json("""{"status":"ok","focus_mode":false}""")
            r.store.setMyFocusMode(true)
            advanceUntilIdle()
            assertEquals(false, r.store.myFocusMode, "응답 focus_mode 를 들이지 않았다")
            assertNull(r.store.focusModeNotice)

            // 금지 그물: profiles 쓰기 0회 · 폰 금지 호출 0.
            assertEquals(emptyList(), r.profileWrites().map { it.key }, "집중을 profiles PATCH 로 썼다")
            assertEquals(emptyList(), r.h.forbiddenCalls())
            assertEquals(emptyList(), r.h.storeRequests.mapNotNull { PhoneForbiddenCalls.violation(it, mode) })
        }
    }

    @Test
    fun deniedSpeaksOneLineAndAdoptsTheServerValue(): Unit = runTest {
        val r = rig()
        r.focus.toggle += Reply.Json("""{"status":"denied","focus_mode":false}""")
        r.store.setMyFocusMode(true)
        advanceUntilIdle()
        assertEquals(MessagesFocusText.deniedOn, r.store.focusModeNotice)
        assertEquals("지금은 집중 모드를 켤 수 없어요", r.store.focusModeNotice)
        assertEquals(false, r.store.myFocusMode)
        assertEquals(true, r.store.focusToggleAvailable, "denied 는 함수가 있다는 답이다")
        // 다음 누름은 문구를 걷고 다시 보낸다(기준선: ok 면 문구 없음).
        r.focus.toggle += Reply.Json("""{"status":"ok","focus_mode":true}""")
        r.store.setMyFocusMode(true)
        assertNull(r.store.focusModeNotice)
        advanceUntilIdle()
        assertEquals(true, r.store.myFocusMode)
        assertNull(r.store.focusModeNotice)
        // 끄다가 거절되면 '끌 수 없어요'.
        r.focus.toggle += Reply.Json("""{"status":"denied","focus_mode":true}""")
        r.store.setMyFocusMode(false)
        advanceUntilIdle()
        assertEquals(MessagesFocusText.deniedOff, r.store.focusModeNotice)
        assertEquals(true, r.store.myFocusMode)
    }

    @Test
    fun missingFunctionHidesTheSwitchAndTheOffButton(): Unit = runTest {
        val r = rig()
        r.focus.get = Reply.Json("""[{"focus_mode":true}]""")
        r.store.focusSettingsDidAppear()
        advanceUntilIdle()
        assertEquals(true, r.store.myFocusMode)
        // 기준선: 함수를 모를 때는 [끄기]가 선다.
        assertTrue(r.store.showsFocusOffAction(peer))
        r.focus.toggle += Reply.missingFunction
        r.store.setMyFocusMode(false)
        advanceUntilIdle()
        assertEquals(false, r.store.focusToggleAvailable)
        assertFalse(r.store.showsFocusModeSwitch, "PGRST202 인데 설정 스위치가 남았다")
        assertFalse(r.store.canToggleFocusMode)
        assertFalse(r.store.showsFocusOffAction(peer), "PGRST202 인데 [끄기]가 남았다")
        assertNull(r.store.focusModeNotice, "숨기기만 한다 — 실패 문구를 세우지 않는다")
        assertEquals(true, r.store.myFocusMode, "값은 그대로")
        // 사유 줄은 판 7 문장("맥에서 집중을 끄면")으로 돌아간다.
        assertEquals(MessageNoticeText.senderFocused, r.store.composerNotice(peer))
        // 다시 눌러도(숨은 단추) 요청이 나가지 않는다.
        r.store.setMyFocusMode(false)
        advanceUntilIdle()
        assertEquals(1, r.toggles().size)
    }

    @Test
    fun failureKeepsTheValueAndSaysSo(): Unit = runTest {
        for (reply in listOf(Reply.serverDown, Reply.Offline, Reply.Json("""{"status":"brand_new_word"}"""))) {
            val r = rig()
            r.store.focusSettingsDidAppear()
            advanceUntilIdle()
            r.focus.toggle += reply
            r.store.setMyFocusMode(true)
            advanceUntilIdle()
            assertEquals(MessagesFocusText.changeFailed, r.store.focusModeNotice, "$reply")
            assertEquals(false, r.store.myFocusMode, "실패인데 값을 바꿨다($reply)")
            assertFalse(r.store.isSavingFocusMode)
            assertTrue(r.store.showsFocusModeSwitch, "실패는 숨김이 아니다($reply)")
            r.store.focusSettingsDidDisappear()
            assertNull(r.store.focusModeNotice, "설정을 떠나면 실패 문구를 걷는다")
        }
    }

    /**
     * 〔판 10 · WP-19〕 `set_focus_mode` 는 서버 묶음 G06 부터다(계약 §10-2) — 서버 문의 `server_bundle` 이 6 미만이면(지금 운영 2) 설정 스위치 · 지금 탭 [집중] ·
     * 대화 [끄기] · 목록 위 [끄기] 가 모두 숨고(한 판정 canToggleFocusMode) 부르지도 않는다. 사유 줄은 판 7 "맥에서 끄라" 문장. 두 모드 다. 기준선 = 6.
     */
    @Test
    fun focusUiWaitsForServerBundle6(): Unit = runTest {
        for (mode in listOf(TestServerMode.legacy, TestServerMode.group)) {
            for (bundle in listOf(1, 2, 5)) {
                val r = rig(mode = mode, bundle = bundle)
                r.focus.get = Reply.Json("""[{"focus_mode":true}]""")
                r.store.focusSettingsDidAppear()
                advanceUntilIdle()
                assertEquals(true, r.store.myFocusMode, "값은 읽는다(맥에서 켠 집중 — 보내기 잠금 재료)")
                assertFalse(r.store.focusFunctionBundled, "$mode · 묶음 $bundle")
                assertFalse(r.store.showsFocusModeSwitch, "G06 전인데 설정 스위치가 섰다($mode · $bundle)")
                assertFalse(r.store.canToggleFocusMode)
                assertFalse(r.store.showsFocusOffAction(peer), "G06 전인데 [끄기]가 섰다($mode · $bundle)")
                assertEquals(MessageNoticeText.senderFocused, r.store.composerNotice(peer), "사유 줄은 판 7 '맥에서' 문장")
                r.store.setMyFocusMode(false)
                advanceUntilIdle()
                assertEquals(0, r.toggles().size, "G06 전 서버에 set_focus_mode 를 불렀다($mode · $bundle)")
            }
            val ready = rig(mode = mode, bundle = ServerModeFixtures.FOCUS_BUNDLE)
            assertTrue(ready.store.focusFunctionBundled)
            assertTrue(ready.store.showsFocusModeSwitch, "G06 인데 스위치가 숨었다($mode)")
        }
    }

    @Test
    fun gateOffAssemblyNeverCallsAndShowsNoSwitch(): Unit = runTest {
        val r = rig(gate = false)
        assertFalse(r.store.showsFocusModeSwitch)
        r.store.setMyFocusMode(true)
        advanceUntilIdle()
        assertEquals(0, r.toggles().size, "게이트가 꺼진 조립(Windows)이 set_focus_mode 를 불렀다")
        // 기준선: 게이트를 켠 조립은 부른다.
        val on = rig(gate = true)
        on.store.setMyFocusMode(true)
        advanceUntilIdle()
        assertEquals(1, on.toggles().size)
    }

    @Test
    fun lateFocusGetDoesNotOverwriteTheToggleAnswer(): Unit = runTest {
        val r = rig()
        val gate = CompletableDeferred<Unit>()
        r.focus.get = Reply.Json("""[{"focus_mode":true}]""")
        r.focus.getGate = gate
        r.store.focusSettingsDidAppear() // 옛 값(켜짐)을 들고 붙잡힌 GET
        runCurrent()
        r.focus.toggle += Reply.Json("""{"status":"ok","focus_mode":false}""")
        r.store.setMyFocusMode(false)
        runCurrent()
        assertEquals(false, r.store.myFocusMode)
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(false, r.store.myFocusMode, "먼저 띄운 GET 의 늦은 답이 켜고 끄기 답을 덮었다")
    }

    @Test
    fun signOutForgetsToggleState(): Unit = runTest {
        val r = rig()
        r.focus.toggle += Reply.missingFunction
        r.store.setMyFocusMode(true)
        advanceUntilIdle()
        assertEquals(false, r.store.focusToggleAvailable)
        r.store.reset()
        assertNull(r.store.focusToggleAvailable, "다음 계정이 앞 계정의 '함수 없음'을 물려받았다")
        assertNull(r.store.focusModeNotice)
        assertFalse(r.store.isSavingFocusMode)
    }
}
