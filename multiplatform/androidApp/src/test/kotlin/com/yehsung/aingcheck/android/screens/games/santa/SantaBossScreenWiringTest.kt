package com.yehsung.aingcheck.android.screens.games.santa

import com.yehsung.aingcheck.core.rules.santa.SantaBossBridge
import com.yehsung.aingcheck.core.stores.me.DrawableCharacterSource
import com.yehsung.aingcheck.core.stores.me.MeContext
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.io.IOException

/**
 * 〔12-22 입력 연결 검토 R1〕 판 화면의 다리 조립([santaBossScreenController])을 **진짜 나 탭 스토어 · 가짜 서버**로 잰다.
 * 스토어 시험(MeSantaBossTest.clearOutlivesTheScreen)은 스토어 함수만 재므로, 화면이 어느 함수를 부르는지는 이 시험이 지킨다.
 *
 * 없으면 어떤 결함이 초록으로 지나가는가:
 *  · 화면 쪽 잡기를 화면 범위(`screenScope.launch { onResult(me.santaBossClear(..)) }`)로 되돌린다 → 첫 요청이 끊긴 뒤
 *    화면을 닫으면 재시도가 사라져 잡은 산타가 서버에 안 남는다 → `clearRetryOutlivesTheClosedScreen`.
 *  · 화면이 조립 함수를 건너뛰고 다리를 따로 만든다 · 앱 어디선가 화면 범위 잡기를 직접 부른다 → `routeBuildsTheBridgeOnlyThroughTheScreenWiring`.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class SantaBossScreenWiringTest {
    private fun state(owned: Boolean, extra: String = "") =
        """{"status":"ok","key":"xmas2026_santa","state":"open","off":false,"character_id":"aing_santa","starts_at":"2026-12-22T18:00:00+09:00",""" +
            """"ends_at":"2027-01-05T00:00:00+09:00","owned":$owned,"tries":1,"needs_update":false,"min_protocol":15,""" +
            """"server_now":"2026-12-23T10:11:12.345+09:00"$extra}"""

    @Test
    fun clearRetryOutlivesTheClosedScreen() = runTest {
        var failNextClear = true
        val h = UiGamesHarness(this) { r ->
            when (r.rpcName) {
                "event_boss_start" -> state(owned = false, extra = ""","token":"t-1","expires_at":"2026-12-23T10:41:12+09:00"""") to 200
                "event_boss_clear" -> if (failNextClear) {
                    failNextClear = false
                    throw IOException("offline")
                } else {
                    state(owned = true) to 200
                }
                "shop_state" -> """{"ruby_balance":30,"characters":[]}""" to 200
                else -> null
            }
        }
        h.signIn()
        val me = MeStore(MeContext(h.sessionStore), h.storeScope, DrawableCharacterSource.of(setOf("aing", "aing_santa")))

        // 판 화면 범위(앱 = rememberCoroutineScope) — 화면이 닫히면 취소된다.
        val screen = Job()
        val screenScope = CoroutineScope(coroutineContext.minusKey(Job) + screen)
        val sent = mutableListOf<String>()
        val controller = santaBossScreenController(me, screenScope, send = { sent += it }, close = {})

        controller.receive("""{"t":"start","req":1}""")
        advanceUntilIdle()
        assertEquals("시작 표를 쥐었다", "t-1", controller.token)

        controller.receive("""{"t":"clear","stats":{"hits":60,"hearts":3,"shots":71,"client_ms":30000}}""")
        runCurrent()
        assertEquals("첫 잡기 요청이 나갔다(망 끊김)", 1, h.server.count("event_boss_clear"))

        // 웹이 '연결이 끊겼어요 · [나가기]' → 사람이 나간다 = 판 화면 범위가 취소된다.
        screen.cancel()
        advanceUntilIdle()

        assertEquals("화면을 닫은 뒤에도 1초 뒤 같은 표로 재시도가 나갔다", 2, h.server.count("event_boss_clear"))
        assertTrue("잡은 산타가 서버 · 상태에 남는다", me.santaBossState?.owned == true)
        assertEquals("답은 그대로 다리에 온다(앱에선 웹뷰가 없으면 버린다)", SantaBossBridge.cleared(status = "ok", owned = true), sent.last())
    }

    @Test
    fun routeBuildsTheBridgeOnlyThroughTheScreenWiring() {
        val root = File("src/main/kotlin")
        val sources = root.walkTopDown().filter { it.isFile && it.extension == "kt" }.toList()
        assertTrue("앱 소스를 못 찾음: ${root.absolutePath}", sources.size > 50)
        val code = sources.associate { it.path to stripComments(it.readText()) }

        // 다리는 한 곳(조립 함수)에서만 만든다 — 클래스 선언은 빼고 센다.
        val builds = code.flatMap { (path, src) -> Regex("""(?<!class )\bSantaBossController\(""").findAll(src).map { path }.toList() }
        assertEquals("다리를 만드는 곳은 santaBossScreenController 하나", 1, builds.size)

        val route = code.entries.single { it.key.endsWith("santa/SantaBossRoute.kt") }.value
        val factory = body(route, "santaBossScreenController")
        assertTrue("조립 함수가 다리를 만든다", factory.contains("SantaBossController("))
        assertTrue("조립 함수의 잡기 = 스토어 수명", factory.contains("santaBossClearDetached("))
        assertTrue("판 화면이 조립 함수를 부른다", body(route, "SantaBossRoute").contains("santaBossScreenController("))

        // 화면 범위로 끊기는 잡기(suspend santaBossClear)를 앱이 직접 부르지 않는다.
        val direct = code.filter { (_, src) -> Regex("""\bsantaBossClear\(""").containsMatchIn(src) }.keys
        assertEquals("앱 소스의 santaBossClear( 직접 호출", emptySet<String>(), direct)
    }

    /** `fun [name](` 의 몸통 — 매개변수 괄호 짝 끝 뒤 첫 '{' 또는 '=' 부터 다음 최상위 선언 앞까지(식 몸통도 받는다). */
    private fun body(code: String, name: String): String {
        val start = Regex("""fun $name\(""").find(code)?.range?.last ?: error("fun $name( 이 없다")
        var depth = 1
        var i = start + 1
        while (i < code.length && depth > 0) {
            when (code[i]) { '(' -> depth++; ')' -> depth-- }
            i++
        }
        val next = Regex("""\n(?:internal |private |@Composable\s*\n)?(?:fun|class|object) """).find(code, i)?.range?.first ?: code.length
        return code.substring(i, next)
    }

    private fun stripComments(src: String): String {
        val out = StringBuilder()
        var i = 0
        var inString = false
        while (i < src.length) {
            val c = src[i]
            if (inString) {
                out.append(c)
                if (c == '\\' && i + 1 < src.length) { out.append(src[i + 1]); i += 2; continue }
                if (c == '"') inString = false
                i++
                continue
            }
            if (c == '"') { inString = true; out.append(c); i++; continue }
            if (src.startsWith("//", i)) { while (i < src.length && src[i] != '\n') i++; continue }
            if (src.startsWith("/*", i)) { val end = src.indexOf("*/", i + 2); i = if (end < 0) src.length else end + 2; continue }
            out.append(c)
            i++
        }
        return out.toString()
    }
}
