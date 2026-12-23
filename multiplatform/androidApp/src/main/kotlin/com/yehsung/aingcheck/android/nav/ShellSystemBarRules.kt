// 원본: Sources/CheckMobileKit/Me/MeGachaViews.swift:133·174 @ 3bd04bd (뽑기 기계 = fullScreenCover + .ignoresSafeArea() — 배경이 상태 바 · 홈 막대 뒤까지 깔린다)
//
// 셸(AingShell)이 목적지 내용에 시스템 막대 몫(상태 바 · 내비 막대 · 탭 막대) 여백을 주지 않는 표 — 그 화면이 **배경을 막대 뒤까지 깔고**
// 내용만 스스로 inset 을 단다(MachineChrome 의 statusBarsPadding). 8c 스토어 07 결함: 셸 여백 때문에 상태 바 · 내비 막대 자리가 남색(셸 면) 띠로 남아
// 보라 배경과 위아래 이음매가 보였다.
// 12-07 언덕 1:1(결정 '판 화면에서는 상태 표시줄 · 내비 막대 자리도 판처럼 어둡게 — 아이폰 판 화면과 같은 느낌'): 밝은 모드에서 어두운 판 위아래에
// 셸 면(밝은 회색) 띠가 남았다. 판 · 결과일 때만(판 상태 [ShellTabBarRules.Play.hillDuelMatch]) 막대 뒤까지 그린다 — 로비는 밝은 화면 그대로 셸 여백을 받는다.
package com.yehsung.aingcheck.android.nav

import androidx.navigation.NavDestination
import androidx.navigation.NavDestination.Companion.hasRoute
import kotlin.reflect.KClass

object ShellSystemBarRules {
    /** 언제나 막대 뒤까지 그리는 목적지. 탭 막대도 숨겨야 한다(ShellTabBarRules — 탭 막대 위에 겹쳐 그리지 않게). */
    val edgeToEdge: List<KClass<*>> = listOf(Dest.GachaMachine::class, Dest.SantaBoss::class)

    /** 판 상태에 따라 막대 뒤까지 그리는 목적지(그때 탭 막대도 숨는다 — ShellTabBarRules 의 같은 판 상태 줄). */
    private val whilePlaying: List<Pair<KClass<*>, (ShellTabBarRules.Play) -> Boolean>> = listOf(
        // 1:1 언덕 드라이브 판 · 결과 — 판 창(HillDuelPalette.window)을 상태 바 · 내비 막대 뒤까지 깐다(HillDuelRoute.hillDuelSystemBars).
        Dest.HillDuel::class to { play -> play.hillDuelMatch },
    )

    /** 판 상태 줄이 있는 목적지(시험이 탭 막대 숨김과 짝을 잰다). */
    val playDependent: List<KClass<*>> get() = whilePlaying.map { it.first }

    fun drawsBehindSystemBars(route: KClass<*>?, play: ShellTabBarRules.Play = ShellTabBarRules.Play()): Boolean =
        route != null && (route in edgeToEdge || whilePlaying.any { (r, on) -> r == route && on(play) })

    /**
     * 〔판 14 · B44〕 '연결 끊김' 한 줄을 위 막대 자리에 둘까 — 끊긴 동안 모든 화면, 다만 막대 뒤까지 그리는 화면(뽑기 기계)은 빼고
     * (셸 여백을 받지 않아 한 줄이 그 화면 꼭대기 — 닫기 단추 — 를 덮는다). [drawsBehindBars] = 지금 목적지의 [drawsBehindSystemBars].
     */
    fun showsConnectionLine(offline: Boolean, drawsBehindBars: Boolean): Boolean = offline && !drawsBehindBars

    /** NavGraph.shellScreen 이 부르는 쪽 — **그 화면의** 목적지(꼭대기가 아니다: 전환 동안 나가는 화면은 제 여백을 지킨다). */
    fun drawsBehindSystemBars(destination: NavDestination?, play: ShellTabBarRules.Play = ShellTabBarRules.Play()): Boolean =
        destination != null && (edgeToEdge.any { destination.hasRoute(it) } || whilePlaying.any { (r, on) -> destination.hasRoute(r) && on(play) })
}
