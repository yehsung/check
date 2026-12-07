// 계약: server-contract.md §13-6 H · layout-B.md '대결 순위에도 [전체 | 내 그룹] 칩' · followups 'WP-10 합친 뒤'(대결 [전체] 켜기 안내)
//
// 소스 계약: 대결 순위 9종의 절은 [DuelRankScopeBar] 가 켜기 안내를 그렸다고 하면(돌려준 값 true) 순위 목록 · 빈 표 · 불러오는 중을 그리지 않는다 —
// 토큰 · 미니게임 판과 같은 '안내 한 장'. 돌려준 값을 버리는 호출이 하나라도 있으면 그 게임만 안내 아래 빈 표 문구('아직 순위가 없어요')가 겹친다.
// 머리를 갈래마다 그리는 절(테트리스)은 목록을 고르기 전에 [duelRankShowsOptIn] 으로 묻는다. 주석은 걷어 내고 잰다(기억 source-contract-tests-need-comment-stripping).
package com.yehsung.aingcheck.ui.games.duel

import com.yehsung.aingcheck.ui.theme.SwiftStyleComments
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals

class DuelRankOptInCallSiteContractTest {
    private val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
    private val gamesMain = File(mp, "ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/games")

    @Test
    fun everyDuelRankingSectionHidesTheListUnderTheOptInCard() {
        val head = Regex("(?<![A-Za-z.])DuelRankScopeBar\\(")
        val sites = ArrayList<String>()
        val bad = ArrayList<String>()
        gamesMain.walkTopDown().filter { it.isFile && it.name.endsWith(".kt") }.forEach { file ->
            val code = SwiftStyleComments.strip(file.readText())
            for (m in head.findAll(code)) {
                if (code.substring(maxOf(0, m.range.first - 4), m.range.first) == "fun ") continue
                val name = file.relativeTo(gamesMain).invariantSeparatorsPath
                sites += name
                val usesValue = code.substring(maxOf(0, m.range.first - 4), m.range.first) == "if ("
                if (!usesValue && !code.contains("duelRankShowsOptIn(")) bad += name
            }
        }
        assertEquals(9, sites.size, "대결 순위 절 9곳(오목 · 체스 · 테트리스 · 큐브 · 뒤집기 · 길건너 · 알까기 · 마작 · 언덕 1:1): $sites")
        assertEquals(emptyList(), bad, "켜기 안내가 서도 목록을 그리는 절")
    }
}
