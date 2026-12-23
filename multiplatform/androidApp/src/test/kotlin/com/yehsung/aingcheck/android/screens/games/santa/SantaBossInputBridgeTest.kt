// 〔12-22 · 대표 상시 규칙 r_xstqW2MNqxbG · 입력 연결 검토 AND-F3〕 늘 도는 전체 시험 안의 '입력 → 엔진' 시험(안드로이드 앱 쪽 고리).
// 웹 게임 안의 손가락 → 게임 엔진 고리는 SantaBossTouchDeviceTest(에뮬레이터 진짜 터치 · gate-full 기기 단계)와 웹 머리 없는 시험이 잰다.
// 여기는 그다음 고리 — 웹이 `SantaAndroid.post(글)` 을 부르면(웹뷰의 자바 다리 줄기) → 메인으로 옮겨 → 다리(SantaBossController) → 서버 몫 → 웹에 답.
// 하나라도 끊기면 사람이 [도전]·시작·잡기를 눌러도 판이 안 열리거나 잡은 산타가 서버에 안 간다.
package com.yehsung.aingcheck.android.screens.games.santa

import android.os.Looper
import android.webkit.JavascriptInterface
import com.yehsung.aingcheck.core.rules.santa.SantaBoss
import com.yehsung.aingcheck.core.stores.me.SantaBossClearResult
import com.yehsung.aingcheck.core.stores.me.SantaBossStartResult
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class SantaBossInputBridgeTest {
    private class Rig {
        val sent = mutableListOf<String>()
        val starts = mutableListOf<Unit>()
        val clears = mutableListOf<Pair<String, Map<String, Int>>>()
        var closed = 0
        val controller = SantaBossController(
            scope = TestScope(UnconfinedTestDispatcher()),
            state = { null },
            start = { starts += Unit; SantaBossStartResult(ok = true, status = "ok", token = "t-7", tries = 1, owned = false) },
            clear = { token, stats, done -> clears += token to stats; done(SantaBossClearResult("ok", owned = true)) },
            send = { sent += it },
            close = { closed += 1 },
        )
        val bridge = SantaBossJsInterface(controller::receive)

        /** 웹뷰가 하듯 메인 아닌 줄기에서 부른다. */
        fun postFromWebThread(text: String?) {
            val t = Thread { bridge.post(text) }
            t.start()
            t.join()
        }

        fun idleMain() = shadowOf(Looper.getMainLooper()).idle()
    }

    @Test
    fun webMessagesReachTheControllerOnMainAndAnswersGoBack() {
        val r = Rig()
        r.postFromWebThread("""{"t":"ready"}""")
        assertEquals("메인으로 옮기기 전에는 아무것도 안 한다(웹 줄기에서 웹뷰를 부르지 않는다)", emptyList<String>(), r.sent)
        r.idleMain()
        assertTrue("ready → boot(손가락 기기)", r.sent.single().contains(""""platform":"android"""") && r.sent.single().contains(""""touch":true"""))

        // 시작 단추 · 화면 누름 → 웹 start → 서버 시작 → started(같은 req).
        r.postFromWebThread("""{"t":"start","req":7}""")
        r.idleMain()
        assertEquals(1, r.starts.size)
        assertEquals("""{"ok":true,"owned":false,"req":7,"t":"started","tries":1}""", r.sent.last())

        // 잡기 → 시작에서 받은 표로 서버에 · cleared 가 웹으로.
        r.postFromWebThread("""{"t":"clear","stats":{"hits":60,"shots":71}}""")
        r.idleMain()
        assertEquals(listOf("t-7" to mapOf("hits" to 60, "shots" to 71)), r.clears)
        assertEquals("""{"owned":true,"status":"ok","t":"cleared"}""", r.sent.last())

        // [나가기] · ✕ → close → 화면 닫기(한 번).
        r.postFromWebThread("""{"t":"close"}""")
        r.postFromWebThread("""{"t":"close"}""")
        r.idleMain()
        assertEquals(1, r.closed)
    }

    @Test
    fun emptyOrOversizedMessagesAreDropped() {
        val r = Rig()
        r.postFromWebThread(null)
        r.postFromWebThread("""{"t":"ready","pad":"""" + "x".repeat(SantaBossJsInterface.MAX_MESSAGE_CHARS) + "\"}")
        r.idleMain()
        assertEquals(emptyList<String>(), r.sent)
    }

    /** 이 표시가 없으면 웹뷰가 메서드를 웹에 내보이지 않는다 — 웹의 모든 입력(시작 · 잡기 · 닫기)이 앱에 안 온다. 이름도 웹 파일과 같은 'SantaAndroid'. */
    @Test
    fun postIsExposedToTheWebUnderTheBridgeName() {
        val post = SantaBossJsInterface::class.java.getMethod("post", String::class.java)
        assertTrue(post.isAnnotationPresent(JavascriptInterface::class.java))
        assertEquals("SantaAndroid", SantaBoss.androidInterfaceName)
    }

    /** 웹 프로세스가 죽으면 참을 돌려 앱이 꺼지지 않고 판 화면이 닫힌다(C2/AND-F8). 다른 주소로는 가지 않는다. */
    @Test
    fun renderProcessGoneClosesTheScreenInsteadOfCrashing() {
        var gone = 0
        val client = SantaBossWebClient { gone += 1 }
        assertTrue(client.onRenderProcessGone(null, null))
        assertEquals(1, gone)
        assertTrue(client.shouldOverrideUrlLoading(null, null as android.webkit.WebResourceRequest?))
    }
}
