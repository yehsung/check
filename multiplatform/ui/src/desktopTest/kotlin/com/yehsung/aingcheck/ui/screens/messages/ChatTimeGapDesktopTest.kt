// 〔대표 — 대화방에서 앞 메시지의 시각과 다음 사진이 붙어 보인다〕 실제 화면에 선 줄 사이를 잰다: 윗말에 시각이 보이면 묶음 사이(1:1 = 3 + 7 · 그룹 = 4 + 8),
// 시각이 없는 같은 분 묶음 안은 좁은 그대로(3 · 4). 글 · 이모티콘 · 사진의 아홉 짝을 한 줄로 이어 두 대화방 · 내 말/남의 말 · 두 모드 · 큰 글자(시각 글자도 두 배)마다 잰다.
// 규칙은 core/stores 의 ChatTimeGapTest(되돌리면 둘 다 빨개진다).
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.me.EncodedPhoto
import com.yehsung.aingcheck.core.stores.me.PhotoEncoding
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.conversationMessages
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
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
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class ChatTimeGapDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }
    private val me = DemoFixtures.DEMO_USER

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    /** T 글 · S 이모티콘 · P 사진 — 이어 놓으면 아홉 짝이 한 번씩 나온다. */
    private val kinds = "TTSSPPTPST"

    private fun body(kind: Char): String = when (kind) {
        'T' -> "글이에요"
        'S' -> "[아잉:기쁨]"
        else -> "📷 사진"
    }

    private fun file(index: Int) = "0f8fad5b-d9cb-469f-a165-00000000000$index"

    @Composable
    private fun Frame(dark: Boolean, textScale: Float = 1f, content: @Composable () -> Unit) {
        CompositionLocalProvider(LocalScreenTicking provides false, LocalDensity provides Density(1f, textScale)) {
            ScreenScene(dark, art, Modifier.size(W.dp, H.dp)) { modifier -> Box(modifier) { content() } }
        }
    }

    private fun ComposeUiTest.settle(scope: TestScope) {
        repeat(4) {
            waitForIdle()
            scope.testScheduler.advanceUntilIdle()
        }
        waitForIdle()
    }

    /** 위에서 아래로 놓인 줄들 사이의 빈 칸(dp). */
    private fun ComposeUiTest.gaps(tags: List<String>): List<Float> {
        val bounds = tags.map { onNodeWithTag(it, useUnmergedTree = true).getUnclippedBoundsInRoot() }
        return bounds.zipWithNext { above, below -> (below.top - above.bottom).value }
    }

    private class Case(val mine: Boolean, val timed: Boolean, val dark: Boolean, val textScale: Float) {
        override fun toString() = "내 말 $mine · 시각 $timed · 어두움 $dark · 글자 $textScale"
    }

    private val cases = listOf(true, false).flatMap { mine ->
        listOf(true, false).flatMap { timed -> listOf(true, false).flatMap { dark -> listOf(1f, 2f).map { Case(mine, timed, dark, it) } } }
    }

    private fun assertGaps(expected: List<Float>, actual: List<Float>, at: String) {
        assertEquals(expected.size, actual.size, at)
        assertTrue(expected.zip(actual).all { (e, a) -> kotlin.math.abs(e - a) < 0.51f }, "$at · 바란 칸 $expected · 잰 칸 $actual")
    }

    // ---------------------------------------------------------------- 1:1

    /** 보내기 시험의 서버: 답을 못 주는가([fails]) · 말들이 지금과 같은 분인가([thisMinute]) · 이력에 새로 선 내 말([landed]). */
    private class Sending(val fails: Boolean = true, val thisMinute: Boolean = false, var landed: String? = null)

    /** [timed] 면 말마다 1분씩 벌어져 모두 시각이 보이고, 아니면 모두 같은 분이라 마지막 말에만 보인다. */
    private fun TestScope.direct(mine: Boolean, timed: Boolean, sending: Sending = Sending()): MessagesStore {
        val from = if (mine) me else PEER
        val to = if (mine) PEER else me
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.base))
        fun at(index: Int): Long {
            if (!sending.thisMinute) return BASE + if (timed) index * 60L else index.toLong()
            return h.clock.now().timeIntervalSince1970.toLong() / 60 * 60 + index
        }
        fun row(id: String, text: String, i: Int) =
            """{"id":"$id","from_user":"$from","to_user":"$to","body":"$text","created_at":null,"is_mine":$mine,""" +
                """"peer_user_id":"$PEER","peer_display_name":"민트","peer_avatar_url":null,"created_epoch":${at(i)},"read_by_peer":${if (mine) "true" else "null"},""" +
                """"unread":${if (mine) "null" else "false"},"kind":"message","can_send":true}"""
        fun history() = "[" + (kinds.mapIndexed { i, kind -> row("m-$i", body(kind), i) } + listOfNotNull(sending.landed?.let { row("m-new", it, 20) })).joinToString(",") + "]"
        fun photos() = "[" + kinds.withIndex().filter { it.value == 'P' }.reversed().joinToString(",") { (i, _) ->
            """{"id":"m-$i","from_user":"$from","to_user":"$to","body":"📷 사진","caption":null,"photo_path":"$from/${file(i)}.jpg","photo_width":640,"photo_height":480,""" +
                """"is_megaphone":false,"is_mine":$mine,"created_epoch_ms":${at(i) * 1_000},"created_epoch_us":${at(i) * 1_000_000},"read_by_peer":null,"unread_for_me":false}"""
        } + "]"
        h.serverMode = TestServerMode.group
        h.override = { r: RecordedRequest ->
            when (r.rpcName) {
                "message_history_with_pokes" -> history()
                "message_page" -> photos()
                "send_message" -> """{"status":"ok"}"""
                "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
                "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
                "app_user_directory" -> "[]"
                else -> null
            }
        }
        h.overrideStatus = { r -> if (r.rpcName == "send_message" && sending.fails) 500 else null }
        h.signIn()
        advanceUntilIdle()
        var n = 0
        val store = MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-${++n}" })
        store.photoEncoder = PhotoEncoding { data -> EncodedPhoto(data, 64, 48) }
        store.appDidBecomeActive()
        advanceUntilIdle()
        return store
    }

    // 없으면: 1:1 대화에서 윗말의 시각과 이어 보낸 사진이 붙어 보인다 — 또는 같은 분에 이어 보낸 말까지 벌어진다.
    @Test
    fun directRowsOpenUnderAVisibleTime() = runTest {
        for (c in cases) {
            val store = direct(c.mine, c.timed)
            runDesktopComposeUiTest(W, H) {
                setContent { Frame(c.dark, c.textScale) { ConversationScreen(store, PEER, onBack = {}, isPhone = true) } }
                settle(this@runTest)
                val at = "1:1 · $c"
                assertEquals(3, store.conversationMessages(PEER).count { it.wire.photo != null }, "$at — 준비: 사진이 사진으로 서지 않았다")
                assertGaps(List(kinds.length - 1) { if (c.timed) 10f else 3f }, gaps(kinds.indices.map { MessagesTags.bubble("m-$it") }), at)
            }
        }
    }

    // 없으면: 방금 보낸(아직 이력에 없는) 말이 윗말의 시각에 붙는다 — 또는 그런 줄끼리도 벌어진다.
    @Test
    fun directPendingRowOpensUnderTheLastTime() = runTest {
        val store = direct(mine = true, timed = false)
        runDesktopComposeUiTest(W, H) {
            setContent { Frame(dark = false) { ConversationScreen(store, PEER, onBack = {}, isPhone = true) } }
            settle(this@runTest)
            for (text in listOf("하나 더요", "둘 더요")) {
                store.setDraft(text, PEER)
                assertTrue(store.sendDraft(PEER, isComposing = false), "준비: 보내지지 않았다")
                settle(this@runTest)
            }
            val last = MessagesTags.bubble("m-${kinds.lastIndex}")
            assertGaps(listOf(10f, 3f), gaps(listOf(last, MessagesTags.pending("local-1"), MessagesTags.pending("local-2"))), "보내는 줄")
        }
    }

    // 없으면: 같은 분에 이어 보낼 때마다 새 말이 넓게 섰다가 다 보내지면 좁아져 줄이 튄다 — 못 보낸 줄은 되돌아온 시각에서 벌어진다.
    @Test
    fun directSendingRowDoesNotJumpWhenItLands() = runTest {
        for (fails in listOf(false, true)) {
            val sending = Sending(fails, thisMinute = true)
            val store = direct(mine = true, timed = false, sending)
            runDesktopComposeUiTest(W, H) {
                setContent { Frame(dark = false) { ConversationScreen(store, PEER, onBack = {}, isPhone = true) } }
                settle(this@runTest)
                val last = MessagesTags.bubble("m-${kinds.lastIndex}")
                store.setDraft("이어서요", PEER)
                sending.landed = "이어서요".takeIf { !fails }
                assertTrue(store.sendDraft(PEER, isComposing = false), "준비: 보내지지 않았다")
                waitForIdle()
                assertGaps(listOf(3f), gaps(listOf(last, MessagesTags.pending("local-1"))), "보내는 중(실패할 것 $fails)")
                settle(this@runTest)
                assertEquals(if (fails) 1 else 0, store.pendingOutgoing.size, "준비: 보내기가 끝나지 않았다")
                if (fails) assertGaps(listOf(10f), gaps(listOf(last, MessagesTags.pending("local-1"))), "보내지 못한 줄")
                else assertGaps(listOf(3f), gaps(listOf(last, MessagesTags.bubble("m-new"))), "다 보내진 뒤")
            }
        }
    }

    // ---------------------------------------------------------------- 그룹 대화방

    private val teamMine = """{"status":"ok","mode":"group","requests_out":[],"teams":[
        {"team_id":"g-1","name":"새벽반","role":"member","visibility":"public","join_policy":"open","member_count":4,"member_cap":50,"weekly_goal_hours":40,
         "joined_at":"2026-09-01T03:00:00+00:00","prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},
         "invite":null,"pending_requests":0,"chat_unread":0,"invite_by_members":false,"admin_managed":false}]}"""

    private fun TestScope.room(mine: Boolean, timed: Boolean): TeamChatStore {
        val from = if (mine) me else PEER
        val card = """{"user_id":"$from","display_name":"가나","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""
        val page = """{"status":"ok","items":[""" + kinds.mapIndexed { i, kind ->
            val text = if (kind == 'P') "null" else "\"${body(kind)}\""
            val photo = if (kind == 'P') """{"path":"$PEER/$from/${file(i)}.jpg","width":640,"height":480}""" else "null"
            // 반응 알약이 붙은 말(둘째) 아래도 한 번만 벌어진다.
            val reactions = if (i == 1) """[{"key":"heart","count":2,"mine":false}]""" else "[]"
            val clock = if (timed) "04:0$i:00Z" else "04:05:0${i}Z"
            """{"message_id":${i + 1},"from":$card,"from_deleted":false,"body":$text,"photo":$photo,"created_at":"2026-09-17T$clock",""" +
                """"hidden":false,"hidden_kind":null,"reactions":$reactions,"reply_to":null}"""
        }.joinToString(",") + """],"next":null}"""
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.override = { r: RecordedRequest ->
            when (r.rpcName) {
                ServerModeFixtures.APP_BOOTSTRAP -> ServerModeFixtures.appBootstrapGroup
                "team_mine" -> teamMine
                "team_chat_page" -> page
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[]}"""
                "list_blocks" -> "[]"
                else -> null
            }
        }
        h.signIn(me)
        val groups = GroupsStore(h.context, h.storeScope)
        advanceUntilIdle()
        groups.refresh()
        advanceUntilIdle()
        val store = TeamChatStore(h.context, groups, h.storeScope)
        advanceUntilIdle()
        check(store.gateOpen) { "시험 조립: 대화방 문" }
        return store
    }

    // 없으면: 그룹 대화방에서 윗말의 시각과 이어 보낸 사진이 붙어 보인다.
    @Test
    fun roomRowsOpenUnderAVisibleTime() = runTest {
        for (c in cases) {
            val store = room(c.mine, c.timed)
            runDesktopComposeUiTest(W, H) {
                setContent { Frame(c.dark, c.textScale) { TeamChatRoomScreen(store, "g-1", onBack = {}) } }
                settle(this@runTest)
                val at = "그룹 · $c"
                assertEquals(3, store.rows("g-1").count { it.photo != null }, "$at — 준비: 사진이 사진으로 서지 않았다")
                assertGaps(List(kinds.length - 1) { if (c.timed) 12f else 4f }, gaps(kinds.indices.map { TeamChatTags.bubble(it + 1L) }), at)
            }
        }
    }

    private companion object {
        const val PEER = "d0000000-0000-4000-8000-0000000000a1"
        /** 13:05:00 KST(시험 시계 14:05 와 같은 날 · 분이 막 시작한 때). */
        const val BASE = 1_789_617_900L
        const val W = 390
        const val H = 3_600
    }
}
