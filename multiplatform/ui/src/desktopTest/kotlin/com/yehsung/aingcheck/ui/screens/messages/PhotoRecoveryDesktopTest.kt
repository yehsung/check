// 대화 사진이 스스로 돌아오는가 — ① 받는 도중 앱이 뒤로 갔다 왔다 ② 인터넷이 끊겼다 이어졌다 ③ 보관함에서 비워졌다 · 그림으로 못 읽었다.
// 화면에 보이는 사진만, 같은 사진은 한 번만 다시 받고, 끝내 못 받으면 도는 표시가 멈추고 눌러서 다시 받는다. 스토어 쪽은 V9MessagePhotoTest · TeamChatStoreTest.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.MessagesPhotoImageCache
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.core.wire.messages.MessagePhotoText
import com.yehsung.aingcheck.core.wire.models.MessagePhotoAttachment
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import java.awt.image.BufferedImage
import java.io.ByteArrayOutputStream
import javax.imageio.ImageIO
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class PhotoRecoveryDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val png = ByteArrayOutputStream().also { ImageIO.write(BufferedImage(8, 6, BufferedImage.TYPE_INT_RGB), "png", it) }.toByteArray()

    /** 실제 보관함 + 지어낸 받기. [fetch] 를 바꿔 끊김 · 이어짐을 만든다. */
    private inner class Rig(capacity: Int = 60) {
        val asks = LinkedHashMap<String, Int>()
        var fetch: suspend (String) -> ByteArray = { error("끊김") }
        val cache = MessagesPhotoImageCache(capacity)
        private val scope = CoroutineScope(Dispatchers.Unconfined)
        val hooks = MessagesPhotoHooks(
            image = { cache.image(it, OWNER) },
            state = { cache.state(it, OWNER) },
            request = { ask(it) },
            retry = { cache.forget(it); ask(it) },
            open = {},
        )

        private fun ask(path: String) = cache.load(path, OWNER, { body -> scope.launch { body() } }) {
            asks[path] = (asks[path] ?: 0) + 1
            fetch(path)
        }
    }

    private fun photo(index: Int) = MessagePhotoAttachment("$OWNER/0f8fad5b-d9cb-469f-a165-${index.toString().padStart(12, '0')}.jpg", 800, 600)

    private fun ComposeUiTest.showList(rig: Rig, count: Int) = setContent {
        CompositionLocalProvider(LocalDensity provides Density(1f)) {
            AingTheme(dark = false) {
                Box(Modifier.size(390.dp, 600.dp)) {
                    LazyColumn { items((0 until count).toList()) { MessagesPhotoBubble(photo(it), rig.hooks, "m$it", onLongPress = null) } }
                }
            }
        }
    }

    private fun ComposeUiTest.broken() = onAllNodesWithText(MessagePhotoText.unavailable, useUnmergedTree = true).fetchSemanticsNodes().size
    private fun ComposeUiTest.spinning() = onAllNodesWithContentDescription(MessagePhotoText.loadingLabel, useUnmergedTree = true).fetchSemanticsNodes().size

    // ① 없으면: 받는 도중 뒤로 갔다 와 끊긴 사진이 스스로 돌아오지 않는다 — 끝내 못 받는 사진이 계속 돌거나 계속 묻는다.
    @Test
    fun aPhotoCutOffWhileAwayComesBackOnce() = runDesktopComposeUiTest(390, 600) {
        val rig = Rig()
        val gate = CompletableDeferred<ByteArray>()
        rig.fetch = { if (rig.asks[it] == 1) gate.await() else error("또 끊김") }
        showList(rig, 1)
        waitForIdle()
        assertEquals(1, spinning(), "준비: 받는 중이 아니다")
        rig.cache.forgetInterrupted()
        gate.completeExceptionally(IllegalStateException("뒤에 있는 사이 끊김"))
        waitForIdle()
        assertEquals(listOf(2), rig.asks.values.toList(), "한 번만 더 받아야 한다")
        assertEquals(1 to 0, broken() to spinning(), "끝내 못 받았으면 도는 표시가 멈춘다")
        rig.fetch = { png }
        onNodeWithTag(MessagesTags.photoBubble("m0")).performClick()
        waitForIdle()
        assertEquals(0 to 0, broken() to spinning(), "눌렀는데 다시 받지 않았다")
    }

    // ② 없으면: 인터넷이 이어져도 보이는 사진이 '못 보임'으로 남는다 — 또는 안 보이는 사진까지 한꺼번에 받는다.
    @Test
    fun onlyVisiblePhotosComeBackWhenTheNetworkReturns() = runDesktopComposeUiTest(390, 600) {
        val rig = Rig()
        showList(rig, 30)
        waitForIdle()
        val visible = rig.asks.keys.toSet()
        assertTrue(visible.size in 2..10, "준비: 화면에 선 사진 ${visible.size}")
        assertTrue(broken() > 0 && spinning() == 0, "준비: 못 받은 칸이 아니다")
        rig.fetch = { png }
        rig.cache.forgetInterrupted()
        waitForIdle()
        assertEquals(visible.associateWith { 2 }, rig.asks.toMap(), "보이는 것만 한 번씩")
        assertEquals(0 to 0, broken() to spinning())
        rig.cache.forgetInterrupted()
        waitForIdle()
        assertEquals(visible.associateWith { 2 }, rig.asks.toMap(), "이미 받은 사진을 또 받았다")
    }

    // ③ 없으면: 보관함에서 비워진 사진이 보이는 채로 끝없이 돈다.
    @Test
    fun aVisiblePhotoDroppedFromTheCacheIsAskedAgain() = runDesktopComposeUiTest(390, 600) {
        val rig = Rig(capacity = 1)
        rig.fetch = { png }
        showList(rig, 1)
        waitForIdle()
        assertEquals(0 to 0, broken() to spinning(), "준비: 사진이 서지 않았다")
        rig.cache.insert(png, "다른 사진", OWNER)
        waitForIdle()
        assertEquals(listOf(2), rig.asks.values.toList(), "비워진 사진을 다시 받지 않았다")
        assertEquals(0 to 0, broken() to spinning())
    }

    // ③ 없으면: 받았지만 그림으로 못 읽은 사진이 끝없이 돌고, 눌러도 다시 못 받는다(크게 보기도 같다).
    @Test
    fun anUnreadablePhotoStopsSpinningAndCanBeAskedAgain() {
        for (viewer in listOf(false, true)) runDesktopComposeUiTest(390, 600) {
            val rig = Rig()
            rig.fetch = { "그림이 아니다".encodeToByteArray() }
            if (viewer) setContent { AingTheme(dark = false) { MessagesPhotoViewer(photo(0), rig.hooks, saver = null, onClose = {}) } } else showList(rig, 1)
            waitForIdle()
            assertEquals(1, broken(), "크게 보기 $viewer — 못 보인 칸이어야 한다")
            assertEquals(listOf(1), rig.asks.values.toList(), "크게 보기 $viewer — 스스로 되풀이해 물었다")
            rig.fetch = { png }
            onNodeWithTag(if (viewer) MessagesTags.PHOTO_VIEWER_RETRY else MessagesTags.photoBubble("m0"), useUnmergedTree = true).performClick()
            waitForIdle()
            assertEquals(0, broken(), "크게 보기 $viewer — 눌렀는데 다시 받지 않았다")
            assertEquals(listOf(2), rig.asks.values.toList())
        }
    }

    // ---------------------------------------------------------------- 그룹 대화방(실제 스토어 · 실제 화면)

    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    private fun ComposeUiTest.settle(scope: TestScope) {
        repeat(4) {
            waitForIdle()
            scope.testScheduler.advanceUntilIdle()
        }
        waitForIdle()
    }

    // 없으면: 그룹 대화방만 스스로 다시 받지 않거나, 못 읽은 사진이 끝없이 돈다.
    @Test
    fun roomPhotoComesBackAndNeverSpinsForever() = runTest {
        val me = DemoFixtures.DEMO_USER
        val path = "$OWNER/$PEER/0f8fad5b-d9cb-469f-a165-000000000001.jpg"
        val card = """{"user_id":"$PEER","display_name":"가나","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""
        val page = """{"status":"ok","items":[{"message_id":1,"from":$card,"from_deleted":false,"body":null,"photo":{"path":"$path","width":640,"height":480},""" +
            """"created_at":"2026-09-17T04:05:00Z","hidden":false,"hidden_kind":null,"reactions":[],"reply_to":null}],"next":null}"""
        val teams = """{"status":"ok","mode":"group","requests_out":[],"teams":[{"team_id":"g-1","name":"새벽반","role":"member","visibility":"public",
            "join_policy":"open","member_count":4,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",
            "prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0,
            "invite_by_members":false,"admin_managed":false}]}"""
        var online = false
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.override = { r: RecordedRequest ->
            when {
                r.rpcName == ServerModeFixtures.APP_BOOTSTRAP -> ServerModeFixtures.appBootstrapGroup
                r.rpcName == "team_mine" -> teams
                r.rpcName == "team_chat_page" -> page
                r.rpcName == "team_chat_mark_read" -> """{"status":"ok"}"""
                r.rpcName == "team_chat_unread" -> """{"status":"ok","items":[]}"""
                r.rpcName == "list_blocks" -> "[]"
                r.path.endsWith(path) && r.method == "POST" -> """{"signedURL":"/object/sign/team-chat-photos/$path?token=t"}"""
                r.path.endsWith(path) -> "그림이 아니다"
                else -> null
            }
        }
        h.overrideStatus = { r -> if (r.path.endsWith(path) && !online) 500 else null }
        h.signIn(me)
        val groups = GroupsStore(h.context, h.storeScope)
        advanceUntilIdle()
        groups.refresh()
        advanceUntilIdle()
        val store = TeamChatStore(h.context, groups, h.storeScope)
        advanceUntilIdle()
        check(store.gateOpen) { "시험 조립: 대화방 문" }
        fun signs() = h.requests.count { it.path.endsWith(path) && it.method == "POST" }
        runDesktopComposeUiTest(390, 800) {
            setContent {
                CompositionLocalProvider(LocalScreenTicking provides false, LocalDensity provides Density(1f)) {
                    ScreenScene(false, art, Modifier.size(390.dp, 800.dp)) { modifier -> Box(modifier) { TeamChatRoomScreen(store, "g-1", onBack = {}) } }
                }
            }
            fun failed() = onAllNodesWithText(TeamChatText.photoFailed, useUnmergedTree = true).fetchSemanticsNodes().size
            settle(this@runTest)
            assertEquals(1, failed(), "준비: 못 받은 칸이 아니다")
            val one = signs()
            online = true
            store.retryInterruptedPhotos()
            settle(this@runTest)
            assertEquals(one + 1, signs(), "보이는 사진을 한 번 다시 받아야 한다")
            // 받은 것이 그림이 아니다 — 도는 표시로 남지 않고 눌러서 다시 받는다.
            assertEquals(1, failed(), "그림으로 못 읽은 사진이 계속 돈다")
            onNodeWithTag(TeamChatTags.photo(1)).performClick()
            settle(this@runTest)
            assertEquals(one + 2, signs(), "눌렀는데 다시 받지 않았다")
        }
    }

    private companion object {
        const val OWNER = "6f1c2a3b-4d5e-4f60-8a7b-9c0d1e2f3a4b"
        const val PEER = "d0000000-0000-4000-8000-0000000000a1"
    }
}
