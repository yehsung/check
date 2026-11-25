// 계약: server-contract.md §0-3 · §7-3 A · §13-2 ◇34 · checkcore-group-layer.md §2-1 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
package com.yehsung.aingcheck.android.app

import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.android.generated.BuildIdentity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/**
 * 판 머리글 `x-aing-client: android/<versionCode>` 의 조립(K4 — ClientIdentity 한 곳). 켜는 날 문지기는 머리글 없는 비브라우저 요청을 **기본으로
 * 막는다**(§7-3 A) — 조립 자리 하나가 빠뜨리면 그 길(위젯 체크 · FCM 등록 · 탭 스토어)이 그날 멈춘다. 그래서 ① 그릇이 만든 서비스의 값을 재고
 * ② 앱 소스의 **모든** `SupabaseWorkService(` 생성이 `clientHeader` 를 싣는지 주석을 걷고 잰다(새 조립 자리가 생겨도 잡힌다) ③ 머리글이 엔진 ·
 * 클라이언트 설정으로 새지 않는지(그러면 Storage · 실시간 · 서명 URL 에도 실린다) 잰다.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class ClientHeaderWiringTest {
    @Test
    fun containerServiceCarriesTheBuildHeader() {
        val app = ApplicationProvider.getApplicationContext<AingApplication>()
        val container = AppContainer(app)
        assertEquals("android/${BuildIdentity.BUILD}", container.clientIdentity.headerValue)
        // 서버 문지기가 인정하는 모양(§13-2 ◇34 — build = versionCode, 판 10 이면 android/10).
        assertTrue(Regex("^android/[0-9]{1,9}$").matches(container.clientIdentity.headerValue))
        assertEquals(container.clientIdentity.headerValue, container.service.clientHeader)
    }

    @Test
    fun everyServiceConstructionInTheAppPassesClientHeader() {
        val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
        val main = File(mp, "androidApp/src/main")
        val files = main.walkTopDown().filter { it.isFile && it.name.endsWith(".kt") }.toList()
        assertTrue("앱 소스를 못 찾았다(${main.path}) — 시험이 헛돈다", files.size > 50)
        val constructions = ArrayList<Pair<String, String>>()
        for (file in files) {
            val code = stripComments(file.readText())
            for (m in Regex("""(?<![A-Za-z0-9_.])SupabaseWorkService\(""").findAll(code)) {
                val before = code.substring(0, m.range.first)
                if (before.endsWith("class ")) continue
                constructions += file.relativeTo(mp).invariantSeparatorsPath to balancedArgs(code, m.range.last + 1)
            }
        }
        assertTrue("SupabaseWorkService 생성 자리를 하나도 못 찾았다 — 시험이 헛돈다", constructions.isNotEmpty())
        val missing = constructions.filterNot { (_, args) -> Regex("""\bclientHeader\s*=""").containsMatchIn(args) }.map { it.first }
        assertEquals("clientHeader 를 싣지 않은 서비스 생성", emptyList<String>(), missing)
        // 머리글 글자는 서비스(core/net) 한 곳에만 — 앱 소스(엔진 팩토리 · 설정)에 직접 붙이면 /rest/v1 밖으로 샌다.
        val leaks = files.filter { stripComments(it.readText()).contains("x-aing-client") }.map { it.relativeTo(mp).invariantSeparatorsPath }
        assertEquals("앱 소스가 머리글을 직접 붙인다", emptyList<String>(), leaks)
        val service = stripComments(File(mp, "core/net/src/commonMain/kotlin/com/yehsung/aingcheck/core/net/SupabaseWorkService.kt").readText())
        val clientConfig = service.substringAfter("val clientConfig").substringBefore("const val")
        assertTrue("클라이언트 설정(모든 요청)에 머리글이 들어갔다", !clientConfig.contains("clientHeader") && !clientConfig.contains("x-aing-client"))
    }

    /**
     * 〔판 10 · WP-15〕 위젯 체크의 `todo_sync` 는 그릇의 서비스 한 벌(위 [containerServiceCarriesTheBuildHeader] 가 머리글을 잰 `service`)을 탄다 —
     * 위젯 갈래는 HTTP 클라이언트 · 서비스를 따로 만들지 않는다(그러면 머리글이 빠진다). 실제 요청의 머리글은 WidgetTodoToggleTest 가 MockEngine 으로 잰다.
     */
    @Test
    fun widgetTodoSyncRidesTheContainerService() {
        val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
        val container = stripComments(File(mp, "androidApp/src/main/kotlin/com/yehsung/aingcheck/android/app/AppContainer.kt").readText())
        val install = container.substringAfter("fun installWidgetRuntime()", "").substringBefore("\n    }")
        assertTrue("installWidgetRuntime 를 못 찾았다 — 시험이 헛돈다", install.isNotEmpty())
        assertTrue(install, install.contains("WidgetTodoToggle.serviceSync(service)"))
        assertEquals("그릇의 서비스는 한 벌", 1, Regex("""\bval service: SupabaseWorkService\b""").findAll(container).count())
        val widgetDir = File(mp, "androidApp/src/main/kotlin/com/yehsung/aingcheck/android/widget")
        val widgetFiles = widgetDir.walkTopDown().filter { it.isFile && it.name.endsWith(".kt") }.toList()
        assertTrue("위젯 소스를 못 찾았다", widgetFiles.size >= 5)
        val makers = widgetFiles.filter { f ->
            val code = stripComments(f.readText())
            code.contains("HttpClient(") || Regex("""(?<![A-Za-z0-9_.])SupabaseWorkService\(""").containsMatchIn(code)
        }.map { it.name }
        assertEquals("위젯 갈래가 서비스 · HTTP 클라이언트를 따로 만든다", emptyList<String>(), makers)
    }

    /** 여는 괄호 바로 뒤에서 짝이 맞는 닫는 괄호까지(글자 안의 괄호는 건너뛴다). */
    private fun balancedArgs(code: String, start: Int): String {
        var depth = 1
        var i = start
        var inString = false
        while (i < code.length && depth > 0) {
            val c = code[i]
            if (inString) {
                if (c == '\\') i++ else if (c == '"') inString = false
            } else when (c) {
                '"' -> inString = true
                '(' -> depth++
                ')' -> depth--
            }
            i++
        }
        return code.substring(start, (i - 1).coerceAtLeast(start))
    }

    /** 주석 걷기(글자 안의 `//` 는 남긴다 — 기억 source-contract-tests-need-comment-stripping). */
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
