// 원본: 맥 Sources/check/SantaBossWindow.swift @ bdf194765(receive — ready · start · clear · close) · 약속 BRIDGE.md §3
package com.yehsung.aingcheck.android.screens.games.santa

import com.yehsung.aingcheck.core.rules.santa.SantaBossState
import com.yehsung.aingcheck.core.rules.santa.SantaBossWire
import com.yehsung.aingcheck.core.stores.me.SantaBossClearResult
import com.yehsung.aingcheck.core.stores.me.SantaBossStartResult
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * 판 화면의 다리 — 웹 글 → 서버 → 웹 답. 표(token)는 화면이 쥐고 웹에 넘기지 않는다 · 마지막 시작의 표로 잡는다 · 표 없이 잡으면 bad_token.
 * 없으면: 웹이 'ready' 뒤에 boot 를 못 받아 첫 화면에 멈춘다 · 시작 실패 낱말이 웹에 안 가 판이 열린다 · 옛 표로 잡아 서버가 거절한다.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class SantaBossControllerTest {
    private class Rig(scope: TestScope) {
        val sent = mutableListOf<String>()
        var closed = 0
        val clears = mutableListOf<Pair<String, Map<String, Int>>>()
        var startResults = ArrayDeque(listOf(
            SantaBossStartResult(ok = true, status = "ok", token = "t-1", tries = 3, owned = false),
            SantaBossStartResult(ok = true, status = "ok", token = "t-2", tries = 4, owned = false),
        ))
        var state: SantaBossState? = SantaBossState(
            SantaBossState.Phase.open, owned = true, tries = 2, endsAt = SantaBossWire.date("2027-01-05T00:00:00+09:00"),
        )
        val controller = SantaBossController(
            scope = scope,
            state = { state },
            start = { startResults.removeFirstOrNull() ?: SantaBossStartResult.failure("game_off") },
            clear = { token, stats, done -> clears += token to stats; done(SantaBossClearResult("ok", owned = true)) },
            send = { sent += it },
            close = { closed += 1 },
        )
    }

    @Test
    fun readySendsBootWithTouchAndUntil() = runTest {
        val r = Rig(this)
        r.controller.receive("""{"t":"ready"}""")
        assertEquals(listOf("""{"owned":true,"platform":"android","t":"boot","touch":true,"tries":2,"until":"1월 4일까지"}"""), r.sent)
    }

    @Test
    fun startThenClearUsesTheLastToken() = runTest {
        val r = Rig(this)
        r.controller.receive("""{"t":"start","req":1}""")
        r.controller.receive("""{"t":"start","req":2}""")
        advanceUntilIdle()
        assertEquals("t-2", r.controller.token)
        r.controller.receive("""{"t":"clear","stats":{"hits":60,"hearts":3,"shots":71,"client_ms":30000}}""")
        advanceUntilIdle()
        assertEquals(listOf("t-2" to mapOf("hits" to 60, "hearts" to 3, "shots" to 71, "client_ms" to 30000)), r.clears)
        assertEquals(
            listOf(
                """{"ok":true,"owned":false,"req":1,"t":"started","tries":3}""",
                """{"ok":true,"owned":false,"req":2,"t":"started","tries":4}""",
                """{"owned":true,"status":"ok","t":"cleared"}""",
            ),
            r.sent,
        )
        // 웹에 가는 글 어디에도 표가 없다.
        assertEquals(0, r.sent.count { "t-1" in it || "t-2" in it })
    }

    @Test
    fun failedStartKeepsNoTokenAndClearWithoutTokenIsBadToken() = runTest {
        val r = Rig(this)
        r.startResults = ArrayDeque(listOf(SantaBossStartResult.failure("game_off")))
        r.controller.receive("""{"t":"start","req":9}""")
        advanceUntilIdle()
        assertNull(r.controller.token)
        r.controller.receive("""{"t":"clear","stats":{}}""")
        advanceUntilIdle()
        assertEquals(
            listOf("""{"ok":false,"req":9,"status":"game_off","t":"started"}""", """{"owned":false,"status":"bad_token","t":"cleared"}"""),
            r.sent,
        )
        assertEquals(emptyList<Pair<String, Map<String, Int>>>(), r.clears)
    }

    /** 없으면: 안드로이드 조립이 14 를 말해 산타 칸 · 줄이 안 서거나 · 번들에 게임 파일이 빠져 남색 빈 화면 · 파일이 바깥 주소를 부른다. */
    @Test
    fun androidAssemblyCarriesTheScreenAndTheSameGameFile() {
        org.junit.Assert.assertTrue(com.yehsung.aingcheck.android.app.AndroidAppConfig.fromBuildConfig().santaBossScreen)
        val file = java.io.File("src/main/assets/${com.yehsung.aingcheck.core.rules.santa.SantaBoss.assetName}")
        org.junit.Assert.assertTrue("게임 파일이 assets 에 없다", file.isFile)
        val html = file.readText()
        org.junit.Assert.assertTrue("다리 이름", "SantaAndroid" in html && "SantaBoss" in html)
        org.junit.Assert.assertFalse("바깥 주소(http) — 웹은 외부 요청 0 이어야 한다", Regex("https?://[A-Za-z]").containsMatchIn(html))
    }

    @Test
    fun closeAndPauseAndUnknown() = runTest {
        val r = Rig(this)
        r.controller.receive("""{"t":"hack"}""")
        r.controller.receive("not json")
        assertEquals(emptyList<String>(), r.sent)
        r.controller.pause()
        assertEquals(listOf("""{"t":"pause"}"""), r.sent)
        r.controller.receive("""{"t":"close"}""")
        assertEquals(1, r.closed)
    }

    /** 〔12-22 입력 연결 검토 AND-F10〕 닫기는 한 번만 — 웹 close 가 두 번 오거나 뒤로와 겹쳐도 목적지를 두 번 빼지 않는다(미션 화면까지 빠졌다). */
    @Test
    fun closeHappensOnlyOnce() = runTest {
        val r = Rig(this)
        r.controller.receive("""{"t":"close"}""")
        r.controller.receive("""{"t":"close"}""")
        r.controller.closeScreen()
        assertEquals(1, r.closed)
    }
}
