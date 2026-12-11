// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §3-2(requests_out · team_preview · team_public_list 의 game_blocks) · §6-2(순위 그룹 범위)
// 〔판 14 · 그룹 게임 잠그기〕 들기 전 '○○·○○ 게임을 막아 둔 그룹이에요' 한 줄 + 순위 미니게임 메뉴에서 그 그룹이 막은 게임 빼기.
package com.yehsung.aingcheck.ui.screens.groups

import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.session.signup.SignUpStore
import kotlinx.coroutines.test.runTest
import com.yehsung.aingcheck.ui.screens.session.TeamJoinFields
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.core.wire.models.GroupOutgoingRequest
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.groups.GroupJoinOutcome
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.groups.PublicGroupRowState
import com.yehsung.aingcheck.core.wire.models.GroupPreview
import com.yehsung.aingcheck.core.wire.models.PublicGroupItem
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.rankings.RankingsScreenRules
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

@OptIn(ExperimentalTestApi::class, kotlinx.coroutines.ExperimentalCoroutinesApi::class)
class GroupPreJoinGameBlocksDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val repoArt = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @Composable
    private fun join(blocks: List<String>?, alreadyMember: Boolean) {
        val code = remember { TextFieldState("ABCD1234") }
        val result = if (alreadyMember) GroupJoinSheetRules.result(GroupJoinOutcome.AlreadyMember("g-2"), GroupListText.alreadyMember) else null
        ScreenScene(false, repoArt, Modifier) {
            Box(Modifier.size(380.dp, 700.dp)) {
                GroupJoinContent(
                    open = true, suspended = false, code = code, isChecking = false,
                    preview = GroupPreview(name = "새벽반", memberCount = 7, joinPolicy = "approval", gameBlocks = blocks),
                    previewFailure = null, canJoin = true, isJoining = false, result = result, isCancelling = false, cancelNotice = null, showWork = null,
                    onPreview = {}, onJoin = {}, onCancel = {}, onClose = {}, onOpenGroup = {},
                )
            }
        }
    }

    // 없으면: 테트리스를 막은 그룹에 들고 나서야 테트리스가 잠긴 것을 안다(계약 §3-2 '가입 전 한 줄').
    @Test
    fun codePreviewSaysWhichGamesTheGroupBlocks(): Unit = runComposeUiTest {
        val blocks = mutableStateOf<List<String>?>(listOf("tetris", "gomoku"))
        val member = mutableStateOf(false)
        setContent { join(blocks.value, member.value) }
        waitForIdle()
        onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertTextEquals("테트리스·오목 게임을 막아 둔 그룹이에요")
        blocks.value = listOf("all")
        waitForIdle()
        onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertTextEquals("모든 게임을 막아 둔 그룹이에요")
        blocks.value = null
        waitForIdle()
        onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertDoesNotExist()
        blocks.value = listOf("tetris")
        member.value = true
        waitForIdle()
        onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertDoesNotExist()
    }

    // 없으면: 공개 목록 줄이 막힌 게임을 말하지 않는다 · 꺼짐(칸 없음)에도 빈 줄이 선다.
    @Test
    fun publicListRowCarriesTheLineOnlyWhenTheServerSendsBlocks() {
        val item = PublicGroupItem(teamId = "p-1", name = "새벽반", memberCount = 3, gameBlocks = listOf("mahjong", "chess", "tetris", "gomoku"))
        val row = GroupDiscoverRules.row(item, PublicGroupRowState.Joinable, notice = null, isCancelling = false)
        assertEquals("테트리스·오목·체스 외 1개 게임을 막아 둔 그룹이에요", row.gameBlocksLine)
        assertNull(GroupDiscoverRules.row(item.copy(gameBlocks = null), PublicGroupRowState.Joinable, null, false).gameBlocksLine)
        assertNull(GroupDiscoverRules.row(item.copy(gameBlocks = emptyList()), PublicGroupRowState.Joinable, null, false).gameBlocksLine)
        assertEquals(GameBlockText.preJoinLine(listOf("tetris")), "테트리스 게임을 막아 둔 그룹이에요")
    }

    // 없으면: 그 그룹 칩에서 막은 게임 순위가 빈 표로 남거나, 보던 게임이 빠졌는데 메뉴가 그 게임을 가리킨다.
    @Test
    fun rankingMenuDropsTheGamesTheChosenGroupBlocks() {
        val hidden = setOf(MiniGameKind.timingBar, MiniGameKind.tetris)
        val kinds = RankingsScreenRules.miniGameKinds(isPhone = true, hidden = hidden)
        assertEquals(RankingsScreenRules.miniGameKinds(isPhone = true).filterNot { it in hidden }, kinds)
        assertEquals(kinds.first(), RankingsScreenRules.miniGameKindFallback(MiniGameKind.timingBar, kinds))
        assertNull(RankingsScreenRules.miniGameKindFallback(kinds.first(), kinds), "보던 게임이 남았으면 그대로")
        assertNull(RankingsScreenRules.miniGameKindFallback(MiniGameKind.tetris, emptyList()), "모두 막았으면 옮길 곳이 없다(안내 한 줄)")
    }

    // 없으면: '승인 기다리는 중' 줄이 그 그룹이 막은 게임을 말하지 않는다(계약 §3-2 requests_out).
    @Test
    fun pendingRequestRowCarriesTheLine() {
        val request = GroupOutgoingRequest(requestId = "r-1", teamId = "g-9", name = "새벽반", gameBlocks = listOf("chess"))
        assertEquals("체스 게임을 막아 둔 그룹이에요", GroupPendingRow.of(request, isCancelling = false).gameBlocksLine)
        assertNull(GroupPendingRow.of(request.copy(gameBlocks = null), isCancelling = false).gameBlocksLine)
    }

    // 없으면: 로그인 전 초대 코드 미리보기에 막힌 게임 줄이 없다(키만 오는 칸 — 사람 정보 없음).
    @Test
    fun signUpCodePreviewCarriesTheLine() = runTest {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.session.serverGate.applyRelease(
            ClientReleaseResponse(status = "ok", platform = "android", minBuild = 1, mode = "group", gate = "off", features = AppBootstrap.Features()),
        )
        val form = SignUpStore(h.session).teamForm
        runComposeUiTest {
            setContent { ScreenScene(false, repoArt, Modifier) { Box(Modifier.size(390.dp, 400.dp)) { TeamJoinFields(form, onSubmit = {}) } } }
            waitForIdle()
            onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertDoesNotExist()
            // 〔12-11 내림〕 내린 게임(윷놀이 · 줄다리기)은 이름을 말하지 않는다 — 함께 막은 체스만.
            runOnIdle { form.groupPreview.value = GroupPreview(name = "새벽반", memberCount = 3, joinPolicy = "open", gameBlocks = listOf("yut", "tug", "chess")) }
            waitForIdle()
            onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertTextEquals("체스 게임을 막아 둔 그룹이에요")
            runOnIdle { form.groupPreview.value = GroupPreview(name = "새벽반", memberCount = 3, joinPolicy = "open") }
            waitForIdle()
            onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertDoesNotExist()
        }
    }
}
