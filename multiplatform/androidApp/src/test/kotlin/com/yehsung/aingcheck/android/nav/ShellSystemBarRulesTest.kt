// 원본: Sources/CheckMobileKit/Me/MeGachaViews.swift:133·174 @ 3bd04bd (fullScreenCover + .ignoresSafeArea())
//
// 8c 스토어 07 결함: 뽑기 기계 화면 위아래(상태 바 · 내비 막대 자리)에 셸 면 색 띠가 남았다. 셸 여백을 걷는 목적지 표(ShellSystemBarRules)에
// 뽑기 기계가 있는지, 그 밖의 목적지(상점 · 로비 · 나 탭)는 여백을 그대로 받는지, 막대 뒤까지 그리는 화면은 탭 막대도 숨는지 잰다.
package com.yehsung.aingcheck.android.nav

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ShellSystemBarRulesTest {
    @Test
    fun gachaMachineDrawsBehindTheSystemBarsAndNothingElseDoes() {
        assertTrue("뽑기 기계가 셸 여백을 받는다 — 상태 바 · 내비 막대 자리에 띠가 남는다", ShellSystemBarRules.drawsBehindSystemBars(Dest.GachaMachine::class))
        // 〔12-21〕 산타 보스전 판 화면 — 남색 바탕을 막대 뒤까지(웹뷰는 안전 영역 안).
        assertTrue(ShellSystemBarRules.drawsBehindSystemBars(Dest.SantaBoss::class))
        for (route in listOf(Dest.Shop::class, Dest.MeHome::class, Dest.Gomoku::class, Dest.CharacterPicker::class)) {
            assertFalse("$route 가 셸 여백을 잃는다(내용이 상태 바 밑으로 들어간다)", ShellSystemBarRules.drawsBehindSystemBars(route))
        }
        assertFalse(ShellSystemBarRules.drawsBehindSystemBars(null as kotlin.reflect.KClass<*>?))
        for (route in ShellSystemBarRules.edgeToEdge) {
            assertTrue("$route 는 막대 뒤까지 그리는데 탭 막대가 남는다", ShellTabBarRules.hidesTabBar(route, ShellTabBarRules.Play()))
        }
    }

    // 〔판 14 · B44〕 없으면: 끊긴 동안 뽑기 기계 꼭대기(닫기 단추)를 한 줄이 덮거나, 다른 화면에서 한 줄이 안 뜬다.
    @Test
    fun connectionLineOnEveryScreenButTheEdgeToEdgeOnes() {
        assertTrue(ShellSystemBarRules.showsConnectionLine(offline = true, drawsBehindBars = false))
        assertFalse("막대 뒤까지 그리는 화면은 덮지 않는다", ShellSystemBarRules.showsConnectionLine(offline = true, drawsBehindBars = true))
        assertFalse(ShellSystemBarRules.showsConnectionLine(offline = false, drawsBehindBars = false))
    }

    /**
     * 12-07 결정(언덕 1:1 — 판 화면에서는 상태 표시줄 · 내비 막대 자리도 판처럼 어둡게): 판 · 결과일 때만 셸 여백을 걷는다. 로비(판 없음)는
     * 밝은 화면이라 셸 여백을 그대로 받는다(기준선 — 같은 목적지 · 판 상태만 다르다). 다른 판 상태(테트리스 판)는 언덕 목적지를 바꾸지 않는다.
     */
    @Test
    fun hillDuelDrawsBehindTheSystemBarsOnlyDuringAMatch() {
        val playing = ShellTabBarRules.Play(hillDuelMatch = true)
        assertTrue("언덕 1:1 판인데 셸 여백을 받는다 — 어두운 판 위아래에 밝은 띠", ShellSystemBarRules.drawsBehindSystemBars(Dest.HillDuel::class, playing))
        assertFalse("언덕 로비가 셸 여백을 잃는다(내용이 상태 바 밑으로)", ShellSystemBarRules.drawsBehindSystemBars(Dest.HillDuel::class, ShellTabBarRules.Play()))
        assertFalse(ShellSystemBarRules.drawsBehindSystemBars(Dest.HillDuel::class, ShellTabBarRules.Play(tetrisMatch = true)))
        for (route in listOf(Dest.GamesHome::class, Dest.TetrisDuel::class, Dest.MiniGame::class, Dest.Shop::class)) {
            assertFalse("$route 가 언덕 판 상태로 셸 여백을 잃는다", ShellSystemBarRules.drawsBehindSystemBars(route, playing))
        }
        // 막대 뒤까지 그릴 때는 탭 막대도 숨는다(탭 막대 위에 판을 겹쳐 그리지 않게) — 같은 판 상태로.
        for (route in ShellSystemBarRules.playDependent) {
            assertTrue("$route 가 판에서 막대 뒤까지 그리는데 탭 막대가 남는다", ShellTabBarRules.hidesTabBar(route, playing))
        }
    }
}
