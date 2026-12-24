// 〔판 10 · WP-19〕 나 → 설정의 그룹 절(그룹 화면 문이 열렸을 때 — DV-09) · 소속 센터 줄(소마 밖은 숨김, RG-01).
//  ① 그룹장(서버가 invite 를 줌): 고른 그룹의 서버 코드 · [초대 링크 보내기] — 공유 글의 링크는 서버 값 그대로(◇38, 주소를 짓지 않는다).
//  ② 권한 없는 그룹원(invite 없음): 코드 칸 '—' · 공유 단추 없음(초대 시트의 '그룹장·부그룹장만'과 짝).
//  ③ legacy: 판 9 팀 절 그대로('팀' · '팀 코드') — 그룹 절 없음.  ④ 센터 줄: legacy 는 판 9 그대로, group 은 소마(`is_soma` — 판 13 소마 인계 A3)에 든 사람만.
//     `is_soma` 칸이 없는 옛 서버면 옛 깃발 `admin_managed` 로 접는다.
// 기준선은 언제나 다른 입력(같은 화면 · 역할 / 모드 / is_soma · admin_managed 만 다름).
package com.yehsung.aingcheck.ui.screens.settingscommon

import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import com.yehsung.aingcheck.ui.screens.session.LocalDesktopWording
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.settingsDidAppear
import com.yehsung.aingcheck.core.wire.models.GroupInvite
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.PushPrefs
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingAppearanceMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class WP19SettingsGroupDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }
    private val notifications = FixedNotificationSettings(NotificationPermission.Granted, PushPrefs(message = true, gomokuInvite = true, feedbackReply = true), emptySet())
    private val link = "https://aing-check.vercel.app/g/AB12CD34"

    private fun teamMine(role: String, invite: String?, adminManaged: Boolean = false, isSoma: Boolean? = null) = """{"status":"ok","mode":"group","requests_out":[],"teams":[
        {"team_id":"team-1","name":"아잉 데모팀","role":"$role","visibility":"public","join_policy":"open","admin_managed":$adminManaged,${if (isSoma == null) "" else "\"is_soma\":$isSoma,"}"member_count":3,
         "weekly_goal_hours":40,"joined_at":"2026-09-01T00:00:00+00:00","prefs":{"show_work":true},"invite":${invite ?: "null"}}]}"""

    private val ownerInvite = """{"code":"AB12CD34","expires_at":null,"max_uses":null,"uses":2,"link":"$link"}"""

    private fun settings(mode: TestServerMode, mine: String? = null): MeStore {
        lateinit var me: MeStore
        runTest {
            val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me")
            h.serverMode = mode
            h.override = { r ->
                when {
                    r.rpcName == "team_mine" && mode == TestServerMode.group && mine != null -> mine
                    r.rpcName == "register_device_fcm" -> """{"status":"ok","device_id":"dev-1"}"""
                    else -> null
                }
            }
            h.signIn()
            advanceUntilIdle()
            me = h.meStore()
            me.settingsDidAppear()
            advanceUntilIdle()
        }
        return me
    }

    private class Sharing : SettingsActions by NoSettingsActions {
        var shared: String? = null
        override fun share(text: String) {
            shared = text
        }
    }

    private class Inviting : SettingsActions by NoSettingsActions {
        val opened = mutableListOf<String>()
        override fun openInvite(teamID: String) {
            opened += teamID
        }
    }

    /** 〔판 22〕 폰: 그룹 묶음은 '초대 코드 · AB12CD34 ›' 한 줄 — 누르면 고른 그룹의 초대 시트(코드 · 링크 보내기는 거기 있다). */
    @Test
    fun phoneOwnerSeesOneInviteRowThatOpensTheSheet() = runComposeUiTest {
        val store = settings(TestServerMode.group, teamMine("owner", ownerInvite))
        val actions = Inviting()
        setContent {
            ScreenScene(false, art, Modifier.size(380.dp, 2000.dp)) { SettingsScreen(store, AppearanceStore(ScreenMemoryPrefs()), actions, it, scrollable = false) }
        }
        onNodeWithText("AB12CD34").assertExists()
        onAllNodesWithTag(SettingsTags.GROUP_INVITE).assertCountEquals(0)
        onNode(hasClickAction() and hasAnyAncestor(hasTestTag(SettingsTags.ROW_INVITE))).performSemanticsAction(SemanticsActions.OnClick)
        assertEquals(listOf("team-1"), actions.opened)
    }

    // 없으면: 초대할 수 없는 사람에게 눌러도 할 일이 없는 줄이 선다.
    @Test
    fun phoneMemberWithoutInviteRightsHasNoInviteRow() = runComposeUiTest {
        val store = settings(TestServerMode.group, teamMine("member", null))
        setContent { ScreenScene(false, art, Modifier.size(380.dp, 2000.dp)) { SettingsScene(store, AingAppearanceMode.Light, notifications, it) } }
        onAllNodesWithTag(SettingsTags.ROW_INVITE).assertCountEquals(0)
        onNodeWithTag(SettingsTags.ROW_APPEARANCE).assertExists()
    }

    /** Windows 는 기능 동결 — 예전 그룹 절 · 절 제목 그대로고 폰의 짧은 줄은 없다. */
    @Test
    fun windowsKeepsTheOldGroupSection() = runComposeUiTest {
        val store = settings(TestServerMode.group, teamMine("owner", ownerInvite))
        val actions = Sharing()
        setContent {
            CompositionLocalProvider(LocalDesktopWording provides true) {
                ScreenScene(false, art, Modifier.size(380.dp, 2600.dp)) { SettingsScreen(store, AppearanceStore(ScreenMemoryPrefs()), actions, it, scrollable = false) }
            }
        }
        for (title in listOf(MeText.groupSection, MeText.rankSection, MeText.safetySection, MeText.accountSection)) onNodeWithText(title).assertExists()
        for (tag in listOf(SettingsTags.ROW_RANK, SettingsTags.ROW_APPEARANCE, SettingsTags.ROW_INVITE, SettingsTags.ROW_NOTIFICATIONS)) onAllNodesWithTag(tag).assertCountEquals(0)
        onNodeWithTag(SettingsTags.GROUP_INVITE_CODE).assertTextEquals("AB12CD34")
        // 긴 설정 화면(스크롤 없이 그림)의 아래쪽 — 좌표 누르기 대신 단추의 누름 동작을 부른다.
        onNodeWithTag(SettingsTags.GROUP_INVITE_SHARE).performSemanticsAction(SemanticsActions.OnClick)
        val text = actions.shared
        assertEquals(GroupManageText.shareText("아잉 데모팀", link, "AB12CD34"), text)
        assertTrue(text!!.lines().contains(link), "서버 링크를 그대로 싣는다(◇38)")
        assertFalse("팀 코드" in text, "옛 팀 코드 문장이 아니다")
    }

    @Test
    fun legacyKeepsTheVersionNineTeamSection() = runComposeUiTest {
        val store = settings(TestServerMode.legacy)
        setContent { ScreenScene(false, art, Modifier.size(380.dp, 2000.dp)) { SettingsScene(store, AingAppearanceMode.Light, notifications, it) } }
        onAllNodesWithTag(SettingsTags.GROUP_INVITE).assertCountEquals(0)
        onNodeWithText(MeText.inviteCodeTitle).assertExists()
        onAllNodesWithText(MeText.groupInviteCodeTitle).assertCountEquals(0)
    }

    // 없으면(판 10~12 — admin_managed 로 판정): 12-06 소마 깃발을 끈 뒤 소마 그룹원 모두의 '소속 센터' 줄이 사라진다(대표 "구분은 해놔야돼").
    @Test
    fun centerRowStandsOnlyForSomaInGroupMode() = runComposeUiTest {
        val cases = listOf(
            Triple("is_soma 참 · 깃발 꺼짐(12-06 뒤 소마)", settings(TestServerMode.group, teamMine("member", null, adminManaged = false, isSoma = true)), true),
            Triple("is_soma 거짓 · 깃발 꺼짐(다른 그룹)", settings(TestServerMode.group, teamMine("member", null, adminManaged = false, isSoma = false)), false),
            Triple("is_soma 칸 없음 · 깃발 켬(옛 서버로 접기)", settings(TestServerMode.group, teamMine("member", null, adminManaged = true)), true),
            Triple("is_soma 거짓 · 깃발 켬(소마 아닌 운영자 관리)", settings(TestServerMode.group, teamMine("member", null, adminManaged = true, isSoma = false)), false),
            Triple("legacy(판 9 그대로)", settings(TestServerMode.legacy), true),
        )
        val which = androidx.compose.runtime.mutableStateOf(cases.first().second)
        setContent { ScreenScene(false, art, Modifier.size(380.dp, 2400.dp)) { SettingsScene(which.value, AingAppearanceMode.Light, notifications, it, androidRows = true) } }
        for ((name, store, shows) in cases) {
            which.value = store
            waitForIdle()
            assertEquals(if (shows) 1 else 0, onAllNodesWithTag(SettingsTags.CENTER_ROW).fetchSemanticsNodes().size, "$name: 센터 줄이 ${if (shows) "없다" else "섰다"}")
        }
    }

    @Test
    fun groupInviteRuleMatchesTheInviteSheetPermissions() {
        val invite = GroupInvite(code = "AB12CD34", link = link)
        val owner = GroupSummary("team-1", "아잉 데모팀", role = "owner", invite = invite)
        val row = SettingsRules.groupInvite(owner, suspended = false)
        assertEquals("AB12CD34", row.codeText)
        assertEquals(GroupManageText.shareText("아잉 데모팀", link, "AB12CD34"), row.shareText)
        // 같은 그룹 · 정지 · 운영자 관리 · 초대 없음(권한 없는 그룹원) → '—' · 공유 없음.
        for (blocked in listOf(
            SettingsRules.groupInvite(owner, suspended = true),
            SettingsRules.groupInvite(owner.copy(adminManaged = true), suspended = false),
            SettingsRules.groupInvite(owner.copy(role = "member", invite = null), suspended = false),
        )) {
            assertEquals("—", blocked.codeText)
            assertNull(blocked.shareText)
        }
        // 링크가 없으면 코드만 싣는다(주소를 짓지 않는다).
        val noLink = SettingsRules.groupInvite(owner.copy(invite = GroupInvite(code = "AB12CD34")), suspended = false)
        assertFalse(noLink.shareText!!.contains("http"))
        // 그룹이 없다(개인).
        val personal = SettingsRules.groupInvite(null, suspended = false)
        assertEquals(MeText.noGroup, personal.name)
        assertEquals("—", personal.codeText)
        assertNull(personal.shareText)
    }
}
