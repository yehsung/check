// 〔판 13 · B04〕 주요 탭 당겨서 새로고침(아이폰 NowTab · MessagesTab · RankingsTab · MeTab `.refreshable` 의 짝).
//  ① 틀 한 벌(AingPullRefresh): 한 번 당기면 한 번 부르고, 끝날 때까지 회전자가 돈다 · 도는 동안 또 당겨도 새로 부르지 않는다 · 없으면 틀도 없다.
//  ② 공용 화면 넷(메시지 목록 · 순위 · 나 탭 · 그룹 목록)이 각자의 스크롤 칸으로 당김을 받는다 — 넘기지 않으면(Windows 플라이아웃 · 스냅숏) 틀이 없다.
//  ③ 그룹 목록은 화면이 직접 잇는다: 문이 열렸으면 당기면 team_mine 을 다시 읽고, 닫혔으면(legacy) 틀이 없다.
// 폰 조립(지금 · 메시지 · 순위 · 나)이 무엇을 다시 읽는지는 기기 시험(PullRefreshTabsDeviceTest)과 조립 계약 시험이 잰다.
package com.yehsung.aingcheck.ui.components

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupListStore
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.rankings.RankingsBoard
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groups.GroupListActions
import com.yehsung.aingcheck.ui.screens.groups.GroupListContent
import com.yehsung.aingcheck.ui.screens.groups.GroupListGate
import com.yehsung.aingcheck.ui.screens.groups.GroupListScreen
import com.yehsung.aingcheck.ui.screens.me.MeHomeScreen
import com.yehsung.aingcheck.core.stores.me.MeStageMood
import com.yehsung.aingcheck.ui.screens.messages.MessagesListScreen
import com.yehsung.aingcheck.ui.screens.rankings.RankingsMyFace
import com.yehsung.aingcheck.ui.screens.rankings.RankingsScreen
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScenes
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class PullToRefreshTabsDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun ComposeUiTest.show(content: @Composable () -> Unit) {
        setContent { ScreenScene(false, art, Modifier) { Box(Modifier.size(380.dp, 900.dp)) { content() } } }
        waitForIdle()
    }

    private fun ComposeUiTest.pull() {
        onNodeWithTag(AingPullRefreshTags.BOX).performTouchInput { swipeDown(startY = top + 10f, endY = top + 700f, durationMillis = 600) }
        waitForIdle()
    }

    private fun ComposeUiTest.hasFrame(): Boolean = onAllNodesWithTag(AingPullRefreshTags.BOX).fetchSemanticsNodes().isNotEmpty()

    private fun ComposeUiTest.spinning(): Boolean = onAllNodes(
        SemanticsMatcher.expectValue(SemanticsProperties.ProgressBarRangeInfo, ProgressBarRangeInfo.Indeterminate), useUnmergedTree = true,
    ).fetchSemanticsNodes().isNotEmpty()

    // ---------------------------------------------------------------- ① 틀

    @Test
    fun onePullOneCallSpinnerUntilDoneAndNoSecondCallWhileBusy() = runComposeUiTest {
        var calls = 0
        val gate = CompletableDeferred<Unit>()
        show {
            AingPullRefresh({ calls++; gate.await() }, Modifier.fillMaxSize()) {
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) { Text("짧은 내용") }
            }
        }
        assertTrue(hasFrame())
        assertTrue(!spinning(), "당기기 전에는 회전자가 없다")
        pull()
        assertEquals(1, calls, "짧은 내용 아래 빈 곳에서 당겨도 한 번 부른다")
        assertTrue(spinning(), "새로 받는 동안 회전자가 돈다")
        pull()
        assertEquals(1, calls, "도는 동안 또 당겨도 새로 부르지 않는다")
        gate.complete(Unit)
        waitForIdle()
        assertTrue(!spinning(), "다 받으면 회전자가 내려간다")
        pull()
        assertEquals(2, calls, "끝난 뒤에는 다시 당겨진다")
    }

    @Test
    fun withoutARefreshThereIsNoFrameAtAll() = runComposeUiTest {
        show {
            AingPullRefresh(null, Modifier.fillMaxSize()) {
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) { Text("내용") }
            }
        }
        assertTrue(!hasFrame(), "넘기지 않으면 틀을 씌우지 않는다(Windows · 스냅숏은 판 12 그대로)")
    }

    // ---------------------------------------------------------------- ② 공용 화면 넷

    /** [screen] 을 당김 있이 · 없이 그려, 있으면 한 번 불리고 없으면 틀이 없음을 본다. */
    private fun checkScreen(name: String, screen: @Composable (onPull: (suspend () -> Unit)?) -> Unit) {
        var calls = 0
        runComposeUiTest {
            show { screen { calls++ } }
            assertTrue(hasFrame(), "$name: 폰이 넘기면 틀이 선다")
            pull()
        }
        assertEquals(1, calls, "$name: 화면의 스크롤 칸이 당김을 받아 한 번 부른다")
        runComposeUiTest {
            show { screen(null) }
            assertTrue(!hasFrame(), "$name: 넘기지 않으면(Windows 플라이아웃) 틀이 없다")
        }
    }

    @Test
    fun messagesListPulls() {
        val store = ScreenScenes.blocked(1)
        checkScreen("메시지 목록") { pull -> MessagesListScreen(store, onOpen = {}, onNewConversation = {}, onMegaphone = {}, onPullRefresh = pull) }
    }

    @Test
    fun rankingsPulls() {
        val store = ScreenScenes.rankings(RankingsBoard.tokens)
        checkScreen("순위") { pull ->
            RankingsScreen(store, me = RankingsMyFace(null, CharacterMood.Plain), scope = rememberCoroutineScope(), onSelectBoard = {}, isPhone = true, onPullRefresh = pull)
        }
    }

    @Test
    fun meTabPulls() {
        val store = ScreenScenes.me()
        checkScreen("나 탭") { pull -> MeHomeScreen(store, MeStageMood.working, open = {}, scope = rememberCoroutineScope(), onPullRefresh = pull) }
    }

    @Test
    fun groupListContentPulls() {
        checkScreen("그룹 목록") { pull ->
            GroupListContent(
                gate = GroupListGate(open = true, entriesOpen = true, suspended = false), rows = emptyList(), pending = emptyList(), teamsMax = 5,
                loadFailed = false, cancelNotice = null, code = rememberTextFieldState(), canEnter = false, onSelect = {}, onCancelRequest = {},
                onRetry = {}, actions = GroupListActions.None, onPullRefresh = pull,
            )
        }
    }

    // ---------------------------------------------------------------- ③ 그룹 목록은 화면이 잇는다

    private val mine = """{"status":"ok","mode":"group","teams":[{"team_id":"g-1","name":"새벽반","role":"owner","visibility":"public",""" +
        """"join_policy":"open","admin_managed":false,"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
        """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0,""" +
        """"invite_by_members":false}],"requests_out":[]}"""

    private fun TestScope.groupList(mode: TestServerMode): Pair<ScreenHarness, GroupListStore> {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = mode
        if (mode == TestServerMode.group) h.override = { r -> if (r.rpcName == "team_mine") mine else null }
        h.signIn()
        val groups = GroupsStore(h.context, h.storeScope)
        advanceUntilIdle()
        groups.refresh()
        advanceUntilIdle()
        return h to GroupListStore(groups)
    }

    @Test
    fun openGroupListRereadsMyGroupsOnPull() = runTest {
        val (h, store) = groupList(TestServerMode.group)
        check(store.groups.isOpen && store.groups.groups.size == 1) { "시험 조립: group 문 · 그룹 하나" }
        var before = -1
        runComposeUiTest {
            show { GroupListScreen(store, GroupListActions.None) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            before = h.requests.count { it.rpcName == "team_mine" }
            assertTrue(hasFrame(), "문이 열린 그룹 목록은 당겨진다")
            pull()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertTrue(!spinning(), "다 읽으면 회전자가 내려간다")
        }
        assertEquals(before + 1, h.requests.count { it.rpcName == "team_mine" }, "당기면 내 그룹(team_mine)을 한 번 더 읽는다")
    }

    @Test
    fun closedGroupListHasNoPull() = runTest {
        val (_, store) = groupList(TestServerMode.legacy)
        runComposeUiTest {
            show { GroupListScreen(store, GroupListActions.None) }
            assertTrue(!hasFrame(), "문이 닫혔으면(legacy) 당기기 없음")
        }
    }
}
