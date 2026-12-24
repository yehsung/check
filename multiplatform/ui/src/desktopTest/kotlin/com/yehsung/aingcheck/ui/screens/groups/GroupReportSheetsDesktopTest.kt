// 〔판 10 · 다듬기 3〕 그룹 길 신고 시트 · 사람 시트(아이폰 1.0.20 맞춤) — 화면 의미:
//  ① 이유 넷(1:1 과 같은 글자) · '기타'면 '직접 적기' 칸 · 200자 넘침은 안내 한 줄 + 단추 꺼짐(자르지 않는다) · [신고하고 차단] 설명 한 줄 · 정지면 제보 안내.
//  ② 순위 탭 사람별 판: 내 줄이 아닌 줄을 누르면 사람 시트([메시지 보내기] · [신고] · [차단] · [신고하고 차단]) · 내 줄은 누를 수 없다 ·
//     [신고하고 차단] → '{이름}님을 신고할까요?' · [차단] → 1:1 차단 확인 시트 · [메시지 보내기] → 그 사람 대화.
//  ③ 대결 시트의 group 길은 '기타'일 때만 직접 적기 · legacy 길은 판 9 시트 그대로.
// 보내는 순서(신고 ok 뒤에만 차단)는 스토어 시험(GroupProfileReportTest)이 잰다 — 여기는 시트가 무엇을 그리고 무엇을 넘기는가만.
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextClearance
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.games.DuelReportTarget
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.rankings.RankingsScope
import com.yehsung.aingcheck.core.stores.rankings.RankingsStore
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.ReportDrafts
import com.yehsung.aingcheck.ui.components.kit.LocalPhoneDesign
import com.yehsung.aingcheck.ui.games.duel.DuelReportSheet
import com.yehsung.aingcheck.ui.screens.messages.MessagesReportSheet
import com.yehsung.aingcheck.ui.screens.messages.MessagesReportTarget
import com.yehsung.aingcheck.ui.screens.messages.MessagesTags
import com.yehsung.aingcheck.ui.screens.messages.SuspendedReportTags
import com.yehsung.aingcheck.ui.screens.rankings.PersonSheetTags
import com.yehsung.aingcheck.ui.screens.rankings.RankingsMyFace
import com.yehsung.aingcheck.ui.screens.rankings.RankingsPersonDeps
import com.yehsung.aingcheck.ui.screens.rankings.RankingsScreen
import com.yehsung.aingcheck.ui.screens.session.kit.KitTags
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class GroupReportSheetsDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    private fun frame(content: @Composable () -> Unit): @Composable () -> Unit = {
        ScreenScene(false, art, Modifier.size(W.dp, H.dp)) { content() }
    }

    // ---------------------------------------------------------------- ① 신고 시트

    // 없으면: 명세 ◇ 다섯 이유가 서버에 가 셋이 invalid_reason 이 되거나, '기타' 칸이 늘 서서 숨은 글이 실린다.
    @Test
    fun fourReasonsAndOtherOpensDirectInput() = runComposeUiTest {
        val sent = mutableListOf<Pair<ContentReportReason, String>>()
        setContent {
            frame {
                GroupReportSheet(title = "이 그룹을 신고할까요?", isSending = false, notice = null, onSubmit = { r, d -> sent += r to d }, onClose = {})
            }()
        }
        onNodeWithText("이 그룹을 신고할까요?").assertExists()
        for (label in listOf("스팸", "욕설·괴롭힘", "부적절한 내용", "기타")) onNodeWithText(label).assertExists()
        for (old in listOf("욕설·혐오", "성적인 내용", "광고·스팸", "사칭", "그 밖")) onAllNodesWithText(old).assertCountEquals(0)
        onNodeWithTag(GroupReportTags.SUBMIT).assertIsNotEnabled()
        onNodeWithTag(GroupReportTags.reason("spam")).performClick()
        onAllNodesWithTag(GroupReportTags.DETAIL).assertCountEquals(0)
        onNodeWithTag(GroupReportTags.SUBMIT).assertIsEnabled().assertTextContains("신고하기")
        onNodeWithTag(GroupReportTags.reason("other")).performClick()
        onNodeWithTag(GroupReportTags.DETAIL).assertExists()
        onNodeWithText("직접 적기", useUnmergedTree = true).assertExists()
        onNodeWithTag(GroupReportTags.COUNTER).assertTextContains("0/200")
        onNodeWithTag(GroupReportTags.DETAIL).performTextInput("광고 이름이에요")
        onNodeWithTag(GroupReportTags.SUBMIT).performScrollTo().performClick()
        assertEquals(listOf(ContentReportReason.other to "광고 이름이에요"), sent)
    }

    // 없으면: 200자를 넘긴 글이 잘려 나가거나 그대로 보내져 서버 too_long 으로만 안다.
    @Test
    fun overflowShowsLineAndDisablesSubmitWithoutTruncating() = runComposeUiTest {
        val sent = mutableListOf<String>()
        setContent { frame { GroupReportSheet(title = "이 글을 신고할까요?", isSending = false, notice = null, onSubmit = { _, d -> sent += d }, onClose = {}) }() }
        onNodeWithTag(GroupReportTags.reason("other")).performClick()
        onNodeWithTag(GroupReportTags.DETAIL).performTextInput("가".repeat(201))
        onNodeWithTag(GroupReportTags.OVERFLOW, useUnmergedTree = true).assertExists()
        onNodeWithText("자세한 내용은 200자까지예요", useUnmergedTree = true).assertExists()
        onNodeWithTag(GroupReportTags.COUNTER).assertTextContains("201/200")
        onNodeWithTag(GroupReportTags.SUBMIT).performScrollTo().assertIsNotEnabled()
        // 기준선: 200자면 안내가 없고 그대로(잘리지 않은 원문) 넘긴다.
        onNodeWithTag(GroupReportTags.DETAIL).performTextClearance()
        onNodeWithTag(GroupReportTags.DETAIL).performTextInput("가".repeat(200))
        onAllNodesWithTag(GroupReportTags.OVERFLOW, useUnmergedTree = true).assertCountEquals(0)
        onNodeWithTag(GroupReportTags.SUBMIT).performScrollTo().assertIsEnabled().performClick()
        assertEquals(listOf("가".repeat(200)), sent)
    }

    /** 〔판 20 · 전체 점검 12-23〕 1:1 판이 열려 신고 창이 통째로 걷혀도 쓴 글은 남고, 보낸 뒤에는 지워지고, 다른 대상에는 안 보인다. */
    @Test
    fun aReportBeingWrittenSurvivesTheSheetGoingAway() = runComposeUiTest {
        ReportDrafts.clearAll()
        val shown = mutableStateOf<String?>("team_name:g1")
        setContent {
            CompositionLocalProvider(LocalPhoneDesign provides true) {
                frame {
                    shown.value?.let { key ->
                        GroupReportSheet(title = "이 그룹을 신고할까요?", isSending = false, notice = null, key = key, onSubmit = { _, _ -> }, onClose = {})
                    }
                }()
            }
        }
        onNodeWithTag(GroupReportTags.reason("other")).performClick()
        onNodeWithTag(GroupReportTags.DETAIL).performTextInput("광고 이름이에요")
        waitForIdle()
        shown.value = null
        waitForIdle()
        shown.value = "team_name:g1"
        waitForIdle()
        onNodeWithTag(GroupReportTags.DETAIL).assertTextContains("광고 이름이에요")
        shown.value = null
        waitForIdle()
        shown.value = "team_name:g2"
        waitForIdle()
        onAllNodesWithTag(GroupReportTags.DETAIL).assertCountEquals(0)
        shown.value = null
        waitForIdle()

        val refused = runBlocking { ReportDrafts.sending("team_name:g1") { false } }
        assertEquals(false to "광고 이름이에요", refused to ReportDrafts.text("team_name:g1"), "거절이면 글을 쥔다")
        runBlocking { ReportDrafts.sending("team_name:g1") { true } }
        assertEquals("", ReportDrafts.text("team_name:g1"), "보낸 글은 지운다")
        ReportDrafts.clearAll()
    }

    @Test
    fun reportAndBlockHasNoteAndButtonText() = runComposeUiTest {
        setContent {
            frame {
                GroupReportSheet(
                    title = "구름님을 신고할까요?", isSending = false, notice = "지금은 할 수 없어요", andBlock = true,
                    onSubmit = { _, _ -> }, onClose = {},
                )
            }()
        }
        onNodeWithText("구름님을 신고할까요?").assertExists()
        onNodeWithTag(GroupReportTags.AND_BLOCK_NOTE).assertTextContains("신고한 뒤 차단해요 · 차단하면 서로 메시지를 주고받을 수 없어요")
        onNodeWithTag(GroupReportTags.SUBMIT).assertTextContains("신고하고 차단")
        onNodeWithText("지금은 할 수 없어요", useUnmergedTree = true).assertExists()
        onAllNodesWithTag(SuspendedReportTags.PANEL).assertCountEquals(0)
    }

    @Test
    fun suspendedShowsFeedbackPanelInsteadOfTheForm() = runComposeUiTest {
        setContent {
            frame { GroupReportSheet(title = "이 그룹을 신고할까요?", isSending = false, notice = null, suspended = true, onSubmit = { _, _ -> }, onClose = {}) }()
        }
        onNodeWithTag(SuspendedReportTags.PANEL).assertExists()
        onAllNodesWithTag(GroupReportTags.SUBMIT).assertCountEquals(0)
        onAllNodesWithTag(GroupReportTags.reason("spam")).assertCountEquals(0)
    }

    // ---------------------------------------------------------------- ② 사람 시트(순위 탭 사람별)

    private fun person(id: String, name: String, seconds: Long, rank: Long) =
        """{"person":{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null},"week_seconds":$seconds,"rank":$rank}"""

    private val teamMine = """{"status":"ok","mode":"group","requests_out":[],"teams":[
        {"team_id":"team-1","name":"아잉 데모팀","role":"member","visibility":"public","join_policy":"open","member_count":3,"weekly_goal_hours":40,
         "joined_at":"2026-09-01T00:00:00+00:00","prefs":{"show_work":true}}]}"""

    private fun routes(): (RecordedRequest) -> String? = { r ->
        when (r.rpcName) {
            "team_mine" -> teamMine
            "team_league" -> """{"status":"ok","week_start":"2026-09-14","min_visible":3,"rows":[]}"""
            "team_person_ranking" -> """{"status":"ok","week_start":"2026-09-14","rows":[
                ${person(DemoFixtures.DEMO_USER, "새벽", 25200, 1)},${person("u-2", "구름", 18000, 2)},${person("u-3", "바람", 3600, 3)}]}"""
            "my_account" -> """{"status":"ok","rank":{"token":{"group":true,"global":false},"minigame":{"group":true,"global":false},"duel":{"group":true,"global":false}}}"""
            "token_usage_board", "minigame_board", "minigame_yesterday_winner" -> "[]"
            else -> if (r.path == "/rest/v1/profiles" && r.method == "GET") """[{"token_usage_public":true}]""" else null
        }
    }

    private class PeopleRig(val h: ScreenHarness, val rankings: RankingsStore, val messages: MessagesStore)

    private fun TestScope.peopleRig(mode: TestServerMode = TestServerMode.group): PeopleRig {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.rankings), null)
        h.serverMode = mode
        h.override = routes()
        h.signIn()
        advanceUntilIdle()
        val rankings = RankingsStore(h.context, h.storeScope, ScreenTestCollation)
        rankings.tabDidAppear()
        advanceUntilIdle()
        rankings.selectScope(RankingsScope.group)
        advanceUntilIdle()
        val messages = MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-1" })
        return PeopleRig(h, rankings, messages)
    }

    // 없으면: 내 줄에 신고 · 차단 시트가 서거나, 다른 사람 줄을 눌러도 아무 일이 없다(아이폰과 다른 화면).
    @Test
    fun personRowsOpenTheSheetExceptMyOwnRow() = runTest {
        val r = peopleRig()
        assertTrue(r.rankings.showsPeople, "시험 조립: 사람별 판이어야 한다")
        val opened = mutableListOf<String>()
        runComposeUiTest {
            setContent {
                frame {
                    val scope = rememberCoroutineScope()
                    RankingsScreen(
                        r.rankings, RankingsMyFace("fox", CharacterMood.Working), scope, onSelectBoard = {}, scrollable = false, isPhone = true,
                        person = RankingsPersonDeps(r.messages) { opened += it },
                    )
                }()
            }
            waitForIdle()
            onAllNodesWithTag(PersonSheetTags.row(DemoFixtures.DEMO_USER)).assertCountEquals(0)
            onNodeWithTag(PersonSheetTags.row("u-3")).assertExists()
            onNodeWithTag(PersonSheetTags.row("u-2")).performClick()
            waitForIdle()
            onNodeWithTag(GroupReportTags.PERSON_SHEET).assertExists()
            onNodeWithTag(GroupReportTags.PERSON_MESSAGE).assertTextContains("메시지 보내기")
            onNodeWithTag(GroupReportTags.PERSON_REPORT).assertTextContains("신고")
            onNodeWithTag(GroupReportTags.PERSON_BLOCK).assertTextContains("차단")
            onNodeWithTag(GroupReportTags.PERSON_REPORT_AND_BLOCK).assertTextContains("신고하고 차단")

            // [신고하고 차단] → '{이름}님을 신고할까요?' + 설명 한 줄 + [신고하고 차단]. 닫으면 사람 시트로 돌아온다.
            onNodeWithTag(GroupReportTags.PERSON_REPORT_AND_BLOCK).performClick()
            waitForIdle()
            onNodeWithText("구름님을 신고할까요?").assertExists()
            onNodeWithTag(GroupReportTags.AND_BLOCK_NOTE).assertExists()
            onNodeWithTag(GroupReportTags.SUBMIT).assertTextContains("신고하고 차단")
            onNodeWithTag(KitTags.SHEET_CLOSE).performClick()
            waitForIdle()
            onNodeWithTag(GroupReportTags.PERSON_SHEET).assertExists()

            // [신고] → 같은 제목, 설명 없음 · 단추 [신고하기].
            onNodeWithTag(GroupReportTags.PERSON_REPORT).performClick()
            waitForIdle()
            onNodeWithText("구름님을 신고할까요?").assertExists()
            onAllNodesWithTag(GroupReportTags.AND_BLOCK_NOTE).assertCountEquals(0)
            onNodeWithTag(GroupReportTags.SUBMIT).assertTextContains("신고하기")
            onNodeWithTag(KitTags.SHEET_CLOSE).performClick()
            waitForIdle()

            // [차단] → 1:1 차단 확인 시트(확인 없는 차단 없음).
            onNodeWithTag(GroupReportTags.PERSON_BLOCK).performClick()
            waitForIdle()
            onNodeWithTag(MessagesTags.BLOCK_SHEET).assertExists()
            onNodeWithText(BlockReportText.blockConfirmTitle("구름")).assertExists()
            onNodeWithTag(KitTags.SHEET_CLOSE).performClick()
            waitForIdle()

            // [메시지 보내기] → 그 사람 대화(시트는 닫힌다).
            onNodeWithTag(GroupReportTags.PERSON_MESSAGE).performClick()
            waitForIdle()
            onAllNodesWithTag(GroupReportTags.PERSON_SHEET).assertCountEquals(0)
        }
        assertEquals(listOf("u-2"), opened)
        assertTrue(r.h.requests.none { it.rpcName == "report_target" || it.rpcName == "block_user" }, "시트를 열고 닫기만 했는데 보냈다")
    }

    @Test
    fun withoutPersonDepsRowsAreNotTappable() = runTest {
        val r = peopleRig()
        runComposeUiTest {
            setContent {
                frame {
                    val scope = rememberCoroutineScope()
                    RankingsScreen(r.rankings, RankingsMyFace("fox", CharacterMood.Working), scope, onSelectBoard = {}, scrollable = false, isPhone = true)
                }()
            }
            waitForIdle()
            onAllNodesWithTag(PersonSheetTags.row("u-2")).assertCountEquals(0)
        }
    }

    // ---------------------------------------------------------------- ③ 대결 시트 group 길 · legacy 길

    private fun TestScope.messagesRig(mode: TestServerMode): MessagesStore {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.base))
        h.serverMode = mode
        h.signIn()
        advanceUntilIdle()
        return MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-1" })
    }

    // 없으면: group 길 대결 신고에 숨은 글이 실리거나, legacy(판 9) 시트 모양이 바뀐다(DV-09).
    @Test
    fun duelSheetsUseOtherOnlyDetailOnGroupPathAndPan9OnLegacy() = runTest {
        val group = messagesRig(TestServerMode.group)
        assertTrue(group.isGroupMode, "시험 조립: group 이어야 한다")
        runComposeUiTest {
            setContent { frame { DuelReportSheet(group, DuelReportTarget.match(PEER, "구름", MATCH), onSent = {}, onClose = {}) }() }
            waitForIdle()
            onAllNodesWithTag(GroupReportTags.DETAIL).assertCountEquals(0)
            onAllNodesWithText(BlockReportText.reportDetailPlaceholder, useUnmergedTree = true).assertCountEquals(0)
            onNodeWithText("기타").performClick()
            onNodeWithTag(GroupReportTags.DETAIL).assertExists()
            onNodeWithText("직접 적기", useUnmergedTree = true).assertExists()
        }
        runComposeUiTest {
            setContent {
                frame { MessagesReportSheet(group, MessagesReportTarget(PEER, "구름", route = com.yehsung.aingcheck.core.stores.messages.ReportRoute.duelMatch(MATCH)), onSent = {}, onClose = {}) }()
            }
            waitForIdle()
            onAllNodesWithTag(GroupReportTags.DETAIL).assertCountEquals(0)
            onAllNodesWithTag(MessagesTags.REPORT_DETAIL).assertCountEquals(0)
            // 넓힌 대상이 없는 1:1 사람 신고(report_content)는 group 에서도 판 9 시트.
        }
        runComposeUiTest {
            setContent { frame { MessagesReportSheet(group, MessagesReportTarget(PEER, "구름"), onSent = {}, onClose = {}) }() }
            waitForIdle()
            onNodeWithTag(MessagesTags.REPORT_DETAIL).assertExists()
        }
        // 기준선: legacy 대결 시트는 판 9 그대로(이유와 상관없이 '자세히 (선택)' 칸 · 판 9 자리표시).
        val legacy = messagesRig(TestServerMode.legacy)
        runComposeUiTest {
            setContent { frame { DuelReportSheet(legacy, DuelReportTarget.match(PEER, "구름", MATCH), onSent = {}, onClose = {}) }() }
            waitForIdle()
            onNodeWithText(BlockReportText.reportDetailHeader).assertExists()
            onNodeWithText(BlockReportText.reportDetailPlaceholder, useUnmergedTree = true).assertExists()
            onAllNodesWithTag(GroupReportTags.DETAIL).assertCountEquals(0)
        }
    }

    companion object {
        const val W = 380
        const val H = 900
        const val PEER = "d0000000-0000-4000-8000-0000000000a1"
        const val MATCH = "aaaaaaaa-0000-4000-8000-0000000000d1"
    }
}
