// 계약: server-contract.md §3-2 team_mine.invite · §13-2 ◇38(링크 = 서버 값 그대로) · §5-1 team · WBS WP-08 · 화면 자리 layout-B.md(초대 시트)
// 〔판 10 · WP-08〕 안드로이드 조립 몫: ① 초대 시트 목적지(groupInviteDestination)가 지금 탭 그래프에 시트로 등록돼 있다(지금 탭 카드 [초대] ·
// 상세 [초대하기]가 같은 한 벌) ② 공유 · 복사 문(ACTION_SEND 고르개 · 붙여넣기판) ③ 사라진 그룹 화면 닫기 — 맨 위가 된 화면만 뒤로, 위부터 차례로.
package com.yehsung.aingcheck.android.screens.groups

import android.content.ClipboardManager
import android.content.Intent
import androidx.compose.material3.Text
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.runComposeUiTest
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavDestination.Companion.hierarchy
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.navigation.toRoute
import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.nav.ShellTabBarRules
import com.yehsung.aingcheck.android.nav.TabsNavHost
import kotlinx.serialization.Serializable
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@Serializable internal data object CloseRoot
@Serializable internal data class CloseScreen(val n: Int)

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w400dp-h800dp-mdpi")
class GroupManageEntriesTest {
    /** 초대 시트는 지금 탭 그래프 안의 시트 — 탭 막대는 그대로 · 인자(teamId)는 백스택에서 그대로 읽힌다 · 뒤로 = 아래 화면. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun inviteSheetIsRegisteredInTheNowTab() = runComposeUiTest {
        lateinit var nav: NavHostController
        setContent {
            nav = rememberNavController()
            TabsNavHost(nav)
        }
        waitForIdle()
        runOnUiThread { nav.navigate(Dest.GroupDetail("t1")) }
        waitForIdle()
        runOnUiThread { nav.navigate(groupInviteDestination("t1")) }
        waitForIdle()
        onNode(hasTestTag("placeholder:그룹 초대"), useUnmergedTree = true).assertExists()
        val current = nav.currentDestination!!
        assertTrue(current.hasRoute(GroupManageDest.Invite::class))
        assertTrue("지금 탭 그래프 안", current.hierarchy.any { it.hasRoute(Dest.NowGraph::class) })
        assertFalse("시트는 탭 막대를 숨기지 않는다", ShellTabBarRules.hidesTabBar(current, ShellTabBarRules.Play()))
        assertEquals(GroupManageDest.Invite("t1"), nav.currentBackStackEntry!!.toRoute<GroupManageDest.Invite>())
        runOnUiThread { nav.popBackStack() }
        waitForIdle()
        assertTrue("뒤로 = 그룹 상세", nav.currentDestination!!.hasRoute(Dest.GroupDetail::class))
    }

    /** 공유는 ACTION_SEND 고르개(서버 링크가 든 글 그대로), 복사는 코드만 붙여넣기판에. */
    @Test
    fun invitePortSharesTextAndCopiesCode() {
        val app = ApplicationProvider.getApplicationContext<android.app.Application>()
        val port = AndroidGroupInvitePort(app)
        val text = "아잉체크 ‘새벽반’ 그룹에 초대해요\nhttps://aing-check.vercel.app/g/ABCD2345\n초대 코드 ABCD2345"
        port.share(text)
        val chooser = shadowOf(app).nextStartedActivity
        assertNotNull(chooser)
        assertEquals(Intent.ACTION_CHOOSER, chooser.action)
        @Suppress("DEPRECATION")
        val send = chooser.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)!!
        assertEquals(Intent.ACTION_SEND, send.action)
        assertEquals("text/plain", send.type)
        assertEquals(text, send.getStringExtra(Intent.EXTRA_TEXT))

        port.copy("ABCD2345")
        val clip = app.getSystemService(ClipboardManager::class.java).primaryClip!!
        assertEquals("ABCD2345", clip.getItemAt(0).text.toString())
    }

    /**
     * 그룹이 사라지면(내보내짐 · 해산) 열린 그룹 화면이 모두 닫힌다 — 각 화면은 **자기가 맨 위가 됐을 때만** 뒤로를 부른다.
     * 화면 둘이 쌓여 있을 때 밑 화면이 먼저 뒤로를 부르면 위 화면(남의 목적지)을 꺼내 버린다 — 그러지 않고 위부터 차례로 닫혀 뿌리로 돌아온다.
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun goneScreensCloseTopFirstDownToTheRoot() = runComposeUiTest {
        lateinit var nav: NavHostController
        val gone = mutableStateOf(false)
        val closes = mutableListOf<Int>()
        setContent {
            nav = rememberNavController()
            NavHost(nav, startDestination = CloseRoot) {
                composable<CloseRoot> { Text("뿌리") }
                composable<CloseScreen> { entry ->
                    val n = entry.toRoute<CloseScreen>().n
                    val back = { closes += n; nav.popBackStack(); Unit }
                    LaunchedEffect(gone.value) { if (gone.value) closeWhenOnTop(entry, back)() }
                    Text("화면 $n")
                }
            }
        }
        waitForIdle()
        runOnUiThread {
            nav.navigate(CloseScreen(1))
            nav.navigate(CloseScreen(2))
        }
        waitForIdle()
        assertTrue(nav.currentDestination!!.hasRoute(CloseScreen::class))
        gone.value = true
        mainClock.advanceTimeBy(5_000)
        waitForIdle()
        assertEquals("위(2) → 밑(1) 차례로 한 번씩", listOf(2, 1), closes)
        assertTrue("뿌리로", nav.currentDestination!!.hasRoute(CloseRoot::class))
    }
}
