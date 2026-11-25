// 계약: server-contract.md §3-2 · §3-6 · checkcore-group-layer.md §4-2 · §4-4 (g1) · 화면 자리 layout-B.md(B안) · WBS WP-03 '내비 뼈대'
// 〔판 10 · WP-03〕 그룹 목적지가 **모두** 지금 등록돼 있는지(뒤 WP 가 NavGraph 를 고치지 않고 자기 파일만 바꾸게): 탭 셸(자리표시 조립)에서 하나씩 열어
// ① 자리표시 몸통이 서고 ② 들어간 탭 그래프가 B안 자리(목록 · 상세 · 관리 = 지금 탭, 대화방 = 메시지 탭)이고 ③ 탭 막대 숨김은 대화방만인지 잰다.
package com.yehsung.aingcheck.android.nav

import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.runComposeUiTest
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavDestination.Companion.hierarchy
import androidx.navigation.NavHostController
import androidx.navigation.compose.rememberNavController
import androidx.navigation.toRoute
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w400dp-h800dp-mdpi")
class GroupDestinationsNavTest {
    /** (목적지, 자리표시 제목, 들어갈 탭 그래프, 탭 막대 숨김). */
    private val table: List<Triple<Any, String, Pair<Any, Boolean>>> = listOf(
        Triple(Dest.Groups, "내 그룹", Dest.NowGraph to false),
        Triple(Dest.GroupCreate, "새 그룹 만들기", Dest.NowGraph to false),
        Triple(Dest.GroupFind, "공개 그룹 찾기", Dest.NowGraph to false),
        Triple(Dest.GroupJoin("ABCD1234"), "코드로 들어가기", Dest.NowGraph to false),
        Triple(Dest.GroupDetail("t1"), "그룹", Dest.NowGraph to false),
        Triple(Dest.GroupSettings("t1"), "그룹 설정", Dest.NowGraph to false),
        Triple(Dest.GroupRequests("t1"), "가입 요청", Dest.NowGraph to false),
        Triple(Dest.GroupMembers("t1"), "그룹원", Dest.NowGraph to false),
        Triple(Dest.TeamChat("t1"), "그룹 대화방", Dest.MessagesGraph to true),
        Triple(Dest.TeamRoster("t1"), "우리 팀 전체 명단", Dest.NowGraph to false),
    )

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun everyGroupDestinationIsRegisteredInItsTab() = runComposeUiTest {
        lateinit var nav: NavHostController
        setContent {
            nav = rememberNavController()
            TabsNavHost(nav)
        }
        waitForIdle()
        for ((dest, title, where) in table) {
            val (graph, hidesTabBar) = where
            runOnUiThread { nav.navigate(dest) }
            waitForIdle()
            onNode(hasTestTag("placeholder:$title"), useUnmergedTree = true).assertExists()
            val current = nav.currentDestination!!
            assertTrue("$dest: 목적지가 아니다", current.hasRoute(dest::class))
            assertTrue("$dest: ${graph::class.simpleName} 안이 아니다", current.hierarchy.any { it.hasRoute(graph::class) })
            assertEquals("$dest: 탭 막대 숨김", hidesTabBar, ShellTabBarRules.hidesTabBar(current, ShellTabBarRules.Play()))
        }
    }

    /** 목적지 인자는 저장 상태로 돌아온다(타입 안전 라우트) — 들어가기 코드 · 그룹 id 가 백스택에서 그대로 읽힌다. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun routeArgumentsRoundTripThroughTheBackStack() = runComposeUiTest {
        lateinit var nav: NavHostController
        setContent {
            nav = rememberNavController()
            TabsNavHost(nav)
        }
        waitForIdle()
        runOnUiThread { nav.navigate(Dest.GroupJoin("ABCD1234")) }
        waitForIdle()
        onNode(hasTestTag("placeholder-detail"), useUnmergedTree = true).assertExists()
        runOnUiThread { nav.navigate(Dest.GroupDetail("team-9")) }
        waitForIdle()
        val entry = nav.currentBackStackEntry!!
        assertEquals(Dest.GroupDetail("team-9"), entry.toRoute<Dest.GroupDetail>())
    }
}
