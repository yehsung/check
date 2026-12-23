// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §3-2(requests_out · team_preview · team_public_list 의 game_blocks) · CHANGE-1211 §6(v2 글)
// 〔판 14 · GGL v2〕 들기 전 '○○·○○은/는 이 그룹 사람끼리 할 수 없어요' 한 줄(맥 · 아이폰 공용 코어 글 그대로 · 12-12 조사는 끝 글자 받침으로).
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
import com.yehsung.aingcheck.core.stores.groups.GroupJoinOutcome
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.groups.PublicGroupRowState
import com.yehsung.aingcheck.core.wire.models.GroupPreview
import com.yehsung.aingcheck.core.wire.models.PublicGroupItem
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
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
    private fun join(blocks: List<String>?, alreadyMember: Boolean, dark: Boolean = false) {
        val code = remember { TextFieldState("ABCD1234") }
        val result = if (alreadyMember) GroupJoinSheetRules.result(GroupJoinOutcome.AlreadyMember("g-2"), GroupListText.alreadyMember) else null
        ScreenScene(dark, repoArt, Modifier) {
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
        onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertTextEquals("테트리스·오목은 이 그룹 사람끼리 할 수 없어요")
        blocks.value = listOf("all")
        waitForIdle()
        onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertTextEquals("이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요")
        blocks.value = null
        waitForIdle()
        onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertDoesNotExist()
        blocks.value = listOf("tetris")
        member.value = true
        waitForIdle()
        onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertDoesNotExist()
    }

    // 〔판 14 · GGL v2〕 출시 디자인 확인용 그림 — 초대 코드 미리보기의 들기 전 한 줄(새 글) · 두 모드(구성 같음 · 색만 다름).
    @Test
    fun codePreviewRendersInBothModes() {
        val out = DesktopSnapshots.outDir()
        for (dark in listOf(false, true)) {
            val img = DesktopSnapshots.render(380, 700) { join(listOf("gomoku", "chess"), alreadyMember = false, dark = dark) }
            DesktopSnapshots.writePng(img, java.io.File(out, "ggl-v2-join-preview-${if (dark) "dark" else "light"}.png"))
            kotlin.test.assertTrue(img.distinctColors() >= 32, "미리보기가 그려지지 않았다")
        }
    }

    // 없으면: 공개 목록 줄이 막힌 게임을 말하지 않는다 · 꺼짐(칸 없음)에도 빈 줄이 선다.
    @Test
    fun publicListRowCarriesTheLineOnlyWhenTheServerSendsBlocks() {
        val item = PublicGroupItem(teamId = "p-1", name = "새벽반", memberCount = 3, gameBlocks = listOf("mahjong", "chess", "tetris", "gomoku"))
        val row = GroupDiscoverRules.row(item, PublicGroupRowState.Joinable, notice = null, isCancelling = false)
        assertEquals("테트리스·오목·체스 외 1개는 이 그룹 사람끼리 할 수 없어요", row.gameBlocksLine)
        assertNull(GroupDiscoverRules.row(item.copy(gameBlocks = null), PublicGroupRowState.Joinable, null, false).gameBlocksLine)
        assertNull(GroupDiscoverRules.row(item.copy(gameBlocks = emptyList()), PublicGroupRowState.Joinable, null, false).gameBlocksLine)
        assertEquals(GameBlockText.preJoinLine(listOf("tetris")), "테트리스는 이 그룹 사람끼리 할 수 없어요")
    }

    // 없으면: '승인 기다리는 중' 줄이 그 그룹이 막은 게임을 말하지 않는다(계약 §3-2 requests_out).
    @Test
    fun pendingRequestRowCarriesTheLine() {
        val request = GroupOutgoingRequest(requestId = "r-1", teamId = "g-9", name = "새벽반", gameBlocks = listOf("chess"))
        assertEquals("체스는 이 그룹 사람끼리 할 수 없어요", GroupPendingRow.of(request, isCancelling = false).gameBlocksLine)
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
            // 〔12-18 다시 엶 · #d_uplcKyndgOiX〕 윷 · 줄다리기 이름도 말한다(정본 차례 — 체스 · 윷 · 줄).
            onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertTextEquals("체스·아잉 윷놀이·아잉 줄다리기는 이 그룹 사람끼리 할 수 없어요")
            // 〔12-12 새 게임 셋 내림〕 내린 박치기 축구는 이름을 말하지 않는다 — 그것만 막은 그룹이면 줄이 없다.
            runOnIdle { form.groupPreview.value = GroupPreview(name = "새벽반", memberCount = 3, joinPolicy = "open", gameBlocks = listOf("gomoku", "bump_soccer")) }
            waitForIdle()
            onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertTextEquals("오목은 이 그룹 사람끼리 할 수 없어요")
            runOnIdle { form.groupPreview.value = GroupPreview(name = "새벽반", memberCount = 3, joinPolicy = "open", gameBlocks = listOf("bump_soccer")) }
            waitForIdle()
            onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertDoesNotExist()
            // 〔판 18 다시 엶 · #d_I46mw2DgbD4Q〕 언덕 드라이브는 이름을 다시 말한다.
            runOnIdle { form.groupPreview.value = GroupPreview(name = "새벽반", memberCount = 3, joinPolicy = "open", gameBlocks = listOf("hill", "bump_soccer")) }
            waitForIdle()
            onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertTextEquals("언덕 드라이브는 이 그룹 사람끼리 할 수 없어요")
            runOnIdle { form.groupPreview.value = GroupPreview(name = "새벽반", memberCount = 3, joinPolicy = "open") }
            waitForIdle()
            onNodeWithTag(GroupTags.JOIN_GAME_BLOCKS).assertDoesNotExist()
        }
    }
}
