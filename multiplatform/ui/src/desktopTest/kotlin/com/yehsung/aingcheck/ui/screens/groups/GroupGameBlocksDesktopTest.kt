// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §1 · §2 · §3-1 · 인계 §4 '그룹 설정 화면'
// 〔판 14 · 그룹 게임 잠그기〕 그룹 설정 '막은 게임' 칸 — 그룹장 · 부그룹장 체크 + '모두 막기' + 저장 · 그룹원 읽기만 · 스위치 꺼짐이면 칸 없음.
package com.yehsung.aingcheck.ui.screens.groups

import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.foundation.ship.likeTheShippedApp
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.stores.groups.GroupSettingsStore
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class GroupGameBlocksDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val repoArt = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    private fun frame(content: @Composable () -> Unit): @Composable () -> Unit = {
        ScreenScene(false, repoArt, Modifier) { Box(Modifier.size(380.dp, 700.dp)) { content() } }
    }

    private fun row(role: String, blocks: String): String =
        """{"team_id":"g-1","name":"새벽반","role":"$role","visibility":"private","join_policy":"open","admin_managed":false,"member_count":3,""" +
            """"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0,""" +
            """"invite_by_members":false,"game_blocks":$blocks}"""

    private class Rig(val h: ScreenHarness, val store: GroupSettingsStore) {
        fun patches(): List<String> = h.requests.filter { it.rpcName == "team_update" }.map { it.bodyText }
    }

    private fun TestScope.rig(role: String, blocks: String = "[]", switchOn: Boolean = true, updateReply: String = """{"status":"ok"}"""): Rig {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        val boot = ServerModeFixtures.appBootstrapGroup.replace("\"features\":{", "\"features\":{\"team_game_blocks\":$switchOn,")
        var saved = blocks
        h.override = { r: RecordedRequest ->
            when (r.rpcName) {
                "team_mine" -> """{"status":"ok","mode":"group","teams":[${row(role, saved)}],"requests_out":[]}"""
                "app_bootstrap" -> boot
                "team_update" -> {
                    if ("\"ok\"" in updateReply) saved = Regex("\"game_blocks\":(\\[[^]]*])").find(r.bodyText)!!.groupValues[1]
                    updateReply
                }
                else -> null
            }
        }
        h.signIn(DemoFixtures.DEMO_USER)
        val groups = GroupsStore(h.context, h.storeScope)
        advanceUntilIdle()
        groups.refresh()
        advanceUntilIdle()
        check(groups.isOpen && groups.groups.size == 1) { "시험 조립: group 문 · 그룹 하나" }
        return Rig(h, GroupSettingsStore(groups, "g-1"))
    }

    private val actions = GroupSettingsActions({}, {}, {}, {})

    /** 〔판 22〕 고르는 칸은 '막은 게임' 안쪽 화면에 선다. */
    private fun editor(r: Rig): @Composable () -> Unit = frame { GroupGameBlocksScreen(r.store, onBack = {}) }

    // 없으면: 그룹장이 고른 게임이 저장되지 않거나(저장 단추 · 체크 줄 · p_patch 한 줄 중 하나가 빠짐) · '모두 막기'를 켜도 낱개가 따로 눌려 섞인 값이 간다.
    @Test
    fun leaderTicksGamesSavesAndAllGreysTheRest() = runTest {
        val r = rig("owner")
        runComposeUiTest {
            setContent(editor(r))
            waitForIdle()
            onNodeWithTag(GroupGameBlockTags.SAVE).performScrollTo().assertIsNotEnabled()
            // 〔12-12〕 내린 언덕 드라이브 · 박치기 축구는 줄이 없다. 〔12-18 다시 엶 · #d_uplcKyndgOiX〕 윷놀이 · 줄다리기 줄은 다시 선다.
            onAllNodesWithTag(GroupGameBlockTags.row(GameBlockKeys.yut)).assertCountEquals(1)
            onAllNodesWithTag(GroupGameBlockTags.row(GameBlockKeys.tug)).assertCountEquals(1)
            // 〔판 18 다시 엶 · #d_I46mw2DgbD4Q〕 언덕 드라이브 줄도 다시 선다 — 남은 내림은 박치기 축구.
            onAllNodesWithTag(GroupGameBlockTags.row(GameBlockKeys.hill)).assertCountEquals(1)
            onAllNodesWithTag(GroupGameBlockTags.row(GameBlockKeys.bumpSoccer)).assertCountEquals(0)
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.gomoku)).performScrollTo().assertIsOff().performClick()
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.tetris)).performScrollTo().performClick()
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.gomoku)).performScrollTo().assertIsOn()
            onNodeWithTag(GroupGameBlockTags.SAVE).performScrollTo().assertIsEnabled().performClick()
            waitForIdle()
        }
        advanceUntilIdle()
        assertEquals(1, r.patches().size)
        assertEquals(true, r.patches()[0].contains(""""p_patch":{"game_blocks":["tetris","gomoku"]}"""), r.patches()[0])
        assertEquals(listOf("tetris", "gomoku"), r.store.gameBlocks)
        assertEquals(GameBlockText.saved, r.store.notice)

        runComposeUiTest {
            setContent(editor(r))
            waitForIdle()
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.tetris)).performScrollTo().assertIsOn()
            onNodeWithTag(GroupGameBlockTags.ALL).performScrollTo().assertIsOff().performClick()
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.chess)).performScrollTo().assertIsOn().assertIsNotEnabled()
            onNodeWithTag(GroupGameBlockTags.SAVE).performScrollTo().performClick()
            waitForIdle()
        }
        advanceUntilIdle()
        assertEquals(true, r.patches().last().contains(""""p_patch":{"game_blocks":["all"]}"""), r.patches().last())
    }

    // 〔판 14 · GGL v2〕 출시 디자인 확인용 그림 — 그룹장 카드(새 안내 글 · 막을 수 있는 게임 줄) · 그룹원 카드 · 두 모드(구성 같음 · 색만 다름).
    @Test
    fun cardsRenderInBothModes() = runTest {
        val leader = rig("owner", blocks = """["gomoku","chess"]""")
        val member = rig("member", blocks = """["gomoku","chess"]""")
        val out = DesktopSnapshots.outDir()
        for ((name, r, editable) in listOf(Triple("leader", leader, true), Triple("member", member, false))) {
            val h = if (editable) 900 else 200
            for (dark in listOf(false, true)) {
                val img = DesktopSnapshots.render(390, h) {
                    ScreenScene(dark, repoArt, Modifier) { Box(Modifier.size(390.dp, h.dp).padding(16.dp)) { if (editable) GroupGameBlocksEditor(r.store) else GroupGameBlocksSummaryCard(r.store) } }
                }
                DesktopSnapshots.writePng(img, java.io.File(out, "ggl-v2-settings-$name-${if (dark) "dark" else "light"}.png"))
                kotlin.test.assertTrue(img.distinctColors() >= 16, "$name 카드가 그려지지 않았다")
            }
        }
    }

    /**
     * 이 앱에 없는 게임(박치기 축구)을 이미 막아 둔 그룹: 줄이 켜진 채 서고, 다른 게임을 고쳐 저장해도 막기가 남고, 체크를 빼고 저장하면 풀리고 줄이 사라진다.
     * 그룹원 요약도 이름을 말한다. 없으면: 다른 기기에서 막아 둔 게임을 이 폰에서 풀 길이 없거나 · 다른 게임을 고칠 때 조용히 풀린다.
     */
    @Test
    fun aGameThisAppLacksCanBeUnblockedWhenAlreadyBlocked() = runTest {
        likeTheShippedApp {
            val owner = rig("owner", blocks = """["bump_soccer"]""")
            val member = rig("member", blocks = """["bump_soccer"]""")
            val memberMixed = rig("member", blocks = """["chess","bump_soccer"]""")
            val soccer = GroupGameBlockTags.row(GameBlockKeys.bumpSoccer)
            runComposeUiTest {
                setContent(editor(owner))
                waitForIdle()
                onNodeWithTag(soccer).performScrollTo().assertIsOn()
                onNode(hasText("박치기 축구")).assertExists()
                for (key in listOf("tetris", "crossy", "gomoku", "chess", "reversi", "alkkagi", "rummy", "mahjong")) {
                    onNodeWithTag(GroupGameBlockTags.row(key)).performScrollTo().assertIsOff()
                }
                onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.gomoku)).performScrollTo().performClick()
                onNodeWithTag(GroupGameBlockTags.SAVE).performScrollTo().assertIsEnabled().performClick()
                waitForIdle()
            }
            advanceUntilIdle()
            assertEquals(1, owner.patches().size)
            assertEquals(true, owner.patches()[0].contains(""""p_patch":{"game_blocks":["gomoku","bump_soccer"]}"""), owner.patches()[0])
            runComposeUiTest {
                setContent(editor(owner))
                waitForIdle()
                onNodeWithTag(soccer).performScrollTo().assertIsOn().performClick()
                onNodeWithTag(soccer).performScrollTo().assertIsOff() // 저장 전에는 줄이 그대로 있다
                onNodeWithTag(GroupGameBlockTags.SAVE).performScrollTo().assertIsEnabled().performClick()
                waitForIdle()
            }
            advanceUntilIdle()
            assertEquals(true, owner.patches().last().contains(""""p_patch":{"game_blocks":["gomoku"]}"""), owner.patches().last())
            runComposeUiTest {
                setContent(editor(owner))
                waitForIdle()
                onAllNodesWithTag(soccer).assertCountEquals(0)
                onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.gomoku)).performScrollTo().assertIsOn()
            }
            runComposeUiTest {
                setContent { frame { GroupSettingsScreen(member.store, actions) }() }
                waitForIdle()
                onNodeWithTag(GroupGameBlockTags.SUMMARY).performScrollTo().assertTextEquals("박치기 축구")
            }
            runComposeUiTest {
                setContent { frame { GroupSettingsScreen(memberMixed.store, actions) }() }
                waitForIdle()
                onNodeWithTag(GroupGameBlockTags.SUMMARY).performScrollTo().assertTextEquals("체스 · 박치기 축구")
            }
            assertEquals(emptyList(), member.patches() + memberMixed.patches())
        }
    }

    /**
     * 〔12-12 내림 검토〕 '모두 막기'를 켰다 끄는 길: 늘 서는 줄만 비고, 이미 막아 둔 이 앱에 없는 게임(박치기 축구)은 그대로 남는다.
     * 없으면(끌 때 빈 값): 내린 키만 막아 둔 그룹은 켰다 끄기만 해도 [저장]이 켜지고, 누르면 그 키가 서버에서 풀린다 —
     * 섞인 그룹(체스 + 언덕 · 축구)은 저장 값이 `[]` 가 된다. 기준선: 보이는 줄(체스)은 끄는 순간 함께 풀린다.
     */
    @Test
    fun allOffKeepsAlreadyBlockedTakenDownKeys() = runTest {
        // 〔판 18〕 언덕은 다시 열어 남은 내린 게임은 박치기 축구 하나다.
        val onlyHidden = rig("owner", blocks = """["bump_soccer"]""")
        val mixed = rig("owner", blocks = """["chess","bump_soccer"]""")
        runComposeUiTest {
            setContent(editor(onlyHidden))
            waitForIdle()
            onNodeWithTag(GroupGameBlockTags.ALL).performScrollTo().assertIsOff().performClick()
            onNodeWithTag(GroupGameBlockTags.SAVE).performScrollTo().assertIsEnabled() // 기준선: 켜면 저장할 값이 바뀐다
            onNodeWithTag(GroupGameBlockTags.ALL).performScrollTo().assertIsOn().performClick()
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.chess)).performScrollTo().assertIsOff()
            onNodeWithTag(GroupGameBlockTags.SAVE).performScrollTo().assertIsNotEnabled()
        }
        runComposeUiTest {
            setContent(editor(mixed))
            waitForIdle()
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.chess)).performScrollTo().assertIsOn()
            onNodeWithTag(GroupGameBlockTags.ALL).performScrollTo().performClick()
            onNodeWithTag(GroupGameBlockTags.ALL).performScrollTo().assertIsOn().performClick()
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.chess)).performScrollTo().assertIsOff()
            onNodeWithTag(GroupGameBlockTags.SAVE).performScrollTo().assertIsEnabled().performClick()
            waitForIdle()
        }
        advanceUntilIdle()
        assertEquals(emptyList(), onlyHidden.patches())
        assertEquals(1, mixed.patches().size)
        assertEquals(true, mixed.patches()[0].contains(""""p_patch":{"game_blocks":["bump_soccer"]}"""), mixed.patches()[0])
        assertEquals(listOf("bump_soccer"), mixed.store.gameBlocks)
    }

    // 없으면: 그룹원에게 체크 · 저장이 서거나(서버 forbidden) · 막은 게임을 볼 길이 없거나 · 스위치가 꺼졌는데 칸이 선다.
    @Test
    fun memberReadsOnlyAndSwitchOffHidesTheCard() = runTest {
        val member = rig("member", blocks = """["gomoku","chess"]""")
        val memberAll = rig("member", blocks = """["all"]""")
        val owner = rig("owner", blocks = """["gomoku","chess"]""")
        val off = rig("owner", blocks = """["gomoku"]""", switchOn = false)
        runComposeUiTest {
            setContent { frame { GroupSettingsScreen(member.store, actions) }() }
            waitForIdle()
            onNodeWithTag(GroupGameBlockTags.SUMMARY).performScrollTo().assertTextEquals("오목 · 체스")
            onAllNodesWithTag(GroupGameBlockTags.SAVE).assertCountEquals(0)
            onAllNodesWithTag(GroupGameBlockTags.ALL).assertCountEquals(0)
        }
        runComposeUiTest {
            setContent { frame { GroupSettingsScreen(memberAll.store, actions) }() }
            waitForIdle()
            onNodeWithTag(GroupGameBlockTags.SUMMARY).performScrollTo().assertTextEquals(GameBlockText.settingsAllOn)
        }
        runComposeUiTest {
            // 기준선: 역할만 다름 — 그룹장은 한 줄 '막은 게임 · 2개 ›'(고르는 칸은 안쪽 화면).
            var opened = 0
            setContent { frame { GroupSettingsScreen(owner.store, GroupSettingsActions({}, {}, {}, {}, openGameBlocks = { opened += 1 })) }() }
            waitForIdle()
            onAllNodesWithTag(GroupGameBlockTags.SUMMARY).assertCountEquals(0)
            onAllNodesWithTag(GroupGameBlockTags.SAVE).assertCountEquals(0)
            onNodeWithTag(GroupGameBlockTags.ROW).performScrollTo()
            onNode(hasText("2개") and hasAnyAncestor(hasTestTag(GroupGameBlockTags.ROW))).assertExists()
            onNodeWithTag(GroupGameBlockTags.ROW).performClick()
            waitForIdle()
            assertEquals(1, opened)
        }
        runComposeUiTest {
            setContent { frame { GroupSettingsScreen(off.store, actions) }() }
            waitForIdle()
            onAllNodesWithTag(GroupGameBlockTags.CARD).assertCountEquals(0)
            onAllNodesWithTag(GroupGameBlockTags.ROW).assertCountEquals(0)
        }
        assertEquals(emptyList(), member.patches() + owner.patches() + off.patches())
    }

    @Test
    fun rowSaysHowManyIncludingGamesThisAppLacks() {
        assertEquals("없음", gameBlocksCount(emptyList()))
        assertEquals("2개", gameBlocksCount(listOf("gomoku", "chess")))
        assertEquals("모두", gameBlocksCount(listOf("all")))
        assertEquals("1개", gameBlocksCount(listOf("bump_soccer")))
        assertEquals("2개", gameBlocksCount(listOf("chess", "bump_soccer")))
    }

    /** 막은 게임 화면 + 껍데기의 시스템 뒤로 자리(켜져 있으면 화면이 받고, 아니면 그냥 나간다). */
    private class Page {
        var backs = 0
        var system: (() -> Unit)? = null
        fun systemBack() = system?.invoke() ?: run { backs += 1 }
    }

    private fun page(store: GroupSettingsStore, p: Page): @Composable () -> Unit = frame {
        GroupGameBlocksScreen(store, onBack = { p.backs += 1 }, systemBack = { enabled, onBack -> p.system = if (enabled) onBack else null })
    }

    // 없으면: 고르고 저장을 잊은 채 나가면 고른 것이 말없이 사라진다. 묻지 않아도 될 때(안 고침 · 되돌림)는 묻지 않는다.
    @Test
    fun leavingWithUnsavedPicksAsksAndSaveSendsOnce() = runTest {
        val r = rig("owner")
        val p = Page()
        runComposeUiTest {
            setContent(page(r.store, p))
            waitForIdle()
            assertEquals(null, p.system, "고친 것이 없으면 시스템 뒤로를 붙잡지 않는다")
            val chess = GroupGameBlockTags.row(GameBlockKeys.chess)
            onNodeWithTag(chess).performScrollTo().performClick()
            onNodeWithTag(chess).performClick()
            waitForIdle()
            assertEquals(null, p.system, "켰다 끄면 고친 것이 없다")

            onNodeWithTag(chess).performClick()
            waitForIdle()
            // 시스템 뒤로 → 물음 · 시트를 그냥 닫으면 고르던 화면 그대로.
            runOnIdle { p.systemBack() }
            waitForIdle()
            onNodeWithText(GroupManageText.gameBlocksAskSave).assertExists()
            assertEquals(0, p.backs)
            onNodeWithTag(GroupManageTags.CONFIRM).performClick()
            repeat(3) {
                testScheduler.advanceUntilIdle()
                waitForIdle()
            }
            assertEquals(1, p.backs, "저장되면 나간다")
        }
        assertEquals(1, r.patches().size)
        assertEquals(listOf("chess"), r.store.gameBlocks)
        assertEquals(false, r.store.groups.hasUnsavedGameBlocks("g-1"))
    }

    @Test
    fun discardLeavesWithoutSending() = runTest {
        val r = rig("owner", blocks = """["gomoku"]""")
        val p = Page()
        runComposeUiTest {
            setContent(page(r.store, p))
            waitForIdle()
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.chess)).performScrollTo().performClick()
            onNodeWithTag(GroupManageTags.BACK).performClick()
            waitForIdle()
            onNodeWithTag(GroupManageTags.CONFIRM_CANCEL).performClick()
            waitForIdle()
        }
        assertEquals(1, p.backs)
        assertEquals(emptyList(), r.patches())
        assertEquals(null, r.store.groups.gameBlocksDraft("g-1"))
        assertEquals(listOf("gomoku"), r.store.gameBlocks)
    }

    // 없으면: 저장이 안 됐는데 화면이 닫혀 저장된 줄 알거나, 고른 것이 지워져 처음부터 다시 고른다.
    @Test
    fun failedSaveStaysWithThePicksAndTheReason() = runTest {
        val r = rig("owner", updateReply = """{"status":"invalid"}""")
        val p = Page()
        runComposeUiTest {
            setContent(page(r.store, p))
            waitForIdle()
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.chess)).performScrollTo().performClick()
            onNodeWithTag(GroupManageTags.BACK).performClick()
            waitForIdle()
            onNodeWithTag(GroupManageTags.CONFIRM).performClick()
            repeat(3) {
                testScheduler.advanceUntilIdle()
                waitForIdle()
            }
            assertEquals(0, p.backs)
            onNodeWithText(GameBlockText.saveFailed).assertExists()
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.chess)).performScrollTo().assertIsOn()
            onNodeWithTag(GroupGameBlockTags.SAVE).performScrollTo().assertIsEnabled()
        }
        assertEquals(1, r.patches().size)
        assertEquals(emptyList(), r.store.gameBlocks)
    }

    /** 뒤로 말고 다른 길(탭 다시 누르기 · 알림)로 나갔다 오면 화면 스토어는 새것이다 — 고르던 값은 남아 있다. 로그아웃하면 없다. */
    @Test
    fun picksSurviveLeavingByAnotherWayButNotSigningOut() = runTest {
        val r = rig("owner")
        runComposeUiTest {
            setContent(page(r.store, Page()))
            waitForIdle()
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.chess)).performScrollTo().performClick()
            waitForIdle()
        }
        runComposeUiTest {
            setContent(page(GroupSettingsStore(r.store.groups, "g-1"), Page()))
            waitForIdle()
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.chess)).performScrollTo().assertIsOn()
            onNodeWithTag(GroupGameBlockTags.SAVE).performScrollTo().assertIsEnabled()
        }
        r.store.groups.reset()
        assertEquals(null, r.store.groups.gameBlocksDraft("g-1"))
        assertEquals(emptyList(), r.patches())
    }
}
