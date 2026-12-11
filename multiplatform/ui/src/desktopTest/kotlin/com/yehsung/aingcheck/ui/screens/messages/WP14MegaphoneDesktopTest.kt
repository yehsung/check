// 계약: server-contract.md §3-8 · §13-7 (g1) · WBS WP-14 시험(UI 스냅숏 · 고르기 잠금 · 개인 📢 끔 · 칩 · 내리기 권한) · layout-B.md(확성기 그룹 고르기)
//
// 〔판 10 · WP-14〕 데스크톱 오프스크린(java.awt.headless=true) 두 갈래 — 스토어는 ScreenHarness(진짜 세션 + 스텁 서버)로 채우고, 그리기는 그 뒤 값으로만 한다.
//  ① 스냅숏(밝음 — 세 번 그려 같다 · 골든과 같다 · 한 군데 다른 기준선은 다르다). 골든: ui/snapshots/screens/messages/desktop/.
//  ② 화면 짝 게이트: legacy 는 고르기 없음 · group 은 칩 · 하나면 고정 · 잠기면 칩이 안 바뀐다 · 개인이면 [보내기] 꺼짐 + 까닭 · 📢 끔 · 칩 · [내리기].
// 기준선은 언제나 다른 입력이다: 그룹 이름 한 글자 · 역할 owner/member · legacy/group.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.net.SupabaseWorkService
import com.yehsung.aingcheck.core.rules.text.MegaphoneText
import com.yehsung.aingcheck.core.session.SessionStore
import com.yehsung.aingcheck.core.stores.messages.MegaphoneHost
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.wire.SupabaseSession
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** 장면 재료: 판 10 확성기 응답(G05 초안 모양)으로 채운 메시지 스토어. */
@OptIn(ExperimentalCoroutinesApi::class)
internal object WP14Scenes {
    const val ME = DemoFixtures.DEMO_USER
    private const val BASE_US = (1_789_621_500L - 3_600) * 1_000_000

    private class Host(private val store: SessionStore) : MegaphoneHost {
        override val session: SupabaseSession? get() = store.session
        override val sessionGeneration: Int get() = store.sessionGeneration
        override val service: SupabaseWorkService get() = store.service
        override suspend fun <T> withSessionRetry(operation: suspend (SupabaseSession) -> T): T = store.withSessionRetry(operation)
        override var rubyBalance: Long? = 100
    }

    fun group(id: String, name: String, role: String = "member"): String =
        """{"team_id":"$id","name":"$name","role":"$role","visibility":"public","join_policy":"open","admin_managed":false,"member_count":6,""" +
            """"member_cap":50,"weekly_goal_hours":20,"invite":null,"pending_requests":0,"chat_unread":0}"""

    fun feedRow(id: String, minutesAgo: Long, team: String?, name: String = "민트", sender: String? = "d0000000-0000-4000-8000-0000000000a1", deleted: Boolean = false): String {
        val us = BASE_US + 3_600_000_000L - minutesAgo * 60_000_000L
        return """{"megaphone_id":"$id","sender_id":${sender?.let { "\"$it\"" } ?: "null"},"sender_display_name":"$name","sender_avatar_url":null,""" +
            """"body":"이번 주 금요일 회식 장소 정해졌어요","recipients":6,"is_mine":false,"created_epoch_ms":${us / 1000},"created_epoch_us":$us,""" +
            """"from_deleted":$deleted,"team_id":${team?.let { "\"$it\"" } ?: "null"}}"""
    }

    private fun info(team: String?): String {
        val n = when (team) { "g-1" -> 14; "g-2" -> 5; else -> 41 }
        val tail = if (team != null) ""","team_id":"$team","team_cooldown_seconds":300,"team_cooldown_remaining_seconds":0""" else ""
        return """{"status":"ok","enabled":true,"price":30,"cooldown_seconds":600,"cooldown_remaining_seconds":0,"global_cooldown_seconds":0,""" +
            """"global_cooldown_remaining_seconds":0,"recipients":$n,"max_length":197,"ruby_balance":100$tail}"""
    }

    fun store(
        mode: TestServerMode = TestServerMode.group,
        groups: List<String>? = null,
        select: String? = null,
        feed: List<String>? = null,
        lockPending: Boolean = false,
        /** 입력칸에 든 글(시트의 칸은 스토어 초안에서 선다) — [보내기] 판정이 빈 글 탓이 아니게. */
        draft: String? = null,
    ): MessagesStore {
        lateinit var store: MessagesStore
        runTest {
            val teamMine = groups?.let { """{"status":"ok","mode":"group","teams":[${it.joinToString(",")}],"requests_out":[]}""" }
            val h = ScreenHarness(this, DemoFixtures(DemoFixtures.base))
            h.serverMode = mode
            h.override = { r ->
                when (r.rpcName) {
                    "megaphone_info" -> info(Regex("\"p_team_id\":\"([^\"]+)\"").find(r.bodyText)?.groupValues?.get(1))
                    "megaphone_feed" -> "[" + feed.orEmpty().joinToString(",") + "]"
                    // 결과 모름(응답 해석 실패) — 요청 id 를 쥔 채 남는다.
                    "send_megaphone" -> "not json"
                    ServerModeFixtures.TEAM_MINE -> teamMine
                    else -> null
                }
            }
            h.signIn()
            advanceUntilIdle()
            if (select != null) h.session.selectGroup(select)
            store = MessagesStore(h.context, h.storeScope, ScreenTestCollation, megaphoneHost = Host(h.session))
            store.megaphone.open()
            advanceUntilIdle()
            if (feed != null) {
                store.megaphoneFeed.open()
                advanceUntilIdle()
            }
            draft?.let { store.megaphone.setDraft(it) }
            if (lockPending) {
                store.megaphone.setDraft("안녕")
                store.megaphone.requestSend()
                store.megaphone.confirmSend()
                advanceUntilIdle()
            }
        }
        return store
    }

    val twoGroups = { second: String -> listOf(group("g-1", "소마 15기"), group("g-2", second, role = "owner")) }
}

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class WP14MegaphoneDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun frame(heightDp: Int, content: @Composable () -> Unit): @Composable () -> Unit = {
        CompositionLocalProvider(LocalScreenTicking provides false) {
            ScreenScene(false, art, Modifier.size(W.dp, heightDp.dp)) { modifier ->
                Box(modifier.background(AingTheme.colors.background)) { content() }
            }
        }
    }

    private fun sheet(store: MessagesStore): @Composable () -> Unit = frame(SHEET_H) { MessagesMegaphoneSheet(store, rubyBalance = 100, onClose = {}) }

    private fun feedRows(): List<String> = listOf(
        WP14Scenes.feedRow("x1", 12, "g-2", name = "민트"),
        WP14Scenes.feedRow("x2", 40, "g-1", name = "보리", sender = "d0000000-0000-4000-8000-0000000000a3"),
        WP14Scenes.feedRow("x3", 90, "g-2", name = "탈퇴한 사용자", sender = null, deleted = true),
    )

    /** 지난 확성기([내 그룹 전부]): 칩 · 줄 그룹 꼬리표 · g-2 그룹장의 [내리기]. [ownerOfSecond] 가 기준선 손잡이(역할 하나). */
    private fun feedStore(ownerOfSecond: Boolean) = WP14Scenes.store(
        groups = listOf(WP14Scenes.group("g-1", "소마 15기"), WP14Scenes.group("g-2", "주말 스터디", role = if (ownerOfSecond) "owner" else "member")),
        select = "g-2",
        feed = feedRows(),
    )

    // ---------------------------------------------------------------- ① 스냅숏

    /** 작성 시트(group): 그룹 설명 · '보낼 그룹' 칩(지금 탭 고른 그룹이 기본) · 그 그룹 받는 사람 수. 기준선 = 둘째 그룹 이름 한 글자. */
    @Test
    fun megaphoneSheetGroupsLight() {
        val scene = WP14Scenes.store(groups = WP14Scenes.twoGroups("주말 스터디"), select = "g-2")
        val other = WP14Scenes.store(groups = WP14Scenes.twoGroups("주말 스터디반"), select = "g-2")
        W4cDesktopSnapshots.check("screens/messages", "wp14-megaphone-sheet-groups-light", W, SHEET_H, sheet(scene), sheet(other))
    }

    /** 지난 확성기: 칩 줄 · 꼬리표 · [내리기](그룹장) · 탈퇴한 사용자. 기준선 = 같은 줄인데 둘째 그룹에서 그룹원(→ [내리기] 없음). */
    @Test
    fun megaphoneFeedGroupsLight() {
        val scene = feedStore(ownerOfSecond = true)
        val other = feedStore(ownerOfSecond = false)
        W4cDesktopSnapshots.check(
            "screens/messages", "wp14-megaphone-feed-groups-light", W, FEED_H,
            frame(FEED_H) { MessagesMegaphoneFeedPage(scene, onBack = {}) },
            frame(FEED_H) { MessagesMegaphoneFeedPage(other, onBack = {}) },
        )
    }

    // ---------------------------------------------------------------- ② 화면 짝 게이트

    @Test
    fun legacySheetHasNoPickerAndGroupSheetHasChips() {
        val legacy = WP14Scenes.store(mode = TestServerMode.legacy, draft = "모두 안녕")
        runComposeUiTest {
            setContent { sheet(legacy)() }
            waitForIdle()
            onNodeWithTag(MegaphoneGroupTags.PICKER).assertDoesNotExist()
            onNodeWithText(MegaphoneText.explainer).assertExists()
            onNodeWithText(MegaphoneText.groupExplainer).assertDoesNotExist()
            onNodeWithTag(MessagesTags.MEGAPHONE_SEND).assertIsEnabled()
        }
        val grouped = WP14Scenes.store(groups = WP14Scenes.twoGroups("주말 스터디"), select = "g-2")
        runComposeUiTest {
            setContent { sheet(grouped)() }
            waitForIdle()
            onNodeWithTag(MegaphoneGroupTags.PICKER).assertExists()
            onNodeWithText(MegaphoneText.groupExplainer).assertExists()
            onNodeWithText("지금 보내면 5명의 화면에 떠요").assertExists()
            onNodeWithTag(MegaphoneGroupTags.choice("g-1")).performClick()
            waitForIdle()
        }
        assertEquals("g-1", grouped.megaphone.selectedTeamID, "칩을 눌렀는데 보낼 그룹이 그대로다")
    }

    @Test
    fun lockedPickerKeepsTheGroup() {
        val locked = WP14Scenes.store(groups = WP14Scenes.twoGroups("주말 스터디"), select = "g-2", lockPending = true)
        assertTrue(locked.megaphone.isTeamLocked, "시험 조립: 결과 모르는 요청 id 를 쥐어야 한다")
        runComposeUiTest {
            setContent { sheet(locked)() }
            waitForIdle()
            onNodeWithTag(MegaphoneGroupTags.LOCKED).assertExists()
            onNodeWithText(MegaphoneText.groupLocked).assertExists()
            onNodeWithTag(MegaphoneGroupTags.choice("g-1")).performClick()
            waitForIdle()
        }
        assertEquals("g-2", locked.megaphone.selectedTeamID, "잠겼는데 칩이 그룹을 바꿨다")
    }

    @Test
    fun singleGroupIsFixedAndPersonalIsOff() {
        val single = WP14Scenes.store(groups = listOf(WP14Scenes.group("g-1", "소마 15기")))
        runComposeUiTest {
            setContent { sheet(single)() }
            waitForIdle()
            onNodeWithTag(MegaphoneGroupTags.FIXED).assertExists()
            onNodeWithTag(MegaphoneGroupTags.choice("g-1")).assertDoesNotExist()
        }
        // 같은 글이 든 채(기준선 = 위 legacy 시트는 같은 글로 켜진다) — 끈 까닭은 개인이라서다.
        val personal = WP14Scenes.store(groups = emptyList(), draft = "모두 안녕")
        runComposeUiTest {
            setContent { sheet(personal)() }
            waitForIdle()
            onNodeWithText(MegaphoneText.personal).assertExists()
            onNodeWithTag(MessagesTags.MEGAPHONE_SEND).assertIsNotEnabled()
            onNodeWithTag(MegaphoneGroupTags.PICKER).assertDoesNotExist()
        }
        runComposeUiTest {
            setContent { frame(LIST_H) { MessagesListScreen(personal, onOpen = {}, onNewConversation = {}, onMegaphone = {}) }() }
            waitForIdle()
            onNodeWithContentDescription("${MessagesListText.megaphone}, ${MegaphoneText.personal}").assertExists()
        }
        // 기준선: 그룹이 있으면 📢 는 평소 이름.
        runComposeUiTest {
            setContent { frame(LIST_H) { MessagesListScreen(single, onOpen = {}, onNewConversation = {}, onMegaphone = {}) }() }
            waitForIdle()
            onNodeWithContentDescription(MessagesListText.megaphone).assertExists()
        }
    }

    @Test
    fun feedChipsTagsAndHideFollowRole() {
        val owner = feedStore(ownerOfSecond = true)
        runComposeUiTest {
            setContent { frame(FEED_H) { MessagesMegaphoneFeedPage(owner, onBack = {}) }() }
            waitForIdle()
            onNodeWithTag(MegaphoneGroupTags.FEED_ALL).assertExists()
            onNodeWithTag(MegaphoneGroupTags.feedChip("g-1")).assertExists()
            onNodeWithTag(MegaphoneGroupTags.feedChip("g-2")).assertExists()
            onNodeWithTag(MegaphoneGroupTags.feedTag("x1")).assertExists()
            onNodeWithTag(MegaphoneGroupTags.feedHide("x1")).assertExists()
            onNodeWithTag(MegaphoneGroupTags.feedHide("x2")).assertDoesNotExist()
            onNodeWithTag(MegaphoneGroupTags.feedHide("x3")).assertExists()
            onNodeWithText("탈퇴한 사용자").assertExists()
            onNodeWithTag(MegaphoneGroupTags.feedChip("g-1")).performClick()
            waitForIdle()
        }
        assertEquals("g-1", owner.megaphoneFeed.teamID)
        // 기준선: legacy 는 칩이 없다.
        val legacy = WP14Scenes.store(mode = TestServerMode.legacy, feed = listOf(WP14Scenes.feedRow("y1", 5, null)))
        runComposeUiTest {
            setContent { frame(FEED_H) { MessagesMegaphoneFeedPage(legacy, onBack = {}) }() }
            waitForIdle()
            onNodeWithTag(MegaphoneGroupTags.FEED_CHIPS).assertDoesNotExist()
            onNodeWithTag(MegaphoneGroupTags.feedHide("y1")).assertDoesNotExist()
        }
        assertFalse(legacy.megaphone.groupScope.groupMode)
    }

    @Test
    fun sheetSendButtonIsWiredToTheScopeBlock() {
        val mp = java.io.File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
        fun code(rel: String) = com.yehsung.aingcheck.ui.theme.SwiftStyleComments.strip(java.io.File(mp, rel).readText()).filter { !it.isWhitespace() }
        val sheets = code("ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/screens/messages/MessagesSheets.kt")
        assertTrue(sheets.contains("enabled=mega.scopeBlock==null&&(field.isComposing||mega.canRequestSend)"), "[보내기]가 범위 막기와 짝이 아니다")
        assertTrue(sheets.contains("LaunchedEffect(mega,gate,profile){mega.syncScope()}"), "서버 문 · 내 그룹이 바뀌어도 범위를 다시 맞추지 않는다")
        assertTrue(sheets.contains("MegaphoneGroupPicker(mega)"), "작성 시트에 보낼 그룹이 없다")
    }

    companion object {
        const val W = 380
        const val SHEET_H = 640
        const val FEED_H = 640
        const val LIST_H = 560
    }
}
