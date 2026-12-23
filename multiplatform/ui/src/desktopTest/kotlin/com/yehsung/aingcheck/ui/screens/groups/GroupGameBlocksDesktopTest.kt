// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §1 · §2 · §3-1 · 인계 §4 '그룹 설정 화면'
// 〔판 14 · 그룹 게임 잠그기〕 그룹 설정 '막은 게임' 칸 — 그룹장 · 부그룹장 체크 + '모두 막기' + 저장 · 그룹원 읽기만 · 스위치 꺼짐이면 칸 없음.
package com.yehsung.aingcheck.ui.screens.groups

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

    private fun TestScope.rig(role: String, blocks: String = "[]", switchOn: Boolean = true): Rig {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        val boot = ServerModeFixtures.appBootstrapGroup.replace("\"features\":{", "\"features\":{\"team_game_blocks\":$switchOn,")
        var saved = blocks
        h.override = { r: RecordedRequest ->
            when (r.rpcName) {
                "team_mine" -> """{"status":"ok","mode":"group","teams":[${row(role, saved)}],"requests_out":[]}"""
                "app_bootstrap" -> boot
                "team_update" -> {
                    saved = Regex("\"game_blocks\":(\\[[^]]*])").find(r.bodyText)!!.groupValues[1]
                    """{"status":"ok"}"""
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

    // 없으면: 그룹장이 고른 게임이 저장되지 않거나(저장 단추 · 체크 줄 · p_patch 한 줄 중 하나가 빠짐) · '모두 막기'를 켜도 낱개가 따로 눌려 섞인 값이 간다.
    @Test
    fun leaderTicksGamesSavesAndAllGreysTheRest() = runTest {
        val r = rig("owner")
        runComposeUiTest {
            setContent { frame { GroupSettingsScreen(r.store, actions) }() }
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
            setContent { frame { GroupSettingsScreen(r.store, actions) }() }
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
                    ScreenScene(dark, repoArt, Modifier) { Box(Modifier.size(390.dp, h.dp).padding(16.dp)) { GroupGameBlocksCard(r.store, editable) } }
                }
                DesktopSnapshots.writePng(img, java.io.File(out, "ggl-v2-settings-$name-${if (dark) "dark" else "light"}.png"))
                kotlin.test.assertTrue(img.distinctColors() >= 16, "$name 카드가 그려지지 않았다")
            }
        }
    }

    /**
     * 〔12-12 새 게임 셋 내림 · 대표 #d_gyqkKyZxfxXW〕 언덕 드라이브 · 박치기 축구를 이미 막아 둔 그룹: 그룹장 목록엔 두 줄이 없고(나머지 여덟 줄),
     * 다른 게임을 고쳐 저장해도 막아 둔 두 키는 서버 값에 남는다(다시 열 때 그대로) · 그룹원 요약은 두 이름을 말하지 않는다(그것만 막았으면 '막은 게임이 없어요').
     * 없으면: 두 줄이 서거나 · 저장이 두 키를 지우거나 · 요약에 "언덕 드라이브 · 박치기 축구"가 나온다.
     */
    @Test
    fun newThreeAlreadyBlockedStayOnTheServerButNeverShow() = runTest {
        // 〔판 18〕 언덕은 다시 열어 남은 내린 게임은 박치기 축구 하나다.
        val owner = rig("owner", blocks = """["bump_soccer"]""")
        val member = rig("member", blocks = """["bump_soccer"]""")
        val memberMixed = rig("member", blocks = """["chess","bump_soccer"]""")
        runComposeUiTest {
            setContent { frame { GroupSettingsScreen(owner.store, actions) }() }
            waitForIdle()
            onAllNodesWithTag(GroupGameBlockTags.row(GameBlockKeys.bumpSoccer)).assertCountEquals(0)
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
            setContent { frame { GroupSettingsScreen(member.store, actions) }() }
            waitForIdle()
            onNodeWithTag(GroupGameBlockTags.SUMMARY).performScrollTo().assertTextEquals(GameBlockText.settingsNone)
        }
        runComposeUiTest {
            setContent { frame { GroupSettingsScreen(memberMixed.store, actions) }() }
            waitForIdle()
            onNodeWithTag(GroupGameBlockTags.SUMMARY).performScrollTo().assertTextEquals("체스")
        }
        assertEquals(emptyList(), member.patches() + memberMixed.patches())
    }

    /**
     * 〔12-12 내림 검토〕 '모두 막기'를 켰다 끄는 길: 보이는 줄만 비고, 이미 막아 둔 내린 게임 키(언덕 드라이브 · 박치기 축구)는 그대로 남는다.
     * 없으면(끌 때 빈 값): 내린 키만 막아 둔 그룹은 켰다 끄기만 해도 [저장]이 켜지고, 누르면 그 키가 서버에서 풀린다 —
     * 섞인 그룹(체스 + 언덕 · 축구)은 저장 값이 `[]` 가 된다. 기준선: 보이는 줄(체스)은 끄는 순간 함께 풀린다.
     */
    @Test
    fun allOffKeepsAlreadyBlockedTakenDownKeys() = runTest {
        // 〔판 18〕 언덕은 다시 열어 남은 내린 게임은 박치기 축구 하나다.
        val onlyHidden = rig("owner", blocks = """["bump_soccer"]""")
        val mixed = rig("owner", blocks = """["chess","bump_soccer"]""")
        runComposeUiTest {
            setContent { frame { GroupSettingsScreen(onlyHidden.store, actions) }() }
            waitForIdle()
            onNodeWithTag(GroupGameBlockTags.ALL).performScrollTo().assertIsOff().performClick()
            onNodeWithTag(GroupGameBlockTags.SAVE).performScrollTo().assertIsEnabled() // 기준선: 켜면 저장할 값이 바뀐다
            onNodeWithTag(GroupGameBlockTags.ALL).performScrollTo().assertIsOn().performClick()
            onNodeWithTag(GroupGameBlockTags.row(GameBlockKeys.chess)).performScrollTo().assertIsOff()
            onNodeWithTag(GroupGameBlockTags.SAVE).performScrollTo().assertIsNotEnabled()
        }
        runComposeUiTest {
            setContent { frame { GroupSettingsScreen(mixed.store, actions) }() }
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
            setContent { frame { GroupSettingsScreen(owner.store, actions) }() }
            waitForIdle()
            onAllNodesWithTag(GroupGameBlockTags.SUMMARY).assertCountEquals(0) // 기준선: 역할만 다름
            onNodeWithTag(GroupGameBlockTags.SAVE).performScrollTo().assertExists()
        }
        runComposeUiTest {
            setContent { frame { GroupSettingsScreen(off.store, actions) }() }
            waitForIdle()
            onAllNodesWithTag(GroupGameBlockTags.CARD).assertCountEquals(0)
        }
        assertEquals(emptyList(), member.patches() + owner.patches() + off.patches())
    }
}
