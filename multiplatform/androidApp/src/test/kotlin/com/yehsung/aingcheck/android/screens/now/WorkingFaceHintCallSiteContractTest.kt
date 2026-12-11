// 원본: 없음 — 얼굴 규칙 검토(.claude/face-rule-1206/review-android-v13-result.md R-2 · detail F3)가 짚은 시험 빈틈.
//
// 소스 계약: 사진 없는 그룹원의 얼굴은 줄이 실은 착용값(characterHint)으로 캐릭터를 세운다 — 캐릭터 표가 오기 전에도 이니셜로 깜박이지 않게
// (대표 12-06 #d_ZyQZSTg31DEm "목록·대화는 누구든 사진, 크게 보이는 무대는 캐릭터" · 인계 같이-2 · 같이-3).
// 값 시험(WorkingFaceHintTest · NowStoreGroupTest)은 스토어까지만 잰다. 화면 골든은 표를 채운 채 찍어 힌트가 그림을 바꾸지 않는다.
// 그래서 화면 호출 네 곳 — 지금 탭 근무 중 줄 · 전체 명단 두 줄 · 메시지 탭 근무 중 띠 — 이 힌트를 넘기는지 글자로 잰다.
// 주석은 걷어 내고 잰다(기억 source-contract-tests-need-comment-stripping). 호출 수 하한을 둬 못 찾았을 때 빈 목록으로 초록이 되지 않게 한다.
package com.yehsung.aingcheck.android.screens.now

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class WorkingFaceHintCallSiteContractTest {
    private val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))

    /** (자리, 파일, 그 안 함수 이름, 최소 호출 수). */
    private val sites = listOf(
        Site("지금 탭 근무 중 얼굴 줄(B1)", "androidApp/src/main/kotlin/com/yehsung/aingcheck/android/screens/now/NowScreen.kt", "NowWorkingFace", 1),
        Site("전체 명단 줄", "androidApp/src/main/kotlin/com/yehsung/aingcheck/android/screens/now/TeamRosterScreen.kt", "TeamRosterRow", 2),
        Site("메시지 탭 근무 중 띠", "ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/screens/messages/MessagesListScreen.kt", "WorkingStrip", 1),
    )

    private data class Site(val label: String, val path: String, val function: String, val minCalls: Int)

    // 없으면: 네 호출 가운데 하나에서 characterHint 를 지워도 모든 시험이 초록이고, 사진 없는 그룹원이 표가 오기 전 이니셜로 돌아간다.
    @Test
    fun workingRowsRosterAndStripPassTheCharacterHint() {
        for (site in sites) {
            val calls = personAvatarCalls(body(stripComments(File(mp, site.path).readText()), site.function))
            assertTrue("${site.label}: PersonAvatar 호출을 못 찾는다(${calls.size}건 < ${site.minCalls}) — 시험이 아무것도 안 잰다", calls.size >= site.minCalls)
            assertEquals("${site.label}: 착용값 힌트를 안 넘기는 얼굴", emptyList<String>(), calls.filter { "characterHint = " !in it })
        }
    }

    /** 몸통 안 `PersonAvatar(` 호출을 괄호 짝을 세어 통째로 뽑는다(`DeletedPersonAvatar(` 같은 다른 이름은 뺀다). */
    private fun personAvatarCalls(code: String): List<String> {
        val out = ArrayList<String>()
        for (m in Regex("(?<![A-Za-z.])PersonAvatar\\(").findAll(code)) {
            var depth = 0
            var i = m.range.last
            while (i < code.length) {
                if (code[i] == '(') depth++
                if (code[i] == ')' && --depth == 0) break
                i++
            }
            out += code.substring(m.range.first, minOf(i + 1, code.length))
        }
        return out
    }

    /** `fun [name](` 의 몸통 — 매개변수 괄호 짝 끝 다음의 첫 '{' 부터 짝 '}' 까지. */
    private fun body(code: String, name: String): String {
        val start = Regex("fun $name\\(").find(code)?.range?.first ?: error("fun $name( 이 없다")
        var paren = 0
        var p = code.indexOf('(', start)
        while (p < code.length) {
            if (code[p] == '(') paren++
            if (code[p] == ')' && --paren == 0) break
            p++
        }
        val open = code.indexOf('{', p)
        var depth = 0
        var i = open
        while (i < code.length) {
            if (code[i] == '{') depth++
            if (code[i] == '}' && --depth == 0) break
            i++
        }
        return code.substring(open, i + 1)
    }

    /** 주석 걷기(글자 안의 `//` 는 남긴다). */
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
