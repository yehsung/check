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
import com.yehsung.aingcheck.android.routing.AingTab
import com.yehsung.aingcheck.android.screens.me.MeDestinations
import com.yehsung.aingcheck.core.stores.me.MeDestination
import com.yehsung.aingcheck.feature.phone.routing.PhoneNavRequest
import com.yehsung.aingcheck.feature.phone.routing.PhoneRouteTarget
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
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
            // 〔판 10 · WP-13〕 보이는 라우트(푸시 숨김 — VisibleRoute)는 백스택 항목에서 읽는다: 글자가 있는 다섯만 라우트, 나머지는 null.
            assertEquals("$dest: 보이는 라우트", visibleRoutes[dest], RoutePlans.routeOf(CurrentDest.of(nav.currentBackStackEntry!!)))
        }
    }

    /** 〔WP-13〕 라우트 글자가 있는 그룹 목적지 → 그 라우트(표에 없는 목적지는 null 이어야 한다). */
    private val visibleRoutes: Map<Any, com.yehsung.aingcheck.android.routing.AingRoute> = mapOf(
        Dest.Groups to com.yehsung.aingcheck.android.routing.AingRoute.Groups,
        Dest.GroupJoin("ABCD1234") to com.yehsung.aingcheck.android.routing.AingRoute.GroupInvite("ABCD1234"),
        Dest.GroupDetail("t1") to com.yehsung.aingcheck.android.routing.AingRoute.Group("t1"),
        Dest.GroupRequests("t1") to com.yehsung.aingcheck.android.routing.AingRoute.GroupRequests("t1"),
        Dest.TeamChat("t1") to com.yehsung.aingcheck.android.routing.AingRoute.TeamChat("t1"),
    )

    /**
     * 〔WP-18 검토〕 가입 결과 알림의 안쪽 대상(글자는 아이폰과 같은 `teams` · `team/<id>`)은 셸이 글자로 열지 않는다: 거절 = 지금 탭 뿌리 위 공개 그룹
     * 찾기(글자 없는 계획 — 보이는 라우트 null), 승인 = 지금 탭 뿌리(고르기는 앱 모델). 다른 탭에 있어도 지금 탭으로 간다.
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun joinResultInnerTargetsOpenFindAndNowWithoutLetters() = runComposeUiTest {
        lateinit var nav: NavHostController
        setContent {
            nav = rememberNavController()
            TabsNavHost(nav)
        }
        waitForIdle()
        val navigator = ShellNavigator(nav)
        runOnUiThread { navigator.selectTab(AingTab.ME) }
        waitForIdle()
        runOnUiThread { NavRequests.apply(PhoneNavRequest.Open(PhoneRouteTarget.GroupFind), nav, navigator) }
        waitForIdle()
        assertTrue("공개 그룹 찾기", nav.currentDestination!!.hasRoute(Dest.GroupFind::class))
        assertTrue(navigator.isCurrentTab(AingTab.NOW))
        assertTrue("바로 밑이 지금 탭 뿌리", nav.previousBackStackEntry?.destination?.hasRoute(Dest.NowHome::class) == true)
        assertEquals("글자 없는 목적지 — 보이는 라우트가 아니다", null, RoutePlans.routeOf(CurrentDest.of(nav.currentBackStackEntry!!)))

        runOnUiThread { navigator.selectTab(AingTab.GAMES) }
        waitForIdle()
        runOnUiThread { NavRequests.apply(PhoneNavRequest.Open(PhoneRouteTarget.GroupOnNow("t1")), nav, navigator) }
        waitForIdle()
        assertTrue("지금 탭 뿌리(상세를 열지 않는다)", nav.currentDestination!!.hasRoute(Dest.NowHome::class))
        // 기준선: 같은 글자의 딥링크(`team/<id>`)는 그룹 상세.
        runOnUiThread { NavRequests.apply(PhoneNavRequest.Open(PhoneRouteTarget.Group("t1")), nav, navigator) }
        waitForIdle()
        assertTrue(nav.currentDestination!!.hasRoute(Dest.GroupDetail::class))
    }

    /**
     * 나 탭 '내 그룹' 줄 → 내 그룹 목록은 **지금 탭 스택**에 쌓인다(탭마다 자기 백스택). 나 탭 스택 위에 지금 탭 목적지를 얹으면 탭 막대는 '지금'을
     * 가리키는데 그 화면은 나 탭 스택이 쥐어, 나 탭을 다시 누르면 내 그룹 목록이 되살아나고 뒤로는 나 탭으로 간다.
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun meRowOpensGroupsOnTheNowTabStack() = runComposeUiTest {
        lateinit var nav: NavHostController
        setContent {
            nav = rememberNavController()
            TabsNavHost(nav)
        }
        waitForIdle()
        val navigator = ShellNavigator(nav)
        runOnUiThread { navigator.selectTab(AingTab.ME) }
        waitForIdle()
        assertTrue(nav.currentDestination!!.hasRoute(Dest.MeHome::class))

        val changedTabs = mutableListOf<AingTab>()
        runOnUiThread { MeDestinations.open(MeDestination.Groups, { nav.navigate(it) }, navigator) { changedTabs += it } }
        waitForIdle()
        assertEquals("탭을 옮겼다고 알린다(폰 라우터 고른 탭)", listOf(AingTab.NOW), changedTabs)
        assertTrue("내 그룹 목록", nav.currentDestination!!.hasRoute(Dest.Groups::class))
        assertTrue("탭 막대는 지금 탭", navigator.isCurrentTab(AingTab.NOW))
        assertTrue("나 탭 스택 위에 얹지 않는다 — 바로 밑이 지금 탭 뿌리", nav.previousBackStackEntry?.destination?.hasRoute(Dest.NowHome::class) == true)
        assertFalse(nav.previousBackStackEntry?.destination?.hasRoute(Dest.MeHome::class) == true)

        runOnUiThread { navigator.selectTab(AingTab.ME) }
        waitForIdle()
        assertTrue("나 탭을 누르면 나 탭 뿌리", nav.currentDestination!!.hasRoute(Dest.MeHome::class))

        runOnUiThread { navigator.selectTab(AingTab.NOW) }
        waitForIdle()
        assertTrue("지금 탭으로 돌아오면 그 탭 스택 그대로", nav.currentDestination!!.hasRoute(Dest.Groups::class))
        runOnUiThread { nav.popBackStack() }
        waitForIdle()
        assertTrue("뒤로 = 지금 탭 뿌리", nav.currentDestination!!.hasRoute(Dest.NowHome::class))

        // 나 탭 안 목적지는 그대로 나 탭 스택에 쌓는다(탭을 옮기지 않는다).
        runOnUiThread { navigator.selectTab(AingTab.ME) }
        waitForIdle()
        runOnUiThread { MeDestinations.open(MeDestination.Settings, { nav.navigate(it) }, navigator) { changedTabs += it } }
        waitForIdle()
        assertTrue(nav.currentDestination!!.hasRoute(Dest.Settings::class))
        assertTrue(navigator.isCurrentTab(AingTab.ME))
        assertEquals(listOf(AingTab.NOW), changedTabs)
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
